begin;
create or replace function public.alpha_take_auth_attempt(operation text, fingerprint text)
returns boolean
language plpgsql security invoker set search_path = ''
as $$
declare
  attempts_now integer;
  window_size interval := interval '15 minutes';
begin
  if operation is null or operation not in ('login_ip', 'login_account', 'recovery', 'invite', 'password', 'tracking')
    or fingerprint is null or fingerprint !~ '^[a-f0-9]{64}$' then
    raise invalid_parameter_value;
  end if;
  insert into alpha_private.rate_limits as r
    values (operation, fingerprint, now(), 1)
    on conflict on constraint rate_limits_pkey do update
    set attempts = case when r.window_started <= now() - window_size then 1 else least(r.attempts + 1, 100) end,
      window_started = case when r.window_started <= now() - window_size then now() else r.window_started end
    returning attempts into attempts_now;
  return attempts_now <= case operation when 'login_ip' then 30 when 'invite' then 15 else 8 end;
end $$;
insert into alpha_private.permissions values ('tracking.manage','Emitir e revogar acompanhamento do cliente');
insert into alpha_private.role_permissions values ('attendant','tracking.manage');

create table alpha_private.order_tracking (
 order_id uuid primary key references alpha_private.service_orders,
 token_hash text unique not null check(token_hash ~ '^[a-f0-9]{64}$'),
 code_hash text not null check(code_hash ~ '^[a-f0-9]{64}$'),
 issued_at timestamptz not null default now(),
 lifetime_days integer not null check(lifetime_days between 1 and 365),
 revoked_at timestamptz,
 receipt_allowed boolean not null default false,
 issued_by uuid not null references alpha_private.staff
);
alter table alpha_private.order_tracking enable row level security;
revoke all on alpha_private.order_tracking from public,anon,authenticated;

create function alpha_private.tracking_admin(target uuid,operation text,token_hash text,code_hash text,days integer,allow_receipt boolean)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('tracking.manage') then raise insufficient_privilege; end if;
 if operation='issue' then
  insert into alpha_private.order_tracking(order_id,token_hash,code_hash,lifetime_days,receipt_allowed,issued_by)
  values(target,token_hash,code_hash,days,allow_receipt,auth.uid())
  on conflict(order_id) do update set token_hash=excluded.token_hash,code_hash=excluded.code_hash,
   lifetime_days=excluded.lifetime_days,receipt_allowed=excluded.receipt_allowed,issued_by=excluded.issued_by,
   issued_at=now(),revoked_at=null;
 elsif operation='revoke' then
  update alpha_private.order_tracking set revoked_at=now() where order_id=target and revoked_at is null;
 elsif operation<>'read' then raise invalid_parameter_value; end if;
 if operation in ('issue','revoke') then
  insert into alpha_private.order_events(order_id,actor_id,event,after_value)
  values(target,auth.uid(),'tracking',jsonb_build_object('label',case when operation='issue' then 'Acompanhamento emitido' else 'Acompanhamento revogado' end));
 end if;
 return jsonb_build_object('number',o.number,'access',(select jsonb_build_object(
  'issued_at',t.issued_at,'revoked_at',t.revoked_at,'lifetime_days',t.lifetime_days,'receipt_allowed',t.receipt_allowed
 ) from alpha_private.order_tracking t where t.order_id=target));
end $$;

create function alpha_private.tracking_order(token_digest text,order_number text,code_digest text)
returns uuid language sql stable set search_path=''
as $$
 select t.order_id from alpha_private.order_tracking t join alpha_private.service_orders o on o.id=t.order_id
 left join alpha_private.order_pickups p on p.order_id=o.id
 where t.revoked_at is null and
  greatest(t.issued_at,coalesce(p.recorded_at,t.issued_at))+make_interval(days=>t.lifetime_days)>now()
  and ((token_digest is not null and t.token_hash=token_digest)
   or (token_digest is null and o.number=order_number and t.code_hash=code_digest));
$$;

create function alpha_private.public_status(status_code text) returns text language sql immutable set search_path=''
as $$
 select case status_code
 when 'received' then 'Equipamento recebido'
 when 'waiting_analysis' then 'Aguardando análise técnica'
 when 'diagnosing' then 'Em análise técnica'
 when 'waiting_approval' then 'Aguardando sua decisão'
 when 'approved' then 'Orçamento aprovado'
 when 'declined' then 'Orçamento recusado'
 when 'waiting_parts' then 'Aguardando peças'
 when 'repair' then 'Em manutenção'
 when 'testing' then 'Em testes'
 when 'ready' then 'Pronto para retirada'
 when 'delivered' then 'Entregue'
 when 'unrepairable' then 'Sem reparo'
 when 'cancelled' then 'Cancelado'
 when 'warranty_return' then 'Retorno em garantia'
 end;
$$;

create function alpha_private.tracking_public_view(token_digest text,order_number text,code_digest text)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare target uuid;
begin
 target:=alpha_private.tracking_order(token_digest,order_number,code_digest);
 if target is null then return null; end if;
 return (select jsonb_build_object('number',o.number,'status',alpha_private.public_status(o.status),
  'equipment',concat_ws(' ',d.brand,d.model),'received_at',o.received_at,'due_on',o.due_on,
  'timeline',(select coalesce(jsonb_agg(jsonb_build_object('status',alpha_private.public_status(e.after_value->>'status'),
    'date',e.occurred_at) order by e.id),'[]') from alpha_private.order_events e
    where e.order_id=target and e.event in ('received','status','pickup','quote_issued','quote_decided')
     and alpha_private.public_status(e.after_value->>'status') is not null),
  'quote',(select alpha_private.quote_projection(q.id) from alpha_private.quotes q
    where q.order_id=target and q.state in ('issued','approved','declined') order by q.version desc limit 1),
  'diagnostic',(select case when v.released then v.customer_summary end from alpha_private.diagnostics g
   join alpha_private.diagnostic_versions v on v.diagnostic_id=g.id where g.order_id=target order by v.version desc limit 1),
  'receipt',case when a.receipt_allowed then (select r.snapshot-'customer'-'receiver' from alpha_private.order_receipts r where r.order_id=target) end
 ) from alpha_private.service_orders o join alpha_private.devices d on d.id=o.device_id
 join alpha_private.order_tracking a on a.order_id=o.id where o.id=target);
end $$;

create function alpha_private.tracking_decide(token_digest text,order_number text,code_digest text,
 quote_id uuid,decision text,selected_items uuid[]) returns void language plpgsql security definer set search_path=''
as $$
declare target uuid; q alpha_private.quotes%rowtype; o alpha_private.service_orders%rowtype; decision_state text; new_quote uuid;
 selection_size integer; selected_total bigint; next_version integer;
begin
 target:=alpha_private.tracking_order(token_digest,order_number,code_digest);
 if target is null then raise insufficient_privilege; end if;
 select * into o from alpha_private.service_orders where id=target for update;
 if target is distinct from alpha_private.tracking_order(token_digest,order_number,code_digest) then raise insufficient_privilege; end if;
 select * into q from alpha_private.quotes where id=quote_id and order_id=target;
 if not found or q.state<>'issued' or o.status<>'waiting_approval'
   or q.valid_until<(now() at time zone 'America/Sao_Paulo')::date then raise sqlstate 'PT409'; end if;
 if decision not in ('approve','decline','partial') or decision is null then raise invalid_parameter_value; end if;
 decision_state:=case when decision='decline' then 'declined' else 'approved' end;
 if decision='partial' then
  select count(*),sum(unit_total::bigint*quantity) into selection_size,selected_total
   from alpha_private.quote_items where quote_id=q.id and id=any(selected_items);
  if selection_size=0 or selection_size is distinct from cardinality(selected_items)
   or selection_size >= (select count(*) from alpha_private.quote_items where quote_id=q.id) then raise invalid_parameter_value; end if;
  select max(version)+1 into next_version from alpha_private.quotes where order_id=target;
  update alpha_private.quotes set state='superseded' where id=q.id;
  insert into alpha_private.quotes(order_id,version,state,terms,warranty,deadline,valid_until,
   issued_at,decision_at,decision_channel,authored_by,analysis_credit)
  values(target,next_version,'approved',q.terms,q.warranty,q.deadline,q.valid_until,now(),now(),'portal_partial',
   q.authored_by,least(q.analysis_credit,selected_total)) returning id into new_quote;
  insert into alpha_private.quote_items(quote_id,request_id,service_id,description,quantity,unit_total,unit_material,rule_id,rule_version,internal_inputs)
  select new_quote,gen_random_uuid(),service_id,description,quantity,unit_total,unit_material,rule_id,rule_version,internal_inputs
  from alpha_private.quote_items where quote_id=q.id and id=any(selected_items);
 else
  new_quote:=q.id;
  next_version:=q.version;
  update alpha_private.quotes set state=decision_state,decision_at=now(),decision_channel='portal' where id=q.id;
 end if;
 update alpha_private.service_orders set status=decision_state,revision=revision+1 where id=target;
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(target,null,'quote_decided',jsonb_build_object('status',decision_state,'label',
  case decision when 'partial' then 'Seleção de serviços aprovada pelo cliente' when 'approve' then 'Orçamento aprovado pelo cliente' else 'Orçamento recusado pelo cliente' end,
  'version',next_version,'quote',new_quote));
end $$;
alter table alpha_private.order_events alter column actor_id drop not null;
create or replace function alpha_private.order_operations(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; assignable boolean;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 assignable:=o.status not in ('delivered','cancelled','unrepairable') and alpha_private.customer_permission('orders.assign');
 return jsonb_build_object('revision',o.revision,'assigned',o.technician_id,'can_assign',assignable,
  'technicians',case when assignable then (select coalesce(jsonb_agg(jsonb_build_object('id',s.user_id,'name',s.display_name)
   order by s.display_name),'[]') from alpha_private.staff s join alpha_private.staff_roles r using(user_id)
   where s.active and r.role_code='technician') else '[]'::jsonb end,
  'transitions',(select coalesce(jsonb_agg(jsonb_build_object('code',t.next,'label',s.label,'reason_required',t.reason_required)
   order by s.label),'[]') from alpha_private.order_transitions t join alpha_private.order_statuses s on s.code=t.next
   where t.previous=o.status and alpha_private.customer_permission(t.permission)),
  'history',(select coalesce(jsonb_agg(to_jsonb(h) order by h.id desc),'[]') from (
   select e.id,e.event,e.occurred_at,coalesce(a.display_name,'Cliente pelo portal') as actor,e.after_value
   from alpha_private.order_events e left join alpha_private.staff a on a.user_id=e.actor_id where e.order_id=target
   order by e.id desc limit 100
  ) h)
 );
end $$;

create function public.alpha_tracking_admin(target uuid,operation text,token_hash text,code_hash text,days integer,allow_receipt boolean)
returns jsonb language sql set search_path='' as $$ select alpha_private.tracking_admin($1,$2,$3,$4,$5,$6); $$;
create function public.alpha_tracking_public_view(token_digest text,order_number text,code_digest text)
returns jsonb language sql stable set search_path='' as $$ select alpha_private.tracking_public_view($1,$2,$3); $$;
create function public.alpha_tracking_decide(token_digest text,order_number text,code_digest text,quote_id uuid,decision text,selected_items uuid[])
returns void language sql set search_path='' as $$ select alpha_private.tracking_decide($1,$2,$3,$4,$5,$6); $$;
revoke execute on function alpha_private.tracking_order(text,text,text),alpha_private.public_status(text),
 alpha_private.tracking_admin(uuid,text,text,text,integer,boolean),public.alpha_tracking_admin(uuid,text,text,text,integer,boolean),
 alpha_private.tracking_public_view(text,text,text),public.alpha_tracking_public_view(text,text,text),
 alpha_private.tracking_decide(text,text,text,uuid,text,uuid[]),public.alpha_tracking_decide(text,text,text,uuid,text,uuid[])
 from public,anon,authenticated;
grant execute on function alpha_private.tracking_admin(uuid,text,text,text,integer,boolean),
 public.alpha_tracking_admin(uuid,text,text,text,integer,boolean) to authenticated;
grant execute on function alpha_private.tracking_public_view(text,text,text),public.alpha_tracking_public_view(text,text,text),
 alpha_private.tracking_decide(text,text,text,uuid,text,uuid[]),public.alpha_tracking_decide(text,text,text,uuid,text,uuid[])
 to service_role;
commit;

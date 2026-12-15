begin;
-- Duration chosen by staff. Existing historical orders are not backfilled.
alter table alpha_private.service_orders add column warranty_months integer
  check(warranty_months between 1 and 120);
alter table alpha_private.service_orders alter column warranty_months set default 3;
-- A repair may finish without an itemized quote. Allow one OS-level certificate.
alter table alpha_private.order_warranties alter column service_id drop not null,
 alter column quote_id drop not null,
 add constraint warranty_source check (
   (service_id is not null and quote_id is not null) or
   (service_id is null and policy_id is null and ends_on is not null and ends_on>=starts_on)
 );
create unique index warranty_order_only on alpha_private.order_warranties(order_id) where service_id is null;

create function alpha_private.warranty_end(ticket uuid) returns date
language sql stable set search_path='' as $$
 select max(ends_on) from alpha_private.order_warranties where order_id=ticket
$$;
revoke all on function alpha_private.warranty_end(uuid) from public,anon,authenticated;

create function alpha_private.order_term(target uuid,expected integer,months integer,destination text,note text)
returns void language plpgsql security definer set search_path='' as $$
declare o alpha_private.service_orders;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id) and
   alpha_private.customer_permission('orders.progress'),false) then raise insufficient_privilege; end if;
 if o.revision is distinct from expected or o.status in ('ready','delivered','cancelled','unrepairable','declined')
   or exists(select from alpha_private.order_warranties where order_id=target)
   then raise sqlstate 'PT409'; end if;
 if destination is null or months is null or months not between 1 and 120 then raise invalid_parameter_value; end if;
 if o.warranty_months is distinct from months then
  update alpha_private.service_orders set warranty_months=months,
   revision=revision+case when destination='' then 1 else 0 end where id=target;
  insert into alpha_private.order_events(order_id,actor_id,event,before_value,after_value)
  values(target,auth.uid(),'warranty.term',jsonb_build_object('months',o.warranty_months),
   jsonb_build_object('months',months,'label','Garantia em meses: '||months));
 end if;
 if destination<>'' then
  perform alpha_private.change_order(target,expected,'status',null,destination,note);
 end if;
end $$;
create function public.alpha_order_term(target uuid,expected integer,months integer,destination text,note text)
returns void language sql security invoker set search_path='' as $$
 select alpha_private.order_term($1,$2,$3,$4,$5)
$$;
revoke all on function alpha_private.order_term(uuid,integer,integer,text,text),public.alpha_order_term(uuid,integer,integer,text,text) from public,anon,authenticated;
grant execute on function alpha_private.order_term(uuid,integer,integer,text,text),public.alpha_order_term(uuid,integer,integer,text,text) to authenticated;

create or replace function alpha_private.issue_warranties() returns trigger language plpgsql security definer set search_path='' as $$
declare q uuid; d date:=(now() at time zone 'America/Sao_Paulo')::date; expiry date;
begin
 if tg_table_name='order_pickups' then return new; end if;
 if new.status<>'ready' or old.status='ready' or exists(select from alpha_private.order_warranties where order_id=new.id)
 then return new; end if;
 expiry:=(d+make_interval(months=>coalesce(new.warranty_months,3)))::date;
 select id into q from alpha_private.quotes where order_id=new.id and state='approved' order by version desc limit 1;
 insert into alpha_private.order_warranties(order_id,service_id,quote_id,policy_id,starts_on,ends_on,terms)
 select distinct new.id,i.service_id,q,p.id,d,greatest(expiry,d+p.days+p.additional_days),
   coalesce(p.terms,'Garantia registrada na conclusão da OS.')
 from alpha_private.quote_items i
 left join alpha_private.quote_warranty_policies f on f.quote_id=q and f.service_id=i.service_id
 left join alpha_private.warranty_policy_versions p on p.id=f.policy_id
 where i.quote_id=q and i.service_id is not null;
 if not found then
  insert into alpha_private.order_warranties(order_id,quote_id,starts_on,ends_on,terms)
  values(new.id,q,d,expiry,'Garantia registrada na conclusão da OS.');
 end if;
 return new;
end $$;

create or replace function alpha_private.tracking_order(token_digest text,order_number text,code_digest text)
returns uuid language sql stable set search_path='' as $$
 select t.order_id from alpha_private.order_tracking t join alpha_private.service_orders o on o.id=t.order_id
 where t.revoked_at is null and
  ((token_digest is not null and t.token_hash=token_digest)
   or (token_digest is null and o.number=order_number and t.code_hash=code_digest))
  and coalesce(alpha_private.warranty_end(t.order_id)>=(now() at time zone 'America/Sao_Paulo')::date,
   case when o.status in ('delivered','ready') then false
    when o.status in ('cancelled','declined','unrepairable') then t.issued_at+make_interval(days=>t.lifetime_days)>now()
    else true end)
$$;
create or replace function alpha_private.order_operations(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; assignable boolean;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 assignable:=o.status not in ('delivered','cancelled','unrepairable') and alpha_private.customer_permission('orders.assign');
 return jsonb_build_object('warranty_months',coalesce(o.warranty_months,3),
  'warranty_end',alpha_private.warranty_end(target),
  'can_set_term',o.status not in ('ready','delivered','cancelled','unrepairable','declined')
    and alpha_private.customer_permission('orders.progress') and not exists(select from alpha_private.order_warranties where order_id=target),
  'revision',o.revision,'assigned',o.technician_id,'can_assign',assignable,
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

create or replace function alpha_private.tracking_admin(target uuid,operation text,token_hash text,code_hash text,days integer,allow_receipt boolean)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('tracking.manage') then raise insufficient_privilege; end if;
 if operation='issue' then
  if coalesce(alpha_private.warranty_end(target)<(now() at time zone 'America/Sao_Paulo')::date,o.status in ('ready','delivered')) then
   raise sqlstate 'PT409' using message='Portal encerrado';
  end if;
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
 return jsonb_build_object('number',o.number,'warranty_end',alpha_private.warranty_end(target),
  'closed',coalesce(alpha_private.warranty_end(target)<(now() at time zone 'America/Sao_Paulo')::date,o.status in ('ready','delivered')),'access',(select jsonb_build_object(
  'issued_at',t.issued_at,'revoked_at',t.revoked_at,'lifetime_days',t.lifetime_days,'receipt_allowed',t.receipt_allowed
 ) from alpha_private.order_tracking t where t.order_id=target));
end $$;

create or replace function alpha_private.tracking_public_view(token_digest text,order_number text,code_digest text)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare target uuid;
begin
 target:=alpha_private.tracking_order(token_digest,order_number,code_digest);
 if target is null then return null; end if;
 return (select jsonb_build_object('warranty_end',alpha_private.warranty_end(target),
  'closes_at',((alpha_private.warranty_end(target)+1)::timestamp at time zone 'America/Sao_Paulo'),
  'number',o.number,'status',alpha_private.public_status(o.status),
  'equipment',concat_ws(' ',d.brand,d.model),'received_at',o.received_at,'due_on',o.due_on,
  'timeline',(select coalesce(jsonb_agg(jsonb_build_object('status',alpha_private.public_status(coalesce(e.after_value->>'status',case when e.event='quote_issued' then 'waiting_approval' when e.event='quote_decided' then (select q.state from alpha_private.quotes q where q.id::text=e.after_value->>'quote') end)),
    'date',e.occurred_at) order by e.id),'[]') from alpha_private.order_events e
    where e.order_id=target and e.event in ('received','status','pickup','quote_issued','quote_decided')
     and alpha_private.public_status(coalesce(e.after_value->>'status',case when e.event='quote_issued' then 'waiting_approval' when e.event='quote_decided' then (select q.state from alpha_private.quotes q where q.id::text=e.after_value->>'quote') end)) is not null),
  'quote',(select alpha_private.quote_projection(q.id) from alpha_private.quotes q
    where q.order_id=target and q.state in ('issued','approved','declined','estimate') order by (q.state='issued') desc,q.version desc limit 1),
  'diagnostic',(select case when v.released then v.customer_summary end from alpha_private.diagnostics g
   join alpha_private.diagnostic_versions v on v.diagnostic_id=g.id where g.order_id=target order by v.version desc limit 1),
  'documents',(select coalesce(jsonb_agg(u.snapshot order by u.issued_at),'[]') from alpha_private.order_documents u where u.order_id=target and u.shared),
  'photos',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'caption',p.caption) order by p.added_at),'[]') from alpha_private.tracking_photos u join alpha_private.order_photos p on p.id=u.photo_id where u.order_id=target),
  'receipt',case when a.receipt_allowed then (select r.snapshot-'customer'-'receiver' from alpha_private.order_receipts r where r.order_id=target) end
 ) from alpha_private.service_orders o join alpha_private.devices d on d.id=o.device_id
 join alpha_private.order_tracking a on a.order_id=o.id where o.id=target);
end $$;

create or replace function alpha_private.warranty_data() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform alpha_private.business_guard('warranty.manage');
 return jsonb_build_object(
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',label)) from alpha_private.service_catalog),'[]'),
 'policies',coalesce((select jsonb_agg(to_jsonb(e) order by version desc) from alpha_private.warranty_policy_versions e),'[]'),
 'warranties',coalesce((select jsonb_agg(to_jsonb(e)||jsonb_build_object('number',o.number,'customer',c.display_name,'service',coalesce(s.label,concat_ws(' ',d.brand,d.model)),'condition',case when e.ends_on is null then 'pending' when (now() at time zone 'America/Sao_Paulo')::date<=e.ends_on then 'within' else 'expired' end)) from alpha_private.order_warranties e join alpha_private.service_orders o on o.id=e.order_id join alpha_private.customers c on c.id=o.customer_id
 join alpha_private.devices d on d.id=o.device_id left join alpha_private.service_catalog s on s.id=e.service_id
 where alpha_private.can_read_order(o.technician_id)),'[]'),
 'claims',coalesce((select jsonb_agg(to_jsonb(e)||jsonb_build_object('number',o.number)) from alpha_private.warranty_claims e join alpha_private.service_orders o on o.id=e.return_order_id where alpha_private.can_read_order(o.technician_id)),'[]'));
end $$;

commit;

begin;
insert into alpha_private.permissions values ('analysis.manage','Registrar proposta e decisão de análise técnica');
insert into alpha_private.role_permissions values ('attendant','analysis.manage');
create table alpha_private.analysis_fee_rules(
 id uuid primary key default gen_random_uuid(), category text references alpha_private.device_categories,
 complexity text not null default '' check(length(complexity)<=100),
 amount integer not null check(amount between 0 and 1000000),
 credit integer not null check(credit between 0 and amount),
 days integer not null check(days between 1 and 90),
 unique nulls not distinct(category,complexity)
);
insert into alpha_private.analysis_fee_rules(category,complexity,amount,credit,days) values
 (null,'',6000,6000,3),(null,'Placa avançada',15000,15000,5);
create table alpha_private.analysis_fees (
 order_id uuid primary key references alpha_private.service_orders,
 rule_id uuid not null references alpha_private.analysis_fee_rules,
 amount integer not null,credit integer not null,days integer not null,
 state text not null check(state in ('pending','accepted','declined','waived')),
 proposed_by uuid not null references alpha_private.staff,
 decided_by uuid references alpha_private.staff,
 proposed_at timestamptz not null default now(),decided_at timestamptz
);
alter table alpha_private.quotes add column analysis_credit integer not null default 0 check(analysis_credit>=0);
alter table alpha_private.analysis_fee_rules enable row level security;
alter table alpha_private.analysis_fees enable row level security;
revoke all on alpha_private.analysis_fee_rules,alpha_private.analysis_fees from public,anon,authenticated;

create function alpha_private.guard_paid_analysis() returns trigger language plpgsql set search_path=''
as $$
begin
 if new.status='diagnosing' and old.status is distinct from new.status and exists(
  select 1 from alpha_private.analysis_fees where order_id=new.id and state in ('pending','declined')
 ) then raise sqlstate 'PT409' using message='Paid analysis requires authorization'; end if;
 return new;
end $$;
create trigger alpha_require_analysis_approval before update of status on alpha_private.service_orders
 for each row execute function alpha_private.guard_paid_analysis();
revoke execute on function alpha_private.guard_paid_analysis() from public,anon,authenticated;

create function alpha_private.freeze_analysis_credit() returns trigger language plpgsql set search_path=''
as $$
begin
 if new.state='issued' and old.state='draft' then
  new.analysis_credit:=least(
   coalesce((select credit from alpha_private.analysis_fees where order_id=new.order_id and state='accepted'),0),
   coalesce((select sum(unit_total::bigint*quantity) from alpha_private.quote_items where quote_id=new.id),0)
  );
 end if;
 return new;
end $$;
create trigger alpha_quote_analysis_credit before update of state on alpha_private.quotes
 for each row execute function alpha_private.freeze_analysis_credit();
revoke execute on function alpha_private.freeze_analysis_credit() from public,anon,authenticated;

create or replace function alpha_private.quote_projection(target uuid) returns jsonb
language sql stable set search_path=''
as $$
 select jsonb_build_object('id',q.id,'version',q.version,'state',q.state,'terms',q.terms,
  'warranty',q.warranty,'deadline',q.deadline,'valid_until',q.valid_until,'issued_at',q.issued_at,
  'analysis_credit',q.analysis_credit,
  'total',coalesce((select sum(i.unit_total::bigint*i.quantity) from alpha_private.quote_items i where i.quote_id=q.id),0)-q.analysis_credit,
  'items',(select coalesce(jsonb_agg(jsonb_build_object('id',i.id,'description',i.description,'quantity',i.quantity,
    'unit_total',i.unit_total,'unit_material',i.unit_material) order by i.created_at,i.id),'[]')
   from alpha_private.quote_items i where i.quote_id=q.id)
 ) from alpha_private.quotes q where q.id=target;
$$;

create function alpha_private.analysis_for_order(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('analysis.manage') then raise insufficient_privilege; end if;
 return jsonb_build_object('can_propose',o.status in ('received','waiting_analysis'),
  'current',(select jsonb_build_object('state',state,'amount',amount,'credit',credit,'days',days)
    from alpha_private.analysis_fees where order_id=target),
  'rules',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'complexity',r.complexity,'amount',r.amount,'credit',r.credit,'days',r.days)
   order by r.complexity,r.amount),'[]') from alpha_private.analysis_fee_rules r join alpha_private.devices d on d.id=o.device_id
   where r.category is null or r.category=d.category)
 );
end $$;

create function alpha_private.analysis_action(target uuid,action text,rule uuid,confirmed boolean)
returns void language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; settings alpha_private.analysis_fee_rules%rowtype; state_value text;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('analysis.manage') then raise insufficient_privilege; end if;
 if o.status not in ('received','waiting_analysis') then raise sqlstate 'PT409'; end if;
 if action='propose' then
  select r.* into settings from alpha_private.analysis_fee_rules r join alpha_private.devices d on d.id=o.device_id
   where r.id=rule and (r.category is null or r.category=d.category);
  if not found then raise invalid_parameter_value; end if;
  state_value:=case when settings.amount=0 then 'waived' else 'pending' end;
  insert into alpha_private.analysis_fees(order_id,rule_id,amount,credit,days,state,proposed_by)
  values(target,rule,settings.amount,settings.credit,settings.days,state_value,auth.uid());
 elsif action in ('accept','decline','waive') then
  if confirmed is distinct from true then raise invalid_parameter_value; end if;
  if action='waive' and not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
  state_value:=case action when 'accept' then 'accepted' when 'decline' then 'declined' else 'waived' end;
  update alpha_private.analysis_fees set state=state_value,decided_by=auth.uid(),decided_at=now()
  where order_id=target and (state='pending' or (state='declined' and action='waive'));
  if not found then raise sqlstate 'PT409'; end if;
 else raise invalid_parameter_value; end if;
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(target,auth.uid(),'analysis_fee',jsonb_build_object('label',case state_value when 'pending' then 'Análise paga proposta'
 when 'accepted' then 'Análise paga autorizada' when 'declined' then 'Análise paga recusada' else 'Taxa de análise dispensada' end));
end $$;

create function alpha_private.analysis_settings(new_category text,new_complexity text,new_amount integer,new_credit integer,new_days integer)
returns jsonb language plpgsql security definer set search_path=''
as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 if new_amount is not null then
  insert into alpha_private.analysis_fee_rules(category,complexity,amount,credit,days)
  values(nullif(new_category,''),btrim(new_complexity),new_amount,new_credit,new_days)
  on conflict(category,complexity) do update set amount=excluded.amount,credit=excluded.credit,days=excluded.days;
 end if;
 return jsonb_build_object(
  'rules',(select coalesce(jsonb_agg(to_jsonb(r) order by r.category,r.complexity),'[]') from alpha_private.analysis_fee_rules r),
  'categories',(select coalesce(jsonb_agg(to_jsonb(c) order by c.label),'[]') from alpha_private.device_categories c)
 );
end $$;

create function public.alpha_analysis_for_order(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.analysis_for_order(target); $$;
create function public.alpha_analysis_action(target uuid,action text,rule uuid,confirmed boolean)
returns void language sql set search_path='' as $$ select alpha_private.analysis_action($1,$2,$3,$4); $$;
create function public.alpha_analysis_settings(new_category text,new_complexity text,new_amount integer,new_credit integer,new_days integer)
returns jsonb language sql set search_path='' as $$ select alpha_private.analysis_settings($1,$2,$3,$4,$5); $$;
revoke execute on function alpha_private.analysis_for_order(uuid),alpha_private.analysis_action(uuid,text,uuid,boolean),
 alpha_private.analysis_settings(text,text,integer,integer,integer),public.alpha_analysis_for_order(uuid),
 public.alpha_analysis_action(uuid,text,uuid,boolean),public.alpha_analysis_settings(text,text,integer,integer,integer) from public,anon,authenticated;
grant execute on function alpha_private.analysis_for_order(uuid),alpha_private.analysis_action(uuid,text,uuid,boolean),
 alpha_private.analysis_settings(text,text,integer,integer,integer),public.alpha_analysis_for_order(uuid),
 public.alpha_analysis_action(uuid,text,uuid,boolean),public.alpha_analysis_settings(text,text,integer,integer,integer) to authenticated;
commit;

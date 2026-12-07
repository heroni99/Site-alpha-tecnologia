begin;
create table alpha_private.finance_categories(
 id uuid primary key default gen_random_uuid(),name text not null unique check(length(name) between 2 and 100),
 kind text not null check(kind in ('revenue','fixed','variable','purchase','tax','other')),active boolean not null default true
);
create table alpha_private.payment_method_versions(
 method text not null check(method in ('pix','cash','credit','debit')),version integer not null check(version>0),
 fee_bps integer not null check(fee_bps between 0 and 10000),fixed_fee integer not null check(fixed_fee between 0 and 100000000),
 max_installments integer not null check(max_installments between 1 and 36),actor uuid not null references alpha_private.staff,
 created_at timestamptz not null default now(),primary key(method,version)
);
create table alpha_private.invoices(
 id uuid primary key default gen_random_uuid(),order_id uuid unique references alpha_private.service_orders,
 purchase_id uuid unique references alpha_private.purchase_orders,quote_id uuid unique references alpha_private.quotes,
 entity_id uuid not null references alpha_private.business_entities,activity text not null check(activity in ('service','resale')),
 direction text not null check(direction in ('receivable','payable')),description text not null check(length(description) between 3 and 500),
 category_id uuid not null references alpha_private.finance_categories,amount integer not null check(amount between 1 and 100000000),
 snapshot jsonb not null,issued_on date not null,actor uuid not null references alpha_private.staff,created_at timestamptz not null default now(),
 cancelled_at timestamptz,cancel_reason text check(length(cancel_reason) between 3 and 500)
);
create table alpha_private.finance_accounts(
 id uuid primary key default gen_random_uuid(),invoice_id uuid not null references alpha_private.invoices,
 installment integer not null,amount integer not null check(amount>0),due_on date not null,
 unique(invoice_id,installment)
);
create index on alpha_private.finance_accounts(due_on);
create table alpha_private.cash_sessions(
 id uuid primary key default gen_random_uuid(),entity_id uuid not null references alpha_private.business_entities,
 opened_by uuid not null references alpha_private.staff,opened_at timestamptz not null default now(),
 opening integer not null check(opening between 0 and 100000000),closed_at timestamptz,
 closing_count integer check(closing_count between 0 and 100000000),expected integer,
 close_reason text check(length(close_reason) between 3 and 500)
);
create unique index on alpha_private.cash_sessions(entity_id,opened_by) where closed_at is null;
create table alpha_private.finance_payments(
 id uuid primary key default gen_random_uuid(),account_id uuid not null references alpha_private.finance_accounts,
 request_id uuid not null unique references alpha_private.business_requests,
 amount integer not null check(amount>0),discount integer not null check(discount>=0),fee integer not null check(fee between 0 and amount),
 method text not null check(method in ('pix','cash','credit','debit')),method_version integer,
 cash_id uuid references alpha_private.cash_sessions,paid_on date not null,actor uuid not null references alpha_private.staff,
 reason text not null check(length(reason) between 3 and 500),created_at timestamptz not null default now(),
 reversed_payment uuid unique references alpha_private.finance_payments,
 foreign key(method,method_version) references alpha_private.payment_method_versions(method,version),
 check((method='cash')=(cash_id is not null))
);
create index on alpha_private.finance_payments(account_id);
create index on alpha_private.finance_payments(cash_id);
create index on alpha_private.finance_payments(paid_on);
create table alpha_private.order_direct_costs(
 id uuid primary key default gen_random_uuid(),order_id uuid not null references alpha_private.service_orders,
 amount integer not null check(amount between 1 and 100000000),description text not null check(length(description) between 3 and 500),
 actor uuid not null references alpha_private.staff,created_at timestamptz not null default now(),reversed_at timestamptz
);
create index on alpha_private.order_direct_costs(order_id);

create function alpha_private.account_paid(target uuid) returns bigint language sql stable set search_path='' as $$
 select coalesce(sum(case when reversed_payment is null then amount::bigint+discount else -amount::bigint-discount end),0) from alpha_private.finance_payments where account_id=target;
$$;
create function alpha_private.cash_expected(target uuid) returns bigint language sql stable set search_path='' as $$
 select c.opening+coalesce((select sum((case when i.direction='receivable' then 1 else -1 end)*(case when p.reversed_payment is null then 1 else -1 end)*p.amount::bigint) from alpha_private.finance_payments p join alpha_private.finance_accounts a on a.id=p.account_id join alpha_private.invoices i on i.id=a.invoice_id where p.cash_id=c.id),0) from alpha_private.cash_sessions c where c.id=target;
$$;
create function alpha_private.finance_command(command text,body jsonb,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid:=nullif(body->>'id','')::uuid; result uuid; amount integer; installments integer; n integer; total integer; v integer;
 a alpha_private.finance_accounts; i alpha_private.invoices; c alpha_private.cash_sessions; p alpha_private.finance_payments;
 q alpha_private.quotes; po alpha_private.purchase_orders; snap jsonb; fee integer; discount integer; pm alpha_private.payment_method_versions;
begin
 perform alpha_private.business_guard('finance.manage');
 result:=alpha_private.business_start(request_id,'finance:'||command,body);if result is not null then return result;end if;
 if command='entity' then
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
  if target is null then insert into alpha_private.business_entities(name,document) values(body->>'name',coalesce(body->>'document','')) returning id into target;
  else update alpha_private.business_entities set name=body->>'name',document=coalesce(body->>'document',''),active=(body->>'active')::boolean where id=target;if not found then raise invalid_parameter_value;end if;end if;
 elsif command='category' then
  if target is null then insert into alpha_private.finance_categories(name,kind) values(body->>'name',body->>'kind') returning id into target;
  else update alpha_private.finance_categories set name=body->>'name',kind=body->>'kind',active=(body->>'active')::boolean where id=target;if not found then raise invalid_parameter_value;end if;end if;
 elsif command='method' then
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
  perform pg_advisory_xact_lock(hashtext('alpha.payment.'||(body->>'method')));
  select coalesce(max(version),0)+1 into v from alpha_private.payment_method_versions where method=body->>'method';
  insert into alpha_private.payment_method_versions values(body->>'method',v,(body->>'fee_bps')::integer,(body->>'fixed_fee')::integer,(body->>'max_installments')::integer,auth.uid(),now());target:=request_id;
 elsif command='cash_open' then
  insert into alpha_private.cash_sessions(entity_id,opened_by,opening) values((body->>'entity_id')::uuid,auth.uid(),(body->>'opening')::integer) returning id into target;
 elsif command='cash_close' then
  select * into strict c from alpha_private.cash_sessions where id=target for update;
  if c.closed_at is not null or c.opened_by<>auth.uid() then raise invalid_parameter_value;end if;
  update alpha_private.cash_sessions set closed_at=now(),closing_count=(body->>'closing_count')::integer,expected=alpha_private.cash_expected(target),close_reason=body->>'reason' where id=target;
 elsif command in ('invoice','bill_order','bill_purchase') then
  amount:=(body->>'amount')::integer;
  if command='bill_order' then
   perform 1 from alpha_private.service_orders where id=(body->>'order_id')::uuid for update;
   select * into strict q from alpha_private.quotes where order_id=(body->>'order_id')::uuid and state='approved' order by version desc limit 1;
   select sum(quantity::bigint*unit_total)-q.analysis_credit,jsonb_build_object('quote',to_jsonb(q),'items',jsonb_agg(to_jsonb(qi))) into amount,snap from alpha_private.quote_items qi where quote_id=q.id;
  elsif command='bill_purchase' then
   select * into strict po from alpha_private.purchase_orders where id=(body->>'purchase_id')::uuid for update;
   if po.state not in ('ordered','partial','received') then raise invalid_parameter_value;end if;
   select sum(quantity::bigint*(unit_cost::bigint+freight+other_cost)),jsonb_agg(to_jsonb(l)) into amount,snap from alpha_private.purchase_lines l where purchase_id=po.id;
  else snap:=body; end if;
  installments:=(body->>'installments')::integer;
  if installments not between 1 and 36 or amount<installments then raise invalid_parameter_value;end if;
  insert into alpha_private.invoices(order_id,purchase_id,quote_id,entity_id,activity,direction,description,category_id,amount,snapshot,issued_on,actor)
  values(case when command='bill_order' then q.order_id else nullif(body->>'order_id','')::uuid end,po.id,q.id,
   case when po.id is not null then po.entity_id else (body->>'entity_id')::uuid end,body->>'activity',
   case when command='bill_order' then 'receivable' when command='bill_purchase' then 'payable' else body->>'direction' end,
   body->>'description',(body->>'category_id')::uuid,amount,snap,(body->>'issued_on')::date,auth.uid()) returning id into target;
  for n in 1..installments loop
   insert into alpha_private.finance_accounts(invoice_id,installment,amount,due_on)
   values(target,n,amount/installments+case when n=installments then amount%installments else 0 end,((body->>'due_on')::date+make_interval(months=>n-1))::date);
  end loop;
 elsif command='cancel_invoice' then
  select * into strict i from alpha_private.invoices where id=target for update;
  perform 1 from alpha_private.finance_accounts where invoice_id=target order by id for update;
  if i.cancelled_at is not null or exists(select 1 from alpha_private.finance_accounts a where a.invoice_id=target and alpha_private.account_paid(a.id)<>0) then raise invalid_parameter_value;end if;
  update alpha_private.invoices set cancelled_at=now(),cancel_reason=body->>'reason' where id=target;
 elsif command='settle' then
  select * into strict a from alpha_private.finance_accounts where id=target for update;
  select * into strict i from alpha_private.invoices where id=a.invoice_id;
  amount:=(body->>'amount')::integer;discount:=coalesce((body->>'discount')::integer,0);
  if discount>0 and not alpha_private.customer_permission('finance.discount') then raise insufficient_privilege;end if;
  if i.cancelled_at is not null or amount is null or amount<=0 or discount<0 or amount::bigint+discount>a.amount-alpha_private.account_paid(a.id) then raise invalid_parameter_value;end if;
  select * into pm from alpha_private.payment_method_versions where method=body->>'method' order by version desc limit 1;
  fee:=coalesce((body->>'fee')::integer,round(amount::numeric*pm.fee_bps/10000)::integer+pm.fixed_fee);
  if fee is null then raise invalid_parameter_value using message='Informe a taxa efetiva ou configure o meio de pagamento';end if;
  if (body->>'method')='cash' then
   select * into strict c from alpha_private.cash_sessions where id=(body->>'cash_id')::uuid for update;
   if c.closed_at is not null or c.entity_id<>i.entity_id or c.opened_by<>auth.uid() or fee<>0 then raise invalid_parameter_value;end if;
  end if;
  insert into alpha_private.finance_payments(account_id,request_id,amount,discount,fee,method,method_version,cash_id,paid_on,actor,reason)
  values(a.id,request_id,amount,discount,fee,body->>'method',pm.version,c.id,(body->>'paid_on')::date,auth.uid(),body->>'reason') returning id into target;
 elsif command='reverse' then
  select * into strict p from alpha_private.finance_payments where id=target;
  -- Match settlement lock order: account then cash.
  perform 1 from alpha_private.finance_accounts where id=p.account_id for update;
  if p.reversed_payment is not null or exists(select 1 from alpha_private.finance_payments where reversed_payment=p.id) then raise invalid_parameter_value;end if;
  if p.cash_id is not null then
   select * into strict c from alpha_private.cash_sessions where id=p.cash_id for update;
   if c.closed_at is not null or c.opened_by<>auth.uid() then raise invalid_parameter_value using message='Caixa fechado; faça conciliação antes de estornar';end if;
  end if;
  insert into alpha_private.finance_payments(account_id,request_id,amount,discount,fee,method,method_version,cash_id,paid_on,actor,reason,reversed_payment)
  values(p.account_id,request_id,p.amount,p.discount,p.fee,p.method,p.method_version,p.cash_id,(body->>'paid_on')::date,auth.uid(),body->>'reason',p.id) returning id into target;
 elsif command='cost' then
  insert into alpha_private.order_direct_costs(order_id,amount,description,actor) values((body->>'order_id')::uuid,(body->>'amount')::integer,body->>'description',auth.uid()) returning id into target;
 elsif command='reverse_cost' then
  update alpha_private.order_direct_costs set reversed_at=now() where id=target and reversed_at is null;if not found then raise invalid_parameter_value;end if;
 else raise invalid_parameter_value;end if;
 return alpha_private.business_finish(request_id,target,'finance:'||command,body);
end $$;

create function alpha_private.finance_data() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform alpha_private.business_guard('finance.read');
 return jsonb_build_object('can_manage',alpha_private.customer_permission('finance.manage'),'can_discount',alpha_private.customer_permission('finance.discount'),
 'entities',coalesce((select jsonb_agg(to_jsonb(e)) from alpha_private.business_entities e),'[]'),
 'categories',coalesce((select jsonb_agg(to_jsonb(e) order by name) from alpha_private.finance_categories e),'[]'),
 'methods',coalesce((select jsonb_agg(to_jsonb(e)) from alpha_private.payment_method_versions e),'[]'),
 'invoices',coalesce((select jsonb_agg(to_jsonb(e)-'snapshot' order by issued_on desc) from alpha_private.invoices e),'[]'),
 'accounts',coalesce((select jsonb_agg(to_jsonb(e)||jsonb_build_object('paid',alpha_private.account_paid(e.id)) order by due_on) from alpha_private.finance_accounts e),'[]'),
 'payments',coalesce((select jsonb_agg(to_jsonb(e) order by created_at desc) from alpha_private.finance_payments e),'[]'),
 'cash',coalesce((select jsonb_agg(to_jsonb(e)||jsonb_build_object('current_expected',alpha_private.cash_expected(e.id))) from alpha_private.cash_sessions e),'[]'),
 'costs',coalesce((select jsonb_agg(to_jsonb(e)) from alpha_private.order_direct_costs e),'[]'),
 'orders',coalesce((select jsonb_agg(to_jsonb(e)) from (select id,number from alpha_private.service_orders order by received_at desc limit 300) e),'[]'),
 'purchases',coalesce((select jsonb_agg(to_jsonb(e)) from (select id,created_at::text as name from alpha_private.purchase_orders where state in ('ordered','partial','received')) e),'[]'));
end $$;
create function public.alpha_finance_command(command text,body jsonb,request_id uuid) returns uuid language sql set search_path='' as $$ select alpha_private.finance_command(command,body,request_id) $$;
create function public.alpha_finance_data() returns jsonb language sql stable set search_path='' as $$ select alpha_private.finance_data() $$;

create table alpha_private.warranty_policy_versions(
 id uuid primary key default gen_random_uuid(),service_id uuid not null references alpha_private.service_catalog,
 version integer not null,days integer not null check(days between 1 and 3650),additional_days integer not null check(additional_days between 0 and 3650),
 starts_at text not null check(starts_at in ('completion','delivery')),terms text not null check(length(terms) between 3 and 4000),
 actor uuid not null references alpha_private.staff,created_at timestamptz not null default now(),unique(service_id,version)
);
create table alpha_private.order_warranties(
 id uuid primary key default gen_random_uuid(),order_id uuid not null references alpha_private.service_orders,
 service_id uuid not null references alpha_private.service_catalog,quote_id uuid not null references alpha_private.quotes,
 policy_id uuid references alpha_private.warranty_policy_versions,
 starts_on date not null,ends_on date,terms text not null,created_at timestamptz not null default now(),unique(order_id,service_id)
);
create table alpha_private.warranty_claims(
 id uuid primary key default gen_random_uuid(),warranty_id uuid not null references alpha_private.order_warranties,
 return_order_id uuid not null unique references alpha_private.service_orders,
 eligible boolean not null,justification text not null check(length(justification) between 3 and 2000),
 outcome text not null default 'review' check(outcome in ('review','accepted','denied','completed')),
 resolution text not null default '' check(length(resolution)<=2000),actor uuid not null references alpha_private.staff,
 created_at timestamptz not null default now(),revision integer not null default 1
);
create index on alpha_private.warranty_claims(warranty_id);
create function alpha_private.issue_warranties() returns trigger language plpgsql security definer set search_path='' as $$
declare ticket uuid; occasion text; q alpha_private.quotes; s record; policy alpha_private.warranty_policy_versions;
begin
 if tg_table_name='order_pickups' then ticket:=new.order_id;occasion:='delivery';
 else if new.status<>'ready' or old.status='ready' then return new;end if;ticket:=new.id;occasion:='completion';end if;
 select * into q from alpha_private.quotes where order_id=ticket and state='approved' order by version desc limit 1;
 if q.id is null then return new;end if;
 for s in select distinct service_id from alpha_private.quote_items where quote_id=q.id and service_id is not null loop
  select * into policy from alpha_private.warranty_policy_versions where service_id=s.service_id order by version desc limit 1;
  if (policy.id is null and occasion='delivery') or policy.starts_at=occasion then
   insert into alpha_private.order_warranties(order_id,service_id,quote_id,policy_id,starts_on,ends_on,terms)
   values(ticket,s.service_id,q.id,policy.id,(now() at time zone 'America/Sao_Paulo')::date,
    (now() at time zone 'America/Sao_Paulo')::date+policy.days+policy.additional_days,coalesce(policy.terms,'Prazo pendente de configuração administrativa; revisar condições do orçamento.')) on conflict do nothing;
  end if;
 end loop;return new;
end $$;
create trigger alpha_delivery_warranty after insert on alpha_private.order_pickups for each row execute function alpha_private.issue_warranties();
create trigger alpha_completion_warranty after update of status on alpha_private.service_orders for each row execute function alpha_private.issue_warranties();
create function alpha_private.warranty_command(command text,body jsonb,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid:=nullif(body->>'id','')::uuid; result uuid; v integer; w alpha_private.order_warranties; o alpha_private.service_orders; t uuid;
begin
 perform alpha_private.business_guard('warranty.manage');
 result:=alpha_private.business_start(request_id,'warranty:'||command,body);if result is not null then return result;end if;
 if command='policy' then
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
  perform 1 from alpha_private.service_catalog where id=(body->>'service_id')::uuid for update;
  select coalesce(max(version),0)+1 into v from alpha_private.warranty_policy_versions where service_id=(body->>'service_id')::uuid;
  insert into alpha_private.warranty_policy_versions(service_id,version,days,additional_days,starts_at,terms,actor)
  values((body->>'service_id')::uuid,v,(body->>'days')::integer,(body->>'additional_days')::integer,body->>'starts_at',body->>'terms',auth.uid()) returning id into target;
 elsif command='claim' then
  select * into strict w from alpha_private.order_warranties where id=target;
  select * into strict o from alpha_private.service_orders where id=w.order_id;
  t:=alpha_private.receive_order(request_id,o.customer_id,o.device_id,'','','','',body->>'justification','','','normal',null);
  update alpha_private.service_orders set status='warranty_return' where id=t;
  insert into alpha_private.warranty_claims(warranty_id,return_order_id,eligible,justification,actor)
   values(w.id,t,w.ends_on is not null and (now() at time zone 'America/Sao_Paulo')::date between w.starts_on and w.ends_on,body->>'justification',auth.uid()) returning id into target;
  insert into alpha_private.order_events(order_id,actor_id,event,after_value) values(t,auth.uid(),'warranty.return',jsonb_build_object('original_order_id',o.id,'warranty_id',w.id));
 elsif command='resolve' then
  update alpha_private.warranty_claims set outcome=body->>'outcome',resolution=body->>'resolution',revision=revision+1 where id=target and revision=(body->>'revision')::integer;
  if not found then raise sqlstate 'PT409' using message='Retorno alterado';end if;
 else raise invalid_parameter_value;end if;
 return alpha_private.business_finish(request_id,target,'warranty:'||command,body);
end $$;
create function alpha_private.warranty_data() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform alpha_private.business_guard('warranty.manage');
 return jsonb_build_object(
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',label)) from alpha_private.service_catalog),'[]'),
 'policies',coalesce((select jsonb_agg(to_jsonb(e) order by version desc) from alpha_private.warranty_policy_versions e),'[]'),
 'warranties',coalesce((select jsonb_agg(to_jsonb(e)||jsonb_build_object('number',o.number,'service',s.label,'condition',case when e.ends_on is null then 'pending' when (now() at time zone 'America/Sao_Paulo')::date<=e.ends_on then 'within' else 'expired' end)) from alpha_private.order_warranties e join alpha_private.service_orders o on o.id=e.order_id join alpha_private.service_catalog s on s.id=e.service_id),'[]'),
 'claims',coalesce((select jsonb_agg(to_jsonb(e)||jsonb_build_object('number',o.number)) from alpha_private.warranty_claims e join alpha_private.service_orders o on o.id=e.return_order_id),'[]'));
end $$;
create function public.alpha_warranty_command(command text,body jsonb,request_id uuid) returns uuid language sql set search_path='' as $$ select alpha_private.warranty_command(command,body,request_id) $$;
create function public.alpha_warranty_data() returns jsonb language sql stable set search_path='' as $$ select alpha_private.warranty_data() $$;
do $$ declare t text;begin
 foreach t in array array['finance_categories','payment_method_versions','invoices','finance_accounts','cash_sessions','finance_payments','order_direct_costs','warranty_policy_versions','order_warranties','warranty_claims'] loop
 execute format('alter table alpha_private.%I enable row level security',t);execute format('revoke all on alpha_private.%I from public,anon,authenticated',t);end loop;
end $$;
revoke all on function alpha_private.account_paid(uuid),alpha_private.cash_expected(uuid),alpha_private.finance_command(text,jsonb,uuid),alpha_private.finance_data(),alpha_private.issue_warranties(),alpha_private.warranty_command(text,jsonb,uuid),alpha_private.warranty_data(),public.alpha_finance_command(text,jsonb,uuid),public.alpha_finance_data(),public.alpha_warranty_command(text,jsonb,uuid),public.alpha_warranty_data() from public,anon,authenticated;
grant execute on function alpha_private.finance_command(text,jsonb,uuid),alpha_private.finance_data(),alpha_private.warranty_command(text,jsonb,uuid),alpha_private.warranty_data(),public.alpha_finance_command(text,jsonb,uuid),public.alpha_finance_data(),public.alpha_warranty_command(text,jsonb,uuid),public.alpha_warranty_data() to authenticated;
commit;

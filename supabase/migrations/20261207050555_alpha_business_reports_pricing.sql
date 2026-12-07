begin;
create function alpha_private.order_cost(target uuid) returns bigint language sql stable set search_path='' as $$
 select coalesce((select sum(case kind when 'issue' then quantity::bigint*unit_cost when 'return' then -quantity::bigint*unit_cost else 0 end) from alpha_private.stock_movements where order_id=target),0)
 +coalesce((select sum(amount::bigint) from alpha_private.order_direct_costs where order_id=target and reversed_at is null),0);
$$;
create function alpha_private.business_report(date_from date,date_to date,entity uuid default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare output jsonb;
begin
 perform alpha_private.business_guard('reports.read');
 if date_from is null or date_to is null or date_to<date_from or date_to-date_from>3660 then raise invalid_parameter_value;end if;
 with inv as (select i.* from alpha_private.invoices i where cancelled_at is null and (entity is null or entity_id=entity)),
 billed as (select i.*,coalesce((select sum((case when p.reversed_payment is null then 1 else -1 end)*p.discount::bigint) from alpha_private.finance_accounts a join alpha_private.finance_payments p on p.account_id=a.id where a.invoice_id=i.id),0) discounts from inv i where direction='receivable' and issued_on between date_from and date_to),
 money as (select p.*,i.direction,i.category_id,(case when p.reversed_payment is null then 1 else -1 end) sign from alpha_private.finance_payments p join alpha_private.finance_accounts a on a.id=p.account_id join inv i on i.id=a.invoice_id where p.paid_on between date_from and date_to),
 quoted as (select q.* from alpha_private.quotes q where (q.decision_at at time zone 'America/Sao_Paulo')::date between date_from and date_to and q.state in ('approved','declined')),
 demand as (select d.category,count(*) total from alpha_private.service_orders o join alpha_private.devices d on d.id=o.device_id where (o.received_at at time zone 'America/Sao_Paulo')::date between date_from and date_to group by d.category),
 catprofit as (select coalesce(d.category,'revenda/outros') category,sum(b.amount::bigint-b.discounts) revenue,sum(case when b.order_id is not null then alpha_private.order_cost(b.order_id) else 0 end) direct_cost,count(*) titles from billed b left join alpha_private.service_orders o on o.id=b.order_id left join alpha_private.devices d on d.id=o.device_id group by d.category),
 services as (select qi.description,sum(qi.quantity) units,sum(qi.quantity::numeric*qi.unit_total) quoted_total from alpha_private.order_pickups op join alpha_private.quotes q on q.order_id=op.order_id and q.state='approved' join alpha_private.quote_items qi on qi.quote_id=q.id where (op.recorded_at at time zone 'America/Sao_Paulo')::date between date_from and date_to group by qi.description),
 profitable as (select qi.description,sum((b.amount::numeric-b.discounts-alpha_private.order_cost(b.order_id))*qi.quantity*qi.unit_total/nullif((select sum(x.quantity::bigint*x.unit_total) from alpha_private.quote_items x where x.quote_id=b.quote_id),0)) gross_profit from billed b join alpha_private.quote_items qi on qi.quote_id=b.quote_id group by qi.description),
 technician as (select coalesce(s.display_name,'Sem técnico atribuído') technician,count(*) completed from alpha_private.order_pickups p join alpha_private.service_orders o on o.id=p.order_id left join alpha_private.staff s on s.user_id=o.technician_id where (p.recorded_at at time zone 'America/Sao_Paulo')::date between date_from and date_to group by s.user_id,s.display_name)
 select jsonb_build_object(
 'from',date_from,'to',date_to,
 'billed',coalesce((select sum(amount::bigint) from billed),0),
 'discounts',coalesce((select sum(discounts) from billed),0),
 'gross_profit',coalesce((select sum(amount::bigint-discounts-case when order_id is null then 0 else alpha_private.order_cost(order_id) end) from billed),0),
 'direct_cost',coalesce((select sum(alpha_private.order_cost(order_id)) from billed where order_id is not null),0),
 'average_ticket',coalesce((select round(avg(amount-discounts)) from billed),0),
 'received',coalesce((select sum(sign*amount::bigint) from money where direction='receivable'),0),
 'expenses',coalesce((select sum(sign*amount::bigint) from money where direction='payable'),0),
 'fees',coalesce((select sum(sign*fee::bigint) from money),0),
 'financial_result',coalesce((select sum(sign*((case when direction='receivable' then 1 else -1 end)*amount::bigint-fee)) from money),0),
 'receivable',coalesce((select sum(a.amount::bigint-alpha_private.account_paid(a.id)) from alpha_private.finance_accounts a join inv i on i.id=a.invoice_id where i.direction='receivable'),0),
 'payable',coalesce((select sum(a.amount::bigint-alpha_private.account_paid(a.id)) from alpha_private.finance_accounts a join inv i on i.id=a.invoice_id where i.direction='payable'),0),
 'approved',(select count(*) from quoted where state='approved'),'declined',(select count(*) from quoted where state='declined'),
 'conversion',coalesce((select round(100.0*count(*) filter(where state='approved')/nullif(count(*),0),2) from quoted),0),
 'opened',(select count(*) from alpha_private.service_orders where (received_at at time zone 'America/Sao_Paulo')::date between date_from and date_to),
 'open_now',(select count(*) from alpha_private.service_orders where status not in ('delivered','cancelled','unrepairable')),
 'completed',(select count(*) from alpha_private.order_pickups where (recorded_at at time zone 'America/Sao_Paulo')::date between date_from and date_to),
 'warranty_returns',(select count(*) from alpha_private.warranty_claims where (created_at at time zone 'America/Sao_Paulo')::date between date_from and date_to),
 'rework_cost',coalesce((select sum(alpha_private.order_cost(return_order_id)) from alpha_private.warranty_claims where (created_at at time zone 'America/Sao_Paulo')::date between date_from and date_to),0),
 'categories',coalesce((select jsonb_agg(to_jsonb(c)) from catprofit c),'[]'),
 'demand',coalesce((select jsonb_agg(to_jsonb(c) order by total desc) from demand c),'[]'),
 'services',coalesce((select jsonb_agg(to_jsonb(c) order by units desc) from services c),'[]'),
 'profitable_services',coalesce((select jsonb_agg(to_jsonb(c) order by gross_profit desc) from profitable c),'[]'),
 'technicians',coalesce((select jsonb_agg(to_jsonb(c) order by completed desc) from technician c),'[]'),
 'stock_alerts',coalesce((select jsonb_agg(jsonb_build_object('name',name,'available',on_hand-reserved,'minimum',minimum)) from alpha_private.stock_items where active and on_hand-reserved<=minimum),'[]'),
 'expense_categories',coalesce((select jsonb_agg(to_jsonb(c)) from (select fc.name,fc.kind,sum(m.sign*m.amount::bigint) amount from money m join alpha_private.finance_categories fc on fc.id=m.category_id where m.direction='payable' group by fc.id) c),'[]'),
 'daily',coalesce((select jsonb_agg(to_jsonb(c) order by report_day) from (select issued_on as report_day,sum(amount::bigint) amount from billed group by issued_on) c),'[]'),
 'order_profit',coalesce((select jsonb_agg(jsonb_build_object('id',b.order_id,'number',o.number,'billed',b.amount,'discounts',b.discounts,'direct_cost',alpha_private.order_cost(b.order_id),'gross_profit',b.amount::bigint-b.discounts-alpha_private.order_cost(b.order_id))) from billed b join alpha_private.service_orders o on o.id=b.order_id),'[]'),
 'unlinked_revenue',(select count(*) from billed where order_id is null)
 ) into output;return output;
end $$;
create function public.alpha_business_report(date_from date,date_to date,entity uuid default null) returns jsonb language sql stable set search_path='' as $$ select alpha_private.business_report(date_from,date_to,entity) $$;

create table alpha_private.price_proposals(
 id uuid primary key default gen_random_uuid(),source text not null,source_row integer not null,
 section text not null,label text not null,reference jsonb not null,status text not null default 'pending' check(status in ('pending','approved','rejected')),
 rule_id uuid references alpha_private.pricing_rules,reviewed_by uuid references alpha_private.staff,reviewed_at timestamptz,
 observed_at timestamptz not null,unique(source,source_row,observed_at)
);
create table alpha_private.order_price_assessments(
 id uuid primary key default gen_random_uuid(),order_id uuid not null references alpha_private.service_orders,
 quote_id uuid not null references alpha_private.quotes,service_kind text not null check(service_kind in ('repair','preventive','upgrade')),
 replacement_cost integer not null check(replacement_cost between 1 and 100000000),
 quoted_total integer not null,estimated_cost integer not null check(estimated_cost between 0 and 100000000),
 notes text not null check(length(notes) between 3 and 2000),actor uuid not null references alpha_private.staff,created_at timestamptz not null default now()
);
create function alpha_private.price_review_data() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 return jsonb_build_object('proposals',coalesce((select jsonb_agg(to_jsonb(p) order by source_row) from alpha_private.price_proposals p),'[]'),
 'categories',coalesce((select jsonb_agg(jsonb_build_object('id',code,'name',label)) from alpha_private.device_categories),'[]'),
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',label,'category',category)) from alpha_private.service_catalog),'[]'),
 'quotes',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',o.number||' · versão '||q.version,'order_id',q.order_id)) from alpha_private.quotes q join alpha_private.service_orders o on o.id=q.order_id),'[]'),
 'assessments',coalesce((select jsonb_agg(to_jsonb(a)||jsonb_build_object('number',o.number) order by a.created_at desc) from alpha_private.order_price_assessments a join alpha_private.service_orders o on o.id=a.order_id),'[]'));
end $$;
create function alpha_private.review_price(command text,body jsonb,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid:=(body->>'id')::uuid;result uuid;p alpha_private.price_proposals;s uuid;r uuid; q alpha_private.quotes;total integer;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 result:=alpha_private.business_start(request_id,'pricing:'||command,body);if result is not null then return result;end if;
 if command='assessment' then
  select * into strict q from alpha_private.quotes where id=target;
  select sum(quantity::bigint*unit_total)-q.analysis_credit into total from alpha_private.quote_items where quote_id=target;
  if total is null then raise invalid_parameter_value;end if;
  insert into alpha_private.order_price_assessments(order_id,quote_id,service_kind,replacement_cost,quoted_total,estimated_cost,notes,actor)
  values(q.order_id,q.id,body->>'service_kind',(body->>'replacement_cost')::integer,total,(body->>'estimated_cost')::integer,body->>'notes',auth.uid()) returning id into target;
 else
  select * into strict p from alpha_private.price_proposals where id=target for update;
  if p.status<>'pending' then raise sqlstate 'PT409' using message='Proposta já revisada';end if;
  if command='approve' then
   s:=nullif(body->>'service_id','')::uuid;
   if s is null then
    insert into alpha_private.service_catalog(label,category,active) values(p.label,body->>'category',true) on conflict(label,category) do update set active=true returning id into s;
   elsif not exists(select 1 from alpha_private.service_catalog where id=s and category=body->>'category') then raise invalid_parameter_value;end if;
   r:=alpha_private.publish_price_rule(null,0,'Aprovado · '||left(p.label,100),body->>'method',jsonb_build_object('service',s::text,'category',body->>'category'),
    jsonb_build_object('base',jsonb_build_array('part','shipping'),'rate',(body->>'rate')::integer,'amount',(body->>'amount')::integer,'minimum',(body->>'minimum')::integer,'round_to',(body->>'round_to')::integer),
    (body->>'priority')::integer,null,null,true,now());
   update alpha_private.price_proposals set status='approved',rule_id=r,reviewed_by=auth.uid(),reviewed_at=now() where id=target;
  elsif command='reject' then update alpha_private.price_proposals set status='rejected',reviewed_by=auth.uid(),reviewed_at=now() where id=target;
  else raise invalid_parameter_value;end if;
 end if;
 return alpha_private.business_finish(request_id,target,'pricing:'||command,body);
end $$;
create function public.alpha_price_review_data() returns jsonb language sql stable set search_path='' as $$ select alpha_private.price_review_data() $$;
create function public.alpha_review_price(command text,body jsonb,request_id uuid) returns uuid language sql set search_path='' as $$ select alpha_private.review_price(command,body,request_id) $$;
alter table alpha_private.price_proposals enable row level security;alter table alpha_private.order_price_assessments enable row level security;
revoke all on alpha_private.price_proposals,alpha_private.order_price_assessments from public,anon,authenticated;
revoke all on function alpha_private.order_cost(uuid),alpha_private.business_report(date,date,uuid),public.alpha_business_report(date,date,uuid),alpha_private.price_review_data(),alpha_private.review_price(text,jsonb,uuid),public.alpha_price_review_data(),public.alpha_review_price(text,jsonb,uuid) from public,anon,authenticated;
grant execute on function alpha_private.business_report(date,date,uuid),public.alpha_business_report(date,date,uuid),alpha_private.price_review_data(),alpha_private.review_price(text,jsonb,uuid),public.alpha_price_review_data(),public.alpha_review_price(text,jsonb,uuid) to authenticated;
commit;

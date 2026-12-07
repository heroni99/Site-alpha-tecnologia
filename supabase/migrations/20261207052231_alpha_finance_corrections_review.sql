begin;
-- Preserve cancelled snapshots while allowing a corrected active title for the same source.
alter table alpha_private.invoices drop constraint invoices_order_id_key;
alter table alpha_private.invoices drop constraint invoices_purchase_id_key;
alter table alpha_private.invoices drop constraint invoices_quote_id_key;
create unique index alpha_active_invoice_order on alpha_private.invoices(order_id) where cancelled_at is null;
create unique index alpha_active_invoice_purchase on alpha_private.invoices(purchase_id) where cancelled_at is null;
create unique index alpha_active_invoice_quote on alpha_private.invoices(quote_id) where cancelled_at is null;
create or replace function alpha_private.finance_command(command text,body jsonb,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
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
   if c.closed_at is not null then
    select * into strict c from alpha_private.cash_sessions where id=(body->>'cash_id')::uuid for update;
   end if;
   if c.closed_at is not null or c.opened_by<>auth.uid() or c.entity_id<>(select entity_id from alpha_private.invoices where id=(select invoice_id from alpha_private.finance_accounts where id=p.account_id)) then raise invalid_parameter_value;end if;
  end if;
  insert into alpha_private.finance_payments(account_id,request_id,amount,discount,fee,method,method_version,cash_id,paid_on,actor,reason,reversed_payment)
  values(p.account_id,request_id,p.amount,p.discount,p.fee,p.method,p.method_version,c.id,(body->>'paid_on')::date,auth.uid(),body->>'reason',p.id) returning id into target;
 elsif command='cost' then
  insert into alpha_private.order_direct_costs(order_id,amount,description,actor) values((body->>'order_id')::uuid,(body->>'amount')::integer,body->>'description',auth.uid()) returning id into target;
 elsif command='reverse_cost' then
  update alpha_private.order_direct_costs set reversed_at=now() where id=target and reversed_at is null;if not found then raise invalid_parameter_value;end if;
 else raise invalid_parameter_value;end if;
 return alpha_private.business_finish(request_id,target,'finance:'||command,body);
end $$;
create function alpha_private.review_analysis_proposal(target uuid,category text,complexity text,amount integer,credit integer,days integer,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare p alpha_private.price_proposals;body jsonb:=jsonb_build_object('id',target,'category',category,'complexity',complexity,'amount',amount,'credit',credit,'days',days);result uuid;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 result:=alpha_private.business_start(request_id,'pricing:analysis',body);if result is not null then return result;end if;
 select * into strict p from alpha_private.price_proposals where id=target for update;
 if p.section<>'ANÁLISE TÉCNICA' or p.status<>'pending' then raise invalid_parameter_value;end if;
 perform alpha_private.analysis_settings(category,complexity,amount,credit,days);
 update alpha_private.price_proposals set status='approved',reviewed_by=auth.uid(),reviewed_at=now() where id=target;
 return alpha_private.business_finish(request_id,target,'pricing:analysis',body);
end $$;
create function public.alpha_review_analysis_proposal(target uuid,category text,complexity text,amount integer,credit integer,days integer,request_id uuid) returns uuid language sql set search_path='' as $$ select alpha_private.review_analysis_proposal(target,category,complexity,amount,credit,days,request_id) $$;
revoke all on function alpha_private.review_analysis_proposal(uuid,text,text,integer,integer,integer,uuid),public.alpha_review_analysis_proposal(uuid,text,text,integer,integer,integer,uuid) from public,anon,authenticated;
grant execute on function alpha_private.review_analysis_proposal(uuid,text,text,integer,integer,integer,uuid),public.alpha_review_analysis_proposal(uuid,text,text,integer,integer,integer,uuid) to authenticated;
commit;

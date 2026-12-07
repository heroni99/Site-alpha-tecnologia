begin;
create or replace function alpha_private.crm_command(command text,body jsonb,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid:=nullif(body->>'id','')::uuid;result uuid;c alpha_private.crm_cases;s alpha_private.communication_settings;t alpha_private.message_templates;m alpha_private.message_queue;o alpha_private.service_orders;q alpha_private.quotes;
 customer uuid;device uuid;ticket uuid;quote uuid;quote_order uuid;template_revision integer;consent text;amount bigint;rendered text;
begin
 perform alpha_private.business_guard('crm.manage');
 result:=alpha_private.business_start(request_id,'crm:'||command,body);if result is not null then return result;end if;
 if command in ('create','update') then
  if command='update' then
   if not alpha_private.can_read_case(target) then raise insufficient_privilege;end if;
   select * into strict c from alpha_private.crm_cases where id=target for update;
   if c.revision<>(body->>'revision')::integer then raise sqlstate 'PT409' using message='Atendimento alterado';end if;
  end if;
  customer:=nullif(body->>'customer_id','')::uuid;device:=nullif(body->>'device_id','')::uuid;ticket:=nullif(body->>'order_id','')::uuid;quote:=nullif(body->>'quote_id','')::uuid;
  if quote is not null then select order_id into strict quote_order from alpha_private.quotes where id=quote;if ticket is not null and ticket<>quote_order then raise invalid_parameter_value;end if;ticket:=quote_order;end if;
  if ticket is not null then
   select * into strict o from alpha_private.service_orders where id=ticket;
   if not alpha_private.can_read_order(o.technician_id) then raise insufficient_privilege;end if;
   if (customer is not null and customer<>o.customer_id) or (device is not null and device<>o.device_id) then raise invalid_parameter_value;end if;
   customer:=o.customer_id;device:=o.device_id;
  end if;
  if customer is not null and not alpha_private.customer_permission('customers.read') then raise insufficient_privilege;end if;
  if device is not null and not exists(select 1 from alpha_private.devices where id=device and customer_id=customer) then raise invalid_parameter_value;end if;
  if nullif(body->>'responsible','') is not null and not exists(select 1 from alpha_private.staff where user_id=(body->>'responsible')::uuid and active) then raise invalid_parameter_value;end if;
  if not exists(select 1 from alpha_private.crm_stages where id=(body->>'stage_id')::uuid and active) then raise invalid_parameter_value;end if;
  if command='create' then
   insert into alpha_private.crm_cases(customer_id,device_id,order_id,quote_id,name,phone,stage_id,responsible,created_by,source,tags,followup_on)
   values(customer,device,ticket,quote,body->>'name',coalesce(body->>'phone',''),(body->>'stage_id')::uuid,nullif(body->>'responsible','')::uuid,auth.uid(),body->>'source',coalesce(body->>'tags',''),nullif(body->>'followup_on','')::date) returning id into target;
  else
   update alpha_private.crm_cases set customer_id=customer,device_id=device,order_id=ticket,quote_id=quote,name=body->>'name',phone=coalesce(body->>'phone',''),stage_id=(body->>'stage_id')::uuid,responsible=nullif(body->>'responsible','')::uuid,source=body->>'source',tags=coalesce(body->>'tags',''),followup_on=nullif(body->>'followup_on','')::date,human_control=(body->>'human_control')::boolean,revision=revision+1,updated_at=now() where id=target;
  end if;
  insert into alpha_private.crm_events(case_id,actor,kind,body) values(target,auth.uid(),command,coalesce(body->>'note','Cadastro atualizado'));
 elsif command in ('note','consent','queue','incoming','simulate','cancel') then
  if command in ('simulate','cancel') then select * into strict m from alpha_private.message_queue where id=target for update;target:=m.case_id;end if;
  if not alpha_private.can_read_case(target) then raise insufficient_privilege;end if;
  select * into strict c from alpha_private.crm_cases where id=target for update;
  if command='note' then
   insert into alpha_private.crm_events(case_id,actor,kind,body) values(target,auth.uid(),'note',body->>'note');
  elsif command='consent' then
   insert into alpha_private.communication_consents(case_id,purpose,state,evidence,actor) values(target,body->>'purpose',body->>'state',body->>'evidence',auth.uid());
  elsif command='incoming' then
   if not alpha_private.is_mfa_owner() or not coalesce((body->>'fictional')::boolean,false) then raise insufficient_privilege;end if;
   insert into alpha_private.crm_events(case_id,actor,kind,body) values(target,auth.uid(),'inbound_test',body->>'note');
   if upper(btrim(body->>'note')) in ('SAIR','PARAR','STOP','CANCELAR') then insert into alpha_private.communication_consents(case_id,purpose,state,evidence,actor) values(target,'all','denied','Opt-out recebido em simulação',auth.uid());end if;
  elsif command='queue' then
   perform alpha_private.business_guard('messages.compose');target:=alpha_private.queue_case_message(target,body->>'code','manual:'||request_id::text);
  elsif command='cancel' then
   update alpha_private.message_queue set state='cancelled',reason='Cancelado pelo operador',updated_at=now() where id=m.id;target:=m.id;
  else
   perform alpha_private.business_guard('messages.compose');
   if m.state not in ('draft','failed','blocked') then raise invalid_parameter_value;end if;
   select * into strict t from alpha_private.message_templates where code=m.code and version=m.template_version;
   select cs.state into consent from alpha_private.communication_consents cs join alpha_private.crm_cases recipient on recipient.id=cs.case_id where (recipient.id=c.id or (c.phone<>'' and recipient.phone=c.phone) or (c.customer_id is not null and recipient.customer_id=c.customer_id)) and cs.purpose in (t.purpose,'all') order by cs.id desc limit 1;
   if consent is distinct from 'granted' or c.phone='' then
    update alpha_private.message_queue set state='blocked',reason='Consentimento ausente/opt-out ou telefone não confirmado',updated_at=now() where id=m.id;
   else
    select * into o from alpha_private.service_orders where id=c.order_id;
    select * into q from alpha_private.quotes where id=coalesce(nullif(m.context->>'quote_id','')::uuid,c.quote_id,(select id from alpha_private.quotes where order_id=c.order_id and state in ('issued','approved') order by version desc limit 1));
    if m.code='quote' and (q.id is null or q.state not in ('issued','approved')) then raise invalid_parameter_value;end if;
    select sum(quantity::bigint*unit_total)-coalesce(q.analysis_credit,0) into amount from alpha_private.quote_items where quote_id=q.id;
    rendered:=replace(replace(replace(replace(replace(t.body,'{nome}',c.name),'{os}',coalesce(o.number,'sem OS')),'{status}',coalesce(m.context->>'status',(select public_label from alpha_private.order_statuses where code=o.status),'Consulte a equipe')),'{valor}',case when amount is null then 'Sob orçamento' else 'R$ '||replace(to_char(amount/100.0,'FM999999990.00'),'.',',') end),'{link}','/acompanhar');
    update alpha_private.message_queue set body=rendered,state='simulated',reason='SIMULAÇÃO: nenhum envio externo realizado',updated_at=now() where id=m.id;
   end if;target:=m.id;
  end if;
 elsif command in ('stage','template','settings') then
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
  if command='stage' then
   perform pg_advisory_xact_lock(hashtext('alpha.crm.stages'));
   if target is not null and not coalesce((body->>'active')::boolean,false) and not exists(select 1 from alpha_private.crm_stages where active and id<>target) then raise invalid_parameter_value using message='Mantenha ao menos uma etapa ativa';end if;
   if target is null then insert into alpha_private.crm_stages(label,position,outcome) values(body->>'label',(body->>'position')::integer,body->>'outcome') returning id into target;
   else update alpha_private.crm_stages set label=body->>'label',position=(body->>'position')::integer,outcome=body->>'outcome',active=(body->>'active')::boolean where id=target;end if;
  elsif command='template' then
   if body->>'text' ~ '\{(?!nome\}|os\}|status\}|valor\}|link\})' then raise invalid_parameter_value;end if;
   perform pg_advisory_xact_lock(hashtext('alpha.template.'||(body->>'code')));
   select coalesce(max(mt.version),0)+1 into template_revision from alpha_private.message_templates mt where mt.code=body->>'code';
   insert into alpha_private.message_templates(code,version,body,purpose,meta_name,created_by) values(body->>'code',template_revision,body->>'text',body->>'purpose',coalesce(body->>'meta_name',''),auth.uid());target:=request_id;
  else
   update alpha_private.communication_settings set assistant_enabled=(body->>'assistant_enabled')::boolean,week_open=(body->>'week_open')::time,week_close=(body->>'week_close')::time,sat_open=(body->>'sat_open')::time,sat_close=(body->>'sat_close')::time,closed_message=body->>'closed_message',handoff_message=body->>'handoff_message';target:=request_id;
  end if;
 else raise invalid_parameter_value;end if;
 return alpha_private.business_finish(request_id,target,'crm:'||command,body);
end $$;
create or replace function alpha_private.crm_data(target uuid default null,search_text text default '',before_date timestamptz default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform alpha_private.business_guard('crm.read');
 if target is not null and not alpha_private.can_read_case(target) then raise insufficient_privilege;end if;
 return jsonb_build_object(
 'cases',coalesce((select jsonb_agg(to_jsonb(x)) from (select c.*,st.label stage,st.outcome,exists(select 1 from alpha_private.quotes q where q.order_id=c.order_id and q.state='issued') awaiting_approval from alpha_private.crm_cases c join alpha_private.crm_stages st on st.id=c.stage_id where alpha_private.can_read_case(c.id) and (target is null or c.id=target or (c.customer_id is not null and c.customer_id=(select customer_id from alpha_private.crm_cases where id=target))) and (c.id=target or before_date is null or c.created_at<before_date) and (search_text='' or strpos(lower(c.name||' '||c.phone||' '||c.source||' '||c.tags),lower(left(search_text,120)))>0) order by (c.id=target) desc nulls last,c.created_at desc,c.id limit 100) x),'[]'),
 'events',coalesce((select jsonb_agg(to_jsonb(x) order by id) from alpha_private.crm_events x where x.case_id=target),'[]'),
 'messages',coalesce((select jsonb_agg(to_jsonb(x) order by created_at desc) from alpha_private.message_queue x where x.case_id=target),'[]'),
 'consents',coalesce((select jsonb_agg(to_jsonb(x) order by id desc) from alpha_private.communication_consents x where x.case_id=target),'[]'),
 'provider_events',coalesce((select jsonb_agg(to_jsonb(x)) from alpha_private.provider_events x where x.case_id=target),'[]'),
 'stages',coalesce((select jsonb_agg(to_jsonb(x) order by position) from alpha_private.crm_stages x),'[]'),
 'staff',coalesce((select jsonb_agg(jsonb_build_object('id',user_id,'name',display_name)) from alpha_private.staff where active),'[]'),
 'customers',case when alpha_private.customer_permission('customers.read') then coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',display_name)) from alpha_private.customers where archived_at is null),'[]') else '[]'::jsonb end,
 'orders',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',number)) from alpha_private.service_orders o where alpha_private.can_read_order(o.technician_id)),'[]'),
 'quotes',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',o.number||' · v'||q.version||' · '||q.state)) from alpha_private.quotes q join alpha_private.service_orders o on o.id=q.order_id where alpha_private.can_read_order(o.technician_id)),'[]'),
 'devices',case when alpha_private.customer_permission('customers.read') then coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',brand||' '||model)) from alpha_private.devices),'[]') else '[]'::jsonb end,
 'templates',case when alpha_private.is_mfa_owner() then coalesce((select jsonb_agg(to_jsonb(mt) order by version desc) from alpha_private.message_templates mt),'[]') else '[]'::jsonb end,
 'settings',case when alpha_private.is_mfa_owner() then (select to_jsonb(x) from alpha_private.communication_settings x) end,
 'can_manage',alpha_private.customer_permission('crm.manage'),'can_compose',alpha_private.customer_permission('messages.compose'),
 'metrics',coalesce((select jsonb_agg(to_jsonb(x)) from (select c.source,count(*) total,count(*) filter(where st.outcome='won') won,count(*) filter(where st.outcome='lost') lost from alpha_private.crm_cases c join alpha_private.crm_stages st on st.id=c.stage_id where alpha_private.can_read_case(c.id) group by c.source) x),'[]'));
end $$;
commit;

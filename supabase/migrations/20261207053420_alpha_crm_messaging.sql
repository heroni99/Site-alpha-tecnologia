begin;
insert into alpha_private.permissions(code,label) values ('crm.read','Consultar atendimentos atribuídos e fila'),('crm.read_all','Consultar todos os atendimentos'),('crm.manage','Gerenciar atendimentos'),('messages.compose','Preparar e simular mensagens');
insert into alpha_private.role_permissions(role_code,permission_code) values('attendant','crm.read'),('attendant','crm.manage'),('attendant','messages.compose');
create table alpha_private.crm_stages(id uuid primary key default gen_random_uuid(),label text not null check(length(label) between 2 and 80),position integer not null check(position between 0 and 1000),outcome text not null check(outcome in ('open','won','lost')),active boolean not null default true);
insert into alpha_private.crm_stages(label,position,outcome) values('Novo atendimento',10,'open'),('Em atendimento',20,'open'),('Aguardando orçamento',30,'open'),('Repescagem',40,'open'),('Convertido',50,'won'),('Encerrado sem conversão',60,'lost');
create table alpha_private.crm_cases(
 id uuid primary key default gen_random_uuid(),customer_id uuid references alpha_private.customers,device_id uuid references alpha_private.devices,order_id uuid references alpha_private.service_orders,quote_id uuid references alpha_private.quotes,
 name text not null check(length(name) between 2 and 120),phone text not null check(phone='' or phone ~ '^[1-9][0-9]{9,14}$'),
 stage_id uuid not null references alpha_private.crm_stages,responsible uuid references alpha_private.staff,created_by uuid references alpha_private.staff,
 source text not null check(length(source) between 1 and 100),attribution jsonb not null default '{}' check(jsonb_typeof(attribution)='object' and octet_length(attribution::text)<=3000),
 tags text not null default '' check(length(tags)<=500),followup_on date,human_control boolean not null default true,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),revision integer not null default 1
);
create index on alpha_private.crm_cases(customer_id);create index on alpha_private.crm_cases(order_id);create index on alpha_private.crm_cases(responsible,stage_id);create index on alpha_private.crm_cases(followup_on);
create table alpha_private.crm_events(id bigint generated always as identity primary key,case_id uuid not null references alpha_private.crm_cases,actor uuid references alpha_private.staff,kind text not null,body text not null check(length(body)<=4000),created_at timestamptz not null default now());
create index on alpha_private.crm_events(case_id,id);
create table alpha_private.communication_consents(id bigint generated always as identity primary key,case_id uuid not null references alpha_private.crm_cases,purpose text not null check(purpose in ('utility','marketing','all')),state text not null check(state in ('granted','denied')),evidence text not null check(length(evidence) between 3 and 1000),actor uuid references alpha_private.staff,created_at timestamptz not null default now());
create index on alpha_private.communication_consents(case_id,id desc);
create table alpha_private.message_templates(code text not null check(code in ('quote','status','ready','followup','aftersale')),version integer not null,body text not null check(length(body) between 3 and 2000),purpose text not null check(purpose in ('utility','marketing')),meta_name text not null default '' check(meta_name='' or meta_name ~ '^[a-z0-9_]{1,512}$'),meta_approved boolean not null default false,created_by uuid references alpha_private.staff,created_at timestamptz not null default now(),primary key(code,version));
insert into alpha_private.message_templates(code,version,body,purpose) values
 ('quote',1,'Olá, {nome}. O orçamento da OS {os} está disponível: {valor}. Consulte a versão e condições pelo portal: {link}. Para aprovar, utilize seu acesso individual.','utility'),
 ('status',1,'Olá, {nome}. Sua OS {os} foi atualizada para: {status}. Acompanhe com seu código de segurança: {link}.','utility'),
 ('ready',1,'Olá, {nome}. Seu equipamento da OS {os} está pronto para retirada. Confirme as orientações e o horário com a equipe. Portal: {link}.','utility'),
 ('followup',1,'Olá, {nome}. Podemos ajudar com o orçamento da OS {os}? Caso prefira não receber acompanhamentos, informe SAIR.','marketing'),
 ('aftersale',1,'Olá, {nome}. Como ficou seu equipamento após o atendimento da OS {os}? Se precisar de ajuda, fale com nossa equipe. Para não receber acompanhamentos, informe SAIR.','marketing');
create table alpha_private.communication_settings(singleton boolean primary key default true check(singleton),assistant_enabled boolean not null default false,timezone text not null default 'America/Sao_Paulo' check(timezone='America/Sao_Paulo'),week_open time not null default '09:00',week_close time not null default '18:00',sat_open time not null default '09:00',sat_close time not null default '14:00',closed_message text not null default 'Estamos fora do horário de atendimento. Sua solicitação será encaminhada à equipe no próximo período de atendimento.',handoff_message text not null default 'Vou encaminhar sua solicitação para nossa equipe. Podemos orientar o atendimento presencial ou combinar a retirada do equipamento.',check(week_close>week_open and sat_close>sat_open),check(length(closed_message) between 3 and 2000 and length(handoff_message) between 3 and 2000));
insert into alpha_private.communication_settings default values;
create table alpha_private.message_queue(
 id uuid primary key default gen_random_uuid(),case_id uuid not null references alpha_private.crm_cases,event_key text not null unique check(length(event_key)<=200),
 code text not null,template_version integer not null,body text not null default '' check(length(body)<=4000),
 state text not null default 'draft' check(state in ('draft','simulated','blocked','failed','cancelled')),
 reason text not null default '',created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 foreign key(code,template_version) references alpha_private.message_templates(code,version)
);
create index on alpha_private.message_queue(case_id,created_at);
create table alpha_private.provider_events(id text primary key check(length(id)<=250),external_identity text not null check(length(external_identity)<=250),case_id uuid references alpha_private.crm_cases,direction text not null check(direction in ('inbound','status')),body text not null check(length(body)<=4000),provider_status text not null,created_at timestamptz not null default now());

create function alpha_private.can_read_case(target uuid) returns boolean language sql stable security definer set search_path='' as $$
 select alpha_private.customer_permission('crm.read') and exists(select 1 from alpha_private.crm_cases c where c.id=target and (alpha_private.customer_permission('crm.read_all') or c.responsible=auth.uid() or c.created_by=auth.uid() or c.responsible is null));
$$;
create function alpha_private.queue_case_message(target uuid,template_code text,event_key text) returns uuid language plpgsql security definer set search_path='' as $$
declare t alpha_private.message_templates;r uuid;
begin
 select * into strict t from alpha_private.message_templates where code=template_code order by version desc limit 1;
 insert into alpha_private.message_queue(case_id,event_key,code,template_version) values(target,event_key,t.code,t.version) on conflict do nothing returning id into r;
 if r is null then select id into r from alpha_private.message_queue q where q.event_key=queue_case_message.event_key;end if;return r;
end $$;
create function alpha_private.crm_command(command text,body jsonb,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid:=nullif(body->>'id','')::uuid;result uuid;c alpha_private.crm_cases;s alpha_private.communication_settings;t alpha_private.message_templates;m alpha_private.message_queue;o alpha_private.service_orders;q alpha_private.quotes;
 customer uuid;device uuid;ticket uuid;quote uuid;version integer;consent text;amount bigint;rendered text;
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
  if quote is not null then select order_id into strict ticket from alpha_private.quotes where id=quote;end if;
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
   select cs.state into consent from alpha_private.communication_consents cs where cs.case_id=c.id and cs.purpose in (t.purpose,'all') order by cs.id desc limit 1;
   if consent is distinct from 'granted' or c.phone='' then
    update alpha_private.message_queue set state='blocked',reason='Consentimento ausente/opt-out ou telefone não confirmado',updated_at=now() where id=m.id;
   else
    select * into o from alpha_private.service_orders where id=c.order_id;
    select * into q from alpha_private.quotes where id=coalesce(c.quote_id,(select id from alpha_private.quotes where order_id=c.order_id and state in ('issued','approved') order by version desc limit 1));
    if m.code='quote' and (q.id is null or q.state not in ('issued','approved')) then raise invalid_parameter_value;end if;
    select sum(quantity::bigint*unit_total)-coalesce(q.analysis_credit,0) into amount from alpha_private.quote_items where quote_id=q.id;
    rendered:=replace(replace(replace(replace(replace(t.body,'{nome}',c.name),'{os}',coalesce(o.number,'sem OS')),'{status}',coalesce((select public_label from alpha_private.order_statuses where code=o.status),'Consulte a equipe')),'{valor}',case when amount is null then 'Sob orçamento' else 'R$ '||replace(to_char(amount/100.0,'FM999999990.00'),'.',',') end),'{link}','/acompanhar');
    update alpha_private.message_queue set body=rendered,state='simulated',reason='SIMULAÇÃO: nenhum envio externo realizado',updated_at=now() where id=m.id;
   end if;target:=m.id;
  end if;
 elsif command in ('stage','template','settings') then
  if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
  if command='stage' then
   if target is null then insert into alpha_private.crm_stages(label,position,outcome) values(body->>'label',(body->>'position')::integer,body->>'outcome') returning id into target;
   else update alpha_private.crm_stages set label=body->>'label',position=(body->>'position')::integer,outcome=body->>'outcome',active=(body->>'active')::boolean where id=target;end if;
  elsif command='template' then
   if body->>'text' ~ '\{(?!nome\}|os\}|status\}|valor\}|link\})' then raise invalid_parameter_value;end if;
   perform pg_advisory_xact_lock(hashtext('alpha.template.'||(body->>'code')));
   select coalesce(max(mt.version),0)+1 into version from alpha_private.message_templates mt where mt.code=body->>'code';
   insert into alpha_private.message_templates(code,version,body,purpose,meta_name,created_by) values(body->>'code',version,body->>'text',body->>'purpose',coalesce(body->>'meta_name',''),auth.uid());target:=request_id;
  else
   update alpha_private.communication_settings set assistant_enabled=(body->>'assistant_enabled')::boolean,week_open=(body->>'week_open')::time,week_close=(body->>'week_close')::time,sat_open=(body->>'sat_open')::time,sat_close=(body->>'sat_close')::time,closed_message=body->>'closed_message',handoff_message=body->>'handoff_message';target:=request_id;
  end if;
 else raise invalid_parameter_value;end if;
 return alpha_private.business_finish(request_id,target,'crm:'||command,body);
end $$;
create function alpha_private.crm_data(target uuid default null,search_text text default '',before_date timestamptz default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform alpha_private.business_guard('crm.read');
 if target is not null and not alpha_private.can_read_case(target) then raise insufficient_privilege;end if;
 return jsonb_build_object(
 'cases',coalesce((select jsonb_agg(to_jsonb(x)) from (select c.*,st.label stage,st.outcome,exists(select 1 from alpha_private.quotes q where q.order_id=c.order_id and q.state='issued') awaiting_approval from alpha_private.crm_cases c join alpha_private.crm_stages st on st.id=c.stage_id where alpha_private.can_read_case(c.id) and (target is null or c.id=target or (c.customer_id is not null and c.customer_id=(select customer_id from alpha_private.crm_cases where id=target))) and (before_date is null or c.created_at<before_date) and (search_text='' or strpos(lower(c.name||' '||c.phone||' '||c.source||' '||c.tags),lower(left(search_text,120)))>0) order by c.created_at desc,c.id limit 100) x),'[]'),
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
create function alpha_private.crm_order_event() returns trigger language plpgsql security definer set search_path='' as $$
declare o alpha_private.service_orders;c uuid;code text;key text;
begin
 if tg_table_name='quotes' then
  if new.state<>'issued' or old.state='issued' then return new;end if;select * into strict o from alpha_private.service_orders where id=new.order_id;code:='quote';key:='quote:'||new.id;
 else
  if new.status=old.status then return new;end if;o:=new;code:=case when o.status='ready' then 'ready' when o.status='delivered' then 'aftersale' else 'status' end;key:='status:'||o.id||':'||o.revision||':'||o.status;
 end if;
 select id into c from alpha_private.crm_cases where order_id=o.id order by created_at desc limit 1;
 if c is null then
  insert into alpha_private.crm_cases(customer_id,device_id,order_id,name,phone,stage_id,responsible,created_by,source)
  select cu.id,o.device_id,o.id,cu.display_name,cu.whatsapp,(select id from alpha_private.crm_stages where active order by position limit 1),o.received_by,auth.uid(),'os' from alpha_private.customers cu where cu.id=o.customer_id returning id into c;
 end if;
 if code='quote' then update alpha_private.crm_cases set quote_id=new.id,revision=revision+1,updated_at=now() where id=c;end if;
 perform alpha_private.queue_case_message(c,code,key);return new;
end $$;
create trigger alpha_crm_status after update of status on alpha_private.service_orders for each row execute function alpha_private.crm_order_event();
create trigger alpha_crm_quote after update of state on alpha_private.quotes for each row execute function alpha_private.crm_order_event();
create function public.alpha_crm_command(command text,body jsonb,request_id uuid) returns uuid language sql set search_path='' as $$select alpha_private.crm_command(command,body,request_id)$$;
create function public.alpha_crm_data(target uuid default null,search_text text default '',before_date timestamptz default null) returns jsonb language sql stable set search_path='' as $$select alpha_private.crm_data(target,search_text,before_date)$$;
do $$declare t text;begin foreach t in array array['crm_stages','crm_cases','crm_events','communication_consents','message_templates','communication_settings','message_queue','provider_events'] loop execute format('alter table alpha_private.%I enable row level security',t);execute format('revoke all on alpha_private.%I from public,anon,authenticated',t);end loop;end $$;
revoke all on function alpha_private.can_read_case(uuid),alpha_private.queue_case_message(uuid,text,text),alpha_private.crm_command(text,jsonb,uuid),alpha_private.crm_data(uuid,text,timestamptz),alpha_private.crm_order_event(),public.alpha_crm_command(text,jsonb,uuid),public.alpha_crm_data(uuid,text,timestamptz) from public,anon,authenticated;
grant execute on function alpha_private.crm_command(text,jsonb,uuid),alpha_private.crm_data(uuid,text,timestamptz),public.alpha_crm_command(text,jsonb,uuid),public.alpha_crm_data(uuid,text,timestamptz) to authenticated;
commit;

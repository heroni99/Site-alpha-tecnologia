begin;
create table alpha_private.document_templates (
 kind text check(kind in ('order','analysis','maintenance','technical','delivery')),
 version integer check(version>0),
 title text not null check(length(title) between 2 and 120),
 company text not null check(length(company) between 2 and 120),
 contact text not null check(length(contact)<=240),
 body text not null check(length(body)<=4000),
 author uuid references alpha_private.staff,
 created_at timestamptz not null default now(),
 primary key(kind,version)
);
insert into alpha_private.document_templates(kind,version,title,company,contact,body) values
 ('order',1,'Ordem de serviço','Alpha Tecnologia','','Registro de recebimento e acompanhamento do equipamento.'),
 ('analysis',1,'Autorização de análise técnica','Alpha Tecnologia','','Autorização registrada para a análise indicada nas condições desta ordem.'),
 ('maintenance',1,'Autorização de manutenção','Alpha Tecnologia','','Autorização vinculada à versão de orçamento identificada abaixo.'),
 ('technical',1,'Relatório técnico','Alpha Tecnologia','','Resumo técnico autorizado para comunicação ao cliente.'),
 ('delivery',1,'Comprovante de entrega','Alpha Tecnologia','','Registro de retirada do equipamento por pessoa identificada.');
create table alpha_private.order_documents (
 id uuid primary key default gen_random_uuid(),order_id uuid not null references alpha_private.service_orders,
 kind text not null,source_reference text not null,template_version integer not null,
 snapshot jsonb not null,shared boolean not null default false,
 issued_by uuid not null references alpha_private.staff,issued_at timestamptz not null default now(),
 unique(order_id,kind,source_reference),
 foreign key(kind,template_version) references alpha_private.document_templates
);
alter table alpha_private.document_templates enable row level security;
alter table alpha_private.order_documents enable row level security;
revoke all on alpha_private.document_templates,alpha_private.order_documents from public,anon,authenticated;

create function alpha_private.documents_for_order(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 return jsonb_build_object('number',o.number,'can_issue',alpha_private.customer_permission('orders.receipt'),
  'can_share',alpha_private.customer_permission('tracking.manage'),
  'documents',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'snapshot',snapshot,'shared',shared)
   order by issued_at desc),'[]') from alpha_private.order_documents where order_id=target));
end $$;

create function alpha_private.order_document_action(target uuid,operation text,document_kind text,document_id uuid,share boolean)
returns void language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; t alpha_private.document_templates%rowtype;
 ref text; fields jsonb; result uuid; company_customer text; equipment text;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 if operation='share' then
  if not alpha_private.customer_permission('tracking.manage') then raise insufficient_privilege; end if;
  update alpha_private.order_documents set shared=share where id=document_id and order_id=target returning id into result;
  if not found then raise no_data_found; end if;
 elsif operation='issue' then
  if not alpha_private.customer_permission('orders.receipt') then raise insufficient_privilege; end if;
  select * into t from alpha_private.document_templates where kind=document_kind order by version desc limit 1;
  if not found then raise invalid_parameter_value; end if;
  if document_kind='order' then
   ref:='original';
   fields:=jsonb_build_object('Defeito relatado',o.reported_issue,'Acessórios',o.accessories,'Estado físico',o.condition_notes);
  elsif document_kind='analysis' then
   select order_id::text,jsonb_build_object('Taxa',to_char(amount/100.0,'FM999999990D00')||' BRL','Abatimento',to_char(credit/100.0,'FM999999990D00')||' BRL','Prazo em dias',days,
    'Data da autorização',decided_at) into ref,fields from alpha_private.analysis_fees where order_id=target and state='accepted';
  elsif document_kind='maintenance' then
   select id::text,jsonb_build_object('Versão do orçamento',version,'Prazo',deadline,'Garantia',warranty,
    'Condições de pagamento',terms,'Decisão',decision_at) into ref,fields from alpha_private.quotes
    where order_id=target and state='approved' order by version desc limit 1;
  elsif document_kind='technical' then
   select v.diagnostic_id::text||':'||v.version,jsonb_build_object('Diagnóstico',v.customer_summary)
   into ref,fields from alpha_private.diagnostics d join alpha_private.diagnostic_versions v on v.diagnostic_id=d.id
   where d.order_id=target and v.released order by v.version desc limit 1;
  elsif document_kind='delivery' then
   select order_id::text,jsonb_build_object('Destinatário',recipient,'Data da entrega',recorded_at)
   into ref,fields from alpha_private.order_pickups where order_id=target;
  end if;
  if ref is null then raise no_data_found; end if;
  select c.display_name,concat_ws(' ',d.brand,d.model) into company_customer,equipment
   from alpha_private.customers c,alpha_private.devices d where c.id=o.customer_id and d.id=o.device_id;
  insert into alpha_private.order_documents(order_id,kind,source_reference,template_version,snapshot,issued_by)
  values(target,document_kind,ref,t.version,jsonb_build_object('title',t.title,'company',t.company,'contact',t.contact,
   'body',t.body,'number',o.number,'issued_at',now(),'customer',company_customer,'equipment',equipment,'fields',fields),auth.uid())
  on conflict(order_id,kind,source_reference) do nothing returning id into result;
  if result is null then return; end if;
 else raise invalid_parameter_value; end if;
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(target,auth.uid(),'document',jsonb_build_object('label',case when operation='issue' then 'Documento emitido' else 'Visibilidade de documento alterada' end,'document',result));
end $$;

create function alpha_private.document_settings(kind_code text,expected integer,new_title text,new_company text,new_contact text,new_body text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare version_now integer;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 if kind_code is not null then
  perform pg_advisory_xact_lock(hashtextextended('document-template:'||kind_code,0));
  select max(version) into version_now from alpha_private.document_templates where kind=kind_code;
  if version_now is null or version_now is distinct from expected then raise sqlstate 'PT409'; end if;
  insert into alpha_private.document_templates(kind,version,title,company,contact,body,author)
  values(kind_code,expected+1,btrim(new_title),btrim(new_company),btrim(new_contact),btrim(new_body),auth.uid());
 end if;
 return (select jsonb_agg(to_jsonb(t) order by t.kind) from (
  select distinct on(kind) kind,version,title,company,contact,body from alpha_private.document_templates order by kind,version desc
 ) t);
end $$;

create or replace function alpha_private.tracking_public_view(token_digest text,order_number text,code_digest text)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare target uuid;
begin
 target:=alpha_private.tracking_order(token_digest,order_number,code_digest);
 if target is null then return null; end if;
 return (select jsonb_build_object('number',o.number,'status',alpha_private.public_status(o.status),
  'equipment',concat_ws(' ',d.brand,d.model),'received_at',o.received_at,'due_on',o.due_on,
  'timeline',(select coalesce(jsonb_agg(jsonb_build_object('status',alpha_private.public_status(coalesce(e.after_value->>'status',case when e.event='quote_issued' then 'waiting_approval' when e.event='quote_decided' then (select q.state from alpha_private.quotes q where q.id::text=e.after_value->>'quote') end)),
    'date',e.occurred_at) order by e.id),'[]') from alpha_private.order_events e
    where e.order_id=target and e.event in ('received','status','pickup','quote_issued','quote_decided')
     and alpha_private.public_status(coalesce(e.after_value->>'status',case when e.event='quote_issued' then 'waiting_approval' when e.event='quote_decided' then (select q.state from alpha_private.quotes q where q.id::text=e.after_value->>'quote') end)) is not null),
  'quote',(select alpha_private.quote_projection(q.id) from alpha_private.quotes q
    where q.order_id=target and q.state in ('issued','approved','declined') order by q.version desc limit 1),
  'diagnostic',(select case when v.released then v.customer_summary end from alpha_private.diagnostics g
   join alpha_private.diagnostic_versions v on v.diagnostic_id=g.id where g.order_id=target order by v.version desc limit 1),
  'documents',(select coalesce(jsonb_agg(u.snapshot order by u.issued_at),'[]') from alpha_private.order_documents u where u.order_id=target and u.shared),
  'photos',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'caption',p.caption) order by p.added_at),'[]') from alpha_private.tracking_photos u join alpha_private.order_photos p on p.id=u.photo_id where u.order_id=target),
  'receipt',case when a.receipt_allowed then (select r.snapshot-'customer'-'receiver' from alpha_private.order_receipts r where r.order_id=target) end
 ) from alpha_private.service_orders o join alpha_private.devices d on d.id=o.device_id
 join alpha_private.order_tracking a on a.order_id=o.id where o.id=target);
end $$;

create function public.alpha_documents_for_order(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.documents_for_order(target); $$;
create function public.alpha_order_document_action(target uuid,operation text,document_kind text,document_id uuid,share boolean)
returns void language sql set search_path='' as $$ select alpha_private.order_document_action($1,$2,$3,$4,$5); $$;
create function public.alpha_document_settings(kind_code text,expected integer,new_title text,new_company text,new_contact text,new_body text)
returns jsonb language sql set search_path='' as $$ select alpha_private.document_settings($1,$2,$3,$4,$5,$6); $$;
revoke execute on function alpha_private.documents_for_order(uuid),alpha_private.order_document_action(uuid,text,text,uuid,boolean),
 alpha_private.document_settings(text,integer,text,text,text,text),public.alpha_documents_for_order(uuid),
 public.alpha_order_document_action(uuid,text,text,uuid,boolean),public.alpha_document_settings(text,integer,text,text,text,text)
 from public,anon,authenticated;
grant execute on function alpha_private.documents_for_order(uuid),alpha_private.order_document_action(uuid,text,text,uuid,boolean),
 alpha_private.document_settings(text,integer,text,text,text,text),public.alpha_documents_for_order(uuid),
 public.alpha_order_document_action(uuid,text,text,uuid,boolean),public.alpha_document_settings(text,integer,text,text,text,text)
 to authenticated;
commit;

begin;
create table alpha_private.public_service_versions(
 id uuid primary key default gen_random_uuid(),service_id uuid not null references alpha_private.service_catalog,rule_id uuid not null,rule_version integer not null,
 title text not null check(length(title) between 2 and 160),description text not null check(length(description) between 3 and 2000),
 conditions text not null check(length(conditions) between 3 and 2000),published boolean not null default false,author uuid not null references alpha_private.staff,
 created_at timestamptz not null default now(),foreign key(rule_id,rule_version) references alpha_private.pricing_rule_versions(rule_id,version)
);
create index on alpha_private.public_service_versions(service_id,created_at desc);
create table alpha_private.site_content(singleton boolean primary key default true check(singleton),catalog_title text not null default 'Serviços da Alpha Tecnologia',contact_intro text not null default 'Conte o que aconteceu com seu equipamento. Nossa equipe orientará o atendimento presencial ou combinará a retirada.',analysis_notice text not null default 'A análise técnica possui condições e autorização próprias. O valor do reparo depende de diagnóstico e aprovação do orçamento.',privacy_notice text not null default 'Usaremos seus dados para responder à solicitação. Comunicação promocional depende de autorização separada.',revision integer not null default 1,check(length(catalog_title) between 3 and 160 and length(contact_intro) between 3 and 2000 and length(analysis_notice) between 3 and 2000 and length(privacy_notice) between 3 and 2000));
insert into alpha_private.site_content default values;
create table alpha_private.lead_submissions(request_id uuid primary key,case_id uuid not null unique references alpha_private.crm_cases,payload_hash text not null check(length(payload_hash)=64),created_at timestamptz not null default now());
create table alpha_private.conversion_events(id uuid primary key default gen_random_uuid(),case_id uuid not null references alpha_private.crm_cases,event_name text not null check(event_name in ('Lead','Contact','Purchase')),event_key text not null unique,analytics_consent boolean not null,created_at timestamptz not null default now(),state text not null default 'local_only' check(state='local_only'));
create function alpha_private.public_services() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('content',(select to_jsonb(s)-'singleton' from alpha_private.site_content s),
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',ps.service_id,'title',ps.title,'description',ps.description,'conditions',ps.conditions,'price',case when pr.method='fixed' then (pr.parameters->>'amount')::integer end))
 from alpha_private.public_service_versions ps join alpha_private.service_catalog sc on sc.id=ps.service_id
 join alpha_private.pricing_rule_versions pr on pr.rule_id=ps.rule_id and pr.version=ps.rule_version
 where ps.published and sc.active and pr.active and pr.created_by is not null and pr.effective_at<=now()
 and not exists(select 1 from alpha_private.public_service_versions newer where newer.service_id=ps.service_id and newer.created_at>ps.created_at)
 and ps.rule_version=(select max(version) from alpha_private.pricing_rule_versions where rule_id=ps.rule_id and effective_at<=now())),'[]'));
$$;
create function alpha_private.site_admin_data() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 return jsonb_build_object('content',(select to_jsonb(s) from alpha_private.site_content s),'publications',coalesce((select jsonb_agg(to_jsonb(s) order by created_at desc) from alpha_private.public_service_versions s),'[]'),
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',label)) from alpha_private.service_catalog),'[]'),
 'rules',coalesce((select jsonb_agg(jsonb_build_object('id',rule_id::text||':'||version,'name',r.name||' · v'||version,'service_id',p.criteria->>'service','rule_id',p.rule_id,'version',p.version)) from alpha_private.pricing_rule_versions p join alpha_private.pricing_rules r on r.id=p.rule_id where active and created_by is not null and effective_at<=now() and version=(select max(v.version) from alpha_private.pricing_rule_versions v where v.rule_id=p.rule_id and v.effective_at<=now())),'[]'),
 'conversions',coalesce((select jsonb_agg(to_jsonb(x)) from (select event_name,analytics_consent,count(*) total from alpha_private.conversion_events group by event_name,analytics_consent) x),'[]'));
end $$;
create function alpha_private.site_command(command text,body jsonb,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid;rule uuid;v integer;target uuid;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 result:=alpha_private.business_start(request_id,'site:'||command,body);if result is not null then return result;end if;
 if command='content' then
  update alpha_private.site_content set catalog_title=body->>'catalog_title',contact_intro=body->>'contact_intro',analysis_notice=body->>'analysis_notice',privacy_notice=body->>'privacy_notice',revision=revision+1 where revision=(body->>'revision')::integer;
  if not found then raise sqlstate 'PT409' using message='Conteúdo alterado';end if;target:=request_id;
 elsif command='publication' then
  target:=(body->>'service_id')::uuid;rule:=split_part(body->>'rule',':',1)::uuid;v:=split_part(body->>'rule',':',2)::integer;
  if not exists(select 1 from alpha_private.pricing_rule_versions p where rule_id=rule and version=v and active and created_by is not null and effective_at<=now() and criteria->>'service'=target::text) then raise invalid_parameter_value using message='Escolha regra aprovada deste serviço';end if;
  perform 1 from alpha_private.service_catalog where id=target for update;
  insert into alpha_private.public_service_versions(service_id,rule_id,rule_version,title,description,conditions,published,author)
  values(target,rule,v,body->>'title',body->>'description',body->>'conditions',(body->>'published')::boolean,auth.uid()) returning id into target;
 else raise invalid_parameter_value;end if;
 return alpha_private.business_finish(request_id,target,'site:'||command,body);
end $$;
create function alpha_private.submit_site_lead(request_id uuid,payload_hash text,name text,phone text,message text,attribution jsonb,marketing boolean,analytics boolean) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid;prior alpha_private.lead_submissions;
begin
 if request_id is null or payload_hash is null or length(payload_hash)<>64 or phone !~ '^[1-9][0-9]{9,14}$' or length(name) not between 2 and 120 or length(message) not between 3 and 2000 or octet_length(attribution::text)>3000 then raise invalid_parameter_value;end if;
 if exists(select 1 from jsonb_object_keys(attribution) k where k not in ('utm_source','utm_medium','utm_campaign','utm_content','utm_term','landing','analytics_consent')) then raise invalid_parameter_value;end if;
 perform pg_advisory_xact_lock(hashtextextended(request_id::text,0));select * into prior from alpha_private.lead_submissions s where s.request_id=submit_site_lead.request_id;
 if prior.case_id is not null then if prior.payload_hash<>payload_hash then raise invalid_parameter_value;end if;return prior.case_id;end if;
 insert into alpha_private.crm_cases(name,phone,stage_id,source,attribution) values(name,phone,(select id from alpha_private.crm_stages where active order by position limit 1),'site',attribution||jsonb_build_object('analytics_consent',analytics)) returning id into target;
 insert into alpha_private.crm_events(case_id,kind,body) values(target,'site_request',message);
 insert into alpha_private.communication_consents(case_id,purpose,state,evidence) values(target,'utility','granted','Solicitação de resposta pelo formulário do site com consentimento explícito');
 if marketing then insert into alpha_private.communication_consents(case_id,purpose,state,evidence) values(target,'marketing','granted','Checkbox opcional do formulário do site');end if;
 insert into alpha_private.lead_submissions values(request_id,target,payload_hash,now());
 insert into alpha_private.conversion_events(case_id,event_name,event_key,analytics_consent) values(target,'Lead','lead:'||request_id,analytics);return target;
end $$;
create function alpha_private.crm_conversion() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if old.stage_id is distinct from new.stage_id and exists(select 1 from alpha_private.crm_stages where id=new.stage_id and outcome='won') then
 insert into alpha_private.conversion_events(case_id,event_name,event_key,analytics_consent) values(new.id,'Contact','converted:'||new.id,coalesce((new.attribution->>'analytics_consent')::boolean,false)) on conflict do nothing;
 end if;return new;
end $$;
create trigger alpha_crm_conversion after update of stage_id on alpha_private.crm_cases for each row execute function alpha_private.crm_conversion();
create function alpha_private.assistant_context(target uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare c alpha_private.crm_cases;
begin
 if not alpha_private.can_read_case(target) then raise insufficient_privilege;end if;select * into strict c from alpha_private.crm_cases where id=target;
 return jsonb_build_object('human_control',c.human_control,'settings',(select to_jsonb(s) from alpha_private.communication_settings s),'catalog',alpha_private.public_services(),
 'analysis',coalesce((select jsonb_agg(jsonb_build_object('category',category,'complexity',complexity,'amount',amount,'credit',credit,'days',days)) from alpha_private.analysis_fee_rules),'[]'));
end $$;
create function alpha_private.ingest_whatsapp_test(event_id text,identity text,direction text,message text,provider_status text) returns boolean language plpgsql security definer set search_path='' as $$
declare target uuid;inserted text;
begin
 if length(event_id) not between 1 and 250 or length(identity) not between 1 and 250 or length(message)>4000 then raise invalid_parameter_value;end if;
 select id into target from alpha_private.crm_cases where phone=identity order by created_at desc limit 1;
 insert into alpha_private.provider_events(id,external_identity,case_id,direction,body,provider_status) values(event_id,identity,target,direction,message,provider_status) on conflict do nothing returning id into inserted;
 if inserted is null then return false;end if;
 if target is not null and direction='inbound' then
  insert into alpha_private.crm_events(case_id,kind,body) values(target,'webhook_test',message);
  if upper(btrim(message)) in ('SAIR','PARAR','STOP','CANCELAR') then insert into alpha_private.communication_consents(case_id,purpose,state,evidence) values(target,'all','denied','Opt-out pelo webhook de teste autenticado');end if;
 end if;return true;
end $$;
create function public.alpha_public_services() returns jsonb language sql stable set search_path='' as $$select alpha_private.public_services()$$;
create function public.alpha_site_admin_data() returns jsonb language sql stable set search_path='' as $$select alpha_private.site_admin_data()$$;
create function public.alpha_site_command(command text,body jsonb,request_id uuid) returns uuid language sql set search_path='' as $$select alpha_private.site_command(command,body,request_id)$$;
create function public.alpha_submit_site_lead(request_id uuid,payload_hash text,name text,phone text,message text,attribution jsonb,marketing boolean,analytics boolean) returns uuid language sql set search_path='' as $$select alpha_private.submit_site_lead(request_id,payload_hash,name,phone,message,attribution,marketing,analytics)$$;
create function public.alpha_assistant_context(target uuid) returns jsonb language sql stable set search_path='' as $$select alpha_private.assistant_context(target)$$;
create function public.alpha_ingest_whatsapp_test(event_id text,identity text,direction text,message text,provider_status text) returns boolean language sql set search_path='' as $$select alpha_private.ingest_whatsapp_test(event_id,identity,direction,message,provider_status)$$;
do $$declare t text;begin foreach t in array array['public_service_versions','site_content','lead_submissions','conversion_events'] loop execute format('alter table alpha_private.%I enable row level security',t);execute format('revoke all on alpha_private.%I from public,anon,authenticated',t);end loop;end $$;
revoke all on function alpha_private.public_services(),alpha_private.site_admin_data(),alpha_private.site_command(text,jsonb,uuid),alpha_private.submit_site_lead(uuid,text,text,text,text,jsonb,boolean,boolean),alpha_private.crm_conversion(),alpha_private.assistant_context(uuid),alpha_private.ingest_whatsapp_test(text,text,text,text,text),public.alpha_public_services(),public.alpha_site_admin_data(),public.alpha_site_command(text,jsonb,uuid),public.alpha_submit_site_lead(uuid,text,text,text,text,jsonb,boolean,boolean),public.alpha_assistant_context(uuid),public.alpha_ingest_whatsapp_test(text,text,text,text,text) from public,anon,authenticated;
grant execute on function alpha_private.site_admin_data(),alpha_private.site_command(text,jsonb,uuid),alpha_private.assistant_context(uuid),public.alpha_site_admin_data(),public.alpha_site_command(text,jsonb,uuid),public.alpha_assistant_context(uuid) to authenticated;
grant execute on function alpha_private.public_services(),alpha_private.submit_site_lead(uuid,text,text,text,text,jsonb,boolean,boolean),alpha_private.ingest_whatsapp_test(text,text,text,text,text),public.alpha_public_services(),public.alpha_submit_site_lead(uuid,text,text,text,text,jsonb,boolean,boolean),public.alpha_ingest_whatsapp_test(text,text,text,text,text) to service_role;
commit;

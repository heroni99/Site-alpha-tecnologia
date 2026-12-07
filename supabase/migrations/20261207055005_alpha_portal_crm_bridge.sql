begin;
create table alpha_private.portal_contact_requests(request_id uuid primary key,order_id uuid not null references alpha_private.service_orders,case_id uuid not null references alpha_private.crm_cases,fingerprint text not null check(length(fingerprint)=64),created_at timestamptz not null default now());
alter table alpha_private.portal_contact_requests enable row level security;revoke all on alpha_private.portal_contact_requests from public,anon,authenticated;
create function alpha_private.portal_contact(token_digest text,order_number text,code_digest text,request_id uuid,fingerprint text,message text) returns uuid language plpgsql security definer set search_path='' as $$
declare ticket uuid;c uuid;o alpha_private.service_orders;prior alpha_private.portal_contact_requests;
begin
 ticket:=alpha_private.tracking_order(token_digest,order_number,code_digest);
 if ticket is null then raise insufficient_privilege;end if;
 if request_id is null or length(message) not between 3 and 2000 or fingerprint is null or length(fingerprint)<>64 then raise invalid_parameter_value;end if;
 perform pg_advisory_xact_lock(hashtextextended(request_id::text,0));select * into prior from alpha_private.portal_contact_requests r where r.request_id=portal_contact.request_id;
 if prior.case_id is not null then if prior.order_id<>ticket or prior.fingerprint<>fingerprint then raise invalid_parameter_value;end if;return prior.case_id;end if;
 select * into strict o from alpha_private.service_orders where id=ticket;
 select id into c from alpha_private.crm_cases where order_id=ticket order by created_at desc limit 1;
 if c is null then insert into alpha_private.crm_cases(customer_id,device_id,order_id,name,phone,stage_id,source)
 select cu.id,o.device_id,o.id,cu.display_name,cu.whatsapp,(select id from alpha_private.crm_stages where active order by position limit 1),'portal' from alpha_private.customers cu where cu.id=o.customer_id returning id into c;end if;
 insert into alpha_private.crm_events(case_id,kind,body) values(c,'portal_request',message);
 insert into alpha_private.portal_contact_requests values(request_id,ticket,c,fingerprint,now());return c;
end $$;
create function public.alpha_portal_contact(token_digest text,order_number text,code_digest text,request_id uuid,fingerprint text,message text) returns uuid language sql set search_path='' as $$select alpha_private.portal_contact(token_digest,order_number,code_digest,request_id,fingerprint,message)$$;
create or replace function alpha_private.ingest_whatsapp_test(event_id text,identity text,direction text,message text,provider_status text) returns boolean language plpgsql security definer set search_path='' as $$
declare target uuid;inserted text;
begin
 if event_id is null or identity is null or length(event_id) not between 1 and 250 or length(identity) not between 1 and 250 or length(message)>4000 then raise invalid_parameter_value;end if;
 -- Serialize events for a sender so simultaneous first messages do not create duplicate inbox cases.
 perform pg_advisory_xact_lock(hashtextextended('wa-test:'||identity,0));
 if exists(select 1 from alpha_private.provider_events pe where pe.id=event_id) then return false;end if;
 select pe.case_id into target from alpha_private.provider_events pe where pe.external_identity=identity and pe.case_id is not null order by pe.created_at desc limit 1;
 if target is null then select id into target from alpha_private.crm_cases where phone=identity order by created_at desc limit 1;end if;
 if target is null and direction='inbound' then
  insert into alpha_private.crm_cases(name,phone,stage_id,source) values('Contato WhatsApp de teste',case when identity ~ '^[1-9][0-9]{9,14}$' then identity else '' end,(select id from alpha_private.crm_stages where active order by position limit 1),'whatsapp_test') returning id into target;
 end if;
 insert into alpha_private.provider_events(id,external_identity,case_id,direction,body,provider_status) values(event_id,identity,target,direction,message,provider_status) on conflict do nothing returning id into inserted;
 if inserted is null then return false;end if;
 if target is not null and direction='inbound' then
  insert into alpha_private.crm_events(case_id,kind,body) values(target,'webhook_test',message);
  if upper(btrim(message)) in ('SAIR','PARAR','STOP','CANCELAR') then insert into alpha_private.communication_consents(case_id,purpose,state,evidence) values(target,'all','denied','Opt-out pelo webhook de teste autenticado');end if;
 end if;return true;
end $$;
revoke all on function alpha_private.portal_contact(text,text,text,uuid,text,text),public.alpha_portal_contact(text,text,text,uuid,text,text) from public,anon,authenticated;
grant execute on function alpha_private.portal_contact(text,text,text,uuid,text,text),public.alpha_portal_contact(text,text,text,uuid,text,text) to service_role;
commit;

begin;
alter table alpha_private.message_queue add column context jsonb not null default '{}';
alter table alpha_private.public_service_versions add column sequence bigint generated always as identity;
create function alpha_private.assistant_handoff(target uuid,reason text,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid;body jsonb:=jsonb_build_object('id',target,'reason',reason);
begin
 perform alpha_private.business_guard('crm.manage');if not alpha_private.can_read_case(target) then raise insufficient_privilege;end if;
 result:=alpha_private.business_start(request_id,'crm:handoff',body);if result is not null then return result;end if;
 if length(reason) not between 3 and 2000 then raise invalid_parameter_value;end if;
 update alpha_private.crm_cases set human_control=true,revision=revision+1,updated_at=now() where id=target;
 insert into alpha_private.crm_events(case_id,actor,kind,body) values(target,auth.uid(),'human_handoff',reason);
 return alpha_private.business_finish(request_id,target,'crm:handoff',body);
end $$;
create function alpha_private.prepare_followups(as_of date,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare c record;result uuid;body jsonb:=jsonb_build_object('as_of',as_of);
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 result:=alpha_private.business_start(request_id,'crm:followups',body);if result is not null then return result;end if;
 if as_of is null then raise invalid_parameter_value;end if;
 for c in select cc.id,cc.followup_on from alpha_private.crm_cases cc join alpha_private.crm_stages st on st.id=cc.stage_id where st.outcome='open' and cc.followup_on<=as_of loop
 perform alpha_private.queue_case_message(c.id,'followup','followup:'||c.id||':'||c.followup_on);end loop;
 return alpha_private.business_finish(request_id,request_id,'crm:followups',body);
end $$;
create or replace function alpha_private.queue_case_message(target uuid,template_code text,event_key text) returns uuid language plpgsql security definer set search_path='' as $$
declare t alpha_private.message_templates;r uuid;c alpha_private.crm_cases;o alpha_private.service_orders;
begin
 select * into strict t from alpha_private.message_templates where code=template_code order by version desc limit 1;
 select * into strict c from alpha_private.crm_cases where id=target;select * into o from alpha_private.service_orders where id=c.order_id;
 insert into alpha_private.message_queue(case_id,event_key,code,template_version,context)
 values(target,event_key,t.code,t.version,jsonb_build_object('order_id',o.id,'quote_id',c.quote_id,'status',(select public_label from alpha_private.order_statuses where code=o.status))) on conflict do nothing returning id into r;
 if r is null then select id into r from alpha_private.message_queue mq where mq.event_key=queue_case_message.event_key;end if;return r;
end $$;
create or replace function alpha_private.public_services() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('content',(select to_jsonb(s)-'singleton' from alpha_private.site_content s),
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',ps.service_id,'title',ps.title,'description',ps.description,'conditions',ps.conditions,'price',case when pr.method='fixed' and not(pr.parameters ?| array['minimum_profit','minimum_margin']) then alpha_private.calculate_price(pr.method,pr.parameters,'{}') end))
 from alpha_private.public_service_versions ps join alpha_private.service_catalog sc on sc.id=ps.service_id join alpha_private.pricing_rule_versions pr on pr.rule_id=ps.rule_id and pr.version=ps.rule_version
 where ps.published and sc.active and pr.active and pr.created_by is not null and pr.effective_at<=now()
 and not exists(select 1 from alpha_private.public_service_versions newer where newer.service_id=ps.service_id and newer.sequence>ps.sequence)
 and ps.rule_version=(select max(version) from alpha_private.pricing_rule_versions where rule_id=ps.rule_id and effective_at<=now())),'[]'));
$$;
create function alpha_private.crm_search(target uuid,search_text text,before_date timestamptz,stage uuid,responsible uuid,awaiting boolean,followups boolean) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 result:=alpha_private.crm_data(target,search_text,before_date);
 if target is not null then return result;end if;
 return jsonb_set(result,'{cases}',coalesce((select jsonb_agg(to_jsonb(x)) from (select c.*,st.label stage,st.outcome,exists(select 1 from alpha_private.quotes q where q.order_id=c.order_id and q.state='issued') awaiting_approval
 from alpha_private.crm_cases c join alpha_private.crm_stages st on st.id=c.stage_id
 where alpha_private.can_read_case(c.id) and (stage is null or c.stage_id=stage) and (responsible is null or c.responsible=responsible)
 and (not awaiting or exists(select 1 from alpha_private.quotes q where q.order_id=c.order_id and q.state='issued'))
 and (not followups or c.followup_on<=(now() at time zone 'America/Sao_Paulo')::date)
 and (before_date is null or c.created_at<before_date) and (search_text='' or strpos(lower(c.name||' '||c.phone||' '||c.source||' '||c.tags),lower(left(search_text,120)))>0)
 order by c.created_at desc,c.id limit 100) x),'[]'));
end $$;
create function public.alpha_crm_search(target uuid,search_text text,before_date timestamptz,stage uuid,responsible uuid,awaiting boolean,followups boolean) returns jsonb language sql stable set search_path='' as $$select alpha_private.crm_search(target,search_text,before_date,stage,responsible,awaiting,followups)$$;
create function public.alpha_assistant_handoff(target uuid,reason text,request_id uuid) returns uuid language sql set search_path='' as $$select alpha_private.assistant_handoff(target,reason,request_id)$$;
create function public.alpha_prepare_followups(as_of date,request_id uuid) returns uuid language sql set search_path='' as $$select alpha_private.prepare_followups(as_of,request_id)$$;
revoke all on function alpha_private.assistant_handoff(uuid,text,uuid),public.alpha_assistant_handoff(uuid,text,uuid),alpha_private.prepare_followups(date,uuid),public.alpha_prepare_followups(date,uuid),alpha_private.crm_search(uuid,text,timestamptz,uuid,uuid,boolean,boolean),public.alpha_crm_search(uuid,text,timestamptz,uuid,uuid,boolean,boolean) from public,anon,authenticated;
grant execute on function alpha_private.assistant_handoff(uuid,text,uuid),public.alpha_assistant_handoff(uuid,text,uuid),alpha_private.prepare_followups(date,uuid),public.alpha_prepare_followups(date,uuid),alpha_private.crm_search(uuid,text,timestamptz,uuid,uuid,boolean,boolean),public.alpha_crm_search(uuid,text,timestamptz,uuid,uuid,boolean,boolean) to authenticated;
commit;

begin;
-- Only booleans leave this gateway; no catalog, financial or personal records.
create function alpha_private.release_readiness() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 return jsonb_build_object(
 'owner_mfa_required',alpha_private.owner_mfa_required(),
 'all_tables_rls',not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='alpha_private' and c.relkind='r' and not c.relrowsecurity),
 'private_tables_protected',not exists(select 1 from information_schema.role_table_grants where table_schema='alpha_private' and grantee in ('anon','authenticated','PUBLIC')),
 'public_rpc_invoker',not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'alpha_%' and p.prosecdef),
 'v4_preserved',(select count(*)=140 and bool_and(status='pending') from alpha_private.price_proposals where reference->>'source_version'='V4'),
 'test_accounts_inactive',not exists(select 1 from alpha_private.staff s join auth.users u on u.id=s.user_id where s.active and u.email like '%@example.invalid'));
end $$;
create function public.alpha_release_readiness() returns jsonb language sql stable set search_path='' as $$select alpha_private.release_readiness()$$;
create function alpha_private.can_use_crm() returns boolean language sql stable security definer set search_path='' as $$select alpha_private.customer_permission('crm.read')$$;
create function public.alpha_can_use_crm() returns boolean language sql stable set search_path='' as $$select alpha_private.can_use_crm()$$;
create function alpha_private.health_check() returns boolean language sql stable security definer set search_path='' as $$select exists(select 1 from alpha_private.owner_access_policy where singleton)$$;
create function public.alpha_health_check() returns boolean language sql stable set search_path='' as $$select alpha_private.health_check()$$;
revoke all on function alpha_private.release_readiness(),public.alpha_release_readiness(),alpha_private.can_use_crm(),public.alpha_can_use_crm(),alpha_private.health_check(),public.alpha_health_check() from public,anon,authenticated;
grant execute on function alpha_private.release_readiness(),public.alpha_release_readiness(),alpha_private.can_use_crm(),public.alpha_can_use_crm() to authenticated;
grant execute on function alpha_private.health_check(),public.alpha_health_check() to service_role;
create function alpha_private.crm_page(target uuid,search_text text,before_date timestamptz,stage uuid,responsible uuid,awaiting boolean,followups boolean,before_id uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 result:=alpha_private.crm_data(target,search_text,before_date);
 if target is not null then return result;end if;
 return jsonb_set(result,'{cases}',coalesce((select jsonb_agg(to_jsonb(x)) from (select c.*,st.label stage,st.outcome,exists(select 1 from alpha_private.quotes q where q.order_id=c.order_id and q.state='issued') awaiting_approval
 from alpha_private.crm_cases c join alpha_private.crm_stages st on st.id=c.stage_id
 where alpha_private.can_read_case(c.id) and (crm_page.stage is null or c.stage_id=crm_page.stage) and (crm_page.responsible is null or c.responsible=crm_page.responsible)
 and (not awaiting or exists(select 1 from alpha_private.quotes q where q.order_id=c.order_id and q.state='issued'))
 and (not followups or c.followup_on<=(now() at time zone 'America/Sao_Paulo')::date)
 and (before_date is null or c.created_at<before_date or (c.created_at=before_date and before_id is not null and c.id>before_id)) and (search_text='' or strpos(lower(c.name||' '||c.phone||' '||c.source||' '||c.tags),lower(left(search_text,120)))>0)
 order by c.created_at desc,c.id limit 100) x),'[]'));
end $$;
create function public.alpha_crm_page(target uuid,search_text text,before_date timestamptz,stage uuid,responsible uuid,awaiting boolean,followups boolean,before_id uuid) returns jsonb language sql stable set search_path='' as $$select alpha_private.crm_page(target,search_text,before_date,stage,responsible,awaiting,followups,before_id)$$;
revoke all on function alpha_private.crm_page(uuid,text,timestamptz,uuid,uuid,boolean,boolean,uuid),public.alpha_crm_page(uuid,text,timestamptz,uuid,uuid,boolean,boolean,uuid) from public,anon,authenticated;
grant execute on function alpha_private.crm_page(uuid,text,timestamptz,uuid,uuid,boolean,boolean,uuid),public.alpha_crm_page(uuid,text,timestamptz,uuid,uuid,boolean,boolean,uuid) to authenticated;
commit;

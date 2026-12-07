begin;
create function alpha_private.crm_attribution_report() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform alpha_private.business_guard('crm.read');
 return coalesce((select jsonb_agg(to_jsonb(x)) from (
 select coalesce(nullif(c.attribution->>'utm_source',''),c.source) source,coalesce(c.attribution->>'utm_medium','') medium,coalesce(c.attribution->>'utm_campaign','') campaign,count(*) total,count(*) filter(where s.outcome='won') won,count(*) filter(where s.outcome='lost') lost
 from alpha_private.crm_cases c join alpha_private.crm_stages s on s.id=c.stage_id where alpha_private.can_read_case(c.id)
 group by coalesce(nullif(c.attribution->>'utm_source',''),c.source),coalesce(c.attribution->>'utm_medium',''),coalesce(c.attribution->>'utm_campaign','')) x),'[]');
end $$;
create function public.alpha_crm_attribution_report() returns jsonb language sql stable set search_path='' as $$select alpha_private.crm_attribution_report()$$;
revoke all on function alpha_private.crm_attribution_report(),public.alpha_crm_attribution_report() from public,anon,authenticated;
grant execute on function alpha_private.crm_attribution_report(),public.alpha_crm_attribution_report() to authenticated;
commit;

begin;
create function alpha_private.business_history(before_id bigint default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 return coalesce((select jsonb_agg(to_jsonb(x) order by id desc) from (select a.id,a.action,a.subject,a.payload,a.occurred_at,s.display_name actor,
 coalesce(i.name,su.name,iv.description,so.number,a.subject::text) subject_name
 from alpha_private.business_audit a join alpha_private.staff s on s.user_id=a.actor
 left join alpha_private.stock_items i on i.id=a.subject left join alpha_private.suppliers su on su.id=a.subject
 left join alpha_private.invoices iv on iv.id=a.subject left join alpha_private.service_orders so on so.id=a.subject
 where before_id is null or a.id<before_id order by a.id desc limit 100) x),'[]');
end $$;
create function public.alpha_business_history(before_id bigint default null) returns jsonb language sql stable set search_path='' as $$ select alpha_private.business_history(before_id) $$;
create function alpha_private.business_capabilities() returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('stock',alpha_private.customer_permission('stock.read'),'finance',alpha_private.customer_permission('finance.read'),'warranty',alpha_private.customer_permission('warranty.manage'),'reports',alpha_private.customer_permission('reports.read'));
$$;
create function public.alpha_business_capabilities() returns jsonb language sql stable set search_path='' as $$ select alpha_private.business_capabilities() $$;
-- Pending warranty durations must be resolved by an explicit owner action, not rewritten by new policies.
create function alpha_private.complete_warranty_policy(target uuid,policy uuid,reason text,request_id uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare w alpha_private.order_warranties;p alpha_private.warranty_policy_versions;result uuid;body jsonb:=jsonb_build_object('id',target,'policy',policy,'reason',reason);
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege;end if;
 result:=alpha_private.business_start(request_id,'warranty:complete_policy',body);if result is not null then return result;end if;
 select * into strict w from alpha_private.order_warranties where id=target for update;
 select * into strict p from alpha_private.warranty_policy_versions where id=policy;
 if w.policy_id is not null or w.ends_on is not null or p.service_id<>w.service_id or length(reason) not between 3 and 2000 then raise invalid_parameter_value;end if;
 update alpha_private.order_warranties set policy_id=p.id,ends_on=starts_on+p.days+p.additional_days,terms=p.terms where id=target;
 return alpha_private.business_finish(request_id,target,'warranty:complete_policy',body);
end $$;
create function public.alpha_complete_warranty_policy(target uuid,policy uuid,reason text,request_id uuid) returns uuid language sql set search_path='' as $$ select alpha_private.complete_warranty_policy(target,policy,reason,request_id) $$;
revoke all on function alpha_private.business_history(bigint),public.alpha_business_history(bigint),alpha_private.business_capabilities(),public.alpha_business_capabilities(),alpha_private.complete_warranty_policy(uuid,uuid,text,uuid),public.alpha_complete_warranty_policy(uuid,uuid,text,uuid) from public,anon,authenticated;
grant execute on function alpha_private.business_history(bigint),public.alpha_business_history(bigint),alpha_private.business_capabilities(),public.alpha_business_capabilities(),alpha_private.complete_warranty_policy(uuid,uuid,text,uuid),public.alpha_complete_warranty_policy(uuid,uuid,text,uuid) to authenticated;
commit;

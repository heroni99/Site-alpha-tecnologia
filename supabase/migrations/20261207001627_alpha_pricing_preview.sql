begin;
create function alpha_private.preview_price_rule(method text,criteria jsonb,parameters jsonb,costs jsonb)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 perform alpha_private.validate_pricing_rule(method,criteria,parameters);
 return jsonb_build_object('amount',alpha_private.calculate_price(method,parameters,costs),
  'services',(select coalesce(jsonb_agg(s.label order by s.label),'[]') from alpha_private.service_catalog s
   where s.active and (not(criteria?'category') or s.category=criteria->>'category')
    and (not(criteria?'service') or s.id::text=criteria->>'service')));
end $$;

create function alpha_private.apply_price_method_batch(targets jsonb,method text,parameters jsonb,effective_at timestamptz)
returns integer language plpgsql security definer set search_path=''
as $$
declare item record; current_rule alpha_private.pricing_rule_versions%rowtype; total integer:=0;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 if jsonb_typeof(targets) is distinct from 'object' or
    not (select count(*) between 1 and 50 from jsonb_object_keys(targets)) then raise invalid_parameter_value; end if;
 for item in select key::uuid as id,value::integer as version from jsonb_each_text(targets) order by key loop
  perform 1 from alpha_private.pricing_rules where id=item.id for update;
  if not found then raise no_data_found; end if;
  select * into current_rule from alpha_private.pricing_rule_versions where rule_id=item.id order by version desc limit 1;
  if current_rule.version is distinct from item.version then raise sqlstate 'PT409'; end if;
  perform alpha_private.validate_pricing_rule(method,current_rule.criteria,parameters);
  insert into alpha_private.pricing_rule_versions(rule_id,version,method,criteria,parameters,priority,cost_min,cost_max,active,effective_at,created_by)
  values(item.id,item.version+1,method,current_rule.criteria,parameters,current_rule.priority,
   current_rule.cost_min,current_rule.cost_max,current_rule.active,effective_at,auth.uid());
  total:=total+1;
 end loop;
 return total;
end $$;

create function public.alpha_preview_price_rule(method text,criteria jsonb,parameters jsonb,costs jsonb)
returns jsonb language sql stable set search_path='' as $$ select alpha_private.preview_price_rule($1,$2,$3,$4); $$;
create function public.alpha_apply_price_method_batch(targets jsonb,method text,parameters jsonb,effective_at timestamptz)
returns integer language sql set search_path='' as $$ select alpha_private.apply_price_method_batch($1,$2,$3,$4); $$;
revoke execute on function alpha_private.preview_price_rule(text,jsonb,jsonb,jsonb),
 alpha_private.apply_price_method_batch(jsonb,text,jsonb,timestamptz),
 public.alpha_preview_price_rule(text,jsonb,jsonb,jsonb),public.alpha_apply_price_method_batch(jsonb,text,jsonb,timestamptz)
 from public,anon,authenticated;
grant execute on function alpha_private.preview_price_rule(text,jsonb,jsonb,jsonb),
 alpha_private.apply_price_method_batch(jsonb,text,jsonb,timestamptz),
 public.alpha_preview_price_rule(text,jsonb,jsonb,jsonb),public.alpha_apply_price_method_batch(jsonb,text,jsonb,timestamptz)
 to authenticated;
commit;

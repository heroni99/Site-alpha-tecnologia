begin;
insert into alpha_private.permissions values ('pricing.simulate','Simular preço de venda'),('pricing.override','Alterar valor comercial manualmente');
insert into alpha_private.role_permissions values ('attendant','pricing.simulate');

create table alpha_private.service_catalog (
 id uuid primary key default gen_random_uuid(),
 label text not null check(length(label) between 2 and 120),
 category text references alpha_private.device_categories,
 active boolean not null default true,
 unique(label,category)
);
insert into alpha_private.service_catalog(label,category) values
 ('Troca de bateria','phone'),('Troca de tela Android','phone'),('Troca de tela iPhone','phone');

create table alpha_private.pricing_rules (
 id uuid primary key default gen_random_uuid(),
 name text not null check(length(name) between 2 and 120)
);
create table alpha_private.pricing_rule_versions (
 rule_id uuid references alpha_private.pricing_rules,
 version integer check(version>0),
 method text not null check(method in ('fixed','multiplier','cost_labor','multiplier_labor','margin','markup','range','complexity','hourly','manual','combined')),
 criteria jsonb not null,
 parameters jsonb not null,
 priority integer not null check(priority between 0 and 1000),
 cost_min integer check(cost_min>=0),
 cost_max integer check(cost_max>=0),
 active boolean not null,
 effective_at timestamptz not null,
 created_by uuid references alpha_private.staff,
 created_at timestamptz not null default now(),
 primary key(rule_id,version),
 check(cost_min is null or cost_max is null or cost_min<=cost_max)
);
create index alpha_pricing_current on alpha_private.pricing_rule_versions(rule_id,effective_at desc,version desc);
alter table alpha_private.service_catalog enable row level security;
alter table alpha_private.pricing_rules enable row level security;
alter table alpha_private.pricing_rule_versions enable row level security;
revoke all on alpha_private.service_catalog,alpha_private.pricing_rules,alpha_private.pricing_rule_versions from public,anon,authenticated;

with entries as (
 insert into alpha_private.pricing_rules(name) values ('Bateria de celular'),('Tela Android até R$ 200'),
 ('Tela Android acima de R$ 200'),('Tela iPhone') returning id,name
)
insert into alpha_private.pricing_rule_versions(rule_id,version,method,criteria,parameters,priority,cost_min,cost_max,active,effective_at)
select e.id,1,'multiplier',jsonb_build_object('service',s.id::text),jsonb_build_object('base',jsonb_build_array('part'),
 'rate',case e.name when 'Tela Android acima de R$ 200' then 30000 when 'Tela iPhone' then 40000 else 35000 end),
 100,case when e.name='Tela Android acima de R$ 200' then 20001 end,
 case when e.name='Tela Android até R$ 200' then 20000 end,true,now()
from entries e join alpha_private.service_catalog s on s.label=case
 when e.name like 'Tela Android%' then 'Troca de tela Android'
 when e.name='Tela iPhone' then 'Troca de tela iPhone' else 'Troca de bateria' end;

create function alpha_private.pricing_integer(config jsonb,key text,fallback integer,maximum integer)
returns integer language plpgsql immutable set search_path=''
as $$
declare value text:=config->>key;
begin
 if value is null then return fallback; end if;
 if value !~ '^[0-9]{1,9}$' or value::numeric>maximum then raise invalid_parameter_value; end if;
 return value::integer;
end $$;

create function alpha_private.validate_pricing_rule(method text,criteria jsonb,parameters jsonb)
returns void language plpgsql stable set search_path=''
as $$
begin
 if jsonb_typeof(criteria) is distinct from 'object' or jsonb_typeof(parameters) is distinct from 'object' then raise invalid_parameter_value; end if;
 if exists(select 1 from jsonb_each(criteria) e
  where e.key not in ('service','category','brand','model','part_type','quality','supplier','complexity')
   or jsonb_typeof(e.value)<>'string' or length(btrim(e.value #>> '{}')) not between 1 and 120) then raise invalid_parameter_value; end if;
 if criteria ? 'service' and not exists(select 1 from alpha_private.service_catalog where id::text=criteria->>'service') then raise invalid_parameter_value; end if;
 if criteria ? 'category' and not exists(select 1 from alpha_private.device_categories where code=criteria->>'category') then raise invalid_parameter_value; end if;
 if jsonb_typeof(parameters->'base') is distinct from 'array' then raise invalid_parameter_value; end if;
 if exists(select 1 from jsonb_array_elements_text(parameters->'base') x
  where x is null or x not in ('part','shipping','labor','supplies','variable','tax','card','platform','reserve')) then raise invalid_parameter_value; end if;
 if jsonb_array_length(parameters->'base')<>(select count(distinct x) from jsonb_array_elements_text(parameters->'base') x) then raise invalid_parameter_value; end if;
 if method in ('multiplier','multiplier_labor','combined') and alpha_private.pricing_integer(parameters,'rate',0,1000000)=0 then raise invalid_parameter_value; end if;
 if method='margin' then perform alpha_private.pricing_integer(parameters,'rate',0,9999); end if;
 if method='markup' then perform alpha_private.pricing_integer(parameters,'rate',0,1000000); end if;
 if method in ('cost_labor','multiplier_labor') and (parameters->'base') ? 'labor' then raise invalid_parameter_value; end if;
 if method in ('fixed','range','complexity','hourly') and alpha_private.pricing_integer(parameters,'amount',0,100000000)=0 then raise invalid_parameter_value; end if;
 perform alpha_private.pricing_integer(parameters,'amount',0,100000000);
 perform alpha_private.pricing_integer(parameters,'surcharge',0,100000000);
 perform alpha_private.pricing_integer(parameters,'discount',0,10000);
 perform alpha_private.pricing_integer(parameters,'minimum',0,100000000);
 perform alpha_private.pricing_integer(parameters,'minimum_profit',0,100000000);
 perform alpha_private.pricing_integer(parameters,'minimum_margin',0,9999);
 perform alpha_private.pricing_integer(parameters,'round_to',1,100000);
 if alpha_private.pricing_integer(parameters,'round_to',1,100000)<1 then raise invalid_parameter_value; end if;
end $$;

create function alpha_private.calculate_price(method text,parameters jsonb,costs jsonb)
returns integer language plpgsql immutable set search_path=''
as $$
declare base numeric; expenses numeric; gross numeric; floor_price numeric; step integer;
 amount integer:=alpha_private.pricing_integer(parameters,'amount',0,100000000);
 rate integer:=alpha_private.pricing_integer(parameters,'rate',0,1000000);
 labor integer:=alpha_private.pricing_integer(costs,'labor',0,100000000);
begin
 select coalesce(sum(alpha_private.pricing_integer(costs,x,0,100000000)),0) into base from jsonb_array_elements_text(parameters->'base') x;
 select coalesce(sum(alpha_private.pricing_integer(costs,x,0,100000000)),0) into expenses
 from unnest(array['part','shipping','labor','supplies','variable','tax','card','platform','reserve']) x;
 gross := case method
  when 'fixed' then amount when 'range' then amount when 'complexity' then amount
  when 'multiplier' then base*rate/10000
  when 'cost_labor' then base+labor
  when 'multiplier_labor' then base*rate/10000+labor
  when 'margin' then base*10000/(10000-rate)
  when 'markup' then base*(10000+rate)/10000
  when 'hourly' then amount::numeric*alpha_private.pricing_integer(costs,'minutes',0,100000)/60
  when 'manual' then alpha_private.pricing_integer(costs,'manual',0,100000000)
  when 'combined' then base*rate/10000+amount end;
 if gross is null or gross<=0 then raise invalid_parameter_value; end if;
 gross := (gross+alpha_private.pricing_integer(parameters,'surcharge',0,100000000))
   * (10000-alpha_private.pricing_integer(parameters,'discount',0,10000))/10000;
 floor_price := alpha_private.pricing_integer(parameters,'minimum',0,100000000);
 if parameters ? 'minimum_profit' then floor_price:=greatest(floor_price,expenses+alpha_private.pricing_integer(parameters,'minimum_profit',0,100000000)); end if;
 if parameters ? 'minimum_margin' then floor_price:=greatest(floor_price,expenses*10000/(10000-alpha_private.pricing_integer(parameters,'minimum_margin',0,9999))); end if;
 step := alpha_private.pricing_integer(parameters,'round_to',1,100000);
 if step=1 then gross:=round(greatest(gross,floor_price)); else gross:=ceil(greatest(gross,floor_price)/step)*step; end if;
 if gross<=0 or gross>100000000 then raise invalid_parameter_value; end if;
 return gross::integer;
end $$;

create function alpha_private.resolve_price(context_values jsonb,costs jsonb) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare result record; part integer; conflicts integer;
begin
 if not alpha_private.customer_permission('pricing.simulate') and not alpha_private.customer_permission('pricing.override') then raise insufficient_privilege; end if;
 if jsonb_typeof(context_values) is distinct from 'object' or jsonb_typeof(costs) is distinct from 'object' then raise invalid_parameter_value; end if;
 part:=alpha_private.pricing_integer(costs,'part',0,100000000);
 select * into result from (
  select q.*,r.name,(select count(*) from jsonb_object_keys(q.criteria)) as specificity
  from (select distinct on(rule_id) * from alpha_private.pricing_rule_versions where effective_at<=now()
    order by rule_id,effective_at desc,version desc) q join alpha_private.pricing_rules r on r.id=q.rule_id
  where q.active and (q.cost_min is null or q.cost_min<=part) and (q.cost_max is null or q.cost_max>=part)
   and not exists(select 1 from jsonb_each_text(q.criteria) e where lower(btrim(context_values->>e.key)) is distinct from lower(btrim(e.value)))
 ) matching order by priority desc,specificity desc,rule_id limit 1;
 if not found then return jsonb_build_object('reason','no_match'); end if;
 select count(*) into conflicts from (
  select distinct on(rule_id) * from alpha_private.pricing_rule_versions where effective_at<=now()
  order by rule_id,effective_at desc,version desc
 ) q where q.active and q.priority=result.priority and (q.cost_min is null or q.cost_min<=part) and (q.cost_max is null or q.cost_max>=part)
  and (select count(*) from jsonb_object_keys(q.criteria))=result.specificity
  and not exists(select 1 from jsonb_each_text(q.criteria) e where lower(btrim(context_values->>e.key)) is distinct from lower(btrim(e.value)));
 if conflicts>1 then return jsonb_build_object('reason','conflict'); end if;
 if result.method='manual' and not alpha_private.customer_permission('pricing.override') then raise insufficient_privilege; end if;
 return jsonb_build_object('reason','matched','rule',result.rule_id,'version',result.version,'name',result.name,
   'priority',result.priority,'specificity',result.specificity,'amount',alpha_private.calculate_price(result.method,result.parameters,costs));
end $$;

create function alpha_private.price_settings() returns jsonb language plpgsql stable security definer set search_path=''
as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 return jsonb_build_object(
  'services',(select coalesce(jsonb_agg(to_jsonb(s) order by s.label),'[]') from alpha_private.service_catalog s),
  'categories',(select coalesce(jsonb_agg(to_jsonb(c) order by c.label),'[]') from alpha_private.device_categories c),
  'rules',(select coalesce(jsonb_agg(to_jsonb(t) order by t.name,t.version desc),'[]') from (
   select r.name,v.* from alpha_private.pricing_rules r join alpha_private.pricing_rule_versions v on v.rule_id=r.id
  ) t));
end $$;

create function alpha_private.publish_price_rule(target uuid,expected integer,rule_name text,method text,criteria jsonb,
 parameters jsonb,priority integer,cost_min integer,cost_max integer,active boolean,effective_at timestamptz)
returns uuid language plpgsql security definer set search_path=''
as $$
declare key uuid:=target; latest integer;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 perform alpha_private.validate_pricing_rule(method,criteria,parameters);
 if key is null then
  if expected is distinct from 0 then raise invalid_parameter_value; end if;
  insert into alpha_private.pricing_rules(name) values(btrim(rule_name)) returning id into key;
 else
  perform 1 from alpha_private.pricing_rules where id=key for update;
  if not found then raise no_data_found; end if;
  select coalesce(max(version),0) into latest from alpha_private.pricing_rule_versions where rule_id=key;
  if expected is distinct from latest then raise sqlstate 'PT409'; end if;
  update alpha_private.pricing_rules set name=btrim(rule_name) where id=key;
 end if;
 insert into alpha_private.pricing_rule_versions(rule_id,version,method,criteria,parameters,priority,cost_min,cost_max,active,effective_at,created_by)
 values(key,expected+1,method,criteria,parameters,priority,cost_min,cost_max,active,effective_at,auth.uid());
 return key;
end $$;

create function alpha_private.save_catalog_service(target uuid,service_name text,device_category text,enabled boolean)
returns uuid language plpgsql security definer set search_path=''
as $$
declare result uuid;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 if target is null then
  insert into alpha_private.service_catalog(label,category,active) values(btrim(service_name),nullif(device_category,''),enabled)
  returning id into result;
 else
  update alpha_private.service_catalog set label=btrim(service_name),category=nullif(device_category,''),active=enabled
  where id=target returning id into result;
  if not found then raise no_data_found; end if;
 end if;
 return result;
end $$;

create function public.alpha_price_settings() returns jsonb language sql stable set search_path=''
as $$ select alpha_private.price_settings(); $$;
create function public.alpha_resolve_price(context_values jsonb,costs jsonb) returns jsonb
language sql stable set search_path='' as $$ select alpha_private.resolve_price($1,$2); $$;
create function public.alpha_publish_price_rule(target uuid,expected integer,rule_name text,method text,criteria jsonb,
 parameters jsonb,priority integer,cost_min integer,cost_max integer,active boolean,effective_at timestamptz)
returns uuid language sql set search_path=''
as $$ select alpha_private.publish_price_rule($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11); $$;
create function public.alpha_save_catalog_service(target uuid,service_name text,device_category text,enabled boolean)
returns uuid language sql set search_path='' as $$ select alpha_private.save_catalog_service($1,$2,$3,$4); $$;
revoke execute on function alpha_private.pricing_integer(jsonb,text,integer,integer),alpha_private.validate_pricing_rule(text,jsonb,jsonb),
 alpha_private.calculate_price(text,jsonb,jsonb),alpha_private.resolve_price(jsonb,jsonb),alpha_private.price_settings(),
 alpha_private.publish_price_rule(uuid,integer,text,text,jsonb,jsonb,integer,integer,integer,boolean,timestamptz),
 alpha_private.save_catalog_service(uuid,text,text,boolean),public.alpha_price_settings(),public.alpha_resolve_price(jsonb,jsonb),
 public.alpha_publish_price_rule(uuid,integer,text,text,jsonb,jsonb,integer,integer,integer,boolean,timestamptz),
 public.alpha_save_catalog_service(uuid,text,text,boolean) from public,anon,authenticated;
grant execute on function alpha_private.resolve_price(jsonb,jsonb),alpha_private.price_settings(),
 alpha_private.publish_price_rule(uuid,integer,text,text,jsonb,jsonb,integer,integer,integer,boolean,timestamptz),
 alpha_private.save_catalog_service(uuid,text,text,boolean),public.alpha_price_settings(),public.alpha_resolve_price(jsonb,jsonb),
 public.alpha_publish_price_rule(uuid,integer,text,text,jsonb,jsonb,integer,integer,integer,boolean,timestamptz),
 public.alpha_save_catalog_service(uuid,text,text,boolean) to authenticated;
commit;

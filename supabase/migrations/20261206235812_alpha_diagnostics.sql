begin;
insert into alpha_private.permissions values
 ('diagnostics.read','Ler diagnósticos internos'),('diagnostics.write','Registrar diagnóstico'),
 ('diagnostics.release','Autorizar diagnóstico para o cliente');
insert into alpha_private.role_permissions values
 ('technician','diagnostics.read'), ('technician','diagnostics.write');

create table alpha_private.diagnostics (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null unique references alpha_private.service_orders
);
create table alpha_private.diagnostic_versions (
 diagnostic_id uuid references alpha_private.diagnostics,
 version integer check(version>0),
 technical jsonb not null,
 customer_summary text not null check(length(customer_summary)<=2000),
 released boolean not null default false,
 author uuid not null references alpha_private.staff,
 created_at timestamptz not null default now(),
 primary key(diagnostic_id,version)
);
create table alpha_private.diagnostic_templates (
 category text references alpha_private.device_categories,
 version integer check(version>0),
 instructions text not null check(length(instructions) between 2 and 3000),
 author uuid not null references alpha_private.staff,
 created_at timestamptz not null default now(),
 primary key(category,version)
);
alter table alpha_private.diagnostics enable row level security;
alter table alpha_private.diagnostic_versions enable row level security;
alter table alpha_private.diagnostic_templates enable row level security;
revoke all on alpha_private.diagnostics,alpha_private.diagnostic_versions,alpha_private.diagnostic_templates from public,anon,authenticated;

create function alpha_private.diagnostic_for_order(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; latest alpha_private.diagnostic_versions%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
   or not alpha_private.customer_permission('diagnostics.read') then raise insufficient_privilege; end if;
 select v.* into latest from alpha_private.diagnostics d join alpha_private.diagnostic_versions v on v.diagnostic_id=d.id
  where d.order_id=target order by v.version desc limit 1;
 return jsonb_build_object(
  'version',coalesce(latest.version,0),'technical',coalesce(latest.technical,'{}'::jsonb),
  'issue',o.reported_issue,'summary',coalesce(latest.customer_summary,''),'released',coalesce(latest.released,false),
  'can_write',alpha_private.customer_permission('diagnostics.write') and o.status in ('diagnosing','repair','testing'),
  'can_release',alpha_private.customer_permission('diagnostics.release'),
  'instructions',coalesce((select t.instructions from alpha_private.diagnostic_templates t join alpha_private.devices d using(category)
    where d.id=o.device_id order by version desc limit 1),'')
 );
end $$;

create function alpha_private.save_diagnostic(target uuid,expected integer,technical_values jsonb,summary text,release_summary boolean)
returns integer language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; record_id uuid; before_version integer;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('diagnostics.read') or not alpha_private.customer_permission('diagnostics.write')
  or o.status not in ('diagnosing','repair','testing') then raise insufficient_privilege; end if;
 if release_summary is true and not alpha_private.customer_permission('diagnostics.release') then raise insufficient_privilege; end if;
 if jsonb_typeof(technical_values) is distinct from 'object' or length(btrim(coalesce(technical_values->>'identified',''))) not between 2 and 2000
  or coalesce(length(summary),2001)>2000 or release_summary is null
  or (release_summary and length(btrim(summary))<2)
  or exists(select 1 from jsonb_each(technical_values) x where x.key not in ('identified','tests','measurements','components',
   'causes','parts','proposed','repair','final_tests') or jsonb_typeof(x.value)<>'string' or length(x.value #>> '{}')>2000)
 then raise invalid_parameter_value; end if;
 insert into alpha_private.diagnostics(order_id) values(target) on conflict(order_id) do nothing;
 select id into strict record_id from alpha_private.diagnostics where order_id=target;
 select coalesce(max(version),0) into before_version from alpha_private.diagnostic_versions where diagnostic_id=record_id;
 if expected is distinct from before_version then raise sqlstate 'PT409'; end if;
 insert into alpha_private.diagnostic_versions(diagnostic_id,version,technical,customer_summary,released,author)
 values(record_id,before_version+1,technical_values,btrim(summary),release_summary,auth.uid());
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(target,auth.uid(),'diagnostic',jsonb_build_object('label','Diagnóstico atualizado','version',before_version+1));
 return before_version+1;
end $$;

create function alpha_private.diagnostic_templates_catalog() returns jsonb
language plpgsql stable security definer set search_path=''
as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 return (select jsonb_agg(to_jsonb(d) order by d.label) from (
  select c.code,c.label,coalesce(t.version,0) as version,coalesce(t.instructions,'') as instructions
  from alpha_private.device_categories c left join lateral (
   select version,instructions from alpha_private.diagnostic_templates where category=c.code order by version desc limit 1
  ) t on true
 ) d);
end $$;

create function alpha_private.publish_diagnostic_template(target text,expected integer,instructions_text text)
returns void language plpgsql security definer set search_path=''
as $$
declare before_version integer;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 perform 1 from alpha_private.device_categories where code=target for update;
 if not found then raise invalid_parameter_value; end if;
 select coalesce(max(version),0) into before_version from alpha_private.diagnostic_templates where category=target;
 if expected is distinct from before_version then raise sqlstate 'PT409'; end if;
 insert into alpha_private.diagnostic_templates(category,version,instructions,author)
 values(target,before_version+1,btrim(instructions_text),auth.uid());
end $$;
create function public.alpha_diagnostic_for_order(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.diagnostic_for_order(target); $$;
create function public.alpha_save_diagnostic(target uuid,expected integer,technical_values jsonb,summary text,release_summary boolean)
returns integer language sql set search_path='' as $$ select alpha_private.save_diagnostic($1,$2,$3,$4,$5); $$;
create function public.alpha_diagnostic_templates_catalog() returns jsonb language sql stable set search_path=''
as $$ select alpha_private.diagnostic_templates_catalog(); $$;
create function public.alpha_publish_diagnostic_template(target text,expected integer,instructions_text text)
returns void language sql set search_path='' as $$ select alpha_private.publish_diagnostic_template($1,$2,$3); $$;
revoke execute on function alpha_private.diagnostic_for_order(uuid),alpha_private.save_diagnostic(uuid,integer,jsonb,text,boolean),
 alpha_private.diagnostic_templates_catalog(),alpha_private.publish_diagnostic_template(text,integer,text),
 public.alpha_diagnostic_for_order(uuid),public.alpha_save_diagnostic(uuid,integer,jsonb,text,boolean),
 public.alpha_diagnostic_templates_catalog(),public.alpha_publish_diagnostic_template(text,integer,text) from public,anon,authenticated;
grant execute on function alpha_private.diagnostic_for_order(uuid),alpha_private.save_diagnostic(uuid,integer,jsonb,text,boolean),
 alpha_private.diagnostic_templates_catalog(),alpha_private.publish_diagnostic_template(text,integer,text),
 public.alpha_diagnostic_for_order(uuid),public.alpha_save_diagnostic(uuid,integer,jsonb,text,boolean),
 public.alpha_diagnostic_templates_catalog(),public.alpha_publish_diagnostic_template(text,integer,text) to authenticated;
commit;

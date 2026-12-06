begin;
alter table alpha_private.order_statuses
 add column sort_order integer not null default 0 check(sort_order between 0 and 999),
 add column color text not null default 'neutral' check(color in ('neutral','blue','amber','green','red'));
update alpha_private.order_statuses s set sort_order=p.position
from unnest(array['received','waiting_analysis','diagnosing','waiting_approval','approved','declined','waiting_parts',
 'repair','testing','ready','delivered','unrepairable','cancelled','warranty_return']) with ordinality p(code,position)
where p.code=s.code;

create table alpha_private.order_status_audit (
 id bigint generated always as identity primary key,
 actor uuid not null references alpha_private.staff,
 code text not null references alpha_private.order_statuses,
 previous jsonb not null, current jsonb not null,
 changed_at timestamptz not null default now()
);
alter table alpha_private.order_status_audit enable row level security;
revoke all on alpha_private.order_status_audit from public,anon,authenticated;

create function alpha_private.order_overview() returns jsonb
language sql stable security definer set search_path=''
as $$
 with visible as (
  select o.status,o.due_on,o.received_at from alpha_private.service_orders o
  where o.status not in ('delivered','cancelled','unrepairable','declined') and alpha_private.can_read_order(o.technician_id)
 )
 select jsonb_build_object(
  'open',(select count(*) from visible),
  'late',(select count(*) from visible where due_on < (now() at time zone 'America/Sao_Paulo')::date),
  'today',(select count(*) from visible where (received_at at time zone 'America/Sao_Paulo')::date=(now() at time zone 'America/Sao_Paulo')::date),
  'statuses',(select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order,x.label),'[]') from (
   select s.code,s.label,s.color,s.sort_order,count(v.status) as total from alpha_private.order_statuses s
   join visible v on s.code=v.status group by s.code
  ) x)
 );
$$;

create function alpha_private.status_settings(status_code text,new_label text,new_color text,new_sort integer) returns void
language plpgsql security definer set search_path=''
as $$
declare old alpha_private.order_statuses%rowtype; updated alpha_private.order_statuses%rowtype;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 select * into old from alpha_private.order_statuses where code=status_code for update;
 if not found then raise invalid_parameter_value; end if;
 update alpha_private.order_statuses set label=btrim(new_label),color=new_color,sort_order=new_sort where code=status_code returning * into updated;
 if old is distinct from updated then
  insert into alpha_private.order_status_audit(actor,code,previous,current)
  values(auth.uid(),status_code,to_jsonb(old),to_jsonb(updated));
 end if;
end $$;
create function alpha_private.status_catalog() returns jsonb
language plpgsql stable security definer set search_path=''
as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 return (select jsonb_agg(to_jsonb(s) order by s.sort_order,s.label) from alpha_private.order_statuses s);
end $$;

create function public.alpha_order_overview() returns jsonb language sql stable set search_path=''
as $$ select alpha_private.order_overview(); $$;
create function public.alpha_status_catalog() returns jsonb language sql stable set search_path=''
as $$ select alpha_private.status_catalog(); $$;
create function public.alpha_status_settings(status_code text,new_label text,new_color text,new_sort integer)
returns void language sql set search_path=''
as $$ select alpha_private.status_settings($1,$2,$3,$4); $$;
revoke execute on function alpha_private.order_overview(),alpha_private.status_catalog(),
 alpha_private.status_settings(text,text,text,integer),public.alpha_order_overview(),public.alpha_status_catalog(),
 public.alpha_status_settings(text,text,text,integer) from public,anon,authenticated;
grant execute on function alpha_private.order_overview(),alpha_private.status_catalog(),
 alpha_private.status_settings(text,text,text,integer),public.alpha_order_overview(),public.alpha_status_catalog(),
 public.alpha_status_settings(text,text,text,integer) to authenticated;
commit;

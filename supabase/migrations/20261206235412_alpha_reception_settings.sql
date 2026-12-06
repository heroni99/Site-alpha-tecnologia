begin;
create table alpha_private.reception_settings (
 singleton boolean primary key default true check(singleton),
 prefix text not null check(prefix ~ '^[A-Z][A-Z0-9]{1,11}$'),
 include_year boolean not null,
 padding integer not null check(padding between 4 and 10),
 revision integer not null default 0
);
insert into alpha_private.reception_settings(prefix,include_year,padding) values('ALPHA',true,6);
create table alpha_private.reception_settings_audit (
 id bigint generated always as identity primary key,
 actor uuid not null references alpha_private.staff,
 previous jsonb not null,current jsonb not null,
 changed_at timestamptz not null default now()
);
alter table alpha_private.reception_settings enable row level security;
alter table alpha_private.reception_settings_audit enable row level security;
revoke all on alpha_private.reception_settings,alpha_private.reception_settings_audit from public,anon,authenticated;

create or replace function alpha_private.receive_order(
 request_id uuid, customer uuid, existing_device uuid, device_category text, device_brand text,
 device_model text, device_serial text, issue text, accessories text, condition_notes text, priority text, due_on date
) returns uuid language plpgsql security definer set search_path=''
as $$
declare order_id uuid; target_device uuid := existing_device; serial_number text; settings alpha_private.reception_settings%rowtype;
begin
 if not alpha_private.customer_permission('orders.receive') or not alpha_private.customer_permission('customers.read') then
  raise insufficient_privilege;
 end if;
 if request_id is null then raise invalid_parameter_value; end if;
 perform pg_advisory_xact_lock(hashtextextended(request_id::text,0));
 select o.id into order_id from alpha_private.service_orders o
  where o.request_id=receive_order.request_id and o.received_by=auth.uid() and o.customer_id=customer;
 if found then return order_id; end if;
 perform 1 from alpha_private.customers c where c.id=customer and c.archived_at is null for share;
 if not found then raise no_data_found; end if;
 if target_device is null then
  insert into alpha_private.devices(customer_id,category,brand,model,serial,created_by)
   values(customer,device_category,btrim(device_brand),btrim(device_model),nullif(btrim(device_serial),''),auth.uid())
   returning id into target_device;
 end if;
 select * into strict settings from alpha_private.reception_settings where singleton;
 serial_number := nextval('alpha_private.service_order_number')::text;
 insert into alpha_private.service_orders(
  request_id,number,customer_id,device_id,received_by,reported_issue,accessories,condition_notes,priority,due_on
 ) values(
  request_id,settings.prefix||'-'||case when settings.include_year then to_char(now() at time zone 'America/Sao_Paulo','YYYY')||'-' else '' end||lpad(serial_number,greatest(settings.padding,length(serial_number)),'0'),
  customer,target_device,auth.uid(),btrim(issue),btrim(accessories),btrim(condition_notes),priority,due_on
 ) returning id into order_id;
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(order_id,auth.uid(),'received',jsonb_build_object('status','received'));
 return order_id;
end $$;

create function alpha_private.reception_numbering() returns jsonb
language plpgsql stable security definer set search_path=''
as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 return (select to_jsonb(s)-'singleton' from alpha_private.reception_settings s where singleton);
end $$;
create function alpha_private.update_reception_numbering(expected integer,new_prefix text,show_year boolean,minimum_digits integer)
returns void language plpgsql security definer set search_path=''
as $$
declare previous alpha_private.reception_settings%rowtype; updated alpha_private.reception_settings%rowtype;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 select * into strict previous from alpha_private.reception_settings where singleton for update;
 if previous.revision is distinct from expected then raise sqlstate 'PT409'; end if;
 update alpha_private.reception_settings set prefix=upper(btrim(new_prefix)),include_year=show_year,
  padding=minimum_digits,revision=revision+1 where singleton returning * into updated;
 insert into alpha_private.reception_settings_audit(actor,previous,current)
 values(auth.uid(),to_jsonb(previous)-'singleton',to_jsonb(updated)-'singleton');
end $$;
create function public.alpha_reception_numbering() returns jsonb language sql stable set search_path=''
as $$ select alpha_private.reception_numbering(); $$;
create function public.alpha_update_reception_numbering(expected integer,new_prefix text,show_year boolean,minimum_digits integer)
returns void language sql set search_path='' as $$ select alpha_private.update_reception_numbering($1,$2,$3,$4); $$;
revoke execute on function alpha_private.reception_numbering(),alpha_private.update_reception_numbering(integer,text,boolean,integer),
 public.alpha_reception_numbering(),public.alpha_update_reception_numbering(integer,text,boolean,integer) from public,anon,authenticated;
grant execute on function alpha_private.reception_numbering(),alpha_private.update_reception_numbering(integer,text,boolean,integer),
 public.alpha_reception_numbering(),public.alpha_update_reception_numbering(integer,text,boolean,integer) to authenticated;
commit;

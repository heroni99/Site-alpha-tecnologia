begin;
insert into alpha_private.permissions values ('orders.photos','Anexar fotos à ordem');
insert into alpha_private.role_permissions values ('attendant','orders.photos'),('technician','orders.photos');

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('alpha-order-evidence','alpha-order-evidence',false,3145728,array['image/jpeg','image/png','image/webp']);

create table alpha_private.order_photos (
 id uuid primary key,
 order_id uuid not null references alpha_private.service_orders,
 content_type text not null check(content_type in ('image/jpeg','image/png','image/webp')),
 added_by uuid not null references alpha_private.staff,
 caption text not null check(length(caption)<=200),
 added_at timestamptz not null default now()
);
create index alpha_order_photos_order on alpha_private.order_photos(order_id,added_at);
alter table alpha_private.order_photos enable row level security;
revoke all on alpha_private.order_photos from public,anon,authenticated;

create function alpha_private.order_photos(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 return jsonb_build_object(
  'can_add',alpha_private.customer_permission('orders.photos') and o.status not in ('cancelled','delivered'),
  'photos',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'content_type',p.content_type,'caption',p.caption)
    order by p.added_at,p.id),'[]') from alpha_private.order_photos p where p.order_id=target)
 );
end $$;

create function alpha_private.register_order_photo(target uuid, photo uuid, mime text, description text) returns void
language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
   or not alpha_private.customer_permission('orders.photos') or o.status in ('cancelled','delivered') then raise insufficient_privilege; end if;
 if not exists(select 1 from storage.objects where bucket_id='alpha-order-evidence' and name=target::text||'/'||photo::text) then
  raise no_data_found;
 end if;
 insert into alpha_private.order_photos(id,order_id,content_type,added_by,caption)
 values(photo,target,mime,auth.uid(),btrim(description));
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(target,auth.uid(),'photo',jsonb_build_object('label','Fotografia anexada','photo',photo));
end $$;

create function public.alpha_order_photos(target uuid) returns jsonb language sql stable set search_path=''
as $$ select alpha_private.order_photos(target); $$;
create function public.alpha_register_order_photo(target uuid,photo uuid,mime text,description text) returns void
language sql set search_path='' as $$ select alpha_private.register_order_photo($1,$2,$3,$4); $$;
revoke execute on function alpha_private.order_photos(uuid),alpha_private.register_order_photo(uuid,uuid,text,text),
 public.alpha_order_photos(uuid),public.alpha_register_order_photo(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function alpha_private.order_photos(uuid),alpha_private.register_order_photo(uuid,uuid,text,text),
 public.alpha_order_photos(uuid),public.alpha_register_order_photo(uuid,uuid,text,text) to authenticated;
commit;

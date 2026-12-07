begin;
alter table alpha_private.order_statuses add column public_label text check(length(public_label) between 2 and 100);
create table alpha_private.tracking_photos (
 order_id uuid references alpha_private.order_tracking,
 photo_id uuid references alpha_private.order_photos,
 primary key(order_id,photo_id)
);
alter table alpha_private.tracking_photos enable row level security;
revoke all on alpha_private.tracking_photos from public,anon,authenticated;

create or replace function alpha_private.public_status(status_code text) returns text language sql stable set search_path=''
as $$
 select coalesce((select s.public_label from alpha_private.order_statuses s where s.code=status_code),case status_code
 when 'received' then 'Equipamento recebido'
 when 'waiting_analysis' then 'Aguardando análise técnica'
 when 'diagnosing' then 'Em análise técnica'
 when 'waiting_approval' then 'Aguardando sua decisão'
 when 'approved' then 'Orçamento aprovado'
 when 'declined' then 'Orçamento recusado'
 when 'waiting_parts' then 'Aguardando peças'
 when 'repair' then 'Em manutenção'
 when 'testing' then 'Em testes'
 when 'ready' then 'Pronto para retirada'
 when 'delivered' then 'Entregue'
 when 'unrepairable' then 'Sem reparo'
 when 'cancelled' then 'Cancelado'
 when 'warranty_return' then 'Retorno em garantia'
 end);
$$;

create or replace function alpha_private.tracking_public_view(token_digest text,order_number text,code_digest text)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare target uuid;
begin
 target:=alpha_private.tracking_order(token_digest,order_number,code_digest);
 if target is null then return null; end if;
 return (select jsonb_build_object('number',o.number,'status',alpha_private.public_status(o.status),
  'equipment',concat_ws(' ',d.brand,d.model),'received_at',o.received_at,'due_on',o.due_on,
  'timeline',(select coalesce(jsonb_agg(jsonb_build_object('status',alpha_private.public_status(coalesce(e.after_value->>'status',case when e.event='quote_issued' then 'waiting_approval' when e.event='quote_decided' then (select q.state from alpha_private.quotes q where q.id::text=e.after_value->>'quote') end)),
    'date',e.occurred_at) order by e.id),'[]') from alpha_private.order_events e
    where e.order_id=target and e.event in ('received','status','pickup','quote_issued','quote_decided')
     and alpha_private.public_status(coalesce(e.after_value->>'status',case when e.event='quote_issued' then 'waiting_approval' when e.event='quote_decided' then (select q.state from alpha_private.quotes q where q.id::text=e.after_value->>'quote') end)) is not null),
  'quote',(select alpha_private.quote_projection(q.id) from alpha_private.quotes q
    where q.order_id=target and q.state in ('issued','approved','declined') order by q.version desc limit 1),
  'diagnostic',(select case when v.released then v.customer_summary end from alpha_private.diagnostics g
   join alpha_private.diagnostic_versions v on v.diagnostic_id=g.id where g.order_id=target order by v.version desc limit 1),
  'photos',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'caption',p.caption) order by p.added_at),'[]') from alpha_private.tracking_photos u join alpha_private.order_photos p on p.id=u.photo_id where u.order_id=target),
  'receipt',case when a.receipt_allowed then (select r.snapshot-'customer'-'receiver' from alpha_private.order_receipts r where r.order_id=target) end
 ) from alpha_private.service_orders o join alpha_private.devices d on d.id=o.device_id
 join alpha_private.order_tracking a on a.order_id=o.id where o.id=target);
end $$;

create function alpha_private.tracking_photo_options(target uuid,selected uuid[]) returns jsonb
language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('tracking.manage') then raise insufficient_privilege; end if;
 if selected is not null then
  if not exists(select 1 from alpha_private.order_tracking where order_id=target and revoked_at is null) then raise sqlstate 'PT409'; end if;
  if cardinality(selected)>30 or cardinality(selected)<>(select count(*) from alpha_private.order_photos p where p.order_id=target and p.id=any(selected))
  then raise invalid_parameter_value; end if;
  delete from alpha_private.tracking_photos where order_id=target;
  insert into alpha_private.tracking_photos(order_id,photo_id)
  select target,p.id from alpha_private.order_photos p where p.order_id=target and p.id=any(selected);
  insert into alpha_private.order_events(order_id,actor_id,event,after_value) values
   (target,auth.uid(),'tracking_photos',jsonb_build_object('label','Publicação de fotografias atualizada','photos',selected));
 end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'caption',p.caption,'shared',t.photo_id is not null)
  order by p.added_at,p.id) from alpha_private.order_photos p left join alpha_private.tracking_photos t
   on t.order_id=p.order_id and t.photo_id=p.id where p.order_id=target),'[]');
end $$;

create function alpha_private.tracking_public_photo(token_digest text,order_number text,code_digest text,photo uuid)
returns jsonb language sql stable security definer set search_path=''
as $$
 select jsonb_build_object('path',p.order_id::text||'/'||p.id::text,'mime',p.content_type)
 from alpha_private.tracking_photos a join alpha_private.order_photos p on p.id=a.photo_id and p.order_id=a.order_id
 where a.order_id=alpha_private.tracking_order(token_digest,order_number,code_digest) and p.id=photo;
$$;

create function alpha_private.update_public_status(status_code text,new_public_label text) returns void
language plpgsql security definer set search_path=''
as $$
declare prior text;
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 select public_label into prior from alpha_private.order_statuses where code=status_code for update;
 if not found then raise invalid_parameter_value; end if;
 update alpha_private.order_statuses set public_label=nullif(btrim(new_public_label),'') where code=status_code;
 insert into alpha_private.order_status_audit(actor,code,previous,current)
 values(auth.uid(),status_code,jsonb_build_object('public_label',prior),jsonb_build_object('public_label',nullif(btrim(new_public_label),'')));
end $$;

create function public.alpha_tracking_photo_options(target uuid,selected uuid[]) returns jsonb
language sql set search_path='' as $$ select alpha_private.tracking_photo_options($1,$2); $$;
create function public.alpha_tracking_public_photo(token_digest text,order_number text,code_digest text,photo uuid)
returns jsonb language sql stable set search_path='' as $$ select alpha_private.tracking_public_photo($1,$2,$3,$4); $$;
create function public.alpha_update_public_status(status_code text,new_public_label text) returns void
language sql set search_path='' as $$ select alpha_private.update_public_status($1,$2); $$;
revoke execute on function alpha_private.tracking_photo_options(uuid,uuid[]),public.alpha_tracking_photo_options(uuid,uuid[]),
 alpha_private.tracking_public_photo(text,text,text,uuid),public.alpha_tracking_public_photo(text,text,text,uuid),
 alpha_private.update_public_status(text,text),public.alpha_update_public_status(text,text) from public,anon,authenticated;
grant execute on function alpha_private.tracking_photo_options(uuid,uuid[]),public.alpha_tracking_photo_options(uuid,uuid[]),
 alpha_private.update_public_status(text,text),public.alpha_update_public_status(text,text) to authenticated;
grant execute on function alpha_private.tracking_public_photo(text,text,text,uuid),public.alpha_tracking_public_photo(text,text,text,uuid)
 to service_role;
commit;

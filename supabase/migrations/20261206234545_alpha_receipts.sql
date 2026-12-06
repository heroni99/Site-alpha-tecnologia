begin;
insert into alpha_private.permissions values ('orders.receipt','Emitir comprovante de recebimento');
insert into alpha_private.role_permissions values ('attendant','orders.receipt');

create table alpha_private.order_receipts (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null unique references alpha_private.service_orders,
 issued_at timestamptz not null default now(),
 issued_by uuid not null references alpha_private.staff,
 snapshot jsonb not null
);
alter table alpha_private.order_receipts enable row level security;
revoke all on alpha_private.order_receipts from public,anon,authenticated;

create function alpha_private.order_receipt(target uuid,issue_document boolean)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; found_document alpha_private.order_receipts%rowtype;
begin
 if issue_document then
  select * into o from alpha_private.service_orders where id=target for update;
 else
  select * into o from alpha_private.service_orders where id=target;
 end if;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 select * into found_document from alpha_private.order_receipts where order_id=target;
 if not found and issue_document then
  if not alpha_private.customer_permission('orders.receipt') then raise insufficient_privilege; end if;
  insert into alpha_private.order_receipts(order_id,issued_by,snapshot)
  select target,auth.uid(),jsonb_build_object(
   'number',o.number,'customer',c.display_name,'equipment',concat_ws(' ',d.brand,d.model),
   'received_at',o.received_at,'receiver',s.display_name,'issue',o.reported_issue,
   'accessories',o.accessories,'condition',o.condition_notes,
   'checklist',(select coalesce(jsonb_agg(jsonb_build_object('item',item,'result',coalesce(k.responses->>item,'untested'))
      order by position),'[]') from alpha_private.order_checklists k
      join alpha_private.checklist_templates t using(category,version)
      cross join lateral unnest(t.items) with ordinality as i(item,position)
      where k.order_id=target)
  )
  from alpha_private.customers c,alpha_private.devices d,alpha_private.staff s
  where c.id=o.customer_id and d.id=o.device_id and s.user_id=o.received_by
  returning * into found_document;
  insert into alpha_private.order_events(order_id,actor_id,event,after_value)
  values(target,auth.uid(),'receipt',jsonb_build_object('label','Comprovante emitido','document',found_document.id));
 end if;
 return jsonb_build_object('document',found_document.snapshot,'issued_at',found_document.issued_at,
 'can_issue',alpha_private.customer_permission('orders.receipt'));
end $$;

create function public.alpha_order_receipt(target uuid,issue_document boolean) returns jsonb
language sql set search_path='' as $$ select alpha_private.order_receipt($1,$2); $$;
revoke execute on function alpha_private.order_receipt(uuid,boolean),public.alpha_order_receipt(uuid,boolean) from public,anon,authenticated;
grant execute on function alpha_private.order_receipt(uuid,boolean),public.alpha_order_receipt(uuid,boolean) to authenticated;
commit;

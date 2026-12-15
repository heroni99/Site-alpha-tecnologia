begin;
-- Keep private identity outside the customer portal snapshot.
alter table alpha_private.order_receipts add column print_identity jsonb;
create or replace function alpha_private.order_receipt(target uuid,issue_document boolean)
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
  insert into alpha_private.order_receipts(order_id,issued_by,print_identity,snapshot)
  select target,auth.uid(),
   jsonb_build_object('phone',c.whatsapp,'cpf',c.profile->>'cpf','serial',d.serial),
   jsonb_build_object(
   'number',o.number,'customer',c.display_name,'equipment',concat_ws(' ',d.brand,d.model),
   'received_at',o.received_at,'receiver',s.display_name,'issue',o.reported_issue,
   'accessories',o.accessories,'condition',o.condition_notes
  )
  from alpha_private.customers c,alpha_private.devices d,alpha_private.staff s
  where c.id=o.customer_id and d.id=o.device_id and s.user_id=o.received_by
  returning * into found_document;
  insert into alpha_private.order_events(order_id,actor_id,event,after_value)
  values(target,auth.uid(),'receipt',jsonb_build_object('label','Comprovante emitido','document',found_document.id));
 end if;
 return jsonb_build_object('document',(found_document.snapshot-'checklist')||jsonb_build_object('checklist','[]'::jsonb),
 'identity',case when found_document.id is not null and alpha_private.customer_permission('customers.read')
   then coalesce(found_document.print_identity,(select jsonb_build_object('phone',c.whatsapp,'cpf',c.profile->>'cpf','serial',d.serial,'live',true)
    from alpha_private.customers c join alpha_private.devices d on d.id=o.device_id where c.id=o.customer_id)) end,'issued_at',found_document.issued_at,
 'can_issue',alpha_private.customer_permission('orders.receipt'));
end $$;

commit;

begin;
create function alpha_private.order_board(search_text text, filter_status text, filter_priority text, only_overdue boolean)
returns jsonb language sql stable security definer set search_path=''
as $$
 with visible as (
  select o.id,o.number,c.display_name as customer_name,concat_ws(' ',d.brand,d.model) as equipment,
   s.code as status,s.label as status_label,s.color,s.sort_order,o.priority,o.due_on,o.received_at,
   (o.due_on < (now() at time zone 'America/Sao_Paulo')::date
    and o.status not in ('delivered','cancelled','unrepairable','declined')) as overdue
  from alpha_private.service_orders o
  join alpha_private.customers c on c.id=o.customer_id
  join alpha_private.devices d on d.id=o.device_id
  join alpha_private.order_statuses s on s.code=o.status
  where alpha_private.can_read_order(o.technician_id)
   and (coalesce(filter_status,'')='' or o.status=filter_status)
   and (coalesce(filter_priority,'')='' or o.priority=filter_priority)
   and strpos(lower(concat_ws(' ',o.number,c.display_name,d.brand,d.model)),lower(left(coalesce(search_text,''),120)))>0
 ), page as (
  select * from visible where not coalesce(only_overdue,false) or overdue order by received_at desc,id limit 100
 )
 select jsonb_build_object(
  'rows',(select coalesce(jsonb_agg(to_jsonb(p) order by p.received_at desc,p.id),'[]') from page p),
  'statuses',(select coalesce(jsonb_agg(jsonb_build_object('code',code,'label',label) order by sort_order,label),'[]')
   from alpha_private.order_statuses)
 );
$$;
create function public.alpha_order_board(search_text text,filter_status text,filter_priority text,only_overdue boolean)
returns jsonb language sql stable set search_path='' as $$ select alpha_private.order_board($1,$2,$3,$4); $$;
revoke execute on function alpha_private.order_board(text,text,text,boolean),public.alpha_order_board(text,text,text,boolean)
 from public,anon,authenticated;
grant execute on function alpha_private.order_board(text,text,text,boolean),public.alpha_order_board(text,text,text,boolean)
 to authenticated;
commit;

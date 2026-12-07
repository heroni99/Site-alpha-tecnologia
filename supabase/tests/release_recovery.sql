begin;
insert into auth.users(id,email) values('95300000-0000-4000-8000-000000000001','restore@example.invalid');
insert into auth.sessions(id,user_id) values('95400000-0000-4000-8000-000000000001','95300000-0000-4000-8000-000000000001');
insert into alpha_private.staff(user_id,display_name,active,owner) values('95300000-0000-4000-8000-000000000001','Restauração descartável',true,true);
set local request.jwt.claims='{"sub":"95300000-0000-4000-8000-000000000001","session_id":"95400000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$declare c uuid;o uuid;d uuid;backup jsonb;begin
 c:=public.alpha_create_customer('Restauração fictícia','55180000009530');
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'phone','Teste','Restauração','','Falha fictícia','','','normal',null);
 select device_id into d from alpha_private.service_orders where id=o;
 select jsonb_build_object('customer',(select to_jsonb(x) from alpha_private.customers x where id=c),'device',(select to_jsonb(x) from alpha_private.devices x where id=d),'order',(select to_jsonb(x) from alpha_private.service_orders x where id=o),'events',(select jsonb_agg(to_jsonb(x)) from alpha_private.order_events x where order_id=o),'checklists',(select jsonb_agg(to_jsonb(x)) from alpha_private.order_checklists x where order_id=o)) into backup;
 delete from alpha_private.order_checklists where order_id=o;
 delete from alpha_private.order_events where order_id=o;
 delete from alpha_private.service_orders where id=o;
 delete from alpha_private.devices where id=d;
 delete from alpha_private.customers where id=c;
 insert into alpha_private.customers select * from jsonb_populate_record(null::alpha_private.customers,backup->'customer');
 insert into alpha_private.devices select * from jsonb_populate_record(null::alpha_private.devices,backup->'device');
 insert into alpha_private.service_orders select * from jsonb_populate_record(null::alpha_private.service_orders,backup->'order');
 -- Inserting an order recreates its default checklist; restore the saved version.
 delete from alpha_private.order_checklists where order_id=o;
 insert into alpha_private.order_checklists select * from jsonb_populate_recordset(null::alpha_private.order_checklists,coalesce(backup->'checklists','[]'));
 insert into alpha_private.order_events overriding system value select * from jsonb_populate_recordset(null::alpha_private.order_events,backup->'events');
 if (select to_jsonb(x) from alpha_private.service_orders x where id=o)<>backup->'order' or not exists(select 1 from public.alpha_find_orders('',o)) then raise exception 'Restauração inconsistente';end if;
 -- A failing command must leave no partial customer update.
 begin
  update alpha_private.customers set display_name='Alteração que deve falhar' where id=c;
  raise exception 'Falha simulada';
 exception when raise_exception then null;
 end;
 if (select display_name from alpha_private.customers where id=c)<>'Restauração fictícia' then raise exception 'Falha não desfez a transação';end if;
end $$;
rollback;

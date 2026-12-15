begin;
insert into auth.users(id,email) values('93000000-0000-4000-8000-000000000001','finance@example.invalid');
insert into auth.sessions(id,user_id) values('94000000-0000-4000-8000-000000000001','93000000-0000-4000-8000-000000000001');
insert into alpha_private.staff(user_id,display_name,active,owner) values('93000000-0000-4000-8000-000000000001','Financeiro fictício',true,true);
set local request.jwt.claims='{"sub":"93000000-0000-4000-8000-000000000001","session_id":"94000000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
declare c uuid; o uuid; n text; d date:=(now() at time zone 'America/Sao_Paulo')::date; t text:=repeat('a',64); k text:=repeat('b',64);
begin
 c:=public.alpha_create_customer('Cliente fictício de garantia','55180000009301');
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'phone','Teste','Android','','Falha fictícia','','','normal',null);
 select number into n from alpha_private.service_orders where id=o;
 if (public.alpha_order_operations(o)->>'warranty_months')::int is distinct from 3 then raise exception 'default'; end if;
 perform public.alpha_tracking_admin(o,'issue',t,k,1,true);
 update alpha_private.order_tracking set issued_at=now()-interval '120 days' where order_id=o;
 if alpha_private.tracking_order(t,null,null) is distinct from o then raise exception 'premature closure'; end if;
 perform public.alpha_order_term(o,0,6,'','');
 begin perform public.alpha_order_term(o,0,1,'',''); raise exception 'stale'; exception when sqlstate 'PT409' then null; end;
 update alpha_private.service_orders set status='testing' where id=o;
 perform public.alpha_order_term(o,1,6,'ready','');
 if alpha_private.warranty_end(o) is distinct from (d+interval '6 months')::date or public.alpha_tracking_public_view(t,null,null)->>'closes_at' is null then raise exception 'end date'; end if;
 if public.alpha_warranty_data()->'warranties'->0->>'customer' is null then raise exception 'missing customer';end if;
 update alpha_private.order_warranties set starts_on=d-92,ends_on=d where order_id=o;
 if alpha_private.tracking_order(null,n,k) is distinct from o then raise exception 'last day';end if;
 update alpha_private.order_warranties set ends_on=d-1 where order_id=o;
 if public.alpha_tracking_public_view(t,null,null) is not null or public.alpha_tracking_public_view(null,n,k) is not null
 or alpha_private.tracking_order(t,null,null) is not null then raise exception 'expired credential';end if;
 begin perform public.alpha_tracking_admin(o,'issue',t,k,365,true);raise exception 'renewed';exception when sqlstate 'PT409' then null;end;
 if has_function_privilege('anon','public.alpha_order_term(uuid,integer,integer,text,text)','execute') then raise exception 'anon'; end if;
end $$;
rollback;

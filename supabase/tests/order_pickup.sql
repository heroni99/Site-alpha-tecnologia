begin;
insert into auth.users(id,email) values
 ('61000000-0000-4000-8000-000000000001','reception@example.invalid'),
 ('61000000-0000-4000-8000-000000000002','technician@example.invalid');
insert into auth.sessions(id,user_id) values
 ('62000000-0000-4000-8000-000000000001','61000000-0000-4000-8000-000000000001'),
 ('62000000-0000-4000-8000-000000000002','61000000-0000-4000-8000-000000000002');
insert into alpha_private.staff(user_id,display_name,active) values
 ('61000000-0000-4000-8000-000000000001','Atendente de teste',true),
 ('61000000-0000-4000-8000-000000000002','Técnico de teste',true);
insert into alpha_private.staff_roles values
 ('61000000-0000-4000-8000-000000000001','attendant'),
 ('61000000-0000-4000-8000-000000000002','technician');
set local role authenticated;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000001","session_id":"62000000-0000-4000-8000-000000000001"}';
do $$
declare c uuid; o uuid;
begin
 c:=public.alpha_create_customer('Retirada fictícia','55180000000976');
 perform public.alpha_update_customer(c,0,'edit','Retirada fictícia','55180000000976',jsonb_build_object('authorized_pickup','Pessoa um'||chr(10)||'Pessoa dois'));
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 perform set_config('alpha.test_order',o::text,true);
end $$;
reset role;
update alpha_private.service_orders set status='ready' where id=current_setting('alpha.test_order')::uuid;
set local role authenticated;
do $$
declare o uuid:=current_setting('alpha.test_order')::uuid;
begin
 if jsonb_array_length(public.alpha_pickup_options(o)->'authorized')<>2 then raise exception 'Autorizados não foram reconhecidos'; end if;
 begin
  perform public.alpha_record_pickup(o,0,'authorized','Outra pessoa',true);
  raise exception 'Pessoa não autorizada aceita';
 exception when insufficient_privilege then null;
 end;
 begin
  perform public.alpha_record_pickup(o,0,'authorized','Pessoa dois',false);
  raise exception 'Identidade dispensada';
 exception when invalid_parameter_value then null;
 end;
 perform public.alpha_record_pickup(o,0,'authorized','Pessoa dois',true);
 if not exists(select 1 from public.alpha_find_orders('',o) where status='delivered') then raise exception 'Entrega não registrada'; end if;
end $$;
rollback;

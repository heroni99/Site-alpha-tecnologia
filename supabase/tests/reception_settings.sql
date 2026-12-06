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
reset role;
update alpha_private.staff set owner=true where user_id='61000000-0000-4000-8000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000001","session_id":"62000000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
declare c uuid; old_order uuid; new_order uuid; old_number text;
begin
 c:=public.alpha_create_customer('Numeração fictícia','55180000000356');
 old_order:=public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 select number into old_number from public.alpha_find_orders('',old_order);
 perform public.alpha_update_reception_numbering((public.alpha_reception_numbering()->>'revision')::integer,'TESTE',false,8);
 new_order:=public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 if not exists(select 1 from public.alpha_find_orders('',new_order) where number ~ '^TESTE-[0-9]{8,}$')
  or not exists(select 1 from public.alpha_find_orders('',old_order) where number=old_number) then
   raise exception 'Formato ou histórico incorreto';
 end if;
end $$;
rollback;

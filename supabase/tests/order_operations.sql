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
 c := public.alpha_create_customer('Teste de atribuição','55180000000684');
 o := public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 perform set_config('alpha.test_order',o::text,true);
 perform public.alpha_change_order(o,0,'assign','61000000-0000-4000-8000-000000000002','','');
 begin
  perform public.alpha_change_order(o,0,'status',null,'waiting_analysis','');
  raise exception 'Revisão antiga aceita';
 exception when sqlstate 'PT409' then null;
 end;
 begin
  perform public.alpha_change_order(o,1,'status',null,'delivered','');
  raise exception 'Salto de status aceito';
 exception when insufficient_privilege then null;
 end;
end $$;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000002","session_id":"62000000-0000-4000-8000-000000000002"}';
do $$
declare o uuid := current_setting('alpha.test_order')::uuid; info jsonb;
begin
 if not exists(select 1 from public.alpha_find_orders('',o)) then raise exception 'Técnico atribuído sem acesso'; end if;
 perform public.alpha_change_order(o,1,'status',null,'waiting_analysis','');
 perform public.alpha_change_order(o,2,'status',null,'diagnosing','');
 info := public.alpha_order_operations(o);
 if (info->>'revision')::integer<>3 or jsonb_array_length(info->'history')<>4 then
  raise exception 'Histórico incompleto';
 end if;
 begin
  perform public.alpha_change_order(o,3,'status',null,'unrepairable','');
  raise exception 'Motivo obrigatório ignorado';
 exception when invalid_parameter_value then null;
 end;
end $$;
rollback;

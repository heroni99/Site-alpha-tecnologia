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
 c := public.alpha_create_customer('Checklist fictício','55180000000845');
 o := public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 perform set_config('alpha.test_order',o::text,true);
 perform set_config('alpha.test_customer',c::text,true);
 perform public.alpha_save_order_checklist(o,0,'{"Tela":"untested","Carcaça":"fault"}');
 if public.alpha_order_checklist(o)->'responses'->>'Carcaça'<>'fault' then raise exception 'Resposta perdida'; end if;
 begin
  perform public.alpha_save_order_checklist(o,1,'{"Tela":"invalid"}');
  raise exception 'Resposta inválida aceita';
 exception when invalid_parameter_value then null;
 end;
 begin
  perform public.alpha_publish_checklist('notebook',1,array['Sem autorização']);
  raise exception 'Atendente criou versão';
 exception when insufficient_privilege then null;
 end;
end $$;
reset role;
update alpha_private.staff set owner=true where user_id='61000000-0000-4000-8000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000001","session_id":"62000000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
declare older uuid:=current_setting('alpha.test_order')::uuid; c uuid:=current_setting('alpha.test_customer')::uuid; newer uuid;
begin
 perform public.alpha_publish_checklist('notebook',1,array['Tela customizada']);
 newer := public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 if public.alpha_order_checklist(older)->>'version'<>'1'
    or public.alpha_order_checklist(newer)->>'version'<>'2'
    or public.alpha_order_checklist(newer)->'items'->>0<>'Tela customizada' then
  raise exception 'Versões não foram preservadas';
 end if;
end $$;
rollback;

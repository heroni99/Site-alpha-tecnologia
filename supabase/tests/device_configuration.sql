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
do $$ begin
 begin
  perform public.alpha_manage_device_configuration('category','teste','Teste','',null);
  raise exception 'Configuração disponível ao atendente';
 exception when insufficient_privilege then null;
 end;
end $$;
reset role;
update alpha_private.staff set owner=true where user_id='61000000-0000-4000-8000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000001","session_id":"62000000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
declare c uuid; o uuid; f uuid; request uuid:=gen_random_uuid();
begin
 perform public.alpha_manage_device_configuration('category','teste','Categoria de teste','',null);
 perform public.alpha_manage_device_configuration('field','teste','Voltagem','number',null);
 select (d->'fields'->0->>'id')::uuid into f from jsonb_array_elements(public.alpha_reception_fields()) d where d->>'code'='teste';
 c:=public.alpha_create_customer('Equipamento fictício','55180000000927');
 begin
  perform public.alpha_receive_order_configured(request,c,null,'teste','Teste','Modelo','','Sem partida','','','normal',null,jsonb_build_object(f::text,'abc'));
  raise exception 'Campo numérico aceitou texto';
 exception when invalid_parameter_value then null;
 end;
 o:=public.alpha_receive_order_configured(request,c,null,'teste','Teste','Modelo','','Sem partida','','','normal',null,jsonb_build_object(f::text,'110'));
 perform public.alpha_manage_device_configuration('toggle','teste','','',f);
 perform public.alpha_receive_order_configured(request,c,null,'teste','Teste','Modelo','','Sem partida','','','normal',null,'{}');
 if public.alpha_order_device_fields(o)->0->>'value'<>'110' then raise exception 'Campo histórico alterado'; end if;
 if jsonb_array_length(public.alpha_order_checklist(o)->'items')<>4 then raise exception 'Categoria sem checklist inicial'; end if;
end $$;
rollback;

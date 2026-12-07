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
declare c uuid; o uuid; first_document jsonb; version_now integer;
begin
 c:=public.alpha_create_customer('Documento fictício','55180000000865');
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 perform public.alpha_order_document_action(o,'issue','order',null,false);
 first_document:=public.alpha_documents_for_order(o)->'documents'->0;
 select (t->>'version')::integer into version_now from jsonb_array_elements(public.alpha_document_settings(null,0,'','','','')) t where t->>'kind'='order';
 perform public.alpha_document_settings('order',version_now,'Título novo','Alpha fictícia','','Modelo alternativo');
 perform public.alpha_order_document_action(o,'issue','order',null,false);
 if public.alpha_documents_for_order(o)->'documents'->0 is distinct from first_document then raise exception 'Emissão histórica foi alterada'; end if;
 perform public.alpha_tracking_admin(o,'issue',repeat('e',64),repeat('f',64),90,false);
 perform public.alpha_order_document_action(o,'share','',(first_document->>'id')::uuid,true);
end $$;
set local role service_role;
do $$ begin
 if jsonb_array_length(public.alpha_tracking_public_view(repeat('e',64),null,null)->'documents')<>1 then raise exception 'Documento não publicado'; end if;
end $$;
rollback;

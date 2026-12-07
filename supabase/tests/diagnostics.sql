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
 c:=public.alpha_create_customer('Diagnóstico fictício','55180000000912');
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 perform set_config('alpha.test_order',o::text,true);
 perform public.alpha_change_order(o,0,'assign','61000000-0000-4000-8000-000000000002','','');
 perform public.alpha_change_order(o,1,'status',null,'waiting_analysis','');
 perform public.alpha_change_order(o,2,'status',null,'diagnosing','');
 begin
  perform public.alpha_diagnostic_for_order(o);
  raise exception 'Atendente consultou diagnóstico interno sem permissão';
 exception when insufficient_privilege then null;
 end;
end $$;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000002","session_id":"62000000-0000-4000-8000-000000000002"}';
do $$
declare o uuid:=current_setting('alpha.test_order')::uuid;
begin
 if public.alpha_save_diagnostic(o,0,'{"identified":"Falha simulada"}','Avaliação concluída',false)<>1 then raise exception 'Versão incorreta'; end if;
 begin
  perform public.alpha_save_diagnostic(o,1,'{"identified":"Falha simulada"}','Avaliação concluída',true);
  raise exception 'Técnico publicou resumo sem permissão';
 exception when insufficient_privilege then null;
 end;
 if public.alpha_diagnostic_for_order(o)->'technical'->>'identified'<>'Falha simulada' then raise exception 'Registro não recuperado'; end if;
end $$;
rollback;

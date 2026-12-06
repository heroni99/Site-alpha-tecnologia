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
declare c uuid; prior jsonb; current_stats jsonb;
begin
 prior:=public.alpha_order_overview();
 c:=public.alpha_create_customer('Indicadores fictícios','55180000000843');
 perform public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',current_date-2);
 current_stats:=public.alpha_order_overview();
 if (current_stats->>'open')::integer<>(prior->>'open')::integer+1
    or (current_stats->>'late')::integer<>(prior->>'late')::integer+1 then raise exception 'Contagem operacional incorreta'; end if;
 begin
  perform public.alpha_status_settings('received','Sem autorização','red',8);
  raise exception 'Alteração de status por atendente permitida';
 exception when insufficient_privilege then null;
 end;
end $$;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000002","session_id":"62000000-0000-4000-8000-000000000002"}';
do $$
begin
 if (public.alpha_order_overview()->>'open')::integer<>0 then raise exception 'Dashboard exibiu OS não atribuída'; end if;
end $$;
rollback;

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
declare customer uuid; other_customer uuid; ticket uuid; device uuid; repeated uuid; second_ticket uuid;
begin
 customer := public.alpha_create_customer('Recebimento fictício Alpha 482','55180000000482');
 other_customer := public.alpha_create_customer('Outro fictício Alpha 482','55180000000483');
 ticket := public.alpha_receive_order('63000000-0000-4000-8000-000000000001',customer,null,'notebook','Marca de teste','Modelo fictício','','Não liga','','','normal',null);
 repeated := public.alpha_receive_order('63000000-0000-4000-8000-000000000001',customer,null,'notebook','Marca de teste','Modelo fictício','','Não liga','','','normal',null);
 if repeated is distinct from ticket then raise exception 'Recebimento repetido não foi idempotente'; end if;
 select (public.alpha_reception_options(customer)->'devices'->0->>'id')::uuid into device;
 if jsonb_array_length(public.alpha_reception_options(customer)->'devices') <> 1 then raise exception 'Equipamento duplicado'; end if;
 second_ticket := public.alpha_receive_order(gen_random_uuid(),customer,device,'','','','','Sem vídeo','','','high',null);
 if ticket=second_ticket then raise exception 'Retorno deveria abrir outra OS'; end if;
 if not exists(select 1 from public.alpha_find_orders('482',ticket) where number like 'ALPHA-%' and status='received') then
  raise exception 'Ordem não encontrada após recebimento';
 end if;
 begin
  perform public.alpha_receive_order(gen_random_uuid(),other_customer,device,'','','','','Sem vídeo','','','normal',null);
  raise exception 'Equipamento de outro cliente aceito';
 exception when foreign_key_violation then null;
 end;
end $$;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000002","session_id":"62000000-0000-4000-8000-000000000002"}';
do $$
begin
 if exists(select 1 from public.alpha_find_orders('482',null)) then raise exception 'Técnico consultou OS fora da atribuição'; end if;
 begin
  perform public.alpha_reception_options(null);
  raise exception 'Recebimento liberado para técnico';
 exception when insufficient_privilege then null;
 end;
end $$;
set local role anon;
do $$
begin
 perform public.alpha_find_orders('',null);
 raise exception 'Consulta anônima liberada';
exception when insufficient_privilege then null;
end $$;
rollback;

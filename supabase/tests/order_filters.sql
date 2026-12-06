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
declare c uuid; a uuid; b uuid; rows jsonb;
begin
 c:=public.alpha_create_customer('Filtros fictícios únicos','55180000000958');
 a:=public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','high',current_date-2);
 b:=public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','','','normal',null);
 rows:=public.alpha_order_board('Filtros fictícios únicos','received','high',true)->'rows';
 if jsonb_array_length(rows)<>1 or rows->0->>'id'<>a::text then raise exception 'Filtros combinados falharam'; end if;
 if jsonb_array_length(public.alpha_order_board('Filtros fictícios únicos','','',false)->'rows')<>2 then raise exception 'Busca excluiu uma OS visível'; end if;
end $$;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000002","session_id":"62000000-0000-4000-8000-000000000002"}';
do $$ begin
 if jsonb_array_length(public.alpha_order_board('Filtros fictícios únicos','','',false)->'rows')<>0 then
  raise exception 'Kanban exibiu OS não atribuída';
 end if;
end $$;
rollback;

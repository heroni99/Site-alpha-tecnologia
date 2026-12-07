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
declare c uuid; o uuid; q uuid; s text; formal uuid;
begin
 c:=public.alpha_create_customer('Estimativa fictícia','55180000000086');
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'phone','Teste','Android','','Tela avariada','','','normal',null);
 perform public.alpha_change_order(o,0,'status',null,'waiting_analysis','');
 perform public.alpha_change_order(o,1,'status',null,'diagnosing','');
 q:=public.alpha_quote_action(o,null,'draft','{}');
 select item->>'id' into s from jsonb_array_elements(public.alpha_quotes_for_order(o)->'services') item
  where item->>'label'='Troca de tela Android';
 perform public.alpha_quote_action(o,q,'add',jsonb_build_object('request',gen_random_uuid(),'service',s,'costs','{"part":20000}'::jsonb));
 perform public.alpha_quote_action(o,q,'estimate','{"terms":"Sujeita a confirmação de disponibilidade","valid_days":10}');
 if public.alpha_quotes_for_order(o)->'versions'->0->>'state'<>'estimate'
  or not exists(select 1 from public.alpha_find_orders('',o) where status='diagnosing') then raise exception 'Estimativa mudou aprovação da OS'; end if;
 begin
  perform public.alpha_quote_action(o,q,'approve','{}');
  raise exception 'Estimativa foi aprovada';
 exception when sqlstate 'PT409' then null;
 end;
 formal:=public.alpha_quote_action(o,q,'draft','{}');
 perform public.alpha_quote_action(o,formal,'issue','{"terms":"Pagamento na retirada","deadline":"3 dias","warranty":"Conforme termo"}');
 if public.alpha_quotes_for_order(o)->'versions'->0->>'state'<>'issued' then raise exception 'Não converteu para proposta formal'; end if;
end $$;
rollback;

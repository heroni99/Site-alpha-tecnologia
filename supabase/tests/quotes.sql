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
declare c uuid; o uuid; q uuid; q2 uuid; s text; rq uuid:=gen_random_uuid(); v jsonb;
begin
 c:=public.alpha_create_customer('Orçamento fictício','55180000000088');
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'phone','Teste','Android','','Tela avariada','','','normal',null);
 perform public.alpha_change_order(o,0,'status',null,'waiting_analysis','');
 perform public.alpha_change_order(o,1,'status',null,'diagnosing','');
 q:=public.alpha_quote_action(o,null,'draft','{}');
 select item->>'id' into s from jsonb_array_elements(public.alpha_quotes_for_order(o)->'services') item
  where item->>'label'='Troca de tela Android';
 begin
  perform public.alpha_quote_action(o,q,'add',jsonb_build_object('request',rq,'service',s,'override',50000,'override_reason','Mudança de preço'));
  raise exception 'Alteração manual sem permissão';
 exception when insufficient_privilege then null;
 end;
 perform public.alpha_quote_action(o,q,'add',jsonb_build_object('request',rq,'service',s,'quantity',1,'material',40000,'costs',jsonb_build_object('part',20000)));
 perform public.alpha_quote_action(o,q,'add',jsonb_build_object('request',rq,'service',s,'quantity',1,'material',40000,'costs',jsonb_build_object('part',20001)));
 perform public.alpha_quote_action(o,q,'issue','{"terms":"Pagamento na retirada","deadline":"3 dias","warranty":"Conforme termo","valid_days":10}');
 v:=public.alpha_quotes_for_order(o)->'versions'->0;
 if v->>'total'<>'70000' or jsonb_array_length(v->'items')<>1
  or (v->'items'->0) ? 'internal_inputs' then raise exception 'Imutabilidade ou projeção incorreta: %',v; end if;
 begin
  perform public.alpha_quote_action(o,q,'remove',jsonb_build_object('item',v->'items'->0->>'id'));
  raise exception 'Orçamento emitido alterado';
 exception when insufficient_privilege then null;
 end;
 perform public.alpha_quote_action(o,q,'approve','{}');
 q2:=public.alpha_quote_action(o,q,'draft','{}');
 if q=q2 or public.alpha_quotes_for_order(o)->'versions'->0->>'total'<>'70000' then raise exception 'Falha na reemissão'; end if;
 if not exists(select 1 from public.alpha_find_orders('',o) where status='approved') then raise exception 'OS sem aprovação'; end if;
end $$;
rollback;

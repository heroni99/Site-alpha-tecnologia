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
declare c uuid; o uuid; q uuid; s text; expected text;
begin
 c:=public.alpha_create_customer('Portal fictício','55180000000474');
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'phone','Teste','Android','','Tela avariada','','','normal',null);
 perform public.alpha_change_order(o,0,'status',null,'waiting_analysis','');
 perform public.alpha_change_order(o,1,'status',null,'diagnosing','');
 q:=public.alpha_quote_action(o,null,'draft','{}');
 select item->>'id' into s from jsonb_array_elements(public.alpha_quotes_for_order(o)->'services') item where item->>'label'='Troca de tela Android';
 perform public.alpha_quote_action(o,q,'add',jsonb_build_object('request',gen_random_uuid(),'service',s,'costs','{"part":20000}'::jsonb));
 perform public.alpha_quote_action(o,q,'add',jsonb_build_object('request',gen_random_uuid(),'service',s,'costs','{"part":20001}'::jsonb));
 perform public.alpha_quote_action(o,q,'issue','{"terms":"Pagamento na retirada","deadline":"3 dias","warranty":"Conforme termo"}');
 perform set_config('alpha.test_order',o::text,true);
 perform set_config('alpha.test_quote',q::text,true);
 select number into expected from public.alpha_find_orders('',o);
 perform set_config('alpha.test_number',expected,true);
 perform public.alpha_tracking_admin(o,'issue',repeat('a',64),repeat('b',64),90,false);
 begin
  perform public.alpha_tracking_public_view(repeat('a',64),null,null);
  raise exception 'RPC pública alcançável sem gateway';
 exception when insufficient_privilege then null;
 end;
end $$;
set local role service_role;
do $$
declare view jsonb; selected uuid; q uuid:=current_setting('alpha.test_quote')::uuid;
begin
 if public.alpha_tracking_public_view(repeat('c',64),null,null) is not null then raise exception 'Token inválido aceito'; end if;
 if public.alpha_tracking_public_view(null,'OUTRA-OS',repeat('b',64)) is not null then raise exception 'Código cruzado aceito'; end if;
 view:=public.alpha_tracking_public_view(null,current_setting('alpha.test_number'),repeat('b',64));
 if view is null or view->>'receipt' is not null or view->'quote'->>'total'<>'130003' then
  raise exception 'Projeção pública incorreta';
 end if;
 if view::text like '%internal_inputs%' or view::text like '%Portal fictício%' then raise exception 'Dados privados na projeção'; end if;
 selected:=(view->'quote'->'items'->0->>'id')::uuid;
 perform public.alpha_tracking_decide(repeat('a',64),null,null,q,'partial',array[selected]);
 view:=public.alpha_tracking_public_view(repeat('a',64),null,null);
 if view->'quote'->>'state'<>'approved' or jsonb_array_length(view->'quote'->'items')<>1 then raise exception 'Aprovação parcial falhou'; end if;
 begin
  perform public.alpha_tracking_decide(repeat('a',64),null,null,q,'decline','{}');
  raise exception 'Aceite duplicado';
 exception when sqlstate 'PT409' then null;
 end;
end $$;
set local role authenticated;
select public.alpha_tracking_admin(current_setting('alpha.test_order')::uuid,'revoke','','',90,false);
set local role service_role;
do $$ begin
 if public.alpha_tracking_public_view(repeat('a',64),null,null) is not null then raise exception 'Token revogado aceito'; end if;
end $$;
rollback;

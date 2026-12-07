begin;
insert into auth.users(id,email) values('95100000-0000-4000-8000-000000000001','release@example.invalid');
insert into auth.sessions(id,user_id) values('95200000-0000-4000-8000-000000000001','95100000-0000-4000-8000-000000000001');
insert into alpha_private.staff(user_id,display_name,active,owner) values('95100000-0000-4000-8000-000000000001','Homologação integrada fictícia',true,true);
set local request.jwt.claims='{"sub":"95100000-0000-4000-8000-000000000001","session_id":"95200000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$declare c uuid;o uuid;q uuid;s uuid;e uuid;cat uuid;inv uuid;acc uuid;cash uuid;revision integer;state text;total integer;w uuid;claim uuid;page jsonb;last_case jsonb;stage uuid;begin
 c:=public.alpha_create_customer('Fluxo integrado fictício','55180000009510');
 o:=public.alpha_receive_order(gen_random_uuid(),c,null,'phone','Fictícia','Modelo teste','','Tela avariada','','','normal',null);
 perform public.alpha_change_order(o,0,'status',null,'waiting_analysis','');
 perform public.alpha_change_order(o,1,'status',null,'diagnosing','');
 perform public.alpha_save_diagnostic(o,0,'{"identified":"Tela fictícia"}','Troca da tela de teste',true);
 q:=public.alpha_quote_action(o,null,'draft','{}');
 select id into s from alpha_private.service_catalog where label='Troca de tela Android';
 perform public.alpha_quote_action(o,q,'add',jsonb_build_object('request',gen_random_uuid(),'service',s,'quantity',1,'costs',jsonb_build_object('part',20001)));
 perform public.alpha_warranty_command('policy',jsonb_build_object('service_id',s,'days',90,'additional_days',0,'starts_at','delivery','terms','Condição fictícia da homologação'),gen_random_uuid());
 perform public.alpha_quote_action(o,q,'issue','{"terms":"Pagamento na retirada","deadline":"Prazo fictício","warranty":"Termo de teste","valid_days":10}');
 perform public.alpha_tracking_admin(o,'issue',repeat('9',64),repeat('8',64),90,false);
 perform public.alpha_tracking_decide(repeat('9',64),null,null,q,'approve','{}');
 foreach state in array array['repair','testing','ready'] loop
  select so.revision into revision from alpha_private.service_orders so where id=o;
  perform public.alpha_change_order(o,revision,'status',null,state,'Etapa fictícia da homologação');
 end loop;
 select id into e from alpha_private.business_entities limit 1;
 cat:=public.alpha_finance_command('category','{"name":"Receita integração descartável","kind":"revenue"}',gen_random_uuid());
 inv:=public.alpha_finance_command('bill_order',jsonb_build_object('order_id',o,'entity_id',e,'activity','service','category_id',cat,'description','Fatura integrada fictícia','issued_on','2026-12-07','due_on','2026-12-07','installments',1),gen_random_uuid());
 select id,amount into acc,total from alpha_private.finance_accounts where invoice_id=inv;
 cash:=public.alpha_finance_command('cash_open',jsonb_build_object('entity_id',e,'opening',0),gen_random_uuid());
 perform public.alpha_finance_command('settle',jsonb_build_object('id',acc,'amount',total,'discount',0,'fee',0,'method','cash','cash_id',cash,'paid_on','2026-12-07','reason','Pagamento fictício integrado'),gen_random_uuid());
 select so.revision into revision from alpha_private.service_orders so where id=o;
 perform public.alpha_record_pickup(o,revision,'customer','Fluxo integrado fictício',true);
 if not exists(select 1 from alpha_private.service_orders where id=o and status='delivered') or alpha_private.account_paid(acc)<>total then raise exception 'Entrega ou financeiro inconsistente';end if;
 select id into w from alpha_private.order_warranties where order_id=o;
 if w is null then raise exception 'Garantia de entrega ausente';end if;
 claim:=public.alpha_warranty_command('claim',jsonb_build_object('id',w,'justification','Retorno fictício para validar vínculo'),gen_random_uuid());
 if not exists(select 1 from alpha_private.warranty_claims where id=claim and eligible and return_order_id<>o) then raise exception 'Retorno incorreto';end if;
 if public.alpha_business_report('2026-12-01','2026-12-31',e)->>'received' is null then raise exception 'Indicadores ausentes';end if;
 -- More than one page at the same instant: the UUID cursor must not skip rows.
 select id into stage from alpha_private.crm_stages where active order by position limit 1;
 insert into alpha_private.crm_cases(name,phone,stage_id,created_by,source)
 select 'cursor-release-fixture-'||n,'',stage,auth.uid(),'Teste descartável' from generate_series(1,102)n;
 page:=public.alpha_crm_page(null,'cursor-release-fixture',null,null,null,false,false,null);
 if jsonb_array_length(page->'cases')<>100 then raise exception 'Primeira página incorreta';end if;
 last_case:=page->'cases'->99;
 page:=public.alpha_crm_page(null,'cursor-release-fixture',(last_case->>'created_at')::timestamptz,null,null,false,false,(last_case->>'id')::uuid);
 if jsonb_array_length(page->'cases')<>2 then raise exception 'Cursor perdeu registros simultâneos';end if;
end $$;
rollback;

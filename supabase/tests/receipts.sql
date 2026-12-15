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
declare c uuid; o uuid; before_receipt jsonb; first_receipt jsonb;
begin
 c := public.alpha_create_customer('Recibo fictício','55180000000986');
 o := public.alpha_receive_order(gen_random_uuid(),c,null,'notebook','Teste','Fictício','','Não liga','Carregador','','normal',null);
 before_receipt := public.alpha_order_receipt(o,false);
 if before_receipt->>'document' is not null then raise exception 'GET emitiu comprovante'; end if;
 first_receipt := public.alpha_order_receipt(o,true);
 if first_receipt->'document'->>'accessories'<>'Carregador' or first_receipt->>'issued_at' is null then
  raise exception 'Comprovante não foi emitido';
 end if;
 if first_receipt#>>'{identity,phone}' is null or (first_receipt->'document') ?| array['cpf','phone','serial'] or jsonb_array_length(first_receipt#>'{document,checklist}')<>0 then raise exception 'Dados da via incorretos';end if;
 perform public.alpha_save_order_checklist(o,0,'{"Tela":"fault"}');
 if public.alpha_order_receipt(o,true) is distinct from first_receipt then raise exception 'Comprovante histórico foi alterado'; end if;
end $$;
rollback;

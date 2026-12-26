-- Somente banco local descartável, com o contrato de intake histórico presente.
begin;
insert into auth.users(id,email) values('97100000-0000-4000-8000-000000000001','manual@example.invalid');
insert into auth.sessions(id,user_id) values('97100000-0000-4000-8000-000000000001','97100000-0000-4000-8000-000000000001');
insert into alpha_private.staff(user_id,display_name,active,owner) values('97100000-0000-4000-8000-000000000001','Equipe fictícia',true,true);
set local request.jwt.claims='{"sub":"97100000-0000-4000-8000-000000000001","session_id":"97100000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
declare c uuid; a uuid; p jsonb;
begin
 c:=public.alpha_create_customer('Cliente fictício manual','5518000000321');
 p:=jsonb_build_object('customer',c,'request_id',gen_random_uuid(),'device_category','notebook','device_brand','Teste','device_model','Exemplo',
  'issue','Teste','priority','normal','custom_values','{}'::jsonb,'time',null,'accessories','','condition_notes','','service',null,
  'lines',jsonb_build_array(jsonb_build_object('kind','Serviço','label','Serviço com valor manual','cents',31750,'qty',1,'minutes',90)));
 a:=(public.alpha_intake(p)->>'id')::uuid;
 assert (select details->>'total'='31750' from alpha_private.intake_plans where order_id=a),'valor manual preservado';
 assert not exists(select 1 from alpha_private.quotes where order_id=a),'não criar aprovação implícita';
 assert a=(public.alpha_intake(p)->>'id')::uuid,'reenvio idempotente';
end $$;
select 'PASS preço manual e idempotência sem orçamento implícito';
rollback;

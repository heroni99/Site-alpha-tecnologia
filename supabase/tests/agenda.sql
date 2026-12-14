begin;
insert into auth.users(id,email) values('95100000-0000-4000-8000-000000000001','release@example.invalid');
insert into auth.sessions(id,user_id) values('95200000-0000-4000-8000-000000000001','95100000-0000-4000-8000-000000000001');
insert into alpha_private.staff(user_id,display_name,active,owner) values('95100000-0000-4000-8000-000000000001','Homologação integrada fictícia',true,true);
set local request.jwt.claims='{"sub":"95100000-0000-4000-8000-000000000001","session_id":"95200000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
declare c uuid; s uuid; a uuid; p jsonb; r uuid:=gen_random_uuid();
begin
 c:=public.alpha_create_customer('Teste agenda','5518000000123');
 s:=(public.alpha_agenda('estimate','{"label":"Serviço exemplo","category":"notebook","days":3,"minutes":90,"cents":12900,"revision":0}')->>'id')::uuid;
 p:=jsonb_build_object('service',s,'estimate_revision',1,'customer',c,'request_id',r,'device_category','notebook','device_brand','Exemplo','device_model','Teste','issue','Teste','priority','normal','custom_values','{}'::jsonb,'time','15:00','accessories','','condition_notes','','device_serial','');
 a:=(public.alpha_agenda('receive',p)->>'id')::uuid;
 assert a=(public.alpha_agenda('receive',p)->>'id')::uuid;
 assert public.alpha_agenda('list',jsonb_build_object('target',a))#>>'{rows,0,time}'='15:00';
 assert public.alpha_agenda('options','{}') is not null;
 perform public.alpha_agenda('estimate',jsonb_build_object('service',s,'revision',1,'cents',18000,'days',4,'minutes',120));
 perform public.alpha_agenda('edit',jsonb_build_object('service',s,'target',a,'revision',1,'due_on','2027-01-04'));
 assert public.alpha_agenda('list','{"start":"2027-01-03"}')#>>'{rows,0,cents}'='12900';
 begin
  perform public.alpha_agenda('edit',jsonb_build_object('target',a,'revision',1));
  raise exception 'stale update';
 exception when sqlstate 'PT409' then null;end;
 insert into auth.users(id,email) values('95100000-0000-4000-8000-000000000002','tech@example.invalid');
 insert into auth.sessions(id,user_id) values('95200000-0000-4000-8000-000000000002','95100000-0000-4000-8000-000000000002');
 insert into alpha_private.staff(user_id,display_name,active,owner) values('95100000-0000-4000-8000-000000000002','Técnico fictício',true,false);
 insert into alpha_private.staff_roles values('95100000-0000-4000-8000-000000000002','technician');
 perform set_config('request.jwt.claims','{"sub":"95100000-0000-4000-8000-000000000002","session_id":"95200000-0000-4000-8000-000000000002","aal":"aal1"}',true);
 assert public.alpha_agenda('list',jsonb_build_object('target',a))->'rows'='[]'::jsonb;
 begin
  perform public.alpha_agenda('edit',jsonb_build_object('target',a,'revision',2));
  raise exception 'unauthorized edit';
 exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claims','{"sub":"95100000-0000-4000-8000-000000000001","session_id":"95200000-0000-4000-8000-000000000001","aal":"aal2"}',true);
 perform public.alpha_agenda('edit',jsonb_build_object('target',a,'revision',2,'service',s,'technician','95100000-0000-4000-8000-000000000002','due_on','2027-01-04'));
 perform set_config('request.jwt.claims','{"sub":"95100000-0000-4000-8000-000000000002","session_id":"95200000-0000-4000-8000-000000000002","aal":"aal1"}',true);
 assert jsonb_array_length(public.alpha_agenda('list',jsonb_build_object('target',a))->'rows')=1;
 assert not has_function_privilege('anon','public.alpha_agenda(text,jsonb)','execute');
end $$;
select 'PASS agenda';
rollback;

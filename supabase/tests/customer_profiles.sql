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
declare c uuid; p jsonb;
begin
 c:=public.alpha_create_customer('Perfil fictício','55180000000693');
 perform set_config('alpha.test_customer',c::text,true);
 perform public.alpha_update_customer(c,0,'edit','Perfil atualizado','(18) 00000-0693','{"type":"company","company":"Oficina fictícia"}');
 p:=public.alpha_customer_profile(c);
 if p->'fields'->>'company'<>'Oficina fictícia' or (p->>'revision')::integer<>1 then raise exception 'Perfil não atualizado'; end if;
 begin
  perform public.alpha_update_customer(c,1,'archive','','','{}');
  raise exception 'Arquivamento disponível ao atendente';
 exception when insufficient_privilege then null;
 end;
end $$;
reset role;
update alpha_private.staff set owner=true where user_id='61000000-0000-4000-8000-000000000001';
set local role authenticated;
set local request.jwt.claims='{"sub":"61000000-0000-4000-8000-000000000001","session_id":"62000000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
declare c uuid:=current_setting('alpha.test_customer')::uuid;
begin
 perform public.alpha_update_customer(c,1,'archive','','','{}');
 if not (public.alpha_customer_profile(c)->>'archived')::boolean then raise exception 'Registro não arquivado'; end if;
 if exists(select 1 from public.alpha_find_customers('Perfil atualizado') where id=c) then raise exception 'Registro arquivado listado'; end if;
end $$;
rollback;

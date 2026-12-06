begin;
insert into auth.users(id,email) values ('40000000-0000-4000-8000-000000000001','customer-fixture@example.invalid');
insert into auth.sessions(id,user_id) values ('50000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001');
insert into alpha_private.staff(user_id,display_name,active) values ('40000000-0000-4000-8000-000000000001','Atendente de teste',true);
insert into alpha_private.staff_roles values ('40000000-0000-4000-8000-000000000001','attendant');
set local role authenticated;
set local request.jwt.claims = '{"sub":"40000000-0000-4000-8000-000000000001","session_id":"50000000-0000-4000-8000-000000000001"}';
do $$
declare created uuid;
begin
  created := public.alpha_create_customer('Cliente fictício 74812','(18) 99998-1111');
  if not exists(select 1 from public.alpha_find_customers('74812') where id=created and whatsapp='5518999981111') then
    raise exception 'Cadastro ou pesquisa falhou';
  end if;
  begin
    perform public.alpha_create_customer('cliente fictício 74812','+55 18 99998-1111');
    raise exception 'Duplicidade aceita';
  exception when unique_violation then null;
  end;
  begin
    perform 1 from alpha_private.customers;
    raise exception 'Tabela privada acessível';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
insert into alpha_private.staff_permissions values ('40000000-0000-4000-8000-000000000001','customers.read',false);
set local role authenticated;
do $$
begin
  perform public.alpha_find_customers('');
  raise exception 'Bloqueio individual ignorado';
exception when insufficient_privilege then null;
end $$;
set local role anon;
do $$
begin
  perform public.alpha_find_customers('');
  raise exception 'Consulta anônima autorizada';
exception when insufficient_privilege then null;
end $$;
rollback;

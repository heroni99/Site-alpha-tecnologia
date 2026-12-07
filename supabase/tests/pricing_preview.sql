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
reset role;
update alpha_private.staff set owner=true where user_id='61000000-0000-4000-8000-000000000001';
set local role authenticated;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000001","session_id":"62000000-0000-4000-8000-000000000001","aal":"aal2"}';
do $$
declare a uuid; b uuid; sim jsonb; t jsonb;
begin
 sim:=public.alpha_preview_price_rule('cost_labor','{}','{"base":["part","shipping"]}','{"part":10000,"shipping":500,"labor":3000}');
 if sim->>'amount'<>'13500' then raise exception 'Prévia incorreta: %',sim; end if;
 a:=public.alpha_publish_price_rule(null,0,'Prévia teste A','fixed','{}','{"base":[],"amount":10000}',1,0,1000,true,now());
 b:=public.alpha_publish_price_rule(null,0,'Prévia teste B','fixed','{}','{"base":[],"amount":20000}',2,1001,2000,false,now());
 t:=jsonb_build_object(a::text,1,b::text,0);
 begin
  perform public.alpha_apply_price_method_batch(t,'multiplier','{"base":["part"],"rate":20000}',now());
  raise exception 'Lote desatualizado aceito';
 exception when sqlstate 'PT409' then null;
 end;
 if public.alpha_apply_price_method_batch(jsonb_build_object(a::text,1,b::text,1),'multiplier','{"base":["part"],"rate":20000}',now())<>2 then
   raise exception 'Lote incorreto';
 end if;
 if exists(select 1 from jsonb_array_elements(public.alpha_price_settings()->'rules') r where r->>'rule_id'=b::text
  and (r->>'version')::integer=2 and ((r->>'priority')::integer<>2 or (r->>'active')::boolean)) then
   raise exception 'Parâmetros específicos do lote alterados';
 end if;
end $$;
rollback;

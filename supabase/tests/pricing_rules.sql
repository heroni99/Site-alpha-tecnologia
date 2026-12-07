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
declare settings jsonb; service_id text; context jsonb; selected uuid; price jsonb; conflict uuid;
begin
 settings:=public.alpha_price_settings();
 select s->>'id' into service_id from jsonb_array_elements(settings->'services') s where s->>'label'='Troca de tela Android';
 context:=jsonb_build_object('service',service_id);
 price:=public.alpha_resolve_price(context,'{"part":20000,"labor":6000,"shipping":1000}');
 if price->>'amount'<>'70000' then raise exception 'Limite R$ 200 incorreto: %',price; end if;
 price:=public.alpha_resolve_price(context,'{"part":20001,"labor":6000,"shipping":1000}');
 if price->>'amount'<>'60003' then raise exception 'Limite R$ 200,01 incorreto: %',price; end if;
 selected:=public.alpha_publish_price_rule(null,0,'Regra de homologação','margin',context,'{"base":["part","shipping"],"rate":2500}',200,null,null,true,now());
 price:=public.alpha_resolve_price(context,'{"part":12000,"shipping":3000}');
 if price->>'amount'<>'20000' or price->>'version'<>'1' then raise exception 'Margem de venda incorreta: %',price; end if;
 perform public.alpha_publish_price_rule(selected,1,'Regra de homologação','multiplier_labor',context,'{"base":["part"],"rate":20000}',200,null,null,true,now());
 price:=public.alpha_resolve_price(context,'{"part":12000,"labor":4000,"shipping":3000}');
 if price->>'amount'<>'28000' or price->>'version'<>'2' then raise exception 'Troca de método incorreta: %',price; end if;
 conflict:=public.alpha_publish_price_rule(null,0,'Conflito de homologação','fixed',context,'{"base":[],"amount":9000}',200,null,null,true,now());
 if public.alpha_resolve_price(context,'{"part":12000}')->>'reason'<>'conflict' then raise exception 'Empate não detectado'; end if;
 perform public.alpha_publish_price_rule(conflict,1,'Conflito de homologação','fixed',context,'{"base":[],"amount":9000}',200,null,null,false,now());
 if public.alpha_resolve_price(context,'{"part":12000}')->>'reason'<>'matched' then raise exception 'Desativação não efetiva'; end if;
end $$;
set local request.jwt.claims = '{"sub":"61000000-0000-4000-8000-000000000002","session_id":"62000000-0000-4000-8000-000000000002"}';
do $$ begin
 begin
  perform public.alpha_price_settings();
  raise exception 'Técnico obteve regras reservadas';
 exception when insufficient_privilege then null;
 end;
end $$;
rollback;

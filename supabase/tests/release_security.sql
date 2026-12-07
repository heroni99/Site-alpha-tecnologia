begin;
do $$begin
 if exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='alpha_private' and c.relkind='r' and not c.relrowsecurity) then raise exception 'Tabela sem RLS';end if;
 if exists(select 1 from information_schema.role_table_grants where table_schema='alpha_private' and grantee in ('anon','authenticated','PUBLIC')) then raise exception 'Acesso direto às tabelas';end if;
 if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and proname like 'alpha_%' and (prosecdef or has_function_privilege('anon',p.oid,'EXECUTE') or not coalesce(proconfig @> array['search_path=""'],false))) then raise exception 'RPC exposto indevidamente';end if;
 if exists(select 1 from storage.buckets where id='alpha-order-evidence' and public) then raise exception 'Bucket público';end if;
 if (select count(*) from alpha_private.price_proposals where reference->>'source_version'='V4' and status='pending')<>140 then raise exception 'V4 alterada';end if;
end $$;
set local role anon;
do $$begin
 begin perform public.alpha_health_check();raise exception 'Gateway anônimo';exception when insufficient_privilege then null;end;
 begin perform public.alpha_release_readiness();raise exception 'Prontidão anônima';exception when insufficient_privilege then null;end;
end $$;
set local role authenticated;
do $$begin
 begin perform public.alpha_release_readiness();raise exception 'Prontidão sem proprietário';exception when insufficient_privilege then null;end;
 begin perform public.alpha_health_check();raise exception 'Gateway por funcionário';exception when insufficient_privilege then null;end;
end $$;
rollback;

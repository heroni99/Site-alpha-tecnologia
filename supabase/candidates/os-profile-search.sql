-- Somente para revisão. Fora das migrations.
begin;
create function public.alpha_intake_profile(payload jsonb) returns jsonb
language plpgsql security invoker set search_path='' as $$
declare result jsonb; current_profile jsonb; target uuid; fields jsonb:=payload->'profile';
begin
 if payload->>'customer' is not null or jsonb_typeof(fields) is distinct from 'object'
  or fields - array['type','cpf','cnpj','email','address','city','cep','company','notes'] <> '{}'::jsonb
 then raise invalid_parameter_value; end if;
 result:=public.alpha_intake(payload-'profile');
 target:=(result->>'customer')::uuid;
 current_profile:=public.alpha_customer_profile(target);
 -- Em reenvios o perfil já editado prevalece.
 if (current_profile->>'revision')::int=0 and current_profile->'fields'='{}'::jsonb then
  perform public.alpha_update_customer(target,0,'edit',current_profile->>'name',current_profile->>'whatsapp', (current_profile->'fields')||fields);
 end if;
 return result;
end $$;
create function alpha_private.search_serial(term text) returns table(id uuid,number text)
language sql stable security definer set search_path='' as $$
 select o.id,o.number::text from alpha_private.service_orders o join alpha_private.devices d on d.id=o.device_id
 where length(trim(term)) between 2 and 120 and strpos(lower(d.serial),lower(trim(term)))>0
 and alpha_private.can_read_order(o.technician_id) and alpha_private.customer_permission('customers.read')
 order by o.received_at desc,o.id limit 6
$$;
create function public.alpha_search_serial(term text) returns table(id uuid,number text)
language sql stable security invoker set search_path='' as $$ select * from alpha_private.search_serial($1) $$;
revoke all on function public.alpha_intake_profile(jsonb),public.alpha_search_serial(text),alpha_private.search_serial(text) from public,anon;
grant execute on function public.alpha_intake_profile(jsonb),public.alpha_search_serial(text),alpha_private.search_serial(text) to authenticated;
commit;
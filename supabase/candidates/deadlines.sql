-- Candidata. Somente ordens abertas acessíveis ao solicitante.
begin;
create function alpha_private.deadline_counts() returns jsonb
language sql stable security definer set search_path='' as $$
 with local_day as (select (now() at time zone 'America/Sao_Paulo')::date as today)
 select jsonb_build_object(
 'due_today',count(*) filter(where o.due_on=d.today),
 'late',count(*) filter(where o.due_on<d.today),
 'waiting_approval',count(*) filter(where o.status='waiting_approval'),
 'waiting_parts',count(*) filter(where o.status='waiting_parts'),
 'ready',count(*) filter(where o.status='ready'))
 from alpha_private.service_orders o cross join local_day d
 where o.status not in ('delivered','cancelled','declined','unrepairable')
 and alpha_private.can_read_order(o.technician_id)
$$;
create function public.alpha_deadline_counts() returns jsonb language sql stable security invoker set search_path=''
as $$select alpha_private.deadline_counts()$$;
revoke all on function alpha_private.deadline_counts(),public.alpha_deadline_counts() from public,anon;
grant execute on function alpha_private.deadline_counts(),public.alpha_deadline_counts() to authenticated;
commit;

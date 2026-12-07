begin;
alter table alpha_private.quotes drop constraint quotes_state_check;
alter table alpha_private.quotes add constraint quotes_state_check
 check(state in ('draft','estimate','issued','approved','declined','superseded'));

alter function alpha_private.quote_action(uuid,uuid,text,jsonb) rename to quote_action_core;
revoke execute on function alpha_private.quote_action_core(uuid,uuid,text,jsonb) from authenticated;

create function alpha_private.quote_action(target uuid,selected uuid,action text,details jsonb)
returns uuid language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; q alpha_private.quotes%rowtype;
begin
 if action is distinct from 'estimate' then return alpha_private.quote_action_core(target,selected,action,details); end if;
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('quotes.read') or not alpha_private.customer_permission('quotes.issue')
  or o.status not in ('diagnosing','waiting_approval','declined','approved') then raise insufficient_privilege; end if;
 select * into q from alpha_private.quotes where id=selected and order_id=target and state='draft';
 if not found then raise sqlstate 'PT409'; end if;
 if not exists(select 1 from alpha_private.quote_items where quote_id=q.id)
  or length(btrim(coalesce(details->>'terms',''))) not between 2 and 2000 then raise invalid_parameter_value; end if;
 update alpha_private.quotes set state='estimate',issued_at=now(),terms=btrim(details->>'terms'),
  deadline=btrim(coalesce(details->>'deadline','')),warranty=btrim(coalesce(details->>'warranty','')),
  valid_until=(now() at time zone 'America/Sao_Paulo')::date+alpha_private.pricing_integer(details,'valid_days',10,365)
 where id=q.id;
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(target,auth.uid(),'quote_estimate',jsonb_build_object('label','Estimativa emitida','version',q.version,'quote',q.id));
 return q.id;
end $$;
revoke execute on function alpha_private.quote_action(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function alpha_private.quote_action(uuid,uuid,text,jsonb) to authenticated;
create or replace function public.alpha_quote_action(target uuid,selected uuid,action text,details jsonb) returns uuid
language sql set search_path='' as $$ select alpha_private.quote_action($1,$2,$3,$4); $$;

create or replace function alpha_private.tracking_public_view(token_digest text,order_number text,code_digest text)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare target uuid;
begin
 target:=alpha_private.tracking_order(token_digest,order_number,code_digest);
 if target is null then return null; end if;
 return (select jsonb_build_object('number',o.number,'status',alpha_private.public_status(o.status),
  'equipment',concat_ws(' ',d.brand,d.model),'received_at',o.received_at,'due_on',o.due_on,
  'timeline',(select coalesce(jsonb_agg(jsonb_build_object('status',alpha_private.public_status(coalesce(e.after_value->>'status',case when e.event='quote_issued' then 'waiting_approval' when e.event='quote_decided' then (select q.state from alpha_private.quotes q where q.id::text=e.after_value->>'quote') end)),
    'date',e.occurred_at) order by e.id),'[]') from alpha_private.order_events e
    where e.order_id=target and e.event in ('received','status','pickup','quote_issued','quote_decided')
     and alpha_private.public_status(coalesce(e.after_value->>'status',case when e.event='quote_issued' then 'waiting_approval' when e.event='quote_decided' then (select q.state from alpha_private.quotes q where q.id::text=e.after_value->>'quote') end)) is not null),
  'quote',(select alpha_private.quote_projection(q.id) from alpha_private.quotes q
    where q.order_id=target and q.state in ('issued','approved','declined','estimate') order by (q.state='issued') desc,q.version desc limit 1),
  'diagnostic',(select case when v.released then v.customer_summary end from alpha_private.diagnostics g
   join alpha_private.diagnostic_versions v on v.diagnostic_id=g.id where g.order_id=target order by v.version desc limit 1),
  'documents',(select coalesce(jsonb_agg(u.snapshot order by u.issued_at),'[]') from alpha_private.order_documents u where u.order_id=target and u.shared),
  'photos',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'caption',p.caption) order by p.added_at),'[]') from alpha_private.tracking_photos u join alpha_private.order_photos p on p.id=u.photo_id where u.order_id=target),
  'receipt',case when a.receipt_allowed then (select r.snapshot-'customer'-'receiver' from alpha_private.order_receipts r where r.order_id=target) end
 ) from alpha_private.service_orders o join alpha_private.devices d on d.id=o.device_id
 join alpha_private.order_tracking a on a.order_id=o.id where o.id=target);
end $$;

commit;

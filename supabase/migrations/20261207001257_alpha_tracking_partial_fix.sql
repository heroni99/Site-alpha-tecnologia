begin;
create or replace function alpha_private.tracking_decide(token_digest text,order_number text,code_digest text,
 quote_id uuid,decision text,selected_items uuid[]) returns void language plpgsql security definer set search_path=''
as $$
declare target uuid; q alpha_private.quotes%rowtype; o alpha_private.service_orders%rowtype; decision_state text; new_quote uuid;
 selection_size integer; selected_total bigint; next_version integer;
begin
 target:=alpha_private.tracking_order(token_digest,order_number,code_digest);
 if target is null then raise insufficient_privilege; end if;
 select * into o from alpha_private.service_orders where id=target for update;
 if target is distinct from alpha_private.tracking_order(token_digest,order_number,code_digest) then raise insufficient_privilege; end if;
 select * into q from alpha_private.quotes where id=quote_id and order_id=target;
 if not found or q.state<>'issued' or o.status<>'waiting_approval'
   or q.valid_until<(now() at time zone 'America/Sao_Paulo')::date then raise sqlstate 'PT409'; end if;
 if decision not in ('approve','decline','partial') or decision is null then raise invalid_parameter_value; end if;
 decision_state:=case when decision='decline' then 'declined' else 'approved' end;
 if decision='partial' then
  select count(*),sum(unit_total::bigint*quantity) into selection_size,selected_total
   from alpha_private.quote_items i where i.quote_id=q.id and id=any(selected_items);
  if selection_size=0 or selection_size is distinct from cardinality(selected_items)
   or selection_size >= (select count(*) from alpha_private.quote_items i where i.quote_id=q.id) then raise invalid_parameter_value; end if;
  select max(version)+1 into next_version from alpha_private.quotes where order_id=target;
  update alpha_private.quotes set state='superseded' where id=q.id;
  insert into alpha_private.quotes(order_id,version,state,terms,warranty,deadline,valid_until,
   issued_at,decision_at,decision_channel,authored_by,analysis_credit)
  values(target,next_version,'approved',q.terms,q.warranty,q.deadline,q.valid_until,now(),now(),'portal_partial',
   q.authored_by,least(q.analysis_credit,selected_total)) returning id into new_quote;
  insert into alpha_private.quote_items(quote_id,request_id,service_id,description,quantity,unit_total,unit_material,rule_id,rule_version,internal_inputs)
  select new_quote,gen_random_uuid(),service_id,description,quantity,unit_total,unit_material,rule_id,rule_version,internal_inputs
  from alpha_private.quote_items i where i.quote_id=q.id and id=any(selected_items);
 else
  new_quote:=q.id;
  next_version:=q.version;
  update alpha_private.quotes set state=decision_state,decision_at=now(),decision_channel='portal' where id=q.id;
 end if;
 update alpha_private.service_orders set status=decision_state,revision=revision+1 where id=target;
 insert into alpha_private.order_events(order_id,actor_id,event,after_value)
 values(target,null,'quote_decided',jsonb_build_object('status',decision_state,'label',
  case decision when 'partial' then 'Seleção de serviços aprovada pelo cliente' when 'approve' then 'Orçamento aprovado pelo cliente' else 'Orçamento recusado pelo cliente' end,
  'version',next_version,'quote',new_quote));
end $$;
commit;

begin;
create table alpha_private.quote_warranty_policies(
 quote_id uuid references alpha_private.quotes,service_id uuid references alpha_private.service_catalog,
 policy_id uuid references alpha_private.warranty_policy_versions,primary key(quote_id,service_id)
);
alter table alpha_private.quote_warranty_policies enable row level security;
revoke all on alpha_private.quote_warranty_policies from public,anon,authenticated;
create function alpha_private.freeze_quote_warranty() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.state in ('issued','approved') then
  insert into alpha_private.quote_warranty_policies(quote_id,service_id,policy_id)
  select new.id,qi.service_id,(select id from alpha_private.warranty_policy_versions where service_id=qi.service_id order by version desc limit 1)
  from alpha_private.quote_items qi where qi.quote_id=new.id and qi.service_id is not null group by qi.service_id on conflict do nothing;
 end if;return new;
end $$;
create trigger alpha_freeze_quote_warranty after update of state on alpha_private.quotes for each row execute function alpha_private.freeze_quote_warranty();
create or replace function alpha_private.issue_warranties() returns trigger language plpgsql security definer set search_path='' as $$
declare ticket uuid;occasion text;q alpha_private.quotes;s record;policy alpha_private.warranty_policy_versions;
begin
 if tg_table_name='order_pickups' then ticket:=new.order_id;occasion:='delivery';
 else if new.status<>'ready' or old.status='ready' then return new;end if;ticket:=new.id;occasion:='completion';end if;
 select * into q from alpha_private.quotes where order_id=ticket and state='approved' order by version desc limit 1;
 if q.id is null then return new;end if;
 for s in select distinct qi.service_id,qwp.policy_id from alpha_private.quote_items qi left join alpha_private.quote_warranty_policies qwp on qwp.quote_id=q.id and qwp.service_id=qi.service_id where qi.quote_id=q.id and qi.service_id is not null loop
  select * into policy from alpha_private.warranty_policy_versions where id=s.policy_id;
  if (policy.id is null and occasion='delivery') or policy.starts_at=occasion then
   insert into alpha_private.order_warranties(order_id,service_id,quote_id,policy_id,starts_on,ends_on,terms)
   values(ticket,s.service_id,q.id,policy.id,(now() at time zone 'America/Sao_Paulo')::date,
    (now() at time zone 'America/Sao_Paulo')::date+policy.days+policy.additional_days,coalesce(policy.terms,'Prazo pendente de configuração administrativa; revisar condições do orçamento.')) on conflict do nothing;
  end if;
 end loop;return new;
end $$;
insert into alpha_private.order_transitions values('warranty_return','diagnosing','orders.progress',false),('warranty_return','cancelled','orders.cancel',true);
revoke all on function alpha_private.freeze_quote_warranty() from public,anon,authenticated;
commit;

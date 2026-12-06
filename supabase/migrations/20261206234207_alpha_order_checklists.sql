begin;
insert into alpha_private.permissions values ('orders.checklist','Preencher checklist de OS');
insert into alpha_private.role_permissions values ('attendant','orders.checklist'),('technician','orders.checklist');

create table alpha_private.checklist_templates (
 category text not null references alpha_private.device_categories,
 version integer not null check(version>0),
 items text[] not null,
 created_at timestamptz not null default now(),
 created_by uuid references alpha_private.staff,
 primary key(category,version)
);
insert into alpha_private.checklist_templates(category,version,items)
select code,1,case
 when code in ('notebook','pc','gamer','macbook') then array['Processador','Memória RAM','Armazenamento','Número de série','Carcaça','Tela','Dobradiças','Teclado','Touchpad','Bateria','Carregador','Conectores','Liga','Acessórios']
 when code='console' then array['Número de série','Estado físico','Lacres','Conectores','HDMI','Superaquecimento','Armazenamento','Liga','Acessórios']
 when code='controller' then array['Revisão da placa','Analógicos','Drift','Botões','Gatilhos','Conectividade','Bateria','Carregamento','Estado físico','Tipo de analógico']
 when code in ('phone','tablet') then array['IMEI ou número de série','Tela','Bateria','Câmeras','Biometria','Carcaça','Conectores','Carregamento','Estado físico']
 else array['Estado físico','Liga','Conectores','Acessórios'] end
from alpha_private.device_categories;

create table alpha_private.order_checklists (
 order_id uuid primary key references alpha_private.service_orders,
 category text not null,
 version integer not null,
 responses jsonb not null default '{}',
 foreign key(category,version) references alpha_private.checklist_templates(category,version)
);
alter table alpha_private.checklist_templates enable row level security;
alter table alpha_private.order_checklists enable row level security;
revoke all on alpha_private.checklist_templates,alpha_private.order_checklists from public,anon,authenticated;

create function alpha_private.attach_checklist() returns trigger language plpgsql set search_path=''
as $$
begin
 insert into alpha_private.order_checklists(order_id,category,version)
 select new.id,t.category,t.version from alpha_private.devices d
 join alpha_private.checklist_templates t using(category)
 where d.id=new.device_id order by t.version desc limit 1;
 return new;
end $$;
revoke execute on function alpha_private.attach_checklist() from public,anon,authenticated;
create trigger alpha_order_snapshot_checklist after insert on alpha_private.service_orders
for each row execute function alpha_private.attach_checklist();

insert into alpha_private.order_checklists(order_id,category,version)
select o.id,d.category,1 from alpha_private.service_orders o join alpha_private.devices d on d.id=o.device_id;

create function alpha_private.order_checklist(target uuid) returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype;
begin
 select * into o from alpha_private.service_orders where id=target;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false) then raise insufficient_privilege; end if;
 return (select jsonb_build_object('items',t.items,'responses',c.responses,'version',c.version,'revision',o.revision,
  'editable',alpha_private.customer_permission('orders.checklist') and o.status not in ('delivered','cancelled'))
 from alpha_private.order_checklists c join alpha_private.checklist_templates t using(category,version)
 where c.order_id=target);
end $$;

create function alpha_private.save_order_checklist(target uuid, expected integer, values_by_item jsonb) returns void
language plpgsql security definer set search_path=''
as $$
declare o alpha_private.service_orders%rowtype; allowed text[]; old_values jsonb;
begin
 select * into o from alpha_private.service_orders where id=target for update;
 if not found or not coalesce(alpha_private.can_read_order(o.technician_id),false)
  or not alpha_private.customer_permission('orders.checklist') or o.status in ('delivered','cancelled') then raise insufficient_privilege; end if;
 if o.revision is distinct from expected then raise sqlstate 'PT409'; end if;
 select t.items,c.responses into allowed,old_values from alpha_private.order_checklists c
 join alpha_private.checklist_templates t using(category,version) where c.order_id=target;
 if not found or jsonb_typeof(values_by_item) is distinct from 'object'
   or exists(select 1 from jsonb_each_text(values_by_item) a where a.key<>all(allowed)
    or a.value is null or a.value not in ('ok','fault','untested','na')) then raise invalid_parameter_value; end if;
 if old_values is not distinct from values_by_item then return; end if;
 update alpha_private.order_checklists set responses=values_by_item where order_id=target;
 update alpha_private.service_orders set revision=revision+1 where id=target;
 insert into alpha_private.order_events(order_id,actor_id,event,before_value,after_value)
 values(target,auth.uid(),'checklist',old_values,jsonb_build_object('label','Checklist atualizado','responses',values_by_item));
end $$;

create function alpha_private.checklist_catalog() returns jsonb
language plpgsql stable security definer set search_path=''
as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 return (select coalesce(jsonb_agg(to_jsonb(t) order by t.label),'[]') from (
  select c.code,c.label,v.version,v.items from alpha_private.device_categories c
  join lateral (select version,items from alpha_private.checklist_templates where category=c.code order by version desc limit 1) v on true
 ) t);
end $$;

create function alpha_private.publish_checklist(target text, expected integer, items text[]) returns void
language plpgsql security definer set search_path=''
as $$
begin
 if not alpha_private.is_mfa_owner() then raise insufficient_privilege; end if;
 perform 1 from alpha_private.device_categories where code=target for update;
 if not found or coalesce(cardinality(items),0) not between 1 and 40
  or exists(select 1 from unnest(items) x where x is null or length(btrim(x)) not between 2 and 100)
  or (select count(distinct lower(btrim(x))) from unnest(items) x)<>cardinality(items) then raise invalid_parameter_value; end if;
 if (select max(version) from alpha_private.checklist_templates where category=target) is distinct from expected then
  raise sqlstate 'PT409';
 end if;
 insert into alpha_private.checklist_templates(category,version,items,created_by)
 values(target,expected+1,array(select btrim(x) from unnest(items) x),auth.uid());
end $$;

create function public.alpha_order_checklist(target uuid) returns jsonb
language sql stable set search_path='' as $$ select alpha_private.order_checklist(target); $$;
create function public.alpha_save_order_checklist(target uuid,expected integer,values_by_item jsonb) returns void
language sql set search_path='' as $$ select alpha_private.save_order_checklist($1,$2,$3); $$;
create function public.alpha_checklist_catalog() returns jsonb
language sql stable set search_path='' as $$ select alpha_private.checklist_catalog(); $$;
create function public.alpha_publish_checklist(target text,expected integer,items text[]) returns void
language sql set search_path='' as $$ select alpha_private.publish_checklist($1,$2,$3); $$;
revoke execute on function alpha_private.order_checklist(uuid),alpha_private.save_order_checklist(uuid,integer,jsonb),
 alpha_private.checklist_catalog(),alpha_private.publish_checklist(text,integer,text[]),
 public.alpha_order_checklist(uuid),public.alpha_save_order_checklist(uuid,integer,jsonb),
 public.alpha_checklist_catalog(),public.alpha_publish_checklist(text,integer,text[]) from public,anon,authenticated;
grant execute on function alpha_private.order_checklist(uuid),alpha_private.save_order_checklist(uuid,integer,jsonb),
 alpha_private.checklist_catalog(),alpha_private.publish_checklist(text,integer,text[]),
 public.alpha_order_checklist(uuid),public.alpha_save_order_checklist(uuid,integer,jsonb),
 public.alpha_checklist_catalog(),public.alpha_publish_checklist(text,integer,text[]) to authenticated;
commit;

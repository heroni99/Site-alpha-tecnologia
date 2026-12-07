begin;
with refs(category,label,amount) as (values
 ('notebook','Reparo de dobradiça ou carcaça',24000),
 ('notebook','SSD de 256 GB instalado',36000),
 ('notebook','RAM de 4 GB instalada',20000),
 ('notebook','Manutenção preventiva de notebook',12000),
 ('gamer','Limpeza de PC Gamer',15000),
 ('console','Limpeza de PS4',15000),
 ('console','Limpeza básica de PS5',18000),
 ('console','Manutenção de PS5 com metal líquido',30000),
 ('controller','PS5 · um analógico TMR',9500),
 ('controller','PS5 · par de analógicos TMR',16150),
 ('controller','PS4 · um analógico TMR',9000),
 ('controller','PS4 · par de analógicos TMR',15000),
 ('controller','Xbox · um analógico TMR',11000),
 ('controller','Xbox · par de analógicos TMR',18000)
), services as (
 insert into alpha_private.service_catalog(category,label,active)
 select category,label,false from refs returning id,category,label
), rules as (
 insert into alpha_private.pricing_rules(name)
 select 'Referência em revisão · '||label from services returning id,name
)
insert into alpha_private.pricing_rule_versions(rule_id,version,method,criteria,parameters,priority,active,effective_at)
select r.id,1,'fixed',jsonb_build_object('service',s.id::text,'category',s.category),
 jsonb_build_object('base','[]'::jsonb,'amount',f.amount),100,false,now()
from rules r join services s on r.name='Referência em revisão · '||s.label
join refs f on f.category=s.category and f.label=s.label;
commit;

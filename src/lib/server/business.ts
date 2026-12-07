import { decimalInput } from '../pricing-fields';
export type BusinessRow = Record<string,string|number|boolean|null>;
export type InventoryData = {
 items: BusinessRow[]; movements: BusinessRow[]; reservations: BusinessRow[]; orders: BusinessRow[];
 suppliers: BusinessRow[]; prices: BusinessRow[]; purchases: BusinessRow[]; lines: BusinessRow[];
 entities: BusinessRow[]; can_manage:boolean; can_purchase:boolean;
};
export type FinanceData={can_manage:boolean;can_discount:boolean;entities:BusinessRow[];categories:BusinessRow[];methods:BusinessRow[];
 invoices:BusinessRow[];accounts:BusinessRow[];payments:BusinessRow[];cash:BusinessRow[];costs:BusinessRow[];orders:BusinessRow[];purchases:BusinessRow[]};
export type WarrantyData={services:BusinessRow[];policies:BusinessRow[];warranties:BusinessRow[];claims:BusinessRow[]};
export type CrmData={cases:(BusinessRow&{attribution:Record<string,string|boolean>})[];events:BusinessRow[];messages:BusinessRow[];consents:BusinessRow[];provider_events:BusinessRow[];stages:BusinessRow[];staff:BusinessRow[];customers:BusinessRow[];orders:BusinessRow[];quotes:BusinessRow[];devices:BusinessRow[];templates:BusinessRow[];settings:BusinessRow|null;can_manage:boolean;can_compose:boolean;metrics:BusinessRow[]};
export type BusinessReport = Record<string,number|string|BusinessRow[]> & {
 categories:BusinessRow[];demand:BusinessRow[];services:BusinessRow[];profitable_services:BusinessRow[];technicians:BusinessRow[];
 stock_alerts:BusinessRow[];expense_categories:BusinessRow[];daily:BusinessRow[];order_profit:BusinessRow[];
};
export type PriceReviewData={proposals:(BusinessRow&{reference:Record<string,string>})[];categories:BusinessRow[];services:BusinessRow[];quotes:BusinessRow[];assessments:BusinessRow[]};
export type BusinessField = {name:string;label:string;type?:'text'|'textarea'|'number'|'date'|'datetime-local'|'money'|'select';
 required?:boolean;value?:string|number|boolean|null;options?:{value:string;label:string}[];min?:number;max?:number};
export type BusinessForm = {command:string;title:string;fields:BusinessField[];hidden?:Record<string,string|number|boolean|null>;button?:string};
export const formKey=(spec:BusinessForm)=>spec.command+':'+JSON.stringify(spec.hidden??{});
export function formBody(form:FormData,spec:BusinessForm): Record<string,string|number|boolean|null> {
 const result:Record<string,string|number|boolean|null>={...spec.hidden};
 for(const f of spec.fields) {
  const value=String(form.get(f.name)??'').trim();
  if(f.required && !value) throw new Error('Campo obrigatório');
  if(value.length>2000) throw new Error('Campo extenso');
  if(f.type==='money') result[f.name]=!f.required&&!value?null:decimalInput(value||'0',2,100000000);
  else if(f.type==='number') {
   const n=Number(value); if(!Number.isSafeInteger(n)||n<(f.min??0)||n>(f.max??1000000)) throw new Error('Número inválido'); result[f.name]=n;
  } else if(f.type==='select') {
   if(!f.options?.some(o=>o.value===value)) throw new Error('Opção inválida'); result[f.name]=value;
  } else if(f.type==='datetime-local') {
   if(!value) throw new Error('Data obrigatória'); result[f.name]=new Date(value+'-03:00').toISOString();
  } else result[f.name]=value;
 }
 return result;
}
export const brl=(n:unknown)=>new Intl.NumberFormat('pt-BR',{style:'currency',currency:'BRL'}).format(Number(n??0)/100);
export const options=(rows:BusinessRow[],key='name')=>rows.map(r=>({value:String(r.id),label:String(r[key])}));
export const field=(name:string,label:string,type:BusinessField['type']='text',extra:Partial<BusinessField>={}):BusinessField=>({name,label,type,required:true,...extra});
export const choose=(name:string,label:string,rows:BusinessRow[],key='name',optional=false):BusinessField=>field(name,label,'select',{options:[...(optional?[{value:'',label:'Sem vínculo'}]:[]),...options(rows,key)],required:!optional});
export const choice=(name:string,label:string,values:Record<string,string>):BusinessField=>field(name,label,'select',{options:Object.entries(values).map(([value,label])=>({value,label}))});
export const costFields=()=>[field('unit_cost','Custo unitário (R$)','money'),field('freight','Frete por unidade (R$)','money',{value:0}),field('other_cost','Outros custos por unidade (R$)','money',{value:0})];

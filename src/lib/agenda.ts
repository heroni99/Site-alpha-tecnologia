export interface Estimate {
 id:string; label:string; category:string|null; cents:number|null; days:number|null; minutes:number|null; revision:number;
}
export interface Appointment {
 id:string; number:string; customer:string; equipment:string; status:string; status_label:string;
 revision:number; due_on:string|null; time:string|null; technician:string|null; technician_id:string|null;
 seller:string|null; seller_id:string|null; service_id:string|null; label:string|null;
 cents:number|null; days:number|null; minutes:number|null;
}
export interface AgendaResult {
 id?:string; rows?:Appointment[]; manage?:boolean; assign?:boolean;
 categories?:{code:string;label:string}[]; services?:Estimate[];
 people?:{id:string;name:string;role:string}[];
}
export const localDay=()=>new Date().toLocaleDateString('en-CA',{timeZone:'America/Sao_Paulo'});
export function shift(date:string,days:number){
 const value=new Date(date+'T12:00:00Z');
 value.setUTCDate(value.getUTCDate()+days);
 return value.toISOString().slice(0,10);
}
export const duration=(n:number)=>Math.floor(n/60)+'h'+String(n%60).padStart(2,'0');
export function appointmentFields(form:FormData){
 const get=(key:string)=>String(form.get(key)??'').trim()||null;
 const [service,version]=(get('service')??'').split(':');
 return {service:service||null,estimate_revision:version||null,seller:get('seller'),technician:get('technician'),time:get('time'),due_on:get('due_on')};
}

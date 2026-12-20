import type {APIRoute} from 'astro';
export const prerender=false;
export const POST:APIRoute=async({locals,request})=>{
 const client=locals.staffClient;
 if(!locals.staff||!client)return new Response(null,{status:401});
 const term=String((await request.formData()).get('term')??'').trim();
 if(term.length<2||term.length>120)return new Response(null,{status:400});
 const [orders,customers]=await Promise.all([
  client.rpc('alpha_order_board',{search_text:term,filter_status:'',filter_priority:'',only_overdue:false}),
  client.rpc('alpha_find_customers',{search_text:term}),
 ]);
 const list=new Map<string,string>();
 for(const o of [...(orders.data?.rows??[]).slice(0,6)])list.set('/painel/ordens/'+o.id,o.number);
 for(const c of customers.data?.slice(0,6)??[])list.set('/painel/cliente?id='+c.id,c.display_name);
 return Response.json({partial:Boolean(orders.error||customers.error),items:Array.from(list,([href,label])=>({href,label}))},{headers:{'Cache-Control':'private, no-store'}});
};
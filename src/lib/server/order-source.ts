import type {StaffClient} from './staff';
import {orderIdentifier} from './order-photos';

// Confirmar o vínculo pela OS, nunca escolher por nome ou telefone isolado.
export async function orderSource(client:StaffClient,target:string,operation:'clone'|'contact'){
 if(!orderIdentifier.test(target))return null;
 const {data}=await client.rpc('alpha_order_action',{target,operation,expected:0});
 return data;
}

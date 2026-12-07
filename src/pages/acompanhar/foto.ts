import type { APIRoute } from 'astro';
import { staffAdmin } from '../../lib/server/staff-admin';
import { trackingLookup } from '../../lib/server/tracking';
import { orderIdentifier, orderPhotoBucket } from '../../lib/server/order-photos';

export const prerender = false;
export const GET: APIRoute = async ({cookies,url}) => {
  const photo=url.searchParams.get('id');
  const lookup=trackingLookup(cookies);
  const admin=staffAdmin();
  if (!admin || !lookup || !photo || !orderIdentifier.test(photo)) return new Response(null,{status:404});
  const {data}=await admin.rpc('alpha_tracking_public_photo',{...lookup,photo});
  if (!data) return new Response(null,{status:404});
  const {data:file}=await admin.storage.from(orderPhotoBucket).download(data.path);
  if (!file) return new Response(null,{status:404});
  return new Response(file,{headers:{
    'Content-Type':data.mime,'X-Content-Type-Options':'nosniff','Cache-Control':'private, no-store',
  }});
};

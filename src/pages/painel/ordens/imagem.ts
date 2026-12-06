import type { APIRoute } from 'astro';
import { staffAdmin } from '../../../lib/server/staff-admin';
import { orderIdentifier, orderPhotoBucket } from '../../../lib/server/order-photos';

export const prerender = false;
export const GET: APIRoute = async ({url,locals}) => {
  const target = url.searchParams.get('os');
  const id = url.searchParams.get('foto');
  if (!target || !id || !orderIdentifier.test(target) || !orderIdentifier.test(id)) return new Response(null,{status:404});
  const {data} = await locals.staffClient!.rpc('alpha_order_photos',{target});
  const photo = data?.photos.find(item => item.id === id);
  if (!photo) return new Response(null,{status:404});
  const admin = staffAdmin();
  if (!admin) return new Response(null,{status:503});
  const {data: file} = await admin.storage.from(orderPhotoBucket).download(target + '/' + id);
  if (!file) return new Response(null,{status:404});
  return new Response(file,{headers:{
    'Content-Type':photo.content_type, 'Cache-Control':'private, no-store', 'X-Content-Type-Options':'nosniff',
  }});
};

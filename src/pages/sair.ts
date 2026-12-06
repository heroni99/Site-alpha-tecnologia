import type { APIRoute } from 'astro';
import { clearStaffCookies } from '../lib/server/staff';

export const prerender = false;

export const POST: APIRoute = async (context) => {
  const client = context.locals.staffClient;
  if (client) await client.auth.signOut({ scope: 'local' });
  clearStaffCookies(context);
  return context.redirect('/login', 303);
};

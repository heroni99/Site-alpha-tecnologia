import { defineMiddleware } from 'astro:middleware';
import { currentStaff, staffClient } from './lib/server/staff';

export const onRequest = defineMiddleware(async (context, next) => {
  const path = context.url.pathname.replace(/\/+$/, '');
  const panel = path === '/painel' || path.startsWith('/painel/');
  if (!panel && path !== '/contato' && !path.startsWith('/acesso/') && path !== '/login' && path !== '/sair' && path !== '/acompanhar' && !path.startsWith('/acompanhar/')) return next();

  async function handle() {
    if (context.request.method === 'POST') {
      const contentType = context.request.headers.get('content-type')?.split(';')[0];
      if (context.request.headers.get('origin') !== context.url.origin ||
          (contentType !== 'application/x-www-form-urlencoded' &&
           !(path === '/painel/ordens/fotos' && contentType === 'multipart/form-data'))) {
        return new Response('Solicitação inválida.', { status: 403 });
      }
    }

    const client = staffClient(context);
    if (client) context.locals.staffClient = client;
    if (!panel) return next();

    if (!client) return new Response('Painel indisponível.', { status: 503 });
    const { data: { user }, error } = await client.auth.getUser();
    if (!user) {
      if (error?.status === 0 || (error?.status ?? 0) >= 500) {
        return new Response('Painel indisponível.', { status: 503 });
      }
      return context.redirect('/login', 303);
    }

    const staff = await currentStaff(client);
    if (staff.error) return new Response('Painel indisponível.', { status: 503 });
    if (!staff.data) return new Response('Acesso não autorizado.', { status: 403 });
    if (staff.data.owner) {
      const policy = await client.rpc('alpha_owner_mfa_required');
      if (policy.error || typeof policy.data !== 'boolean') return new Response('Painel indisponível.', { status: 503 });
      const { data, error } = await client.auth.mfa.getAuthenticatorAssuranceLevel();
      if (error) return new Response('Painel indisponível.', { status: 503 });
      if (policy.data && data.currentLevel !== 'aal2') return context.redirect('/acesso/mfa', 303);
    }
    context.locals.staff = staff.data;
    return next();
  }

  const response = await handle();
  const headers = new Headers(response.headers);
  headers.set('Cache-Control', 'private, no-store');
  headers.set('X-Robots-Tag', 'noindex, nofollow');
  // Keep the origin on same-origin form POSTs so CSRF validation can verify it.
  headers.set('Referrer-Policy', 'same-origin');
  return new Response(response.body, { status: response.status, headers });
});

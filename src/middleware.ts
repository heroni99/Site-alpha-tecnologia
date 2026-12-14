import { defineMiddleware } from 'astro:middleware';
import { currentStaff, staffClient } from './lib/server/staff';
import { bodyWithinLimit, isProductionDeployment, productionConfigurationSafe } from './lib/server/request-safety';

export const onRequest = defineMiddleware(async (context, next) => {
  const path = context.url.pathname.replace(/\/+$/, '');
  const panel = path === '/painel' || path.startsWith('/painel/');
  if (!panel && path !== '/contato' && !path.startsWith('/acesso/') && path !== '/login' && path !== '/sair' && path !== '/acompanhar' && !path.startsWith('/acompanhar/')) return next();

  // Auth callbacks can run after Astro consumes its cookie jar. Collect the
  // session headers separately and attach them to the response we return.
  const authCookies = new Map<string, string>();
  async function handle() {
    if (!productionConfigurationSafe(process.env)) return new Response('Configuração operacional pendente.', { status: 503 });
    if (!['GET', 'HEAD', 'POST'].includes(context.request.method)) return new Response('Método não permitido.', { status: 405, headers: { Allow: 'GET, HEAD, POST' } });
    if (context.request.method === 'POST') {
      const contentType = context.request.headers.get('content-type')?.split(';')[0];
      if (context.request.headers.get('origin') !== context.url.origin ||
          (contentType !== 'application/x-www-form-urlencoded' &&
           !(path === '/painel/ordens/fotos' && contentType === 'multipart/form-data'))) {
        return new Response('Solicitação inválida.', { status: 403 });
      }
      if (!await bodyWithinLimit(context.request, path === '/painel/ordens/fotos' ? 3300000 : 131072)) {
        return new Response('Solicitação muito grande ou incompleta. Reduza o envio e tente novamente.', { status: 413 });
      }
    }

    const needsSession = panel || path === '/sair' || path === '/login' || path.startsWith('/acesso/');
    const client = needsSession ? staffClient(context, authCookies) : null;
    // Session initialization may refresh cookies. Finish it before Astro starts rendering.
    if (client) await client.auth.initialize();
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
      if (isProductionDeployment(process.env) && policy.data !== true) return new Response('Requisitos de segurança pendentes.', { status: 503 });
      const { data, error } = await client.auth.mfa.getAuthenticatorAssuranceLevel();
      if (error) return new Response('Painel indisponível.', { status: 503 });
      if (policy.data && data.currentLevel !== 'aal2') return context.redirect('/acesso/mfa', 303);
    }
    if (/^\/painel\/(estoque|fornecedores-fontes)\/?$/.test(path)) {
      return context.redirect(staff.data.owner ? '/painel/servicos' : '/painel', 303);
    }
    context.locals.staff = staff.data;
    return next();
  }

  const reference = crypto.randomUUID();
  let response: Response;
  try { response = await handle(); }
  catch {
    response = new Response('Não foi possível concluir. Atualize a página antes de repetir. Referência: ' + reference, { status: 503 });
  }
  if (response.status >= 500) console.error(JSON.stringify({ event: 'alpha_request_failed', reference, area: panel ? 'panel' : 'access_or_portal', status: response.status }));
  const headers = new Headers(response.headers);
  for (const cookie of authCookies.values()) headers.append('Set-Cookie', cookie);
  headers.set('X-Request-Id', reference);
  headers.set('Cache-Control', 'private, no-store');
  headers.set('X-Robots-Tag', 'noindex, nofollow');
  // Keep the origin on same-origin form POSTs so CSRF validation can verify it.
  headers.set('Referrer-Policy', 'same-origin');
  return new Response(response.body, { status: response.status, headers });
});

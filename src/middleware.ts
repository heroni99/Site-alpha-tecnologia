import { defineMiddleware } from 'astro:middleware';
import { currentStaff, menuAccess, staffClient } from './lib/server/staff';
import { bodyWithinLimit, isProductionDeployment, productionConfigurationSafe } from './lib/server/request-safety';

const loadedAt = performance.now();
let firstRequest = true;
export const onRequest = defineMiddleware(async (context, next) => {
  const cold = firstRequest;
  firstRequest = false;
  const age = performance.now() - loadedAt;
  const path = context.url.pathname.replace(/\/+$/, '');
  const panel = path === '/painel' || path.startsWith('/painel/');
  if (path === '/saude') {
    const response = await next();
    response.headers.set('X-Alpha-Instance', cold ? 'cold' : 'warm');
    response.headers.append('Server-Timing', 'init;dur=' + age.toFixed(1));
    return response;
  }
  if (!panel && path !== '/contato' && !path.startsWith('/acesso/') && path !== '/login' && path !== '/sair' && path !== '/acompanhar' && !path.startsWith('/acompanhar/')) return next();

  // Auth callbacks can run after Astro consumes its cookie jar. Collect the
  // session headers separately and attach them to the response we return.
  const started = performance.now();
  let rendering = 0;
  const timings: string[] = [];
  function metric(name: string, duration: number) {
    timings.push(name + ';dur=' + duration.toFixed(1));
  }
  const measured: typeof fetch = async (input, init) => {
    const start = performance.now();
    try { return await globalThis.fetch(input, init); }
    finally {
      const pathname = new URL(input instanceof Request ? input.url : String(input)).pathname;
      const match = /^\/rest\/v1\/rpc\/(alpha_[a-z_0-9]+)$/.exec(pathname);
      if (match && timings.length < 40) metric(match[1], performance.now() - start);
    }
  };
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
    const client = needsSession ? staffClient(context, authCookies, panel ? measured : undefined) : null;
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
    rendering = performance.now();
    metric('auth', rendering - started);
    context.locals.staffUserId = user.id;
    context.locals.staff = staff.data;
    // Overlap menu reads with page data only for known HTML routes after all gates.
    if (context.request.method === 'GET' &&
        /^\/painel(?:\/(?:clientes|financeiro|indicadores|agenda|ordens(?:\/(?:nova|[a-f0-9-]{36}))?))?$/.test(path)) {
      void menuAccess(context.locals);
    }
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
  headers.set('X-Alpha-Instance', cold ? 'cold' : 'warm');
  if (panel && rendering && context.locals.staff && response.status === 200 &&
      headers.get('content-type')?.includes('text/html')) {
    const now = performance.now();
    metric('init', age);
    metric('render', now - rendering);
    metric('total', now - started);
    headers.set('Server-Timing', timings.join(', '));
  }
  headers.set('X-Request-Id', reference);
  headers.set('Cache-Control', 'private, no-store');
  headers.set('X-Robots-Tag', 'noindex, nofollow');
  // Keep the origin on same-origin form POSTs so CSRF validation can verify it.
  headers.set('Referrer-Policy', 'same-origin');
  return new Response(response.body, { status: response.status, headers });
});

import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const entry = process.argv[2];
const origin = 'https://preview.example.invalid';
const api = 'https://auth.example.invalid';
process.env.SUPABASE_URL = api;
process.env.SUPABASE_PUBLISHABLE_KEY = 'local-test-key';
process.env.SUPABASE_SECRET_KEY = 'mock-server-key';
process.env.STAFF_APP_ORIGIN = origin;
const encode = (obj) => Buffer.from(JSON.stringify(obj)).toString('base64url');
const token = [encode({ alg: 'HS256', typ: 'JWT' }), encode({
  aal: 'aal2',
  sub: '10000000-0000-4000-8000-000000000001',
  exp: Math.floor(Date.now() / 1000) + 3600,
}), 'mock-signature'].join('.');
const user = { id: '10000000-0000-4000-8000-000000000001', email: 'owner@example.invalid' };
let rateAllowed = true;
let recovered = false;
let verified = false;
let owner = true;
let active = true;

globalThis.fetch = async (input, init) => {
  const req = new Request(input, init);
  const url = new URL(req.url);
  assert.equal(url.origin, api);
  if (url.pathname === '/auth/v1/token') {
    return Response.json({ access_token: token, refresh_token: 'mock-refresh', token_type: 'bearer', expires_in: 3600, user });
  }
  if (url.pathname === '/rest/v1/rpc/alpha_take_auth_attempt') {
    assert.equal(req.headers.get('apikey'), 'mock-server-key');
    return Response.json(rateAllowed);
  }
  if (url.pathname === '/auth/v1/recover') {
    assert.equal(url.searchParams.get('redirect_to'), origin + '/acesso/senha');
    recovered = true;
    return Response.json({});
  }
  if (url.pathname === '/auth/v1/verify') {
    const { type, token_hash } = await req.json();
    assert.equal(type, 'recovery');
    assert.equal(token_hash, 'test-token-for-recovery');
    if (verified) return Response.json({ code: 'otp_expired', msg: 'Expired token' }, { status: 403 });
    verified = true;
    return Response.json({ access_token: token, refresh_token: 'mock-refresh', token_type: 'bearer', expires_in: 3600, user });
  }
  assert.equal(req.headers.get('authorization'), 'Bearer ' + token);
  switch (url.pathname) {
    case '/auth/v1/user':
      if (req.method === 'PUT') assert.equal((await req.json()).password, 'new-test-password');
      return Response.json(user);
    case '/rest/v1/rpc/alpha_current_staff':
      return Response.json(active ? [{ display_name: 'Pessoa de teste', owner }] : []);
    case '/rest/v1/rpc/alpha_owner_mfa_required':
      return Response.json(true);
    case '/rest/v1/rpc/alpha_order_overview':
      return Response.json({ open: 3, late: 1, today: 1, statuses: [{ label: 'Em manutenção', total: 3 }] });
    case '/rest/v1/rpc/alpha_can_use_crm':
      return Response.json(false);
    case '/rest/v1/rpc/alpha_business_capabilities':
      return Response.json({ stock: false, finance: false, warranty: false, reports: false });
    case '/rest/v1/rpc/alpha_find_customers':
      return Response.json([]);
    case '/rest/v1/rpc/alpha_staff_directory':
      return Response.json({ staff: [], roles: [], permissions: [] });
    case '/auth/v1/logout':
      return new Response(null, { status: 204 });
    default:
      throw Error('Unexpected service call ' + url.pathname);
  }
};

const { default: app } = await import(pathToFileURL(resolve(entry)).href);
const request = (path, options) => app.fetch(new Request(origin + path, { ...options, headers: { 'x-forwarded-for': '127.0.0.1', ...options?.headers } }));
const post = (path, body, cookie, requestOrigin = origin) => request(path, {
  method: 'POST',
  headers: { origin: requestOrigin, ...(cookie ? { cookie } : {}) },
  body: new URLSearchParams(body),
});

const login = await request('/login');
assert.equal(login.status, 200);
assert.match(login.headers.get('content-security-policy'), /frame-ancestors 'none'/);
assert.match(await login.text(), /autocomplete="current-password"/);
assert.equal(login.headers.get('cache-control'), 'private, no-store');
assert.equal(login.headers.get('referrer-policy'), 'same-origin');
assert.equal((await request('/painel')).headers.get('location'), '/login');
assert.equal((await post('/login', {}, '', 'https://other.example.invalid')).status, 403);
assert.equal((await post('/login', {}, '', 'null')).status, 403);
assert.equal((await post('/login', {})).status, 400);

rateAllowed = false;
assert.equal((await post('/login', { email: user.email, password: 'mock-password' })).status, 429);
rateAllowed = true;
const authenticated = await post('/login', { email: user.email, password: 'mock-password' });
assert.equal(authenticated.status, 303, await authenticated.clone().text());
assert.equal(authenticated.headers.get('location'), '/painel');
const cookies = authenticated.headers.getSetCookie();
assert.ok(cookies.some((value) => /secure/i.test(value) && /httponly/i.test(value)));
const cookie = cookies.map((value) => value.split(';')[0]).join('; ');
const panel = await request('/painel', { headers: { cookie } });
assert.equal(panel.status, 200);
const panelHtml = await panel.text();
assert.match(panelHtml, /Pessoa de teste/);
assert.match(panelHtml, /Em manutenção/);
assert.match(panelHtml, /33%/);
assert.equal((await request('/painel/funcionarios', { headers: { cookie } })).status, 200);
owner = false;
assert.equal((await request('/painel/funcionarios', { headers: { cookie } })).status, 403);
active = false;
assert.equal((await request('/painel', { headers: { cookie } })).status, 403);
const logout = await post('/sair', {}, cookie);
assert.equal(logout.status, 303);
assert.ok(logout.headers.getSetCookie().some((value) => /max-age=0|expires=Thu, 01 Jan 1970/i.test(value)));
assert.equal((await post('/acesso/recuperar', { email: user.email })).status, 200);
assert.equal(recovered, true);
const resetLink = '/acesso/senha?type=recovery&token_hash=test-token-for-recovery';
assert.equal((await request(resetLink)).status, 200);
assert.equal(verified, false);
const resetForm = {
  type: 'recovery', token_hash: 'test-token-for-recovery', password: 'new-test-password', confirm: 'new-test-password',
};
assert.equal((await post('/acesso/senha', resetForm)).headers.get('location'), '/login?senha=1');
assert.equal((await post('/acesso/senha', resetForm)).status, 400);
console.log('PASS: SSR CSP, login, cookies, owner access, revoked access, logout cross-origin POST and password recovery');

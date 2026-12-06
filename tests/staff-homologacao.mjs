import assert from 'node:assert/strict';
import { createHmac, randomUUID } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';
import { createServerClient } from '@supabase/ssr';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const { SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, ALPHA_TEST_OWNER, ALPHA_TEST_EMPLOYEE, ALPHA_TEST_PASSWORD } = process.env;
assert.ok(SUPABASE_URL && SUPABASE_PUBLISHABLE_KEY && ALPHA_TEST_OWNER && ALPHA_TEST_EMPLOYEE && ALPHA_TEST_PASSWORD);
const client = () => createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  auth: { autoRefreshToken: false, persistSession: false },
});
const entry = process.argv[2];
const app = entry && (await import(pathToFileURL(resolve(entry)).href)).default;
const cookies = new Map();
const owner = createServerClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  cookieOptions: { name: 'alpha-staff' },
  cookies: {
    getAll: () => Array.from(cookies, ([name, value]) => ({ name, value })),
    setAll: (changes) => {
      for (const { name, value } of changes) cookies.set(name, value);
    },
  },
});
async function panel() {
  const cookie = Array.from(cookies, ([name, value]) => name + '=' + value).join('; ');
  return app.fetch(new Request('https://homologacao.example.invalid/painel/funcionarios', { headers: { cookie } }));
}
const employee = client();
function ok(result) {
  assert.ifError(result.error);
  return result.data;
}
function totp(secret) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  const bits = Array.from(secret.toUpperCase(), (letter) => alphabet.indexOf(letter).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from(bits.match(/.{8}/g).map((byte) => parseInt(byte, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(Date.now() / 30_000)));
  const hash = createHmac('sha1', key).update(counter).digest();
  const offset = hash[hash.length - 1] & 15;
  return ((hash.readUInt32BE(offset) & 0x7fffffff) % 1_000_000).toString().padStart(6, '0');
}
let enrolledFactor;
try {
  ok(await owner.auth.signInWithPassword({ email: ALPHA_TEST_OWNER, password: ALPHA_TEST_PASSWORD }));
  assert.equal((await owner.rpc('alpha_staff_directory')).error?.code, '42501');
  if (app) assert.equal((await panel()).headers.get('location'), '/acesso/mfa');
  const factor = ok(await owner.auth.mfa.enroll({ factorType: 'totp', issuer: 'Alpha Test', friendlyName: randomUUID() }));
  enrolledFactor = factor.id;
  ok(await owner.auth.mfa.challengeAndVerify({ factorId: factor.id, code: totp(factor.totp.secret) }));

  if (app) assert.equal((await panel()).status, 200);
  const subject = ok(await owner.rpc('alpha_register_invited_staff', {
    email_address: ALPHA_TEST_EMPLOYEE, full_name: 'Funcionário de teste',
  }));
  const directory = ok(await owner.rpc('alpha_staff_directory'));
  const entry = directory.staff.find(({ id }) => id === subject);
  assert.equal(entry.active, false);
  ok(await owner.rpc('alpha_update_staff_access', {
    subject, expected_revision: entry.revision, enabled: true, assigned_roles: ['attendant'], overrides: {},
  }));
  ok(await employee.auth.signInWithPassword({ email: ALPHA_TEST_EMPLOYEE, password: ALPHA_TEST_PASSWORD }));
  assert.equal(ok(await employee.rpc('alpha_current_staff').single()).owner, false);
  assert.equal((await employee.rpc('alpha_staff_directory')).error?.code, '42501');
  assert.equal((await employee.rpc('alpha_staff_history')).error?.code, '42501');

  ok(await owner.rpc('alpha_revoke_staff_sessions', { subject }));
  assert.deepEqual(ok(await employee.rpc('alpha_current_staff')), []);
  const events = ok(await owner.rpc('alpha_staff_history')).filter(({ subject }) => subject === 'Funcionário de teste');
  assert.equal(events[0]?.action, 'sessions_revoked');
  assert.ok(events.some(({ action }) => action === 'registered'));
  assert.ok(events.some(({ action }) => action === 'access_updated'));
  console.log('PASS: Supabase real — senha, MFA, AAL1 bloqueado, cadastro, ativação, isolamento, revogação e auditoria');
} finally {
  if (enrolledFactor) await owner.auth.mfa.unenroll({ factorId: enrolledFactor });
  await Promise.allSettled([owner.auth.signOut(), employee.auth.signOut()]);
}

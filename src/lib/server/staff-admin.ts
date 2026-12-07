import { createHmac } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';
import type { StaffDatabase } from './staff';

function setting(name: string) {
  return process.env[name] ?? import.meta.env[name];
}

export function staffAdmin() {
  const secret = setting('SUPABASE_SECRET_KEY');
  const endpoint = setting('SUPABASE_URL');
  if (!secret || !endpoint) return null;
  return createClient<StaffDatabase>(endpoint, secret, {
    auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
  });
}

export function staffPasswordUrl() {
  const origin = setting('STAFF_APP_ORIGIN');
  if (!origin) return null;
  const url = new URL('/acesso/senha', origin);
  return url.protocol === 'https:' || (import.meta.env.DEV && url.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(url.hostname))
    ? url.href : null;
}

export async function takeAuthAttempt(operation: string, identifier: string) {
  const client = staffAdmin();
  const secret = setting('SUPABASE_SECRET_KEY');
  if (!client || !secret) return null;
  const fingerprint = createHmac('sha256', secret).update(identifier).digest('hex');
  const { data, error } = await client.rpc('alpha_take_auth_attempt', { operation, fingerprint });
  return error ? null : data;
}

export function staffEmail(value: FormDataEntryValue | null | undefined) {
  if (typeof value !== 'string') return null;
  const email = value.trim().toLowerCase();
  return email.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ? email : null;
}

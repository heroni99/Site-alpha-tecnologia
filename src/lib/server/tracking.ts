import { createHmac, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';
import type { APIContext } from 'astro';

const cookieName = 'alpha-tracking';
const tokenPattern = /^[A-Za-z0-9_-]{43}$/;

export function trackingDigest(kind: 'token' | 'code' | 'session', value: string) {
  const secret = process.env.SUPABASE_SECRET_KEY ?? import.meta.env.SUPABASE_SECRET_KEY;
  return secret ? createHmac('sha256',secret).update(kind+'|'+value).digest('hex') : null;
}

export function issueTrackingCredentials() {
  return {
    token: randomBytes(32).toString('base64url'),
    code: String(randomInt(0,100000000)).padStart(8,'0'),
  };
}

export function trackingCredentials(form: FormData | null) {
  const token = form?.get('token');
  if (typeof token === 'string' && tokenPattern.test(token)) return token;
  const number = form?.get('number');
  const code = form?.get('code');
  if (typeof number !== 'string' || typeof code !== 'string') return null;
  const normalized = number.trim().toUpperCase();
  if (!/^[A-Z0-9-]{5,40}$/.test(normalized) || !/^\d{8}$/.test(code.trim())) return null;
  return normalized+'|'+code.trim();
}

export function trackingCookie(context: Pick<APIContext,'cookies' | 'url'>, value: string | null) {
  const options = {path:'/acompanhar',httpOnly:true,secure:!import.meta.env.DEV || context.url.protocol==='https:',sameSite:'lax' as const};
  if (value===null) context.cookies.delete(cookieName,options);
  else {
    const session=Buffer.from(value,'utf8').toString('base64url');
    const signature=trackingDigest('session',session);
    if (signature) context.cookies.set(cookieName,session+'.'+signature,{...options,maxAge:30*60});
  }
}

function verifiedCookie(cookies: APIContext['cookies']) {
  const match = /^([A-Za-z0-9_-]{1,80})\.([a-f0-9]{64})$/.exec(cookies.get(cookieName)?.value ?? '');
  if (!match) return null;
  const expected=trackingDigest('session',match[1]);
  if (!expected || !timingSafeEqual(Buffer.from(expected,'hex'),Buffer.from(match[2],'hex'))) return null;
  return Buffer.from(match[1],'base64url').toString('utf8');
}

export function trackingLookup(cookies: APIContext['cookies'], value=verifiedCookie(cookies)) {
  if (!value) return null;
  if (tokenPattern.test(value)) {
    const digest=trackingDigest('token',value);
    return digest ? {token_digest:digest,order_number:null,code_digest:null} : null;
  }
  if (!/^[A-Z0-9-]{5,40}\|\d{8}$/.test(value)) return null;
  const digest=trackingDigest('code',value);
  return digest ? {token_digest:null,order_number:value.split('|')[0],code_digest:digest} : null;
}

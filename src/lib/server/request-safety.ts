// Validate streamed bodies too: Content-Length is not a trustworthy size boundary.
export async function bodyWithinLimit(request: Request, maximum: number, timeoutMs = 10000) {
  const length = request.headers.get('content-length');
  if (length && (!/^\d+$/.test(length) || Number(length) > maximum)) return false;
  const reader = request.clone().body?.getReader();
  if (!reader) return true;
  let timer: ReturnType<typeof setTimeout> | undefined;
  const timeout = new Promise<never>((_, reject) => { timer = setTimeout(() => reject(new Error('timeout')), timeoutMs); });
  try {
    let size = 0;
    while (true) {
      const { done, value } = await Promise.race([reader.read(), timeout]);
      if (done) return true;
      size += value.byteLength;
      if (size > maximum) return false;
    }
  } catch { return false; }
  finally { clearTimeout(timer); void reader.cancel().catch(() => {}); }
}

export function isProductionDeployment(env: Record<string, string | undefined>) {
  return env.VERCEL_ENV === 'production' || env.CONTEXT === 'production' ||
    import.meta.env?.ALPHA_NETLIFY_PRODUCTION === true;
}

export function productionConfigurationSafe(env: Record<string, string | undefined>) {
  if (!isProductionDeployment(env)) return true;
  try {
    const origin = new URL(env.STAFF_APP_ORIGIN ?? '');
    const database = new URL(env.SUPABASE_URL ?? '');
    return origin.protocol === 'https:' && !['localhost', '127.0.0.1'].includes(origin.hostname)
      && database.protocol === 'https:' && database.hostname !== 'zkgxlxxhqayfuikmwxwl.supabase.co'
      && env.WHATSAPP_TEST_WEBHOOK_ENABLED !== 'true';
  } catch { return false; }
}

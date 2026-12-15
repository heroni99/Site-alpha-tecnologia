import type { StaffClient } from './staff';
import { issueTrackingCredentials, trackingDigest } from './tracking';
import { trackingQrPath } from './tracking-qr';

export async function printTracking(client: StaffClient, target: string, origin: URL, issue: boolean) {
  const request = { target, token_hash: '', code_hash: '', days: 90, allow_receipt: false };
  const { data } = await client.rpc('alpha_tracking_admin', { ...request, operation: 'read' });
  if (!data || data.closed) return { allowed: false as const };

  const active = Boolean(data.access && !data.access.revoked_at);
  if (!issue) return { allowed: true as const, active };

  const { token, code } = issueTrackingCredentials();
  const link = new URL('/acompanhar', origin);
  link.hash = token;
  const qr = trackingQrPath(link.href);
  const tokenHash = trackingDigest('token', token);
  const codeHash = trackingDigest('code', data.number + '|' + code);
  if (!qr || !tokenHash || !codeHash) return { allowed: true as const, active };

  const { error } = await client.rpc('alpha_tracking_admin', {
    ...request,
    operation: 'issue',
    token_hash: tokenHash,
    code_hash: codeHash,
    days: data.access?.lifetime_days ?? request.days,
    allow_receipt: data.access?.receipt_allowed ?? false,
  });
  if (error) return { allowed: true as const, active };
  return { allowed: true as const, active: true, print: { qr, code, link: link.href, number: data.number } };
}

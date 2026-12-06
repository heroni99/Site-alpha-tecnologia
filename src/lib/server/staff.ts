import type { APIContext } from 'astro';
import { createServerClient, parseCookieHeader } from '@supabase/ssr';

export function staffClient({ request, cookies, url }: Pick<APIContext, 'request' | 'cookies' | 'url'>) {
  const endpoint = process.env.SUPABASE_URL ?? import.meta.env.SUPABASE_URL;
  const key = process.env.SUPABASE_PUBLISHABLE_KEY ?? import.meta.env.SUPABASE_PUBLISHABLE_KEY;
  if (!endpoint || !key) return null;

  return createServerClient<StaffDatabase>(endpoint, key, {
    cookieOptions: {
      name: 'alpha-staff',
      path: '/',
      httpOnly: true,
      secure: !import.meta.env.DEV || url.protocol === 'https:',
      sameSite: 'lax',
    },
    cookies: {
      getAll: () => parseCookieHeader(request.headers.get('cookie') ?? '')
        .filter(({ name }) => name === 'alpha-staff' || name.startsWith('alpha-staff.')),
      setAll: (changes) => {
        for (const { name, value, options } of changes) cookies.set(name, value, options);
      },
    },
  });
}

export type StaffClient = NonNullable<ReturnType<typeof staffClient>>;
export type StaffMember = { display_name: string; owner: boolean };
type AccessOption = { code: string; label: string };
type StaffEvent = {
  id: number;
  action: string;
  recorded_at: string;
  actor: string;
  subject: string;
  before_access: unknown;
  after_access: unknown;
};
export type StaffDirectory = {
  staff: Array<{
    id: string;
    name: string;
    revision: number;
    active: boolean;
    roles: string[];
    permissions: Record<string, boolean>;
  }>;
  roles: AccessOption[];
  permissions: AccessOption[];
};

export type StaffDatabase = {
  public: {
    Tables: Record<never, never>;
    Views: Record<never, never>;
    Functions: {
      alpha_register_invited_staff: { Args: { email_address: string; full_name: string }; Returns: string };
      alpha_revoke_staff_sessions: { Args: { subject: string }; Returns: undefined };
      alpha_take_auth_attempt: { Args: { operation: string; fingerprint: string }; Returns: boolean };
      alpha_staff_history: { Args: Record<never, never>; Returns: StaffEvent[] };
      alpha_find_customers: { Args: { search_text: string }; Returns: { id: string; display_name: string; whatsapp: string }[] };
      alpha_create_customer: { Args: { customer_name: string; phone: string }; Returns: string };
      alpha_current_staff: { Args: Record<never, never>; Returns: StaffMember[] };
      alpha_staff_directory: { Args: Record<never, never>; Returns: StaffDirectory };
      alpha_update_staff_access: {
        Args: {
          subject: string;
          expected_revision: number;
          enabled: boolean;
          assigned_roles: string[];
          overrides: Record<string, boolean>;
        };
        Returns: undefined;
      };
    };
  };
};
export async function currentStaff(client: StaffClient) {
  return client.rpc('alpha_current_staff').maybeSingle();
}

export function clearStaffCookies(context: Pick<APIContext, 'request' | 'cookies'>) {
  for (const { name } of parseCookieHeader(context.request.headers.get('cookie') ?? '')) {
    if (name === 'alpha-staff' || name.startsWith('alpha-staff.')) {
      context.cookies.delete(name, { path: '/' });
    }
  }
}

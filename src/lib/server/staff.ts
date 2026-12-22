import type { APIContext } from 'astro';
import { createServerClient, parseCookieHeader, serializeCookieHeader } from '@supabase/ssr';

export function staffClient({ request, url }: Pick<APIContext, 'request' | 'url'>, cookieHeaders: Map<string, string>, transport?: typeof fetch) {
  const endpoint = process.env.SUPABASE_URL ?? import.meta.env.SUPABASE_URL;
  const key = process.env.SUPABASE_PUBLISHABLE_KEY ?? import.meta.env.SUPABASE_PUBLISHABLE_KEY;
  if (!endpoint || !key) return null;

  return createServerClient<StaffDatabase>(endpoint, key, {
    global: { fetch: transport ?? globalThis.fetch },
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
        for (const { name, value, options } of changes) {
          cookieHeaders.set(name, serializeCookieHeader(name, value, options));
        }
      },
    },
  });
}

export type StaffClient = NonNullable<ReturnType<typeof staffClient>>;
export type StaffMember = { display_name: string; owner: boolean };
type AccessOption = { code: string; label: string };
type OrderDocument = { title: string; company: string; contact: string; body: string; number: string;
  issued_at: string; customer: string; equipment: string; fields: Record<string,string|number> };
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
      alpha_health_check:{Args:Record<never,never>;Returns:boolean};
      alpha_can_use_crm:{Args:Record<never,never>;Returns:boolean};
      alpha_release_readiness:{Args:Record<never,never>;Returns:Record<string,boolean>};
      alpha_crm_page:{Args:{target:string|null;search_text:string;before_date:string|null;before_id:string|null;stage:string|null;responsible:string|null;awaiting:boolean;followups:boolean};Returns:import('./business').CrmData};
      alpha_crm_attribution_report:{Args:Record<never,never>;Returns:import('./business').BusinessRow[]};
      alpha_portal_contact:{Args:{token_digest:string|null;order_number:string|null;code_digest:string|null;request_id:string;fingerprint:string;message:string};Returns:string};
      alpha_crm_search:{Args:{target:string|null;search_text:string;before_date:string|null;stage:string|null;responsible:string|null;awaiting:boolean;followups:boolean};Returns:import('./business').CrmData};
      alpha_assistant_handoff:{Args:{target:string;reason:string;request_id:string};Returns:string};
      alpha_prepare_followups:{Args:{as_of:string;request_id:string};Returns:string};
      alpha_public_services:{Args:Record<never,never>;Returns:import('./communications').PublicCatalog};
      alpha_site_admin_data:{Args:Record<never,never>;Returns:{content:import('./business').BusinessRow;publications:import('./business').BusinessRow[];services:import('./business').BusinessRow[];rules:import('./business').BusinessRow[];conversions:import('./business').BusinessRow[]}};
      alpha_site_command:{Args:{command:string;body:Record<string,string|number|boolean|null>;request_id:string};Returns:string};
      alpha_submit_site_lead:{Args:{request_id:string;payload_hash:string;name:string;phone:string;message:string;attribution:Record<string,string>;marketing:boolean;analytics:boolean};Returns:string};
      alpha_assistant_context:{Args:{target:string};Returns:import('./communications').AssistantContext};
      alpha_ingest_whatsapp_test:{Args:import('./communications').TestProviderEvent;Returns:boolean};
      alpha_crm_data:{Args:{target:string|null;search_text:string;before_date:string|null};Returns:import('./business').CrmData};
      alpha_crm_command:{Args:{command:string;body:Record<string,string|number|boolean|null>;request_id:string};Returns:string};
      alpha_review_analysis_proposal:{Args:{target:string;category:string;complexity:string;amount:number;credit:number;days:number;request_id:string};Returns:string};
      alpha_business_capabilities:{Args:Record<never,never>;Returns:{stock:boolean;finance:boolean;warranty:boolean;reports:boolean}};
      alpha_business_history:{Args:{before_id:number|null};Returns:{id:number;action:string;subject_name:string;actor:string;occurred_at:string;payload:Record<string,unknown>}[]};
      alpha_complete_warranty_policy:{Args:{target:string;policy:string;reason:string;request_id:string};Returns:string};
      alpha_business_report: { Args:{date_from:string;date_to:string;entity:string|null}; Returns:import('./business').BusinessReport };
      alpha_price_review_data: { Args:Record<never,never>; Returns:import('./business').PriceReviewData };
      alpha_review_price: { Args:{command:string;body:Record<string,string|number|boolean|null>;request_id:string}; Returns:string };
      alpha_finance_data: { Args:Record<never,never>; Returns:import('./business').FinanceData };
      alpha_finance_command: { Args:{command:string;body:Record<string,string|number|boolean|null>;request_id:string}; Returns:string };
      alpha_warranty_data: { Args:Record<never,never>; Returns:import('./business').WarrantyData };
      alpha_warranty_command: { Args:{command:string;body:Record<string,string|number|boolean|null>;request_id:string}; Returns:string };
      alpha_inventory_data: { Args:Record<never,never>; Returns:import('./business').InventoryData };
      alpha_inventory_command: { Args:{command:string;body:Record<string,string|number|boolean|null>;request_id:string}; Returns:string };
      alpha_owner_mfa_required: { Args: Record<never, never>; Returns: boolean };
      alpha_register_invited_staff: { Args: { email_address: string; full_name: string }; Returns: string };
      alpha_revoke_staff_sessions: { Args: { subject: string }; Returns: undefined };
      alpha_take_auth_attempt: { Args: { operation: string; fingerprint: string }; Returns: boolean };
      alpha_staff_history: { Args: Record<never, never>; Returns: StaffEvent[] };
      alpha_agenda: { Args:{ action:string; payload:Record<string,unknown> }; Returns:import('../agenda').AgendaResult };
      alpha_order_action: {
        Args:{target:string;operation:string;expected:number};
        Returns:{customer:string;device:string;phone:string;number:string;issue:string;accessories:string;condition:string;priority:string;months:number};
      };
      alpha_order_board: {
        Args: { search_text: string; filter_status: string; filter_priority: string; only_overdue: boolean };
        Returns: {
          trash_enabled?:boolean; rows: { revision:number;expires?:string;blocked?:boolean;id: string; number: string; customer_name: string; equipment: string; status: string;
            status_label: string; color: string; sort_order: number; due_on: string | null; priority: string; overdue: boolean | null }[];
          statuses: { code: string; label: string }[];
        };
      };
      alpha_order_overview: { Args: Record<never, never>; Returns: {
        open: number; late: number; today: number; statuses: { code: string; label: string; color: string; sort_order: number; total: number }[];
      } };
      alpha_status_catalog: { Args: Record<never, never>; Returns: { code: string; label: string; color: string; sort_order: number; public_label: string|null }[] };
      alpha_status_settings: { Args: { status_code: string; new_label: string; new_color: string; new_sort: number }; Returns: undefined };
      alpha_order_receipt: { Args: { target: string; issue_document: boolean }; Returns: {
        identity: {phone:string;cpf:string|null;serial:string|null;live?:boolean}|null; issued_at: string | null; can_issue: boolean; document: {
          number: string; customer: string; equipment: string; received_at: string; receiver: string;
          issue: string; accessories: string; condition: string;
        } | null;
      } };
      alpha_order_photos: { Args: { target: string }; Returns: {
        can_add: boolean; photos: { id: string; content_type: string; caption: string }[];
      } };
      alpha_register_order_photo: { Args: { target: string; photo: string; mime: string; description: string }; Returns: undefined };
      alpha_order_checklist: { Args: { target: string }; Returns: {
        items: string[]; responses: Record<string,string>; version: number; revision: number; editable: boolean;
      } };
      alpha_save_order_checklist: { Args: { target: string; expected: number; values_by_item: Record<string,string> }; Returns: undefined };
      alpha_checklist_catalog: { Args: Record<never, never>; Returns: { code: string; label: string; version: number; items: string[] }[] };
      alpha_publish_checklist: { Args: { target: string; expected: number; items: string[] }; Returns: undefined };
      alpha_order_operations: {
        Args: { target: string };
        Returns: {
          warranty_months:number; warranty_end:string|null; can_set_term:boolean; revision: number; assigned: string | null; can_assign: boolean;
          technicians: { id: string; name: string }[];
          transitions: { code: string; label: string; reason_required: boolean }[];
          history: { id: number; event: string; occurred_at: string; actor: string; after_value: { label?: string; reason?: string } }[];
        };
      };
      alpha_order_term: {Args:{target:string;expected:number;months:number;destination:string;note:string};Returns:undefined};
      alpha_change_order: {
        Args: { target: string; expected: number; operation: string; technician: string | null; next_status: string; reason: string };
        Returns: undefined;
      };
      alpha_intake_profile: { Args:{payload:Record<string,unknown>};Returns:{id:string;customer:string} };
      alpha_search_serial: { Args:{term:string};Returns:{id:string;number:string}[] };
      alpha_intake: { Args:{payload:Record<string,unknown>};Returns:{id:string;customer:string} };
      alpha_intake_plan: { Args:{target:string}; Returns:{service:string|null;base:number|null;minutes:number|null;total:number;freight:number;discount:number;payment:string;note:string;lines:{label:string;kind:string;qty:number;cents:number;minutes:number}[]} };
      alpha_reception_options: {
        Args: { customer: string|null };
        Returns: { categories: { code: string; label: string }[]; devices: { id: string; brand: string; model: string }[] };
      };
      alpha_documents_for_order: { Args: { target: string }; Returns: { number: string; can_issue: boolean; can_share: boolean;
        documents: { id: string; snapshot: OrderDocument; shared: boolean }[] } };
      alpha_order_document_action: { Args: { target: string; operation: string; document_kind: string; document_id: string|null; share: boolean }; Returns: undefined };
      alpha_document_settings: { Args: { kind_code: string|null; expected: number; new_title: string; new_company: string; new_contact: string; new_body: string };
        Returns: { kind: string; version: number; title: string; company: string; contact: string; body: string }[] };
      alpha_tracking_photo_options: { Args: { target: string; selected: string[]|null }; Returns: { id: string; caption: string; shared: boolean }[] };
      alpha_tracking_public_photo: { Args: { token_digest: string|null; order_number: string|null; code_digest: string|null; photo: string };
        Returns: { path: string; mime: string } };
      alpha_update_public_status: { Args: { status_code: string; new_public_label: string }; Returns: undefined };
      alpha_tracking_admin: { Args: { target: string; operation: string; token_hash: string; code_hash: string;
        days: number; allow_receipt: boolean }; Returns: { number: string; closed:boolean; warranty_end:string|null; access: {
          issued_at: string; revoked_at: string|null; lifetime_days: number; receipt_allowed: boolean;
        } | null };
      };
      alpha_tracking_public_view: { Args: { token_digest: string|null; order_number: string|null; code_digest: string|null };
        Returns: { warranty_end:string|null; closes_at:string|null; number: string; status: string; equipment: string; received_at: string; due_on: string|null;
          timeline: { status: string; date: string }[]; diagnostic: string|null; photos: { id: string; caption: string }[]; documents: OrderDocument[];
          receipt: { issue: string; accessories: string; condition: string }|null;
          quote: { id: string; version: number; state: string; terms: string; warranty: string; deadline: string;
            valid_until: string|null; total: number; analysis_credit: number;
            items: { id: string; description: string; quantity: number; unit_total: number }[] }|null;
        };
      };
      alpha_tracking_decide: { Args: { token_digest: string|null; order_number: string|null; code_digest: string|null;
        quote_id: string; decision: string; selected_items: string[] }; Returns: undefined };
      alpha_analysis_for_order: { Args: { target: string }; Returns: { can_propose: boolean;
        current: { state: string; amount: number; credit: number; days: number } | null;
        rules: { id: string; complexity: string; amount: number; credit: number; days: number }[];
      } };
      alpha_analysis_action: { Args: { target: string; action: string; rule: string|null; confirmed: boolean }; Returns: undefined };
      alpha_analysis_settings: { Args: { new_category: string; new_complexity: string;
        new_amount: number|null; new_credit: number|null; new_days: number|null }; Returns: {
        categories: { code:string; label:string }[];
        rules: { category: string|null; complexity: string; amount: number; credit: number; days: number }[];
      } };
      alpha_quotes_for_order: { Args: { target: string }; Returns: {
        number: string; status: string; can_write: boolean; can_override: boolean; can_issue: boolean; can_decide: boolean;
        services: { id: string; label: string }[];
        versions: { id: string; version: number; state: string; total: number; deadline: string; warranty: string;
          terms: string; valid_until: string | null; issued_at: string | null; analysis_credit: number;
          items: { id: string; description: string; quantity: number; unit_material: number; unit_total: number }[];
        }[];
      } };
      alpha_quote_action: { Args: { target: string; selected: string|null; action: string; details: Record<string,unknown> }; Returns: string };
      alpha_preview_price_rule: { Args: { method: string; criteria: Record<string,string>; parameters: Record<string,number|string[]>;
        costs: Record<string,number> }; Returns: { amount: number; services: string[] } };
      alpha_apply_price_method_batch: { Args: { targets: Record<string,number>; method: string;
        parameters: Record<string,number|string[]>; effective_at: string }; Returns: number };
      alpha_price_settings: { Args: Record<never, never>; Returns: {
        services: { id: string; label: string; category: string | null; active: boolean }[];
        categories: { code: string; label: string }[];
        rules: { rule_id: string; name: string; version: number; method: string; criteria: Record<string,string>;
          parameters: Record<string,number|string[]>; priority: number; cost_min: number|null; cost_max: number|null;
          active: boolean; effective_at: string }[];
      } };
      alpha_resolve_price: { Args: { context_values: Record<string,string>; costs: Record<string,number> }; Returns: {
        reason: string; amount?: number; name?: string; version?: number; priority?: number; specificity?: number; rule?: string;
      } };
      alpha_publish_price_rule: { Args: { target: string|null; expected: number; rule_name: string; method: string;
        criteria: Record<string,string>; parameters: Record<string,number|string[]>; priority: number;
        cost_min: number|null; cost_max: number|null; active: boolean; effective_at: string }; Returns: string };
      alpha_save_catalog_service: { Args: { target: string|null; service_name: string; device_category: string; enabled: boolean }; Returns: string };
      alpha_diagnostic_for_order: { Args: { target: string }; Returns: {
        version: number; technical: Record<string,string>; issue: string; summary: string; released: boolean;
        can_write: boolean; can_release: boolean; instructions: string;
      } };
      alpha_save_diagnostic: { Args: { target: string; expected: number; technical_values: Record<string,string>; summary: string; release_summary: boolean }; Returns: number };
      alpha_diagnostic_templates_catalog: { Args: Record<never, never>; Returns: { code: string; label: string; version: number; instructions: string }[] };
      alpha_publish_diagnostic_template: { Args: { target: string; expected: number; instructions_text: string }; Returns: undefined };
      alpha_pickup_options: { Args: { target: string }; Returns: { revision: number; customer: string; authorized: string[] } };
      alpha_record_pickup: { Args: { target: string; expected: number; recipient_type: string; recipient_name: string; verified: boolean }; Returns: undefined };
      alpha_reception_numbering: { Args: Record<never, never>; Returns: { prefix: string; include_year: boolean; padding: number; revision: number } };
      alpha_update_reception_numbering: { Args: { expected: number; new_prefix: string; show_year: boolean; minimum_digits: number }; Returns: undefined };
      alpha_reception_fields: { Args: Record<never, never>; Returns: {
        code: string; label: string; fields: { id: string; label: string; kind: string; active: boolean }[];
      }[] };
      alpha_manage_device_configuration: { Args: {
        action: string; target_category: string; field_label: string; field_kind: string; field_id: string | null;
      }; Returns: undefined };
      alpha_order_device_fields: { Args: { target: string }; Returns: { label: string; value: string }[] };
      alpha_receive_order_configured: { Args: {
        request_id: string; customer: string; existing_device: string | null; device_category: string;
        device_brand: string; device_model: string; device_serial: string; issue: string;
        accessories: string; condition_notes: string; priority: string; due_on: string | null;
        custom_values: Record<string,string>;
      }; Returns: string };
      alpha_receive_order: {
        Args: {
          request_id: string; customer: string; existing_device: string | null; device_category: string;
          device_brand: string; device_model: string; device_serial: string; issue: string;
          accessories: string; condition_notes: string; priority: string; due_on: string | null;
        };
        Returns: string;
      };
      alpha_find_orders: {
        Args: { search_text: string; order_id: string | null };
        Returns: {
          id: string; number: string; customer_name: string; equipment: string; status: string;
          status_label: string; priority: string; due_on: string | null; received_at: string;
          issue: string; accessories: string; condition_notes: string;
        }[];
      };
      alpha_customer_profile: { Args: { target: string }; Returns: {
        name: string; whatsapp: string; revision: number; fields: Record<string,string>; archived: boolean;
        can_edit: boolean; can_archive: boolean; device_count: number; order_count: number;
        orders: { id: string; number: string; received_at: string }[];
      } };
      alpha_update_customer: { Args: { target: string; expected: number; action: string;
        customer_name: string; phone: string; fields: Record<string,string> }; Returns: undefined };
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
// Keep this promise on the current Astro request. Never share permissions across sessions.
export function menuAccess(locals: App.Locals) {
  return locals.menuAccess ??= (async () => {
    const { data, error } = await locals.staffClient!.rpc('alpha_business_capabilities');
    return error ? null : data;
  })().catch(() => null);
}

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

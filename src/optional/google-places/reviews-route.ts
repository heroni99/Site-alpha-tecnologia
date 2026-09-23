import type { APIRoute } from 'astro';
import { getSecret } from 'astro:env/server';
import { normalizeGoogleReviews } from '../../lib/google-reviews';

// Integração arquivada: este arquivo não está em src/pages e não cria rota pública.
// Reativar somente após nova decisão sobre custos, políticas e credenciais.

export const prerender = false;

const fieldMask = [
  'rating',
  'userRatingCount',
  'googleMapsUri',
  'attributions',
  'reviews.rating',
  'reviews.text',
  'reviews.originalText',
  'reviews.relativePublishTimeDescription',
  'reviews.publishTime',
  'reviews.authorAttribution',
  'reviews.googleMapsUri',
  'reviews.visitDate',
].join(',');

const jsonHeaders = {
  'Content-Type': 'application/json; charset=utf-8',
  'Cache-Control': 'no-store',
};

function unavailable(status: number): Response {
  return new Response(JSON.stringify({ error: 'reviews_unavailable' }), {
    status,
    headers: jsonHeaders,
  });
}

export const GET: APIRoute = async () => {
  const apiKey = getSecret('GOOGLE_PLACES_API_KEY')?.trim();
  const placeId = getSecret('GOOGLE_PLACE_ID')?.trim();

  if (!apiKey || !placeId) {
    return unavailable(503);
  }

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 5000);

  try {
    const url = new URL(`https://places.googleapis.com/v1/places/${encodeURIComponent(placeId)}`);
    url.searchParams.set('languageCode', 'pt-BR');

    const upstream = await fetch(url, {
      headers: {
        'X-Goog-Api-Key': apiKey,
        'X-Goog-FieldMask': fieldMask,
      },
      signal: controller.signal,
      cache: 'no-store',
    });

    if (!upstream.ok) return unavailable(upstream.status === 429 ? 503 : 502);

    const normalized = normalizeGoogleReviews(await upstream.json() as unknown);
    if (!normalized) return unavailable(502);

    return new Response(JSON.stringify(normalized), { status: 200, headers: jsonHeaders });
  } catch {
    return unavailable(controller.signal.aborted ? 504 : 503);
  } finally {
    clearTimeout(timeout);
  }
};

export const ALL: APIRoute = () => new Response(JSON.stringify({ error: 'method_not_allowed' }), {
  status: 405,
  headers: { ...jsonHeaders, Allow: 'GET' },
});

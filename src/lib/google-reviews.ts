import type { GoogleReviewsData, ReviewAttribution, ReviewItem } from '../types/reviews';

function record(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

function text(value: unknown): string | undefined {
  return typeof value === 'string' && value.trim() ? value.trim() : undefined;
}

function httpsUrl(value: unknown): string | undefined {
  const candidate = text(value);
  if (!candidate) return undefined;

  try {
    const url = new URL(candidate);
    return url.protocol === 'https:' ? url.href : undefined;
  } catch {
    return undefined;
  }
}

function googleMapsUrl(value: unknown): string | undefined {
  const candidate = httpsUrl(value);
  if (!candidate) return undefined;
  const hostname = new URL(candidate).hostname;
  return hostname === 'google.com' || hostname === 'www.google.com' ||
    hostname === 'maps.google.com' || hostname === 'maps.app.goo.gl'
    ? candidate
    : undefined;
}

function avatarUrl(value: unknown): string | undefined {
  const candidate = httpsUrl(value);
  if (!candidate) return undefined;
  const hostname = new URL(candidate).hostname;
  return hostname === 'googleusercontent.com' || hostname.endsWith('.googleusercontent.com')
    ? candidate
    : undefined;
}

function validRating(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) && value >= 1 && value <= 5
    ? value
    : null;
}

function normalizeVisitDate(value: unknown): string | undefined {
  const date = record(value);
  const year = date?.year;
  const month = date?.month;
  return Number.isInteger(year) && typeof year === 'number' && year > 0 &&
    Number.isInteger(month) && typeof month === 'number' && month >= 1 && month <= 12
    ? `${String(month).padStart(2, '0')}/${year}`
    : undefined;
}

function normalizeReview(value: unknown): ReviewItem | null {
  const review = record(value);
  const author = record(review?.authorAttribution);
  const authorName = text(author?.displayName);
  const rating = validRating(review?.rating);
  const reviewUrl = googleMapsUrl(review?.googleMapsUri);

  if (!review || !authorName || rating === null || !Number.isInteger(rating) || !reviewUrl) return null;

  const localizedText = text(record(review.text)?.text);
  const originalText = text(record(review.originalText)?.text);
  const publishedAt = text(review.publishTime);

  return {
    author: authorName,
    rating,
    text: localizedText,
    period: text(review.relativePublishTimeDescription),
    publishedAt: publishedAt && !Number.isNaN(Date.parse(publishedAt)) ? publishedAt : undefined,
    avatarUrl: avatarUrl(author?.photoUri),
    authorUrl: googleMapsUrl(author?.uri),
    reviewUrl,
    visitDate: normalizeVisitDate(review.visitDate),
    translated: Boolean(localizedText && originalText && localizedText !== originalText),
  };
}

function normalizeAttributions(value: unknown): ReviewAttribution[] {
  if (!Array.isArray(value)) return [];
  return value.flatMap((item): ReviewAttribution[] => {
    const attribution = record(item);
    const name = text(attribution?.provider);
    return name ? [{ name, url: httpsUrl(attribution?.providerUri) }] : [];
  });
}

export function normalizeGoogleReviews(value: unknown): GoogleReviewsData | null {
  const place = record(value);
  const placeUrl = googleMapsUrl(place?.googleMapsUri);
  if (!place || !placeUrl) return null;

  const rating = validRating(place.rating);
  const totalReviews = typeof place.userRatingCount === 'number' &&
    Number.isSafeInteger(place.userRatingCount) && place.userRatingCount >= 0
    ? place.userRatingCount
    : null;
  const reviews = Array.isArray(place.reviews)
    ? place.reviews.slice(0, 5).map(normalizeReview).filter((review): review is ReviewItem => review !== null)
    : [];
  if (rating === null && totalReviews === null && !Array.isArray(place.reviews)) return null;

  return {
    rating,
    totalReviews,
    googleMapsUrl: placeUrl,
    reviews,
    attributions: normalizeAttributions(place.attributions),
  };
}

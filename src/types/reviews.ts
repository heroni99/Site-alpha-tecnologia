export interface ReviewItem {
  readonly author: string;
  readonly rating: number;
  readonly text?: string;
  readonly period?: string;
  readonly publishedAt?: string;
  readonly avatarUrl?: string;
  readonly authorUrl?: string;
  readonly reviewUrl: string;
  readonly visitDate?: string;
  readonly translated?: boolean;
}

export interface ReviewAttribution {
  readonly name: string;
  readonly url?: string;
}

export interface GoogleReviewsData {
  readonly rating: number | null;
  readonly totalReviews: number | null;
  readonly googleMapsUrl: string;
  readonly reviews: readonly ReviewItem[];
  readonly attributions: readonly ReviewAttribution[];
}

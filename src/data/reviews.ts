export interface ManualReview {
  readonly name: string;
  readonly rating: 1 | 2 | 3 | 4 | 5;
  readonly text: string;
  readonly period?: string;
  readonly date?: string;
  readonly url?: string;
}

// Adicione somente avaliações reais, com texto e autoria conferidos.
export const manualReviews: readonly ManualReview[] = [];

import type { ImageMetadata } from 'astro';

export interface BrandLogo {
  readonly src: ImageMetadata;
  readonly alt: string;
}

// Ao receber a logo oficial, importe-a de src/assets/images/brand/.
export const brandLogo: BrandLogo | null = null;

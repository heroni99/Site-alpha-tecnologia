import type { ImageMetadata } from 'astro';
import alphaEagle from '../assets/images/brand/alpha-eagle.png';

export interface HeroPhoto {
  readonly src: ImageMetadata;
  readonly alt: string;
}

export const heroPhoto: HeroPhoto | null = {
  src: alphaEagle,
  alt: 'Símbolo da águia da Alpha Tecnologia',
};

import type { ImageMetadata } from 'astro';
import controller from '../assets/images/brand/controle-alpha.webp';

export interface HeroPhoto {
  readonly src: ImageMetadata;
  readonly alt: string;
}

export const heroPhoto: HeroPhoto | null = {
  src: controller,
  alt: 'Ilustração de um controle desmontado, com a placa e os analógicos à vista',
};

import type { ImageMetadata } from 'astro';
import celularTela from '../assets/images/carousel/carousel-celular-tela-01.png';
import notebookUpgrade from '../assets/images/carousel/carousel-notebook-upgrade-01.png';
import consoleLimpeza from '../assets/images/carousel/carousel-console-limpeza-01.png';
import controleTmr from '../assets/images/carousel/carousel-controle-tmr-01.png';
import notebookDobradica from '../assets/images/carousel/carousel-notebook-dobradica-01.png';
import interiorLoja from '../assets/images/store/interior-loja-01.png';

export interface CarouselPhoto {
  src: ImageMetadata;
  alt: string;
}

export const carouselPhotos: CarouselPhoto[] = [
  { src: celularTela, alt: 'Celular aberto durante troca de tela na bancada técnica' },
  { src: notebookUpgrade, alt: 'Notebook aberto durante instalação de SSD e memória' },
  { src: consoleLimpeza, alt: 'Limpeza interna de console com pincel' },
  { src: controleTmr, alt: 'Placa de controle com analógicos TMR na bancada' },
  { src: notebookDobradica, alt: 'Reparo da dobradiça de um notebook' },
  { src: interiorLoja, alt: 'Interior da loja da Alpha Tecnologia em Araçatuba' },
];

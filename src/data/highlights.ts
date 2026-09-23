import type { ImageMetadata } from 'astro';
import notebookDobradica from '../assets/images/services/notebook-dobradica-01.png';
import controleTmr from '../assets/images/services/controle-tmr-01.png';
import consoleLimpeza from '../assets/images/services/console-limpeza-01.jpg';
import notebookUpgrade from '../assets/images/incoming/notebook-upgrade-01.png';

export interface HighlightPhoto {
  readonly src: ImageMetadata;
  readonly alt: string;
  readonly square?: boolean;
}

export interface Highlight {
  readonly id: string;
  readonly title: string;
  readonly description: string;
  readonly photo?: HighlightPhoto;
}

export const highlights: readonly Highlight[] = [
  {
    id: 'dobradica-e-carcaca',
    title: 'Reparo de dobradiça e carcaça',
    description: 'Recuperação da estrutura do notebook, regulagem das dobradiças e revisão do equipamento.',
    photo: { src: notebookDobradica, alt: 'Detalhe de reparo na dobradiça de um notebook' },
  },
  {
    id: 'analogicos-tmr',
    title: 'Analógicos TMR',
    description: 'Tecnologia magnética moderna utilizada em controles compatíveis para substituir analógicos com problemas de drift.',
    photo: { src: controleTmr, alt: 'Placa de controle e analógicos TMR sobre a bancada', square: true },
  },
  {
    id: 'limpeza-de-consoles',
    title: 'Limpeza de consoles',
    description: 'Limpeza interna e troca de pasta térmica em PS4, PS5 e Xbox.',
    photo: { src: consoleLimpeza, alt: 'Console aberto durante limpeza do sistema de ventilação' },
  },
  {
    id: 'upgrade-de-notebook-e-computador',
    title: 'Upgrade de notebook e computador',
    description: 'Instalação de SSD e memória RAM para melhorar o desempenho do equipamento.',
    photo: { src: notebookUpgrade, alt: 'Notebook aberto com SSD e memória RAM para upgrade', square: true },
  },
];

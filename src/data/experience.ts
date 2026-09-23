export interface Benefit {
  readonly title: string;
  readonly description: string;
}

export const benefits: readonly Benefit[] = [
  {
    title: 'AGILIDADE',
    description: 'Sabemos que ficar sem seu equipamento pode atrapalhar sua rotina. Por isso buscamos agilizar o diagnóstico e o reparo.',
  },
  {
    title: 'BUSCAMOS E ENTREGAMOS',
    description: 'Consulte a disponibilidade de coleta e entrega em Araçatuba e cidades da região.',
  },
  {
    title: 'TRANSPARÊNCIA',
    description: 'Explicamos o problema e o serviço necessário antes da execução.',
  },
  {
    title: 'GARANTIA',
    description: 'Os serviços realizados possuem garantia conforme o reparo executado.',
  },
];

export const processSteps: readonly string[] = [
  'Entre em contato.',
  'Conte o problema.',
  'Traga o equipamento ou consulte nossa coleta.',
  'Fazemos a análise.',
  'Você recebe o orçamento.',
  'Após a aprovação realizamos o serviço.',
];

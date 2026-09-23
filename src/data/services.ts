export interface ServiceCategory {
  readonly id: string;
  readonly name: string;
  readonly items: readonly string[];
}

export const serviceCategories: readonly ServiceCategory[] = [
  {
    id: 'celulares',
    name: 'CELULARES',
    items: ['Troca de tela', 'Bateria', 'Conector de carga', 'Reparos gerais'],
  },
  {
    id: 'notebooks',
    name: 'NOTEBOOKS',
    items: [
      'Reparo de dobradiça',
      'Reparo de carcaça',
      'Troca de teclado',
      'Troca de tela',
      'Bateria',
      'Conector de carga',
      'Limpeza interna',
      'Pasta térmica',
      'Upgrade',
    ],
  },
  {
    id: 'computadores',
    name: 'COMPUTADORES',
    items: [
      'Diagnóstico',
      'Manutenção',
      'Limpeza',
      'Montagem',
      'Upgrade',
      'Melhoria de desempenho',
    ],
  },
  {
    id: 'consoles',
    name: 'CONSOLES',
    items: ['PlayStation', 'Xbox', 'Limpeza interna', 'Pasta térmica', 'Reparos'],
  },
  {
    id: 'controles',
    name: 'CONTROLES',
    items: [
      'Analógicos TMR',
      'Reparo de drift',
      'Botões',
      'Gatilhos',
      'Membranas',
      'Limpeza',
      'Reforma',
    ],
  },
  {
    id: 'upgrades',
    name: 'UPGRADES',
    items: ['SSD', 'Memória RAM', 'Melhoria de desempenho'],
  },
];

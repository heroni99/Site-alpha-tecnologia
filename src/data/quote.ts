export const quoteEquipment = ['Celular', 'Notebook', 'Computador', 'Console', 'Controle', 'Outro'] as const;

export type QuoteEquipment = (typeof quoteEquipment)[number];

export const quoteProblems: Record<QuoteEquipment, readonly string[]> = {
  Celular: ['Tela quebrada', 'Bateria', 'Conector de carga', 'Não liga', 'Outro problema'],
  Notebook: ['Está lento', 'Não liga', 'Dobradiça / carcaça', 'Tela', 'Teclado', 'Upgrade SSD / RAM', 'Limpeza / aquecimento', 'Outro problema'],
  Computador: ['Não liga', 'Está lento', 'Limpeza', 'Upgrade', 'Problema de vídeo', 'Outro problema'],
  Console: ['Superaquecimento / limpeza', 'Não liga', 'Fonte', 'Conector USB', 'Outro problema'],
  Controle: ['Drift no analógico', 'Analógico TMR', 'LB / RB', 'Gatilhos', 'Bateria', 'Outro problema'],
  Outro: ['Outro problema'],
};

export const serviceQuoteEquipment: Readonly<Record<string, QuoteEquipment | undefined>> = {
  celulares: 'Celular',
  notebooks: 'Notebook',
  computadores: 'Computador',
  consoles: 'Console',
  controles: 'Controle',
};

export const serviceAnalyticsIds: Readonly<Record<string, string | undefined>> = {
  celulares: 'service_cellphone',
  notebooks: 'service_notebook',
  consoles: 'service_console',
  controles: 'service_controller',
};

export const highlightQuotePresets: Readonly<Record<string, { equipment: QuoteEquipment; problem: string } | undefined>> = {
  'dobradica-e-carcaca': { equipment: 'Notebook', problem: 'Dobradiça / carcaça' },
  'analogicos-tmr': { equipment: 'Controle', problem: 'Analógico TMR' },
  'limpeza-de-consoles': { equipment: 'Console', problem: 'Superaquecimento / limpeza' },
};

export const highlightAnalyticsIds: Readonly<Record<string, string | undefined>> = {
  'dobradica-e-carcaca': 'service_notebook',
  'analogicos-tmr': 'service_controller',
  'limpeza-de-consoles': 'service_console',
};

export function isQuoteEquipment(value: string): value is QuoteEquipment {
  return quoteEquipment.some((equipment) => equipment === value);
}

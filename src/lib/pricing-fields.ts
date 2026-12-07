export const pricingMethods: Record<string,string> = {
  fixed: 'Preço fixo', multiplier: 'Multiplicador sobre a base', cost_labor: 'Custo mais mão de obra',
  multiplier_labor: 'Multiplicador mais mão de obra', margin: 'Margem sobre a venda',
  markup: 'Acréscimo sobre o custo', range: 'Preço por faixa', complexity: 'Preço por complexidade',
  hourly: 'Hora técnica', manual: 'Valor manual', combined: 'Base multiplicada mais valor fixo',
};

export const pricingComponents: Record<string,string> = {
  part:'Peça', shipping:'Frete', labor:'Mão de obra', supplies:'Insumos', variable:'Despesas variáveis',
  tax:'Impostos em reais', card:'Taxas de cartão em reais', platform:'Taxas de plataforma em reais', reserve:'Reserva',
};

export const pricingScopes: Record<string,string> = {
  brand:'Marca', model:'Modelo', part_type:'Tipo de peça', quality:'Qualidade', supplier:'Fornecedor', complexity:'Complexidade',
};

export function decimalInput(value: string, places: number, maximum: number) {
  const normalized = value.trim().replace(',', '.');
  if (!/^[0-9]{1,9}(?:\.[0-9]{1,4})?$/.test(normalized)) throw new Error('Valor inválido');
  const [integer, fractional = ''] = normalized.split('.');
  if (fractional.length > places) throw new Error('Precisão inválida');
  const scaled = Number(integer) * 10 ** places + Number(fractional.padEnd(places, '0'));
  if (!Number.isSafeInteger(scaled) || scaled > maximum) throw new Error('Valor fora do limite');
  return scaled;
}

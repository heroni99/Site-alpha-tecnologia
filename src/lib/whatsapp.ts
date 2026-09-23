import { siteConfig } from '../config/site';
import { quoteProblems, type QuoteEquipment } from '../data/quote';

function whatsappUrl(message: string): string {
  const url = new URL(`https://wa.me/${siteConfig.whatsapp}`);
  url.searchParams.set('text', message);
  return url.toString();
}

export function getWhatsAppUrl(service?: string): string {
  const serviceName = service?.trim();

  if (serviceName && /[<>\u0000-\u001F\u007F]/u.test(serviceName)) {
    throw new TypeError('O nome do serviço deve ser texto simples.');
  }

  const message = serviceName
    ? `${siteConfig.defaultWhatsappMessage} Serviço: ${serviceName}`
    : siteConfig.defaultWhatsappMessage;

  return whatsappUrl(message);
}

export function getQuoteWhatsAppUrl(equipment: QuoteEquipment, problem?: string, model?: string): string {
  if (problem && !quoteProblems[equipment].includes(problem)) {
    throw new TypeError('O problema deve pertencer ao equipamento selecionado.');
  }

  const cleanModel = model?.replace(/[\u0000-\u001F\u007F*]/gu, ' ').replace(/\s+/gu, ' ').trim().slice(0, 100);
  const lines = [
    `Olá! Vim pelo site da ${siteConfig.name}.`,
    '',
    `Preciso de atendimento para um *${equipment}*.`,
  ];

  if (cleanModel || problem) lines.push('');
  if (cleanModel) lines.push(`Modelo: *${cleanModel}*`);
  if (problem) lines.push(`Problema: *${problem}*.`);

  return whatsappUrl(lines.join('\n'));
}

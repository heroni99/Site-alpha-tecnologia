import { siteConfig } from '../config/site';

const businessTime = new Intl.DateTimeFormat('en-US', {
  timeZone: siteConfig.timezone,
  weekday: 'short',
  hour: '2-digit',
  minute: '2-digit',
  hourCycle: 'h23',
});

function toMinutes(time: string): number {
  const [hour, minute] = time.split(':').map(Number);
  return (hour ?? NaN) * 60 + (minute ?? NaN);
}

export type BusinessStatus = 'open' | 'closed' | 'unknown';

export function getBusinessStatusAt(date: Date = new Date()): BusinessStatus {
  const parts = businessTime.formatToParts(date);
  const weekday = parts.find((part) => part.type === 'weekday')?.value;
  const hour = Number(parts.find((part) => part.type === 'hour')?.value);
  const minute = Number(parts.find((part) => part.type === 'minute')?.value);

  const schedule = weekday === 'Sat'
    ? siteConfig.openingHours.saturday
    : weekday && ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'].includes(weekday)
      ? siteConfig.openingHours.weekdays
      : undefined;

  if (!schedule || !Number.isFinite(hour) || !Number.isFinite(minute)) return 'unknown';

  const [opens = '', closes = ''] = schedule.split(' - ');
  const current = hour * 60 + minute;
  return current >= toMinutes(opens) && current < toMinutes(closes) ? 'open' : 'closed';
}

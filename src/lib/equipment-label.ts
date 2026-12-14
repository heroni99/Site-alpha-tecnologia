export function equipmentLabel(value: string) {
  return value.trim().replace(/^não informad[ao]\s+/i, '').replace(/^(.+)\s+\1$/i, '$1') || '—';
}

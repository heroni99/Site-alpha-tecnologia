export const orderPhotoBucket = 'alpha-order-evidence';
export const orderPhotoLimit = 3 * 1024 * 1024;
export const orderIdentifier = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i;

export function orderPhotoMime(bytes: Uint8Array) {
  const starts = (signature: number[]) => signature.every((byte,i) => bytes[i] === byte);
  if (starts([255,216,255]) && bytes.at(-2) === 255 && bytes.at(-1) === 217) return 'image/jpeg';
  if (starts([137,80,78,71,13,10,26,10]) && bytes.length >= 33) return 'image/png';
  if (starts([82,73,70,70]) && bytes.length >= 16 && bytes[8] === 87 && bytes[9] === 69 && bytes[10] === 66 && bytes[11] === 80) return 'image/webp';
  return null;
}

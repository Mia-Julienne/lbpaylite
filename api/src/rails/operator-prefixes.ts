/** Prefixes identify the original allocation; number portability can change the current carrier. */
export const OPERATOR_PREFIXES = {
  mtn: ['67', '650', '651', '652', '653', '654', '680', '681', '682', '683'],
  orange: [
    '69',
    '655',
    '656',
    '657',
    '658',
    '659',
    '640',
    '641',
    '642',
    '686',
    '687',
    '688',
    '689',
  ],
} as const;

export function normalizeCameroonPhone(phone: string): string {
  const compact = phone.replace(/[\s()-]/g, '').replace(/^\+/, '');
  const national = compact.startsWith('237') ? compact.slice(3) : compact;
  if (!/^\d{9}$/.test(national)) {
    throw new Error('Phone must be a Cameroon number with 9 national digits');
  }
  return `237${national}`;
}

export function detectCameroonNetwork(phone: string): 'mtn' | 'orange' | null {
  let normalized: string;
  try {
    normalized = normalizeCameroonPhone(phone);
  } catch {
    return null;
  }
  const national = normalized.slice(3);
  if (OPERATOR_PREFIXES.mtn.some((prefix) => national.startsWith(prefix))) return 'mtn';
  if (OPERATOR_PREFIXES.orange.some((prefix) => national.startsWith(prefix))) return 'orange';
  return null;
}

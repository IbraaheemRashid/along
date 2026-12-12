export const LEGAL_ROUTES = ['privacy', 'terms', 'eula', 'support'];

const ROUTE_MAP = new Map([
  ['', 'home'],
  ['/', 'home'],
  ['/privacy', 'privacy'],
  ['/legal/privacy', 'privacy'],
  ['/terms', 'terms'],
  ['/legal/terms', 'terms'],
  ['/eula', 'eula'],
  ['/legal/eula', 'eula'],
  ['/support', 'support'],
]);

function normalizePath(raw) {
  const cleaned = String(raw || '').trim().toLowerCase().replace(/\/+$/, '');
  if (!cleaned || cleaned === '/') return '/';
  return cleaned.startsWith('/') ? cleaned : `/${cleaned}`;
}

export function resolveRoute(pathname = '/', hash = '') {
  const rawHash = String(hash || '').trim();
  if (rawHash) {
    const stripped = rawHash.replace(/^#/, '');
    if (stripped.startsWith('/') || LEGAL_ROUTES.includes(stripped.toLowerCase())) {
      const fromHash = ROUTE_MAP.get(normalizePath(stripped));
      if (fromHash) return fromHash;
    }
  }
  return ROUTE_MAP.get(normalizePath(pathname)) || 'home';
}

export function routePath(route) {
  return LEGAL_ROUTES.includes(route) ? `/${route}` : '/';
}

export function routeTitle(route) {
  switch (route) {
    case 'privacy': return 'Privacy Policy — Along';
    case 'terms': return 'Terms of Service — Along';
    case 'eula': return 'End-User License Agreement — Along';
    case 'support': return 'Support — Along';
    default: return 'Along — Peptide Protocol Tracker';
  }
}

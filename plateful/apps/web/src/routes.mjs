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

function normalizeBase(raw) {
  const cleaned = String(raw || '/').trim().replace(/^\/+|\/+$/g, '');
  return cleaned ? `/${cleaned.toLowerCase()}` : '';
}

function normalizePath(raw, base = '/') {
  let cleaned = String(raw || '').trim().toLowerCase().replace(/\/+$/, '');
  if (!cleaned || cleaned === '/') return '/';
  if (!cleaned.startsWith('/')) cleaned = `/${cleaned}`;
  const prefix = normalizeBase(base);
  if (prefix && (cleaned === prefix || cleaned.startsWith(`${prefix}/`))) {
    cleaned = cleaned.slice(prefix.length) || '/';
  }
  return cleaned;
}

export function resolveRoute(pathname = '/', hash = '', base = '/') {
  const rawHash = String(hash || '').trim();
  if (rawHash) {
    const stripped = rawHash.replace(/^#/, '');
    if (stripped.startsWith('/') || LEGAL_ROUTES.includes(stripped.toLowerCase())) {
      const fromHash = ROUTE_MAP.get(normalizePath(stripped, base));
      if (fromHash) return fromHash;
    }
  }
  return ROUTE_MAP.get(normalizePath(pathname, base)) || 'home';
}

export function routePath(route, base = '/') {
  const prefix = normalizeBase(base);
  const suffix = LEGAL_ROUTES.includes(route) ? `/${route}` : '/';
  if (!prefix) return suffix;
  return suffix === '/' ? `${prefix}/` : `${prefix}${suffix}`;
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

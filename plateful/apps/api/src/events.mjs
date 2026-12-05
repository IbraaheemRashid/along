import { APIError, exactKeys } from './http.mjs';

// Peptide-tracker client events only. Never accept peptide names, doses, notes,
// injection sites, weight values or other health details.
const milestones = new Set([
  'app_opened', 'setup_completed', 'first_log', 'week_two_return', 'paywall_viewed', 'purchase_completed',
]);
const eventNames = new Set([
  ...milestones,
  'setup_step_viewed',
  'dose_logged',
  'peptide_added',
  'reminder_enabled',
  'error',
]);
const metadata = {
  platform: new Set(['ios', 'web']),
  feature: new Set(['setup', 'paywall', 'protocol', 'dose', 'reminders', 'progress', 'settings']),
  surface: new Set(['welcome', 'setup', 'paywall', 'today', 'protocol', 'progress', 'settings']),
  result: new Set(['success', 'empty', 'cancelled', 'failure']),
};

export function validateEvent(input, now = new Date()) {
  exactKeys(input, ['name', 'properties']);
  if (!eventNames.has(input.name)) {
    throw new APIError(400, 'invalid_event', 'This client event is not supported.');
  }
  const properties = input.properties ?? {};
  exactKeys(properties, Object.keys(metadata));
  for (const [key, value] of Object.entries(properties)) {
    if (!metadata[key].has(value)) throw new APIError(400, 'invalid_event_properties', 'Only predefined event metadata is accepted.');
  }
  return { id: crypto.randomUUID(), timestamp: now.toISOString(), name: input.name, ...properties };
}

// The local demo also accepts legacy preview events. Only the six iOS
// milestones with their platform label cross the live ingestion boundary.
export function validateMilestone(input) {
  exactKeys(input, ['name', 'properties']);
  exactKeys(input.properties, ['platform']);
  if (!milestones.has(input.name) || input.properties.platform !== 'ios') {
    throw new APIError(400, 'invalid_event', 'Unsupported app milestone.');
  }
  return validateEvent(input);
}

export function analyticsConfigured(env) {
  return ['staging', 'production'].includes(env.APP_ENV) && env.TINYBIRD_ENABLED === 'true' && !!env.TINYBIRD_APPEND_TOKEN;
}

export async function sendToTinybird(events, env, fetcher = fetch) {
  if (!analyticsConfigured(env)) {
    throw new APIError(503, 'analytics_not_configured', 'Analytics ingestion is not configured.');
  }
  let base;
  try { base = new URL(env.TINYBIRD_API_URL); } catch { throw new APIError(503, 'analytics_not_configured', 'Configure a Tinybird regional endpoint.'); }
  if (base.protocol !== 'https:' || !/^api(?:\.[a-z0-9-]+){0,2}\.tinybird\.co$/.test(base.hostname)
      || base.username || base.password || base.port || base.pathname !== '/' || base.search || base.hash
      || !/^[a-zA-Z0-9_]{1,64}$/.test(env.TINYBIRD_DATASOURCE || '') || !Array.isArray(events) || events.length === 0 || events.length > 100) {
    throw new APIError(503, 'analytics_not_configured', 'Configure a Tinybird regional endpoint and data source.');
  }
  const safeEvents = events.map(event => {
    exactKeys(event, ['id', 'timestamp', 'name', ...Object.keys(metadata)]);
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(event.id || '')
        || typeof event.timestamp !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(event.timestamp)
        || !Number.isFinite(Date.parse(event.timestamp))) {
      throw new APIError(400, 'invalid_event', 'Invalid queued event.');
    }
    const properties = Object.fromEntries(Object.keys(metadata).filter(k => k in event).map(k => [k, event[k]]));
    const valid = validateMilestone({ name: event.name, properties });
    return { ...valid, id: event.id, timestamp: event.timestamp };
  });
  const url = new URL('/v0/events', base);
  url.searchParams.set('name', env.TINYBIRD_DATASOURCE);
  url.searchParams.set('wait', 'true');
  const result = await fetcher(url, {
    method: 'POST', headers: { 'authorization': `Bearer ${env.TINYBIRD_APPEND_TOKEN}`, 'content-type': 'application/x-ndjson' },
    body: safeEvents.map(event => JSON.stringify(event)).join('\n') + '\n',
    redirect: 'error', signal: AbortSignal.timeout(15000),
  });
  const receipt = result.status === 200 ? await result.json().catch(() => null) : null;
  if (receipt?.successful_rows !== events.length || receipt?.quarantined_rows !== 0) throw new APIError(502, 'analytics_unavailable', 'Analytics ingestion is unavailable.');
}

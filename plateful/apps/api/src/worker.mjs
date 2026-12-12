import { APIError, checkOrigin, isLocalDemo, json, readJSON } from './http.mjs';
import { ask, isAskConfigured } from './ask.mjs';
import { anonymousSession } from './auth.mjs';
import { entitlements, billingWebhook, billingLiveConfigured } from './billing.mjs';
import { journey, saveCheckIn, saveMilestone, reflect } from './journal.mjs';
import { analyticsConfigured, sendToTinybird, validateEvent, validateMilestone } from './events.mjs';
import { joinWaitlist, pruneWaitlist, waitlistConfigured } from './waitlist.mjs';

const routes = new Map([
  ['/ask', 'POST'], ['/health', 'GET'], ['/api/auth/sign-in/anonymous', 'POST'],
  ['/me/entitlements', 'GET'], ['/journey', 'GET'], ['/check-ins', 'POST'],
  ['/milestones', 'POST'], ['/weekly-reflection', 'POST'], ['/events', 'POST'],
  ['/waitlist', 'POST'], ['/webhooks/superwall', 'POST'], ['/webhooks/stripe', 'POST'],
  ['/.well-known/apple-app-site-association', 'GET'],
]);

function appleAppSiteConfig(env) {
  const teamId = typeof env.APPLE_TEAM_ID === 'string' ? env.APPLE_TEAM_ID.trim() : '';
  const bundleId = typeof env.APPLE_BUNDLE_ID === 'string' && env.APPLE_BUNDLE_ID.trim()
    ? env.APPLE_BUNDLE_ID.trim()
    : 'dev.along.prototype';
  if (!/^[A-Z0-9]{10}$/.test(teamId) || !/^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$/.test(bundleId)) {
    return null;
  }
  return `${teamId}.${bundleId}`;
}

function appleAppSiteAssociation(env) {
  const appId = appleAppSiteConfig(env);
  if (!appId) throw new APIError(404, 'not_found', 'Route not found.');
  return json({
    applinks: {
      details: [
        {
          appIDs: [appId],
          components: [
            { '/': '/app/*', comment: 'Along deep links' },
            { '/': '/invite/*', comment: 'Along invite links' },
          ],
        },
      ],
    },
    webcredentials: {
      apps: [appId],
    },
  });
}

async function route(request, env) {
  const { pathname } = new URL(request.url);
  const method = routes.get(pathname);
  if (!method) throw new APIError(404, 'not_found', 'Route not found.');
  if (request.method !== method) return json({ error: 'method_not_allowed', message: 'Method not allowed.' }, 405, { allow: method });
  switch (pathname) {
    case '/ask': return ask(request, env);
    case '/health': {
      const demo = isLocalDemo(request, env);
      if (demo) {
        return json({
          service: 'along-api', version: 1, mode: 'demo',
          status: 'ok', liveReady: false,
          notice: 'Local sample data; no live AI, billing or account.',
        }, 200);
      }
      const isLiveEnv = ['staging', 'production'].includes(env.APP_ENV);
      const features = {
        analytics: analyticsConfigured(env),
        ask: isAskConfigured(env),
        waitlist: waitlistConfigured(env),
        universalLinks: Boolean(appleAppSiteConfig(env)),
        billingWebhooks: billingLiveConfigured(env),
      };
      const liveReady = isLiveEnv && Object.values(features).some(Boolean);
      return json({
        service: 'along-api',
        version: 1,
        mode: liveReady ? env.APP_ENV : 'unconfigured',
        status: liveReady ? 'ok' : 'setup_required',
        liveReady,
        features,
        notice: liveReady
          ? 'Configured Along Worker services are active.'
          : 'Live app services are disabled.',
      }, liveReady ? 200 : 503);
    }
    case '/api/auth/sign-in/anonymous': return anonymousSession(request, env);
    case '/me/entitlements': return entitlements(request, env);
    case '/journey': return journey(request, env);
    case '/check-ins': return saveCheckIn(request, env);
    case '/milestones': return saveMilestone(request, env);
    case '/weekly-reflection': return reflect(request, env);
    case '/events': {
      if (isLocalDemo(request, env)) {
        validateEvent(await readJSON(request));
        return json({ mode: 'demo', accepted: true, stored: false, notice: 'Validated locally; no analytics were sent or stored.' }, 202);
      }
      if (!analyticsConfigured(env)) throw new APIError(503, 'analytics_not_configured', 'Analytics ingestion is not configured.');
      const event = validateMilestone(await readJSON(request, 1024));
      await sendToTinybird([event], env);
      return json({ accepted: true, stored: true });
    }
    case '/waitlist': return joinWaitlist(request, env);
    case '/webhooks/superwall': return billingWebhook('superwall', request, env);
    case '/webhooks/stripe': return billingWebhook('stripe', request, env);
    case '/.well-known/apple-app-site-association': return appleAppSiteAssociation(env);
  }
}

export default {
  async fetch(request, env = {}) {
    let cors = {};
    let response;
    try {
      cors = checkOrigin(request, env);
      if (request.method === 'OPTIONS') {
        if (!routes.has(new URL(request.url).pathname)) throw new APIError(404, 'not_found', 'Route not found.');
        response = new Response(null, { status: 204 });
      } else {
        response = await route(request, env);
      }
    } catch (error) {
      // Do not echo thrown provider/DB messages, input, tokens or stack traces.
      response = error instanceof APIError
        ? json({ error: error.code, message: error.message }, error.status)
        : json({ error: 'service_unavailable', message: 'Please try again. The service is unavailable.' }, 503);
    }
    const headers = new Headers(response.headers);
    for (const [key, value] of Object.entries(cors)) headers.set(key, value);
    headers.set('x-content-type-options', 'nosniff');
    headers.set('cache-control', 'no-store');
    return new Response(response.body, { status: response.status, headers });
  },
  async scheduled(_controller, env) {
    await pruneWaitlist(env);
  },
};

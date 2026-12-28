/**
 * The client id rule and the URL shape, in one place.
 *
 * Both surfaces in this package build URLs from a client id — the full-screen
 * one opens `/chat/{clientId}`, the embedded one puts the id on a script tag.
 * If they validated separately the two would drift, and the symptom would be
 * an id that opens fine full-screen and silently fails to embed.
 */

/** Where the hosted chat page and `widget.js` are served from. */
export const DEFAULT_BASE_URL = 'https://telybot.com';

/**
 * `tb_live_` followed by 8-48 hex characters, per CONTRACT.md.
 *
 * Anchored at both ends because the realistic failure is a copy-paste that
 * brought a trailing newline or a stray quote with it. An unanchored test
 * accepts that, and the id then goes into a URL that 404s — in front of a
 * customer, on a screen nobody on the team is looking at.
 */
const CLIENT_ID_PATTERN = /^tb_live_[0-9a-f]{8,48}$/;

/**
 * Returns the id, or throws.
 *
 * Throwing is deliberate, here and for a bad `baseUrl` (`normaliseBaseUrl`),
 * and nowhere else in this package. A malformed
 * client id is a mistake in the integrator's own source: it fails identically
 * on every run, so it surfaces on the first launch in development and can
 * never reach a customer. A failed page load is the opposite — a runtime
 * condition on someone's train commute — and must never throw. See `open()`
 * and `embedWidget()`, which both report failure by return value.
 */
export function assertClientId(clientId: string): string {
  if (typeof clientId !== 'string' || !CLIENT_ID_PATTERN.test(clientId)) {
    throw new Error(
      `[TelyBot] "${String(clientId)}" is not a Telybot client id. Expected ` +
        `tb_live_ followed by 8-48 hex characters. Copy it from Install in ` +
        `the Telybot dashboard: https://telybot.com/app/`,
    );
  }
  return clientId;
}

/**
 * A host on the developer's own network: localhost, `.local`, loopback,
 * private and link-local addresses. The same rule in every Telybot SDK.
 */
export function isLocalHost(host: string): boolean {
  const h = host.toLowerCase().replace(/^\[|\]$/g, '');
  if (h === 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) return true;
  // No leading zeros: a WebView reads `010.1.1.1` as octal, the public 8.1.1.1.
  const v4 = /^(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})$/.exec(h);
  if (v4) {
    const a = Number(v4[1]);
    const b = Number(v4[2]);
    return a === 127 || a === 10 || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) || (a === 169 && b === 254);
  }
  if (h.includes(':')) {
    return h === '::1' || /^f[cd][0-9a-f]{0,2}:/.test(h) || /^fe[89ab][0-9a-f]?:/.test(h);
  }
  return false;
}

/**
 * Trims a trailing slash so callers can pass either form, and refuses
 * anything that is not http(s).
 *
 * The scheme check is not pedantry: `baseUrl` is the one value here that
 * tends to arrive from an environment variable or a remote config, and
 * without the check a `javascript:` string would be handed straight to
 * `window.open` inside the host app.
 */
export function normaliseBaseUrl(baseUrl?: string): string {
  const raw = (baseUrl ?? '').trim();
  if (!raw) return DEFAULT_BASE_URL;

  let parsed: URL;
  try {
    parsed = new URL(raw);
  } catch {
    throw new Error(
      `[TelyBot] baseUrl "${raw}" is not an absolute URL. Pass something ` +
        `like "https://telybot.com", or omit it to use the default.`,
    );
  }
  if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') {
    throw new Error(`[TelyBot] baseUrl "${raw}" must be http or https.`);
  }
  // Plain http only for a server on the developer's own network: in a
  // released app it would carry the customer's messages in the clear
  // (CONTRACT.md, "The URL every SDK opens").
  if (parsed.protocol === 'http:' && !isLocalHost(parsed.hostname)) {
    throw new Error(
      `[TelyBot] baseUrl "${raw}": http:// is only for a server on your own ` +
        `network (localhost, a private address). Use https://${parsed.host}.`,
    );
  }
  // A query or a #fragment is refused rather than tolerated: both callers
  // append a path (`/chat/{id}`, `/widget.js`), so "https://host?x=1" would
  // build "https://host?x=1/chat/tb_live_…" — a URL nobody can see is wrong
  // until it 404s in front of a customer. CONTRACT.md: bad configuration
  // fails at init. The React Native SDK applies the same rule.
  if (parsed.search || parsed.hash || raw.endsWith('?') || raw.endsWith('#')) {
    throw new Error(
      `[TelyBot] baseUrl "${raw}" must not carry a query string or a ` +
        `#fragment: the chat path is appended to it. Pass an origin, ` +
        `optionally with a path prefix, such as "https://example.com/support".`,
    );
  }
  // Keep the path: a self-host may sit under a prefix such as
  // https://example.in/support, and dropping it would 404 every request.
  return raw.replace(/\/+$/, '');
}

/** The hosted chat page for a bot — the single URL every Telybot SDK opens. */
export function chatUrl(clientId: string, baseUrl?: string): string {
  return `${normaliseBaseUrl(baseUrl)}/chat/${assertClientId(clientId)}`;
}

/** The embeddable widget script for a deployment. */
export function widgetScriptUrl(baseUrl?: string): string {
  return `${normaliseBaseUrl(baseUrl)}/widget.js`;
}

/** The Capacitor bridge on `window`, or null on a plain web page and in SSR. */
export function capacitorBridge(): Record<string, any> | null {
  if (typeof window === 'undefined') return null;
  const bridge = (window as unknown as { Capacitor?: Record<string, any> }).Capacitor;
  return bridge ?? null;
}

/**
 * In the installed iOS or Android app. `window.Capacitor` alone does not say
 * so: the same app built for the web has it too.
 */
export function isNativePlatform(): boolean {
  const bridge = capacitorBridge();
  if (!bridge) return false;
  try {
    if (typeof bridge.isNativePlatform === 'function') return Boolean(bridge.isNativePlatform());
    return Boolean(bridge.isNative);
  } catch {
    return false;
  }
}

/** Console-only. Nothing in this package reports a runtime problem by throwing. */
export function warn(message: string, detail?: unknown): void {
  if (typeof console === 'undefined' || !console.warn) return;
  if (detail === undefined) console.warn(`[TelyBot] ${message}`);
  else console.warn(`[TelyBot] ${message}`, detail);
}

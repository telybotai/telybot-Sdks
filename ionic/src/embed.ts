/**
 * The embedded surface: the same `widget.js` script tag a Telybot customer
 * pastes into a website, injected into the Capacitor WebView's document.
 *
 * An Ionic or Capacitor app already IS a web view, so the plain script tag
 * works there unchanged, and for most apps it is the better answer — a
 * floating launcher over your own UI, no plugin, no navigation away from your
 * screens. This helper exists only so you do not have to hand-write the tag,
 * guess the injection point, or handle the double-embed case yourself.
 */
import { assertClientId, isNativePlatform, warn, widgetScriptUrl } from './config.js';

export interface EmbedOptions {
  /** From Install in the Telybot dashboard: `tb_live_…`. */
  clientId: string;
  /** Defaults to `https://telybot.com`. Set it for staging or a self-host. */
  baseUrl?: string;
}

/**
 * Your signed-in customer, for the embedded widget's `setVisitor`. Each is
 * optional; the chat drops one that does not look like what it claims — a
 * name of 1–80 characters on one line, a phone number with 8–15 digits, an
 * email up to 254 characters.
 */
export interface TelyBotVisitor {
  name?: string;
  phone?: string;
  email?: string;
}

/**
 * The controls `widget.js` publishes once it is running in the page.
 *
 * This is the widget's own API, not this package's — see `getEmbeddedWidget()`
 * for the one caveat that matters.
 */
export interface EmbeddedWidget {
  /** Opens the chat panel. */
  open(): void;
  /** Closes the panel, leaving the floating launcher. */
  close(): void;
  toggle(): void;
  readonly isOpen: boolean;
  /**
   * Puts a question in the chat's message box, unsent; true when it took it.
   * Absent on a widget older than October 2026, hence optional.
   */
  prefill?(question: string): boolean;
  /**
   * Closes the sheet the chat has open (an item, the cart, a booking) and
   * returns true; false when none is open. Route Capacitor's Android
   * `backButton` here first. Absent on a widget older than October 2026.
   */
  back?(): boolean;
  /**
   * Your signed-in customer — `{name, phone, email}`, each optional; `{}`
   * forgets them. Offered, never sent, in the forms that ask for them; true
   * when something usable was left. Absent on a widget older than October
   * 2026. The one way in for them: the full-screen `TelyBot.open()` does not
   * take them, as its link would keep them in the browser's history.
   */
  setVisitor?(details: TelyBotVisitor | null): boolean;
  /**
   * Your signed-in customer, PROVEN: a JWT your own server signed with the
   * bot's identity secret (Your bot → Actions → Security → Verified visitors), `sub`
   * = their id in your system, `exp` within thirty days; true when it was
   * taken. `''` or null forgets it. Absent on a widget older than October
   * 2026. Embedded widget only: the full-screen `TelyBot.open()` would keep
   * it in the browser's history.
   */
  identify?(token: string | null): boolean;
}

/**
 * Our own attribute, so `embedWidget()` can recognise the tag it added.
 *
 * Matching on `src` instead would also match a tag the developer pasted into
 * `index.html` by hand — which is a case we WANT to detect, and do, via the
 * `window.TelyBot` check below. Two different questions, two different tests.
 */
const SCRIPT_MARKER = 'data-telybot-embed';

/** The load in flight, so a second call waits for it rather than passing it. */
let loading: Promise<boolean> | null = null;

/**
 * Injects `<script src="{baseUrl}/widget.js" data-key="{clientId}" async>`
 * (in the installed app also `data-surface="capacitor"`, so the chat is
 * recorded as an app chat rather than a website one).
 *
 * Resolves `true` when the script has loaded and executed. That is not the
 * same as "the chat bubble is visible": the widget then fetches its own
 * config over the network, and can still decline to mount (a bot that is not
 * live, or an authorised-domains list that does not include this app's
 * origin). Failures after this point are reported in the console by the
 * widget, which never renders a broken bubble on someone's page.
 *
 * Resolves `false` instead of rejecting when the script cannot be fetched —
 * offline, blocked, wrong `baseUrl`. Nothing about a chat widget justifies
 * taking the host app down with it.
 *
 * A call made while the script is still loading gets that load's promise.
 *
 * Throws, at once, only for a malformed `clientId` or a refused `baseUrl`,
 * which are source-code errors that fail on the very first run. See
 * `assertClientId` and `normaliseBaseUrl`.
 */
export function embedWidget(options: EmbedOptions): Promise<boolean> {
  const clientId = assertClientId(options.clientId);
  const src = widgetScriptUrl(options.baseUrl);

  if (typeof document === 'undefined') {
    // Angular Universal and every other prerender step run this module with
    // no DOM. Failing the whole server render over a chat bubble would be a
    // poor trade, so this is a no-op there and the widget appears when the
    // page hydrates in the browser.
    warn('no document available — skipping the embed (server-side rendering?)');
    return Promise.resolve(false);
  }

  // Two ways the widget can already be present: we added the tag before, or
  // it is running. widget.js has its own double-embed guard, so a second tag
  // would be harmless but pointless — and a second network request.
  if (getEmbeddedWidget()) return Promise.resolve(true);
  if (loading) return loading;
  if (document.querySelector(`script[${SCRIPT_MARKER}]`)) return Promise.resolve(true);

  const load = new Promise<boolean>((resolve) => {
    const script = document.createElement('script');
    script.src = src;
    script.async = true;
    script.setAttribute('data-key', clientId);
    script.setAttribute(SCRIPT_MARKER, '');
    if (isNativePlatform()) script.setAttribute('data-surface', 'capacitor');

    script.addEventListener(
      'load',
      () => {
        loading = null;
        resolve(true);
      },
      { once: true },
    );
    script.addEventListener(
      'error',
      () => {
        // Remove the tag on the way out. Left in place it would satisfy the
        // idempotency check above and turn away every later retry, so one
        // failed load would mean no chat until the app restarts.
        script.remove();
        loading = null;
        warn(`could not load ${src} — chat is unavailable until it does.`);
        resolve(false);
      },
      { once: true },
    );

    (document.head || document.documentElement).appendChild(script);
  });
  loading = load;
  return load;
}

/**
 * The running widget's controls, or `null` if it is not in the page yet.
 *
 * Use it to open the chat from your own button instead of the floating
 * launcher.
 *
 * Two things to know. First, the object lives at `window.TelyBot`, which is
 * NOT this package's exported `TelyBot` — that one drives the full-screen
 * surface and the two share no state. Second, this can return non-null in the
 * gap between the script executing and the widget finishing its config fetch;
 * calling `open()` in that gap does nothing at all rather than erroring. If
 * you are wiring a button, the gap is over long before anyone can press it.
 */
export function getEmbeddedWidget(): EmbeddedWidget | null {
  if (typeof window === 'undefined') return null;
  type Loaded = EmbeddedWidget & { __loaded?: boolean };
  const w = window as unknown as { TelyBot?: Loaded };
  // `__loaded` is widget.js's own marker. Testing it, rather than testing for
  // the object, avoids mistaking some other `window.TelyBot` for the widget.
  const widget = w.TelyBot;
  return widget && widget.__loaded ? widget : null;
}

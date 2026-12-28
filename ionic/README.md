# @telybot/capacitor

**Most Ionic apps should just use the script tag.** An Ionic or Capacitor app is
already a web view, so the plain website widget runs inside it unchanged. No npm
package, no plugin, no native build step:

```html
<!-- src/index.html, before </body> -->
<script src="https://telybot.com/widget.js"
        data-key="tb_live_YOUR_CLIENT_ID" async></script>
```

Rebuild, run, and the launcher is there. That is the whole integration, and for
most apps it is the better one: the chat floats over your own screens, your
navigation keeps working behind it, and there is nothing to keep in sync.

This package exists for one case the script tag does not cover — when you want
the chat presented as a **separate full-screen surface** over your app rather
than embedded in your own DOM. It also ships a typed helper for the script tag
above, because that is still the right answer for most apps.

## What this actually is

Every Telybot SDK is a thin wrapper around one hosted chat page:

```
{baseUrl}/chat/{clientId}      baseUrl defaults to https://telybot.com
```

A `baseUrl` must be `https://`; `http://` is accepted only for a server on your
own network (localhost, a `.local` name, or a loopback, private or link-local
address) and throws for any other host (2.1.0).

There is no chat UI in this package. There is no native code in it either. The
full-screen surface hands that URL to the system browser view
(SFSafariViewController on iOS, Custom Tabs on Android) and the embedded surface
injects the same `widget.js` a Telybot customer pastes into a website. Both render
the one hosted chat page, which is why a change an owner makes in their
dashboard is live in your app immediately, with no release from you.

If "it's a web view" is a dealbreaker, it is better to know now than after you
ship. [CONTRACT.md](../CONTRACT.md) explains the trade in full.

## Install

```bash
npm install @telybot/capacitor
```

Zero dependencies. For the full-screen surface, also install the optional peer:

```bash
npm install @capacitor/browser && npx cap sync
```

It is optional in the real sense — without it the package falls back to
`window.open` and still works, with the limits noted under
[Full-screen](#option-2-full-screen) below.

There is nothing to import: on a device, `npx cap sync` is enough, and this
package picks the plugin up off the Capacitor bridge itself. On the web the
plugin is not used, even if your own code imports it: the chat opens in a new
browser tab, which is the customer's to close.

Get your client id from **Install** in the
[Telybot dashboard](https://telybot.com/app/).

## Option 1: embedded (recommended)

The typed equivalent of the script tag, for when you would rather configure the
client id in code than in `index.html`:

```ts
import { embedWidget } from '@telybot/capacitor';

// Once, at app bootstrap.
await embedWidget({ clientId: 'tb_live_YOUR_CLIENT_ID' });
```

It resolves `true` when the script loaded, `false` if it could not be fetched.
It never throws for a network failure. A second call while the first is still
loading resolves with it. In the installed app the chat is recorded as an app
chat (the script tag you write yourself in `index.html` is recorded as a
website chat).

To open the chat from your own button instead of the floating launcher:

```ts
import { getEmbeddedWidget } from '@telybot/capacitor';

getEmbeddedWidget()?.open();
```

Two things about the embedded widget that are easy to trip over:

- **It mounts once per page load and has no teardown.** Embed it at bootstrap,
  not inside a component that unmounts on navigation. There is no API to remove
  it again, and this package does not pretend otherwise.
- **`window.TelyBot` is not this package's `TelyBot`.** The widget publishes
  its own controls on that global. `getEmbeddedWidget()` is the typed way to
  reach them. The `TelyBot` you import drives the full-screen surface, and the
  two share no state.

## Option 2: full-screen

```ts
import { TelyBot } from '@telybot/capacitor';

TelyBot.init('tb_live_YOUR_CLIENT_ID');        // once, at bootstrap

// From a button:
const opened = await TelyBot.open();
if (!opened) {
  // Show your own "couldn't open chat, try again". This call hands off to the
  // OS and has no UI of its own to put a retry in.
}
```

`open()` also takes the config inline, so `init()` is optional:

```ts
await TelyBot.open({ clientId: 'tb_live_…', baseUrl: 'https://staging.telybot.com' });
```

After `init()`, what `open()` is given is laid over it: `open({ question })`
keeps the client id and the server `init()` stored, so a staging `init()` stays
on staging.

And a question to start with — put in the chat's message box, unsent; it
travels in the URL's #fragment, so it never reaches a server log:

```ts
await TelyBot.open({ question: 'Is this in stock?' });
```

On the embedded path the widget's own controls do the same:
`getEmbeddedWidget()?.open(); getEmbeddedWidget()?.prefill?.('Is this in stock?')`.
Route Capacitor's Android `backButton` to `getEmbeddedWidget()?.back?.()` first,
so back closes a sheet the chat has open (an item, the cart) before it leaves
your page.

### Which path it takes

| Situation | Surface | `close()` | `isShowing` |
|---|---|---|---|
| `@capacitor/browser` installed, iOS | SFSafariViewController | works | accurate |
| `@capacitor/browser` installed, Android | Custom Tabs | plugin 5.2+, see below | accurate |
| No plugin, on device | system browser, via the Capacitor bridge | no | always `false` |
| Web / `ionic serve`, with or without the plugin | new browser tab | no | always `false` |

**Android `close()`.** It closes the Custom Tab with `@capacitor/browser` 5.2
or later. With an older plugin (4.x, 5.0, 5.1), which cannot close one,
`close()` resolves `false` instead of throwing and the customer leaves with
Back.

**Without the plugin, on device**, the URL leaves your process and there is no
handle back. `open()` resolves `true` because it did open, and `isShowing`
reports `false` because the honest answer is that we cannot see it any more.
Install `@capacitor/browser` if you need either of those to mean more.

**On the web**, `open()` must be called directly from the click handler. An
`await` before it spends the user gesture and the browser blocks the popup;
`open()` resolves `false` and says so in the console. The tab it opens is an
ordinary browser tab that a page cannot watch or close: `isShowing` reports
`false`, `close()` resolves `false`, and each `open()` is another tab. For a
chat your page controls on the web, embed it (Option 1).

## API

```ts
TelyBot.init(clientId: string, baseUrl?: string): void
TelyBot.open(options?: { clientId?, baseUrl?, question? }): Promise<boolean>   // alias: show()
TelyBot.close(): Promise<boolean>                                // alias: dismiss()
TelyBot.isOpen: boolean                                          // alias: isShowing

embedWidget(options: { clientId, baseUrl? }): Promise<boolean>
getEmbeddedWidget(): EmbeddedWidget | null
chatUrl(clientId: string, baseUrl?: string): string
```

`show`/`dismiss`/`isShowing` are the names every Telybot SDK uses;
`open`/`close`/`isOpen` are the same three operations under the names a
JavaScript caller expects. They are the same functions, not variants.

`question` goes in the chat's message box, unsent (up to 500 characters, as
one line). It travels in the URL's #fragment, which no server sees.

That is the entire surface of this package's own calls. There is no
`sendMessage` and no unread count, and the full screen takes no signed-in
customer (the embedded widget's `setVisitor` and `identify` are below). The other SDKs' reply check (a person's reply the chat has not
shown yet) cannot work here: the full screen is the phone's browser, which the
app cannot read. A reply simply shows when the chat reopens — on the embedded
path, when the panel opens. A method that does not work end to end is worse
than a missing one.

An invalid `clientId` throws immediately — it must match
`tb_live_` + 8-48 hex characters — and so does a `baseUrl` that is refused
(not an absolute http(s) URL, `http://` to a host outside your own network, or
one with a query or #fragment), and so does `open()` called before any client
id has been given. `init()`, `chatUrl()`, `open()` and `embedWidget()` throw
these at once rather than through the promise. Nothing else in this package
throws, and it is deliberate: all of these are mistakes in your own source that fail
identically on every run, so they surface on your first launch rather than in
front of a customer. Runtime failures (offline, blocked, refused) are all
reported by return value.

### Your signed-in customer: the embedded widget only

```ts
getEmbeddedWidget()?.setVisitor?.({ name: user.name, phone: user.phone, email: user.email });
getEmbeddedWidget()?.setVisitor?.({});   // on sign-out

// Proven, not just offered: a JWT your server signed with the bot's identity secret
// (Your bot → Actions → Security → Verified visitors), sub = the customer's id, exp within thirty days.
getEmbeddedWidget()?.identify?.(tokenFromYourServer);
getEmbeddedWidget()?.identify?.('');   // on sign-out
```

Call `identify('')` when the customer signs out: the embedded widget lives in
your app's own page, so it cannot tell a sign-out from a screen that simply
did not say who is there. That call drops the signed-in customer's chat, their
held orders and their cart on the device, so the next person starts fresh.

The details are **offered, never sent**, in the forms that ask for them ("talk
to a person", an order, a booking, a welcome question for a name, phone or
email); the customer submits them. They are your app's word, not a verified
identity. A value that does not look like what it claims is dropped whole,
never cut: a name of 1–80 characters on one line, a phone number with 8–15
digits (and only spaces and `+ - ( ) .` besides), an email address up to 254
characters.

**The full-screen `open()` does not take them.** It opens the system browser
(Custom Tabs, SFSafariViewController, a tab on the web), which can keep the
whole link — #fragment included — in its history, and Chrome syncs that
history to the customer's other devices. A name, a phone number and an email
do not belong there, so only the question goes in that link. Use the embedded
widget when you want the chat to know your customer.

## Things this package cannot do for you

### The keyboard, on the embedded path

The single most common web-view chat defect is the keyboard covering the input.
On the full-screen path the system browser view handles it and there is nothing
to configure. On the **embedded** path it is your app's window, so it is your
setting:

- **iOS** — leave `@capacitor/keyboard`'s `resize` at its default (`native`).
  Setting `resize: 'none'` leaves the keyboard over the chat input.
- **Android** — keep `adjustResize` on the activity, which is Capacitor's
  default. Changing it to `adjustPan` for some other screen affects this one.

### Safe areas, on the embedded path

`widget.js` fills the viewport it is given and adds no inset padding of its own.
On a phone screen (520px and under) the chat panel goes edge to edge. In a
default Capacitor app the web view is already laid out inside the safe area, so
this is fine. If you have gone edge-to-edge — `viewport-fit=cover` with a
transparent status bar — check the panel header and the launcher on a notched
device, because the widget will go edge-to-edge with you.

The full-screen path is unaffected: the system browser view draws its own chrome
and handles insets itself.

### Authorized domains

If the bot owner has set **Authorized Domains** in the dashboard, the embedded
widget has to satisfy it. A Capacitor web view reports its origin as
`capacitor://localhost` (iOS) or `https://localhost` (Android), and `localhost`
always passes — so a default Capacitor app works with no dashboard change.

If you set `server.hostname` in `capacitor.config.ts`, your web view stops
reporting `localhost` and starts reporting that hostname. Add it to Authorized
Domains, or the widget loads and then silently refuses to mount.

The full-screen path is unaffected — the hosted page is served by the platform
itself and is always allowed.

### Theme

The chat's theme — light, dark, or matching the visitor's device — is set once
by the bot owner in the dashboard, and the hosted page applies it. There is no
theme option on this package and no per-app override; the owner's setting
reaches every surface at once, which is the point of a single hosted renderer.

- **Embedded path** — `widget.js` runs on your page and is themed fully,
  including "Match the visitor", which follows the device's colour scheme.
- **Full-screen path** — the chat inside the system browser sheet is themed
  by the same setting. The sheet's own chrome (the toolbar and the Done/close
  control) is the platform's and follows the device, not the bot: a system
  browser view has no bridge for the page to announce its theme through, so
  this package cannot make an "Always dark" bot's sheet chrome dark on a
  light device. The native Android, iOS, React Native and Flutter SDKs do
  match their chrome to the page; if that matters to you, they are the
  better fit.

### Attachments, on the embedded path

If the bot's chat offers an attach button, the picker opens on both paths without a line
of code from this package — but only one of them is your app's problem.

**Full-screen path**: the system browser sheet is Safari or Chrome. It owns the picker
and the permission prompts, and there is nothing for you to add.

**Embedded path**: `widget.js` runs in *your* web view, so the picker is your app's.
Capacitor's own `BridgeWebChromeClient` answers it on Android (asking for `CAMERA` at
runtime only if the input requests capture and your app declares the permission), and
WKWebView answers it on iOS. The iOS half needs a key in your `Info.plist`:

```xml
<key>NSCameraUsageDescription</key>
<string>Attach a photo to your support conversation.</string>
```

Add it whether or not you expect the camera to be used. WebKit's upload sheet offers
**Take Photo or Video** for any input that accepts images — the page cannot suppress the
option — and iOS terminates an app that reaches the camera with no usage description,
mid-conversation, in front of the customer. Add `NSMicrophoneUsageDescription` as well if
the chat accepts video. The photo library itself needs no key (`PHPicker`).

### Conversation continuity

The chat keeps its conversation in DOM storage, per client id, for 24 hours.
The embedded widget stores that in **your app's** web view; the full-screen
surface stores it in the **system browser's**. They are separate jars, so a
conversation started one way does not continue in the other. Pick one surface
per app rather than offering both.

The full-screen surface needs 0.2.0 for this: `open()` adds `?via=capacitor`
to the chat link so the page knows it is inside an app. Without it the page
took the browser sheet for a website visit, where a conversation lasts one
tab — and every `open()` is a new tab, so each open started a new
conversation.

## Inside the chat

Both surfaces load the same chat. All of this is the page's, so it reaches your app without an
SDK update:

* **A welcome message with suggestion buttons**, in the language the bot is set to; the header
  says "AI assistant".
* **The conversation is kept on the device for 24 hours**, and the chat makes no visitor id.
  (On a website a conversation lasts one browser tab.)
* **Orders and bookings**, when the business takes them: a cart, booking dates and times, a
  link to call the business when an order or booking has waited too long, and "Add to
  calendar" for a confirmed booking.
* **Attachments**: photos (JPEG, PNG, WebP, GIF) and PDF, DOCX, TXT, CSV and MD files.
  On the embedded path the picker is your app's web view's; see "Attachments, on the embedded
  path".
* **Links leave the chat**: `tel:` opens the dialer, `mailto:` the mail app, and web links the
  browser.
* **"Add to calendar" is a link to an `.ics` file.** iOS opens it in Calendar as a calendar to
  subscribe to, so the booking arrives as a small calendar of its own rather than as one event
  in yours. Android offers the phone's calendar app when that app imports `.ics` files — current
  Google Calendar does — and otherwise the browser downloads the file.

## Limitations

Stated plainly, because discovering these after shipping is worse:

- **Not offline-capable.** It is a hosted page. No connection, no chat.
- **No push notifications, and no reply check.** If a customer leaves the
  chat, nothing brings them back; a reply waits in the chat for them.
- **The full-screen chat does not take your signed-in customer.** Its link
  would stay in the browser's history; see
  [Your signed-in customer](#your-signed-in-customer-the-embedded-widget-only).
- **No theme API.** Theme and accent colour come from the dashboard and apply
  everywhere at once; there is no per-app override. See [Theme](#theme) for
  what the system browser sheet does and does not follow.
- **No teardown for the embedded widget.** It mounts once per page load.
- **`close()` cannot close the chat on Android** with `@capacitor/browser`
  older than 5.2, and on no device without the plugin. See [Which path it takes](#which-path-it-takes).
- **Attachments on the embedded path are your app's permissions.** The picker opens
  with no change to this package, but an iOS app missing `NSCameraUsageDescription` is
  *terminated* when a customer picks "Take Photo or Video". See
  [Attachments, on the embedded path](#attachments-on-the-embedded-path).
- **No analytics and no device identifiers.** Nothing here observes your users.
  That is a design constraint, not an oversight.

On outbound links: the chat now carries many of them, not just the
"Powered by Telybot" footer — every URL or markdown link in a bot answer is
rendered as an anchor with `target="_blank" rel="noopener noreferrer"`. On the
full-screen path those open outside the chat by construction (the system
browser owns the surface). On the embedded path, what happens to a
`target="_blank"` tap is your shell's external-navigation policy, not this
package's: stock Capacitor hands it to the system browser, but a Cordova or
hand-rolled WebView shell may drop it — if links in answers do nothing in your
app, that is where to look.

## Licence

MIT — see [LICENSE](../LICENSE) at the repository root.

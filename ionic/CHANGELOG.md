# Changelog — @telybot/capacitor

## 2.1.1 — unreleased

* **On the web, the full-screen chat is a browser tab of the customer's.** `open()` opens it
  and resolves `true`; a blocked popup resolves `false`. The tab cannot be watched or closed
  from your page (a browser does not allow it for a page on another site), so there
  `isShowing` reads `false` and `close()` resolves `false`. Earlier versions said both
  worked: `isShowing` could stick at `true`, and `close()` closed nothing. For a chat your
  page controls on the web, use `embedWidget()`. In an installed app nothing changes.
* **`embedWidget()`** called again while the first call is loading waits for the same load,
  and a failed load can be tried again. In an installed app the embedded chat is recorded as
  an app chat.
* **`isShowing`** no longer sticks when a web view hands back its own window.
* **Types** resolve in TypeScript CommonJS projects on `node16` and `nodenext`.
* **`http://` hosts written with leading zeros** (`http://010.1.1.1`) are refused: a web view
  reads them as another, public address.

## 2.1.0 — 2026-12-14

* **`identify(token)`** on the embedded widget's controls (`getEmbeddedWidget()`). Your
  signed-in customer, proven: a JWT your server signed with the bot's identity secret
  (Your bot → Actions → Security → Verified visitors). Needs a Telybot server from 2026-10-25.
* **`http://` only on your own network.** A `baseUrl` starting `http://` is now refused at
  `init` and `open` unless it names localhost, a `.local` name, or a loopback, private or
  link-local address (`10.0.2.2`, `192.168.x.x` and the like). Any other server must be
  `https://`: plain http in a released app carries your customers' messages in the clear.

## 2.0.0 — 2026-10-14

* **Client ids start with `tb_live_`.** Every key was renamed on the server (its random
  part kept), and a `kb_live_` id is now refused. Copy the new key from Install in the
  dashboard. A 1.0.0 app cannot take a `tb_live_` key, so it needs this release.
* Removes what was kept for apps built before 1.0.0: an older copy's script tag is no longer
  recognised, and the embedded widget is read from `window.TelyBot` only. An app already on
  1.0.0 changes nothing.

## 1.0.0 — 2026-10-13

* `npm install @telybot/capacitor`; `TelyBot` (also the default export), `TelyBotOptions`,
  `TelyBotVisitor`. Console messages start `[TelyBot]`.
* The chat full screen in the system browser (`TelyBot.open`), with a question already typed,
  or embedded in your own web view (`embedWidget`, `getEmbeddedWidget`), where your
  signed-in customer's details can be offered with `setVisitor`.

Versions before 1.0.0 were released under an earlier name; their notes are in the repository history.

# Changelog

## 2.1.1 — unreleased

* **A signed-in customer keeps their chat.** Try again no longer signs a `setUser` customer out
  and starts a new conversation.
* **Replies belong to the customer who is signed in.** `clearUser()`, or another customer's
  token, clears the previous customer's waiting reply, also after the app was restarted. A
  fresh token for the same customer keeps it. Call `clearUser()` when a customer signs out,
  not at every launch: it also drops a visitor's waiting reply.
* **`show()` and `dismiss()`.** `dismiss()` followed at once by `show()` opens the chat;
  `dismiss()` under a screen of your own leaves `show()` usable; a second `show(question:)`
  before the chat has drawn keeps its question.
* **Loading.** An HTTP 4xx or 5xx shows the retry screen. A redirect on the first load to the
  `www.` form or to https is followed; one to anywhere else shows the retry screen instead
  of opening the browser. A cancelled load on iOS no longer shows the retry screen.
* **`http://` hosts written with leading zeros** (`http://010.1.1.1`) are refused: a web view
  reads them as another, public address.
* Needs `webview_flutter` 4.8.0 or later.

## 2.1.0 — 2026-12-14

* **`TelyBot.setUser(token)` / `clearUser()`.** Your signed-in customer, proven: a JWT your
  server signed with the bot's identity secret (Your bot → Actions → Security → Verified visitors).
  Needs a Telybot server from 2026-10-25.
* **`http://` only on your own network.** A `baseUrl` starting `http://` is now refused at init
  unless it names localhost, a `.local` name, or a loopback, private or link-local address
  (`10.0.2.2`, `192.168.x.x` and the like). Any other server must be `https://`: plain http in a
  released app carries your customers' messages in the clear.
* **Only the shared link schemes leave the chat.** `http`, `https`, `mailto`, `tel`, `sms`,
  `whatsapp`, `upi`, `geo` and `maps` are handed to the system as before; any other scheme in a
  chat answer (another app's deep link) is no longer opened, and is not passed to your
  `onExternalLink` handler either.

## 2.0.0 — 2026-10-14

* **Client ids start with `tb_live_`.** Every key was renamed on the server (its random
  part kept), and a `kb_live_` id is now refused. Copy the new key from Install in the
  dashboard. A 1.0.0 app cannot take a `tb_live_` key, so it needs this release.
* Removes everything that was kept for apps built before 1.0.0: the older message names and
  the one-time move of an older install's reply list. Apart from the new key, an app already on 1.0.0 changes nothing.
* Needs a Telybot server that names its messages `telybot:…` (telybot.com does).

## 1.0.0 — 2026-10-13

* `flutter pub add telybot`, then `import 'package:telybot/telybot.dart';`. Classes `TelyBot`,
  `TelyBotChat`, `TelyBotConfigError`, `TelyBotExternalLinkHandler`, `kTelyBotDefaultBaseUrl`.
* The chat full screen (`TelyBot.show`) or inside one of your own screens (`TelyBotChat`),
  with a question already typed, your signed-in customer's details offered in its forms, and
  Android back closing a sheet before it leaves the chat.
* A reply the customer was waiting for, while the chat is closed: `TelyBot.hasUnreadReply`
  and `TelyBot.onReply`.
* The JavaScript channel is `TelyBotFlutter`; the page's messages are `telybot:theme`,
  `telybot:sheets` and `telybot:waits`. The User-Agent mark is `TelyBot/1.0.0 (Flutter)`.

Versions before 1.0.0 were released under an earlier name; their notes are in the repository history.

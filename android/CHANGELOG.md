# Changelog — com.telybot:telybot

## 2.1.1 — unreleased

* **A signed-in customer keeps their chat.** Try again, `reload()` and the reload after the
  chat's renderer crashed no longer sign a `setUser` customer out and start a new conversation.
* **Replies belong to the customer who is signed in.** `clearUser()`, or another customer's
  token, clears the previous customer's waiting reply, also after the app was restarted. A
  fresh token for the same customer keeps it. Call `clearUser()` when a customer signs out,
  not at every launch: it also drops a visitor's waiting reply.
* **`show()` and `dismiss()`.** `show()` twice no longer opens two chats, and `dismiss()` right
  after `show()` closes the chat. `isShowing` is true from `show()` and false from `dismiss()`.
* **Back** leaves the chat from the retry screen.
* **Files.** The picker offers every type the chat accepts, and several files when the chat
  allows it.
* **Questions and replies.** `reload()` followed by `prefill()` keeps the question; a question
  is trimmed and cut at 500 characters on every path; a reply is marked seen only by a chat
  that drew it; a late `init` still checks for replies, and the check gives up after 20 seconds.
* **Loading.** A redirect on the first load is followed only to the same host (or its `www.`
  form), path and port, and never from https to http. `data:`, `blob:` and `javascript:`
  navigations are blocked. A picture or font with a failed certificate no longer covers the
  chat, and a link back to the chat no longer replaces the conversation on screen. After a
  renderer crash the chat reloads once by itself, and a missing WebView at that moment no
  longer crashes the app.
* **`http://` hosts written with leading zeros** (`http://010.1.1.1`) are refused: a web view
  reads them as another, public address.

## 2.1.0 — 2026-12-14

* **`setUser(token)` / `clearUser()`.** Your signed-in customer, proven: a JWT your server
  signed with the bot's identity secret (Your bot → Actions → Security → Verified visitors). Needs a
  Telybot server from 2026-10-25. `clearUser()` on sign-out starts the next customer on a chat
  of their own.
* Log lines name the chat page without its `#` part, which can carry the customer's token.
* Built with Gradle 9.9.2 (was 9.8.1), which fixes Gradle's November 2026 security advisories,
  and the wrapper now checks the download against Gradle's published checksum. The library
  is unchanged.
* **`http://` only on your own network.** A `baseUrl` starting `http://` is now refused at
  `init` unless it names localhost, a `.local` name, or a loopback, private or link-local
  address (`10.0.2.2`, `192.168.x.x` and the like). Any other server must be `https://`: plain
  http in a released app carries your customers' messages in the clear.
* **Only the shared link schemes leave the chat.** `http`, `https`, `mailto`, `tel`, `sms`,
  `whatsapp`, `upi`, `geo` and `maps` are handed to the system as before; any other scheme in a
  chat answer (another app's deep link, `intent:`) is no longer opened.
* **First-load redirects stay on your host.** While the chat first loads, a redirect is followed
  only to the configured host or its `www.` form; a redirect anywhere else shows the retry
  screen instead of loading that page with the bridge open to it.

## 2.0.0 — 2026-10-14

* **Client ids start with `tb_live_`.** Every key was renamed on the server (its random
  part kept), and a `kb_live_` id is now refused. Copy the new key from Install in the
  dashboard. A 1.0.0 app cannot take a `tb_live_` key, so it needs this release.
* Removes everything that was kept for apps built before 1.0.0: the deprecated class and
  package names, the older message names and the one-time move of an older install's reply
  list. Apart from the new key, an app already on 1.0.0 changes nothing.
* Needs a Telybot server that names its messages `telybot:…` (telybot.com does).

## 1.0.0 — 2026-10-13

* `implementation("com.github.telybotai:telybot-Sdks:v1.0.0")` (Maven `com.telybot:telybot`),
  package `com.telybot.sdk`: `TelyBot`, `TelyBot.Listener`, `TelyBotView`, `TelyBotActivity`.
* The chat full screen (`TelyBot.show`) or inside one of your own screens (`TelyBotView`),
  with a question already typed, your signed-in customer's details offered in its forms, and
  back closing a sheet before it leaves the chat.
* A reply the customer was waiting for, while the chat is closed: `onReply` and
  `hasUnreadReply`.
* The JavaScript bridge is `TelyBotNative`; the page's messages are `telybot:theme`,
  `telybot:sheets` and `telybot:waits`. The User-Agent mark is `TelyBot/1.0.0 (Android)`.

Versions before 1.0.0 were released under an earlier name; their notes are in the repository history.

# Changelog — @telybot/react-native

## 2.1.1 — unreleased

* **`useTelyBotReplies({ userToken })`.** Pass the signed-in customer's token (or `null` when
  nobody is signed in) and the reply badge knows whose it is while no chat is on screen:
  signing out or switching customer clears the previous customer's waiting reply, and a
  fresh token for the same customer keeps it. Left out, the hook behaves as before.
* **Loading.** A redirect on the first load to the `www.` form or to https is followed; one
  to anywhere else shows the retry screen, and so does an error page after a followed
  redirect. A `baseUrl` with `:443` or `:80` loads on iOS.
* **The reply check** sends no cookies and ignores an answer from another site or one over
  1 MB. An inline storage object is no longer read again on every render.
* **`show()`** accepts any value and uses only text, so `onPress={bot.show}` type-checks.
* **`http://` hosts written with leading zeros** (`http://010.1.1.1`) are refused: a web view
  reads them as another, public address.

## 2.1.0 — 2026-12-14

* **`userToken` prop** on `<TelyBot />` and `<TelyBotChat />`. Your signed-in customer, proven: a
  JWT your server signed with the bot's identity secret (Your bot → Actions → Security → Verified
  visitors). Needs a Telybot server from 2026-10-25.
* **`http://` only on your own network.** A `baseUrl` starting `http://` is now refused at
  render (`buildChatUrl` throws) unless it names localhost, a `.local` name, or a loopback,
  private or link-local address (`10.0.2.2`, `192.168.x.x` and the like). Any other server must
  be `https://`: plain http in a released app carries your customers' messages in the clear.

## 2.0.0 — 2026-10-14

* **Client ids start with `tb_live_`.** Every key was renamed on the server (its random
  part kept), and a `kb_live_` id is now refused. Copy the new key from Install in the
  dashboard. A 1.0.0 app cannot take a `tb_live_` key, so it needs this release.
* Removes everything that was kept for apps built before 1.0.0: the older message names and
  the one-time move of an older install's reply list. Apart from the new key, an app already on 1.0.0 changes nothing.
* Needs a Telybot server that names its messages `telybot:…` (telybot.com does).

## 1.0.0 — 2026-10-13

* `npm install @telybot/react-native react-native-webview`. Components and hooks `TelyBot`,
  `TelyBotChat`, `useTelyBot`, `useTelyBotReplies`; types `TelyBot…`.
* The chat as a modal (`<TelyBot />`) or inside one of your own screens (`<TelyBotChat />`),
  with a question already typed, your signed-in customer's details offered in its forms, and
  Android back closing a sheet before it leaves the chat.
* A reply the customer was waiting for, while the chat is closed: `useTelyBotReplies`.
* The page's messages are `telybot:theme`, `telybot:sheets` and `telybot:waits`, and back is
  answered as `telybot:back`. The User-Agent mark is `TelyBot/1.0.0 (ReactNative)`.

Versions before 1.0.0 were released under an earlier name; their notes are in the repository history.

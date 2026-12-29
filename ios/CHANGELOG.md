# Changelog — TelyBot (iOS)

## 2.1.1 — unreleased

* **A signed-in customer keeps their chat.** Try again and the reload after the web process
  ended no longer sign a `setUser` customer out and start a new conversation. A second
  process death within a minute shows the retry screen.
* **Replies belong to the customer who is signed in.** `clearUser()`, or another customer's
  token, forgets the previous customer's waiting reply, also after the app was restarted. A
  fresh token for the same customer keeps it. Call `clearUser()` when a customer signs out,
  not at every launch: it also drops a visitor's waiting reply. An unchanged `setVisitor` or
  `setUser` does nothing.
* **`TelyBotChatControlling`** for embedded chats (`prefill`, `reload`, `active`), and
  `active:` on the SwiftUI `TelyBotView`. With `active` off, a reply stays unread.
* **Loading.** A redirect on the first load is followed only to the same host (or its `www.`
  form), path and port, and never from https to http. An HTTP error page shows the retry
  screen and never replaces a conversation. A reply is not marked seen by a chat that did not
  load. The bridge listens only to the chat's own main frame.
* **Looks.** "Match the visitor" follows the device again; the retry screen's wording matches
  Android and takes your accent colour; a floating iPad keyboard no longer shrinks the chat;
  a notice is shown when no app can open a link.
* **Privacy.** The privacy manifest declares the user id and marks its data types as linked;
  logs carry no full URLs. A visitor's phone number whose first digit after `+` is 0 is
  dropped.
* **`http://` hosts written with leading zeros** (`http://010.1.1.1`) are refused: a web view
  reads them as another, public address.
* **A missing camera line is said at start.** `initialize` logs an error when your app's
  `Info.plist` has no `NSCameraUsageDescription`: without it iOS closes the app when a customer
  chooses Take Photo in the chat. Nothing else changes; a bot with photos and files off can
  ignore it.

## 2.1.0 — 2026-12-14

* **`setUser(_:)` / `clearUser()`.** Your signed-in customer, proven: a JWT your server signed
  with the bot's identity secret (Your bot → Actions → Security → Verified visitors). Needs a Telybot
  server from 2026-10-25. `clearUser()` on sign-out starts the next customer on a chat of their
  own. The token is held under the same lock as the SDK's other state.
* **`http://` only on your own network.** A `baseUrl` starting `http://` is now refused at init
  unless it names localhost, a `.local` name, or a loopback, private or link-local address
  (`10.0.2.2`, `192.168.x.x` and the like). Any other server must be `https://`: plain http in a
  released app carries your customers' messages in the clear.
* **Only the shared link schemes leave the chat.** `http`, `https`, `mailto`, `tel`, `sms`,
  `whatsapp`, `upi`, `geo` and `maps` are handed to the system as before; any other scheme in a
  chat answer (another app's deep link) is no longer opened.
* **First-load redirects stay on your host.** A redirect while the chat first loads is compared
  with the host you configured, not one followed before it, and a redirect to another host shows
  the retry screen instead of opening it in the browser.

## 2.0.0 — 2026-10-14

* **Client ids start with `tb_live_`.** Every key was renamed on the server (its random
  part kept), and a `kb_live_` id is now refused. Copy the new key from Install in the
  dashboard. A 1.0.0 app cannot take a `tb_live_` key, so it needs this release.
* Removes everything that was kept for apps built before 1.0.0: the deprecated second
  product and its type names, the older message names and the one-time move of an older
  install's reply list. Apart from the new key, an app already on 1.0.0 changes nothing.
* Needs a Telybot server that names its messages `telybot:…` (telybot.com does).

## 1.0.0 — 2026-10-13

* Swift Package Manager: product `TelyBot` (`import TelyBot`) from
  `https://github.com/telybotai/telybot-Sdks`, package `telybot-sdks`. CocoaPods:
  `pod 'TelyBot', :podspec => 'https://raw.githubusercontent.com/telybotai/telybot-Sdks/v1.0.0/TelyBot.podspec'`.
* The chat as a sheet (`TelyBot.show`), as a view controller of your own
  (`TelyBot.makeChatViewController`) or in SwiftUI (`TelyBotView`, `.telyBot(isPresented:question:)`),
  with a question already typed and your signed-in customer's details offered in its forms.
* A reply the customer was waiting for, while the chat is closed: `onReply` and
  `hasUnreadReply`.
* The script message handler is `telyBot`; the page's messages are `telybot:theme` and
  `telybot:waits`. The User-Agent ends `TelyBot/1.0.0 (iOS)`. Log subsystem `com.telybot.sdk`.

Versions before 1.0.0 were released under an earlier name; their notes are in the repository history.

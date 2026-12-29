# TelyBot — iOS

**This is a WebView wrapper.** `TelyBot` presents a sheet containing a `WKWebView`
pointed at `https://telybot.com/chat/<your client id>`. The transcript, the
composer, the welcome message and the accent colour are all the hosted chat page — the
same one that runs on your website. There is no native chat UI in this package, and
saying so up front is the point: an integrator who finds that out after shipping has
been misled.

The reason there is one renderer and not four is that owners change their settings in
the dashboard and expect their customers to see the change immediately. A native iOS
chat would mean waiting for an App Store review before a shop's new opening hours
reached the people asking about them.

* iOS 15+, Swift 5.9+ (and Swift 6)
* Zero dependencies. No analytics, no device identifiers, no tracking. It ships a privacy
  manifest listing what the chat sends to Telybot for the business (below).
* Two calls to get a chat on screen: `initialize` and `show`.

## Install

### Swift Package Manager

SwiftPM requires `Package.swift` at the root of a repository, so this monorepo keeps its
manifest there — the repository URL resolves directly.

In Xcode: **File → Add Package Dependencies…** and enter
`https://github.com/telybotai/telybot-Sdks`

Or in a `Package.swift` (the package identity is the repository name in lowercase,
`telybot-sdks`):

```swift
dependencies: [
    .package(url: "https://github.com/telybotai/telybot-Sdks", from: "2.1.1")
],
targets: [
    .target(name: "YourApp", dependencies: [.product(name: "TelyBot", package: "telybot-sdks")])
]
```

Working inside this monorepo, point at the repo root (that is where the manifest lives —
`ios/` has none): `.package(path: "../telybot-Sdks")`

### CocoaPods

```ruby
pod 'TelyBot', :podspec => 'https://raw.githubusercontent.com/telybotai/telybot-Sdks/v2.1.1/TelyBot.podspec'
```

Pointing at the podspec by URL works whether or not the pod is on CocoaPods trunk. Pin it to a
release tag, as above: the podspec on `main` can name a version whose tag does not exist yet.

## Use

```swift
import TelyBot

TelyBot.initialize(clientId: "tb_live_3f9a2c81")   // once, at launch
TelyBot.show()                                      // from your support button
```

That is the whole integration. `show()` presents from the top-most view controller of
the active window; pass one explicitly if you would rather choose:
`TelyBot.show(from: self)`.

| Call | What it does |
|---|---|
| `initialize(clientId:baseUrl:)` | Stores the configuration and validates the client id. `baseUrl` defaults to `https://telybot.com`. |
| `show(from:question:)` | Presents the chat as a sheet; `question` goes in its message box, unsent. A second call while it is up only puts its question in the box. |
| `dismiss()` | Closes it. Safe to call when nothing is showing. |
| `isShowing` | Whether the chat is on screen right now, including after a swipe-down. |
| `onShow`, `onDismiss` | Optional closures, called on the main thread when the sheet appears and when it has gone. |
| `makeChatViewController(question:)` | The chat as a view controller for one of your own screens (below). |
| `setVisitor(name:phone:email:)`, `clearVisitor()` | Your signed-in customer, offered in the chat's forms (below). |
| `setUser(_:)`, `clearUser()` | Your signed-in customer, proven by a token your server signed (below). |
| `onReply`, `hasUnreadReply`, `checkForReplies()` | A reply from the business while the chat is closed (below). |

Your client id is under **Install** in the [Telybot
dashboard](https://telybot.com/app/).

### Open with a question

```swift
TelyBot.show(question: "Is this in stock?")
```

The question is put in the chat's message box; the customer reads it and taps send. It
travels in the URL's #fragment, so it never reaches a server log. Up to 500 characters,
as one line: the chat joins lines and collapses runs of spaces.

### Your signed-in customer

```swift
TelyBot.setVisitor(name: user.name, phone: user.phone, email: user.email)  // any of them

// Proven, not just offered: a JWT your server signed with the bot's identity secret
// (Your bot → Actions → Security → Verified visitors), sub = the customer's id, exp within thirty days.
TelyBot.setUser(tokenFromYourServer)

// On sign-out:
TelyBot.clearUser()
TelyBot.clearVisitor()
```

**Call `setUser` after every app launch, before a chat is opened** (before `show()`, and
before you create an embedded chat). The token is kept in memory only, and a chat that
opens without one after a signed-in chat is read as a sign-out: the stored conversation is
dropped. A refreshed token for the same customer (the same `sub`) keeps their waiting reply;
switching to another customer or signing out, even after an app restart, clears it
(`hasUnreadReply` goes back to `false`).

The chat then does not ask what your app already knows. The details are **offered, never
sent**: they appear in "talk to a person", an order, a booking, and a welcome question for
a name, a phone number or an email, and the customer submits them. Until then nothing
leaves the phone — they travel in the URL's #fragment. They are your app's word, not a
verified identity. A value that does not look like what it claims is dropped whole,
never shortened: a name of up to 80 characters, a phone number of 8–15 digits (spaces
and `+ - ( ) .` allowed; after a `+` the first digit is not `0`), an email address of up to
254 characters.
Both calls reach every chat open now — the sheet and embedded chats
(`makeChatViewController`, `TelyBotView`) alike, one still loading included — and
every one after.

### A reply while the chat is closed

A customer who asks for a person leaves their details and closes the chat; you answer
from the dashboard later. The chat shows the answer the next time it opens. This tells
your app it is there:

```swift
TelyBot.onReply = { chatButton.showBadge() }          // once per new reply, main thread
TelyBot.onShow = { chatButton.hideBadge() }
// when your screen appears: if TelyBot.hasUnreadReply { chatButton.showBadge() }
```

The SDK asks when your app comes to the foreground — once a minute at most, and only for
chats in which the customer asked for a person in the last 14 days.
`TelyBot.checkForReplies()` asks now (once in 10 seconds at most). `hasUnreadReply` stays
`true` until the customer opens the chat (the sheet, or an embedded chat on screen that has
loaded), which
shows the reply. An embedded chat that is loaded but not on screen — in a tab that is not
selected — may draw the reply, but that does not count as seen: the SDK asks at once, and
you get `onReply` for it like any other. The list of chats to ask about is the page's
own — chat ids and times, in
a small file in Application Support excluded from backup (not `UserDefaults`, so the
privacy manifest still declares no required-reason API); nothing else is stored or sent.
There is no push: a reply is noticed when the app is opened.

### The chat inside one of your own screens

For a Help tab or a support screen, instead of the sheet:

```swift
// UIKit: push it, or add it as a child view controller
if let chat = TelyBot.makeChatViewController(question: "Is this in stock?") {
    navigationController?.pushViewController(chat, animated: true)
}

// SwiftUI
TelyBotView(question: "Is this in stock?")
    .navigationTitle("Help")

// SwiftUI, as a sheet with its own close button
Button("Chat with us") { showChat = true }
    .telyBot(isPresented: $showChat)
```

The embedded chat can be driven as Android's `TelyBotView` can:

```swift
let chat = TelyBot.makeChatViewController()
(chat as? TelyBotChatControlling)?.prefill("Is this in stock?")   // into the message box, unsent
(chat as? TelyBotChatControlling)?.reload()                       // load the page again
(chat as? TelyBotChatControlling)?.active = false                 // on screen, but not in front

// SwiftUI
TelyBotView(active: selectedTab == .help)
```

`active` is `true` by default. Set it `false` while the chat stays up as far as UIKit knows but
the customer cannot see it (covered by a view of your own, a page of a pager that is not
selected), so that a reply it draws still counts as unread. A view controller that has really
disappeared needs nothing from you.

Embedded, the chat has no close button — your screen's navigation is the way out. It
starts below a navigation bar, pads itself above a tab bar and the home indicator, and
moves out of the keyboard's way itself. `isShowing`, `onShow` and `onDismiss` describe
the sheet `show()` presents, not an embedded chat or a SwiftUI sheet. `onDismiss` comes
however the sheet goes — its close button, `dismiss()`, a swipe, or your app dismissing
it or the screen under it.

### A different host

```swift
TelyBot.initialize(clientId: "tb_live_3f9a2c81", baseUrl: "https://chat.yourcompany.in")
```

For self-hosting and staging. A path is kept, so `https://yourcompany.in/support`
becomes `https://yourcompany.in/support/chat/tb_live_…`. A plain `http://` base is
accepted only for a machine on your own network (localhost, a `.local` name, or a
loopback, private or link-local address) and refused for any other host (2.1.0); even
then App Transport Security will block the load unless your app's `Info.plist` allows
that host.

A base that redirects to its own host or its `www.` form — `http` to `https`, apex to
`www.` — is followed while the chat is first loading, and the redirected address becomes
the chat's own, as long as it keeps the port and the chat page's path. A redirect anywhere
else (another host, another path, down to `http`) shows the retry screen, so point
`baseUrl` at the final origin. Only `http`, `https`, `mailto`, `tel`, `sms`, `whatsapp`,
`upi`, `geo` and `maps` links are handed to the system; any other scheme is not opened.

### Theme

The owner sets the Theme (Match the visitor / Always light / Always dark) in the
dashboard, and the hosted page resolves it — it is the page that knows. The page reports
the result to the chat screen. For an always light or always dark bot the screen matches it:
dark background `#0b1220` with light status-bar text, or light background `#f7f8fc` with
dark text, on the loading cover, the retry screen and the close button. For "Match the
visitor", and until the page reports, it follows the device's appearance, and flips with it
while it is open. The loading spinner and the Try again button take the bot's accent colour.
There is no theme property on the SDK — a host app cannot override what the owner chose.

### A bad client id fails loudly

The id must match `tb_live_` followed by 8–48 lowercase hex characters. Anything else
trips an assertion in debug and CI, logs at fault level in release (subsystem
`com.telybot.sdk`, visible in Console.app), and leaves the bot switched off. It never
throws into your code and never crashes your shipped app — but it will not open a 404
page in front of your customer either.

## Attachments: one `Info.plist` key your app must have

If the bot's chat offers an attach button, WebKit opens the picker itself — this SDK
writes no code for it and there is nothing to switch on. What it does need is a key in
**your** app's `Info.plist`:

```xml
<key>NSCameraUsageDescription</key>
<string>Attach a photo to your support conversation.</string>
```

Add it whether or not you think anyone will use the camera. WebKit's upload action sheet
offers **Take Photo or Video** for any input that accepts images — the page does not ask
for the camera and cannot turn the option off — and iOS kills an app that reaches the
camera with no usage description. That is your app terminating in front of a customer,
in a code path neither this SDK nor the page can prevent; the key is the whole fix. Add
`NSMicrophoneUsageDescription` as well if the chat accepts video.

Nothing else is required. Choosing from the photo library goes through `PHPicker`, which
needs no `NSPhotoLibraryUsageDescription`, and picking a document needs nothing at all.
The keys are only ever read as the reason shown in the system prompt; adding them does
not make this SDK use the camera, and it still reads no device identifier.

## What it does that you would otherwise have to get right yourself

* **Links leave the chat.** The page carries a real "Powered by Telybot" link. Any
  navigation to another host, any `target="_blank"`, and any `tel:`/`mailto:`/`sms:`
  goes to the system browser, so the conversation is still there when the customer
  comes back. A WebView that follows such a link in place loses the conversation with
  no way to return.
* **The keyboard does not cover the input.** The web view ends at the keyboard's top
  edge, so the chat has less room rather than having part of it under the keys — the
  message box sits right above the keyboard, the header stays at the top, in portrait
  and landscape.
* **The close button never covers the chat.** It has a bar of its own above the page,
  below the status bar and the Dynamic Island, rather than sitting over the chat's own
  header buttons.
* **Safe areas.** The page already ships `viewport-fit=cover`, so it is hosted
  full-bleed and pads its own content out of the notch and the home indicator.
* **The conversation survives.** DOM storage is kept in the persistent website data
  store, so closing the sheet — or the app — does not start a new conversation.
* **Failures show a retry, never an exception.** A dead network, an error status from the
  server or a certificate the phone does not trust shows a retry screen saying which. Once
  the chat is up, a later failure leaves the conversation where it is. A web content process
  killed in the background reloads instead of leaving a blank sheet; killed again within a
  minute, it shows the retry screen instead of looping. A link no app on the device can open
  says so.
* **A privacy manifest ships with it** (`PrivacyInfo.xcprivacy`, from 0.2.0): no
  tracking, no tracking domains, no required-reason API. It lists what the chat sends
  to Telybot for the business — the conversation, attached photos and documents, orders and
  bookings, the name, email, phone and address an order, a booking or the contact form
  asks for, and your customer's user id when you pass `setUser` — all for app
  functionality. They are declared as linked to the customer's identity, because with
  `setUser` the server attaches their id, email and name to the conversation. Xcode's
  privacy report for your app includes it; your App Store privacy label should say the
  same (if you never call `setUser` you collect no user id through this SDK, and the
  conversation is linked to a person only by what they type into it).
* **Swift 6 ready.** It builds clean in Swift 6 language mode as well as Swift 5 (the
  package itself still declares tools 5.9, so it builds wherever it did).

## Inside the chat

All of this is the hosted page's, so it reaches your app without an SDK update:

* **A welcome message with suggestion buttons**, in the language the bot is set to; the header
  says "AI assistant".
* **The conversation is kept on the device for 24 hours**, and the chat makes no visitor id.
  (On a website a conversation lasts one browser tab.)
* **Orders and bookings**, when the business takes them: a cart, booking dates and times, a
  link to call the business when an order or booking has waited too long, and "Add to
  calendar" for a confirmed booking.
* **Attachments**: photos (JPEG, PNG, WebP, GIF) and PDF, DOCX, TXT, CSV and MD files.
* **Links leave the chat**: `tel:` opens the dialer, `mailto:` the mail app, and web links the
  browser.
* **"Add to calendar" is a link to an `.ics` file.** iOS opens it in Calendar as a calendar to
  subscribe to, so the booking arrives as a small calendar of its own rather than as one event
  in yours. Android offers the phone's calendar app when that app imports `.ics` files — current
  Google Calendar does — and otherwise the browser downloads the file.

## Limits, stated plainly

* **Not offline.** It is a hosted page; with no network there is a retry screen and
  nothing else.
* **No push notifications.** A reply that arrives while your app is closed is noticed
  when the app is next opened (`onReply`, above), not before.
* **No message API.** Not "coming soon" — absent, because nothing behind it works end to
  end yet. The only thing your app asserts to the server is `setUser`'s token, signed by
  your own server; `setVisitor` offers details to the customer and tells the server nothing.
* **Theming is the dashboard's.** There is no theme property on the SDK. The owner
  picks light, dark or "match the visitor" once in the dashboard; the page resolves it
  and the sheet follows the page (see Theme above). Everything else about how the chat
  looks is set in the dashboard, not from Swift.
* **App targets only.** The SDK presents UI and opens links through
  `UIApplication.shared`, so it is marked unavailable in app extensions and will not
  build into one.
* **The camera prompt's wording is yours.** Attachments work with no code here (see
  above), but the sheet's "Take Photo or Video" option needs
  `NSCameraUsageDescription` in your app — this SDK cannot supply it, and without it
  iOS terminates your app when a customer taps that option.
  `initialize` logs an error in the Xcode console when the line is missing.
* **iOS and iPadOS.** Mac Catalyst is not tested and not claimed.
* **Clearing the app's website data clears the conversation on that device.**

## Tests

```
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

Pure unit tests over client-id validation, URL building, the chat screen's rules, the
visitor's cleaning and the
reply check's rules (its requests go to a stand-in, not the network) — no simulator, no
host app.
An Xcode toolchain is still required: the Command Line Tools ship no XCTest, so a bare
`swift test` under `/Library/Developer/CommandLineTools` stops at `no such module 'XCTest'`.
The parts of the SDK that decide whether a customer sees their chat or a 404 are kept
free of UIKit precisely so they can be tested that way.

## Licence

MIT — see [LICENSE](LICENSE). The same licence covers every package in this
repository; the copy here is what CocoaPods reads when the pod is installed from
this directory.

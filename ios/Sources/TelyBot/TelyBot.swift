#if canImport(UIKit)
import UIKit

/// What an embedded chat (`makeChatViewController`) can be asked, as the Android SDK's
/// `TelyBotView` can.
///
/// ```swift
/// (chat as? TelyBotChatControlling)?.prefill("Is this in stock?")
/// ```
@MainActor
public protocol TelyBotChatControlling: AnyObject {
    /// Puts `question` in the chat's message box, unsent. On a chat that has not loaded
    /// yet it is kept and put there once it has.
    func prefill(_ question: String)

    /// Loads the chat page again (the conversation itself is kept).
    func reload()

    /// Whether this chat is the one the customer is looking at. `true` by default; set
    /// it `false` while the chat stays on screen as far as UIKit knows but is out of
    /// sight (covered by your own view, a pager's neighbour), and `true` again after.
    /// While `false`, replies count as unread.
    var active: Bool { get set }
}

/// The whole public surface of the SDK.
///
/// `TelyBot` presents one screen: a sheet containing a `WKWebView` pointed at
/// `{baseUrl}/chat/{clientId}`. There is no message API here. The one identity call,
/// `setUser`, carries a token your own server signed. The one unread signal, `hasUnreadReply`, is a reply from a person at the business that
/// the chat has not shown yet — something the server can answer honestly.
///
/// Call these from the main thread. Calls that arrive on another thread are hopped to
/// the main queue rather than being allowed to corrupt UIKit state; the hop is a
/// safety net, not a supported calling convention. (Deliberately not `@MainActor`:
/// that would stop every existing call site outside a main-actor context from
/// compiling, Swift 5 apps included.)
@available(iOSApplicationExtension, unavailable,
           message: "TelyBot presents UI over the host app and opens links in Safari, neither of which an app extension can do.")
public enum TelyBot {

    // MARK: - State

    /// The configuration and the sheet on screen, behind a lock: `initialize` and
    /// `isShowing` may be called from any thread, and Swift 6 refuses unguarded
    /// global state.
    private static let state = TelyBotState()

    // MARK: - Public API

    /// Stores the configuration and validates the client id.
    ///
    /// Call once, typically in `application(_:didFinishLaunchingWithOptions:)`.
    ///
    /// A malformed client id fails loudly: it trips an assertion in debug and CI, and
    /// logs at fault level in a release build. It never throws into your app and never
    /// crashes a shipped one — but the bot stays switched off until the id is fixed,
    /// because the alternative is a 404 page wearing your support button.
    ///
    /// - Parameters:
    ///   - clientId: from **Install** in the Telybot dashboard. `tb_live_`
    ///     followed by 8–48 lowercase hex characters.
    ///   - baseUrl: override only for self-hosting or staging. Must match
    ///     `TelyBotConfiguration.defaultBaseUrl` when omitted; the literal is repeated
    ///     here because a public default argument cannot reference an internal constant.
    public static func initialize(clientId: String, baseUrl: String = "https://telybot.com") {
        do {
            let configuration = try TelyBotConfiguration(clientId: clientId, baseUrl: baseUrl)
            state.configuration = configuration
            TelyBotReplies.shared.start(configuration)
            // Said once, at start, where a developer reads it: an app without the camera
            // line is ended by iOS when a customer chooses Take Photo. Logged as an error
            // and nothing more, because a bot with photos and files off needs no line.
            if let warning = TelyBotRules.missingCameraLine(info: Bundle.main.infoDictionary) {
                TelyBotLog.error(warning)
            }
        } catch {
            state.configuration = nil
            fail("TelyBot.initialize failed and the bot is disabled. \(error)")
        }
    }

    /// Presents the chat over the host app.
    ///
    /// - Parameters:
    ///   - presenter: the view controller to present from. When `nil`, the top-most view
    ///     controller of the active window is used, which is what a button handler almost
    ///     always wants.
    ///   - question: optional: put in the chat's message box for the customer to send —
    ///     they still tap send. It travels in the URL's #fragment, never in a server log.
    ///     With the chat already showing, it replaces what is in the box.
    public static func show(from presenter: UIViewController? = nil, question: String? = nil) {
        onMain {
            guard let configuration = state.configuration else {
                fail("TelyBot.show() was called before a successful initialize(clientId:). Nothing was presented.")
                return
            }
            // Two taps on a support button must not stack two chats; a question for a
            // chat already showing goes into its message box instead.
            if let showing = state.presented {
                if let question = question { showing.prefill(question) }
                return
            }

            guard let host = (presenter ?? topMostViewController())?.topOfPresentationStack else {
                TelyBotLog.error("TelyBot.show() found no visible view controller to present from. Nothing was presented.")
                return
            }

            let controller = TelyBotViewController(configuration: configuration, question: question)
            controller.onCloseRequested = { TelyBot.dismiss() }
            // The one place a gone sheet is reported, however it went: the close button,
            // `dismiss()`, a swipe down, or the host dismissing it (or the screen under
            // it) itself. The controller calls this once. Identity-checked: a sheet
            // closed by `dismiss()` reports after a new one may already be up.
            controller.onDidDismiss = { [weak controller] in
                if TelyBot.state.presented === controller { TelyBot.state.presented = nil }
                TelyBot.state.onDismiss?()
            }

            controller.modalPresentationStyle = .pageSheet
            controller.presentationController?.delegate = controller
            if let sheet = controller.sheetPresentationController {
                sheet.detents = [.large()]
                // The grabber is the only hint that the sheet can be swiped away; the
                // close button covers everyone who never tries.
                sheet.prefersGrabberVisible = true
            }

            state.presented = controller
            host.present(controller, animated: true) {
                TelyBot.state.onShow?()
            }
        }
    }

    /// Closes the chat. Safe to call when nothing is showing.
    public static func dismiss() {
        onMain {
            guard let controller = state.presented else { return }
            state.presented = nil
            // `onDismiss` comes from the controller once it has gone (`onDidDismiss`).
            controller.presentingViewController?.dismiss(animated: true)
        }
    }

    /// Called on the main thread once the chat sheet is on screen.
    public static var onShow: (() -> Void)? {
        get { state.onShow }
        set { state.onShow = newValue }
    }

    /// Called on the main thread once the chat sheet has gone — by its close button, a
    /// swipe down, `dismiss()`, or your app dismissing it or the screen under it.
    public static var onDismiss: (() -> Void)? {
        get { state.onDismiss }
        set { state.onDismiss = newValue }
    }

    /// Called on the main thread when a person from the business has answered a
    /// customer who asked for one, while no chat was on screen — so they have not seen
    /// it. Once per new reply. Show a badge or a dot on your chat button;
    /// `hasUnreadReply` stays `true` until the customer opens the chat, which shows the
    /// reply. The SDK asks when your app comes to the foreground (once a minute at
    /// most), and when you call `checkForReplies()`.
    public static var onReply: (() -> Void)? {
        get { state.onReply }
        set { state.onReply = newValue }
    }

    /// `true` when the business has replied to this customer while no chat was on
    /// screen, until the customer opens the chat. Only a reply the chat itself has not
    /// shown yet counts. A chat that is loaded but not on screen — an embedded chat in a
    /// tab that is not selected — may draw the reply, but that is not the customer
    /// seeing it: it stays unread until a chat is on screen. Any thread.
    public static var hasUnreadReply: Bool {
        TelyBotReplies.shared.hasUnreadReply
    }

    /// Asks now whether the business has replied, rather than at the next foreground.
    /// At most one request every 10 seconds; none at all unless the customer asked for
    /// a person in the last 14 days. The answer arrives as `onReply`.
    public static func checkForReplies() {
        TelyBotReplies.shared.look(forced: true)
    }

    /// Your signed-in customer, so the chat does not ask them what your app already
    /// knows. Offered — never sent — in the forms that ask for them: "talk to a person",
    /// an order, a booking, and a welcome question for a name, a phone number or an
    /// email. The customer sees the values and submits them; until then nothing leaves
    /// the phone (they travel in the URL's #fragment, which no server sees). They are
    /// your app's word, not a verified identity, and are treated as typed by the
    /// customer. Each is optional; one that does not look like what it claims is
    /// dropped whole, never shortened: a name of up to 80 characters, a phone number of
    /// 8–15 digits (with spaces and `+ - ( ) .`, not starting `+0`), an email address of
    /// up to 254. Applies to every chat open now, embedded ones included, and every one
    /// after. The same details again change nothing.
    public static func setVisitor(name: String? = nil, phone: String? = nil, email: String? = nil) {
        guard state.replaceVisitor(TelyBotVisitor(name: name, phone: phone, email: email)) else { return }
        onMain {
            NotificationCenter.default.post(name: TelyBotViewController.visitorChanged, object: nil)
        }
    }

    /// Forgets `setVisitor`'s details — call it when the customer signs out.
    public static func clearVisitor() {
        setVisitor(name: nil, phone: nil, email: nil)
    }

    /// Your signed-in customer, PROVEN: a token your own server signed with the bot's
    /// identity secret (Your bot → Actions → Security → Verified visitors in the dashboard).
    /// The chat then knows who it is talking to without asking, and an action can look
    /// up their own order. Unlike `setVisitor`, this is asserted to the server, which
    /// verifies it; a token that does not verify is ignored there and the chat goes on
    /// as a visitor's. It travels in the URL's #fragment (no server log) and is kept in
    /// memory only. Sign it with HS256, `sub` = the customer's id in your system, `exp`
    /// within thirty days; pass a fresh one when it is about to expire. `nil` or
    /// anything that is not a JWT forgets it — call `clearUser()` on sign-out.
    ///
    /// Kept in memory only: call it after every app launch, BEFORE a chat is opened. A
    /// chat opened without it after a signed-in one is read as a sign-out.
    ///
    /// A fresh token for the same customer (the same `sub`) keeps the replies waiting
    /// (`hasUnreadReply`); another customer's, or none, forgets them.
    public static func setUser(_ token: String?) {
        replaceUser(TelyBotUser.clean(token), signedOut: false)
    }

    /// Forgets `setUser`'s token — call it when the customer signs out. The replies
    /// waiting go too, those of an earlier launch included.
    public static func clearUser() {
        replaceUser(nil, signedOut: true)
    }

    private static func replaceUser(_ next: String?, signedOut: Bool) {
        let previous = state.replaceUserToken(next)
        // The same token again is no news; no token at all may still find an earlier
        // launch's replies on the device.
        if previous == next && next != nil { return }
        TelyBotReplies.shared.userSaid(
            previous: TelyBotRules.ownerMark(previous),
            next: TelyBotRules.ownerMark(next),
            signedOut: signedOut
        )
        guard previous != next else { return }
        onMain {
            NotificationCenter.default.post(name: TelyBotViewController.visitorChanged, object: nil)
        }
    }

    /// The token from `setUser`, cleaned; `nil` for none.
    static var userToken: String? {
        state.userToken
    }

    /// The details from `setVisitor`, cleaned; `nil` for none.
    static var visitor: TelyBotVisitor? {
        state.visitor
    }

    /// From the reply check, on the main thread.
    static func deliverReply() {
        state.onReply?()
    }

    /// The chat as a view controller for one of your own screens — a Help tab, a support
    /// screen — instead of the sheet `show()` presents. Push it, or add it as a child.
    ///
    /// It has no close button: your screen's navigation is the way out. The chat starts
    /// below the top safe area (a navigation bar, the status bar) and pads itself above a
    /// tab bar or the home indicator, and it moves out of the keyboard's way itself. In
    /// SwiftUI, use `TelyBotView`.
    ///
    /// The controller conforms to `TelyBotChatControlling`:
    /// `(chat as? TelyBotChatControlling)?.prefill("Is this in stock?")`.
    ///
    /// - Parameter question: optional, as in `show(from:question:)`.
    /// - Returns: `nil` before a successful `initialize(clientId:)`.
    @MainActor
    public static func makeChatViewController(question: String? = nil) -> UIViewController? {
        makeController(question: question, showsCloseButton: false)
    }

    @MainActor
    static func makeController(question: String?, showsCloseButton: Bool) -> TelyBotViewController? {
        guard let configuration = state.configuration else {
            fail("TelyBot: the chat was asked for before a successful initialize(clientId:).")
            return nil
        }
        return TelyBotViewController(configuration: configuration, question: question, showsCloseButton: showsCloseButton)
    }

    /// Whether the chat is presented right now.
    ///
    /// Reads `false` once the sheet is gone by any route, including a swipe down or a
    /// dismissal the host performed itself.
    public static var isShowing: Bool {
        state.presented != nil
    }

    // MARK: - Internals

    /// Loud in development, survivable in production. `assertionFailure` is compiled
    /// out of release builds, so a shipping app gets a fault-level log and a disabled
    /// bot instead of a crash in front of its users.
    private static func fail(_ message: String) {
        TelyBotLog.fault(message)
        assertionFailure(message)
    }

    /// Runs `work` on the main thread: now when already there, else next on the main
    /// queue. The box carries the closure across; it is only ever run on main.
    private static func onMain(_ work: @escaping @MainActor () -> Void) {
        let box = MainWork(work)
        if Thread.isMainThread {
            MainActor.assumeIsolated { box.run() }
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated { box.run() }
            }
        }
    }

    @MainActor
    private static func topMostViewController() -> UIViewController? {
        // `UIApplication.windows` is deprecated and returns windows from background
        // scenes; presenting into one of those puts the chat on a screen nobody is
        // looking at.
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let foreground = scenes.filter { $0.activationState == .foregroundActive }
        let window = (foreground.isEmpty ? scenes : foreground)
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
            ?? foreground.flatMap { $0.windows }.first
        return window?.rootViewController
    }
}

/// `TelyBot`'s two pieces of state. A lock rather than the main actor, so that
/// `isShowing` can still be read synchronously from any thread.
private final class TelyBotState: @unchecked Sendable {
    private let lock = NSLock()
    private var storedConfiguration: TelyBotConfiguration?
    private weak var storedPresented: TelyBotViewController?

    /// `nil` until `initialize` succeeds. A failed `initialize` deliberately leaves it
    /// `nil` so that a later `show()` refuses instead of opening a 404 in front of
    /// somebody's customer.
    var configuration: TelyBotConfiguration? {
        get { lock.lock(); defer { lock.unlock() }; return storedConfiguration }
        set { lock.lock(); storedConfiguration = newValue; lock.unlock() }
    }

    /// Weak on purpose. While the sheet is up UIKit holds it; if the host tears down
    /// its modal stack without telling us, this goes `nil` on its own and `isShowing`
    /// stops lying.
    var presented: TelyBotViewController? {
        get { lock.lock(); defer { lock.unlock() }; return storedPresented }
        set { lock.lock(); storedPresented = newValue; lock.unlock() }
    }

    private var storedOnShow: (() -> Void)?
    private var storedOnDismiss: (() -> Void)?

    /// The host's callbacks; read and written from any thread, called on main.
    var onShow: (() -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return storedOnShow }
        set { lock.lock(); storedOnShow = newValue; lock.unlock() }
    }

    var onDismiss: (() -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return storedOnDismiss }
        set { lock.lock(); storedOnDismiss = newValue; lock.unlock() }
    }

    private var storedOnReply: (() -> Void)?
    private var storedVisitor: TelyBotVisitor?

    var onReply: (() -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return storedOnReply }
        set { lock.lock(); storedOnReply = newValue; lock.unlock() }
    }

    private var storedUserToken: String?

    var userToken: String? {
        lock.lock(); defer { lock.unlock() }
        return storedUserToken
    }

    /// Returns the token it replaced.
    func replaceUserToken(_ next: String?) -> String? {
        lock.lock(); defer { lock.unlock() }
        let previous = storedUserToken
        storedUserToken = next
        return previous
    }

    var visitor: TelyBotVisitor? {
        lock.lock(); defer { lock.unlock() }
        return storedVisitor
    }

    /// `false` when nothing changed.
    func replaceVisitor(_ next: TelyBotVisitor?) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard storedVisitor != next else { return false }
        storedVisitor = next
        return true
    }
}

/// A main-actor closure on its way to the main queue (see `TelyBot.onMain`).
private struct MainWork: @unchecked Sendable {
    let run: @MainActor () -> Void
    init(_ run: @escaping @MainActor () -> Void) { self.run = run }
}

private extension UIViewController {
    /// UIKit silently ignores `present` on a controller that is already presenting
    /// something, so walk to whatever is actually on top first.
    var topOfPresentationStack: UIViewController {
        var controller = self
        while let presented = controller.presentedViewController, !presented.isBeingDismissed {
            controller = presented
        }
        return controller
    }
}
#endif

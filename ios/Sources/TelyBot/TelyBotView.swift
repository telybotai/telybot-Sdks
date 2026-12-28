#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

/// The chat as a SwiftUI view, for a Help tab or a support screen of your own.
///
/// ```swift
/// TelyBotView()                                // after TelyBot.initialize(clientId:)
/// TelyBotView(question: "Is this in stock?")
/// ```
///
/// No close button: the screen it sits in is the way out. It starts below the top safe
/// area, pads itself above a tab bar or the home indicator, and moves out of the
/// keyboard's way itself (so SwiftUI's own keyboard avoidance is switched off for it).
/// A new `question` on a view already showing goes into the chat's message box.
/// Pass `active: false` while the view stays up but out of the customer's sight, so a
/// reply it draws still counts as unread.
///
/// To present the chat as a sheet instead, use `.telyBot(isPresented:question:)`.
@available(iOSApplicationExtension, unavailable)
public struct TelyBotView: View {
    private let question: String?
    private let active: Bool
    private let onClose: (() -> Void)?

    /// - Parameters:
    ///   - question: optional: put in the chat's message box for the customer to
    ///     send. It travels in the URL's #fragment, never in a server log.
    ///   - active: whether this chat is the one the customer is looking at (see
    ///     `TelyBotChatControlling.active`).
    public init(question: String? = nil, active: Bool = true) {
        self.question = question
        self.active = active
        self.onClose = nil
    }

    init(question: String?, onClose: @escaping () -> Void) {
        self.question = question
        self.active = true
        self.onClose = onClose
    }

    public var body: some View {
        TelyBotRepresentable(question: question, active: active, onClose: onClose)
            .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}

@available(iOSApplicationExtension, unavailable)
private struct TelyBotRepresentable: UIViewControllerRepresentable {
    let question: String?
    let active: Bool
    let onClose: (() -> Void)?

    final class Coordinator {
        var lastQuestion: String?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UIViewController {
        context.coordinator.lastQuestion = question
        // Before initialize(clientId:) there is no chat to show; TelyBot has already
        // said so in the log, and an empty controller is all there is to render.
        guard let controller = TelyBot.makeController(question: question, showsCloseButton: onClose != nil) else {
            return UIViewController()
        }
        controller.onCloseRequested = onClose
        controller.active = active
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let chat = controller as? TelyBotViewController else { return }
        chat.onCloseRequested = onClose
        chat.active = active
        if question != context.coordinator.lastQuestion {
            context.coordinator.lastQuestion = question
            if let question = question { chat.prefill(question) }
        }
    }
}

@available(iOSApplicationExtension, unavailable)
public extension View {
    /// Presents the chat as a sheet while `isPresented` is true, with its own close
    /// button; closing it (the button or a swipe down) sets `isPresented` back to false.
    ///
    /// SwiftUI owns this sheet: `TelyBot.isShowing`, `onShow` and `onDismiss` describe
    /// the sheet `TelyBot.show()` presents, not this one.
    func telyBot(isPresented: Binding<Bool>, question: String? = nil) -> some View {
        sheet(isPresented: isPresented) {
            TelyBotView(question: question, onClose: { isPresented.wrappedValue = false })
                .ignoresSafeArea()
        }
    }
}
#endif

import CommonCrypto
import Foundation

// The chat screen's decisions, free of UIKit and WebKit so that `swift test` covers
// them on a Mac. `TelyBotViewController` is the part that acts on them.

/// What the retry screen says. The same English sentences as the Android SDK's.
enum TelyBotFailure: Equatable {
    case offline, unavailable, insecure, restarted

    var message: String {
        switch self {
        case .offline: return "Chat isn't connecting. Check your internet connection and try again."
        case .unavailable: return "Chat is unavailable right now. Please try again in a moment."
        case .insecure: return "Chat couldn't be opened securely on this network."
        case .restarted: return "Chat had to restart on this device. Please try again."
        }
    }

    /// A load that failed before any answer: a certificate the device will not trust
    /// is its own message, everything else is the connection.
    static func forLoadError(domain: String, code: Int) -> TelyBotFailure {
        // NSURLErrorSecureConnectionFailed (-1200) … ClientCertificateRequired (-1206)
        domain == NSURLErrorDomain && (-1206 ... -1200).contains(code) ? .insecure : .offline
    }
}

enum TelyBotRules {

    // MARK: - The host app's own set-up

    /// The line an app must carry for "Take Photo or Video" in the chat's attach
    /// sheet. Without it iOS ends the app the moment a customer taps that option, in
    /// front of them, and nothing in a build or in review says so beforehand.
    static let cameraUsageKey = "NSCameraUsageDescription"

    /// What to log at start when the app's Info.plist has no camera line (missing, not
    /// a string, or blank), or `nil` when it has one. The SDK cannot supply the line:
    /// the wording is the app's own.
    static func missingCameraLine(info: [String: Any]?) -> String? {
        let words = (info?[cameraUsageKey] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard words.isEmpty else { return nil }
        return "TelyBot: this app's Info.plist has no \(cameraUsageKey). When photos and files are on "
            + "for your bot, iOS closes the app as soon as a customer chooses Take Photo in the chat. "
            + "Add the key with a sentence of your own, for example \"Attach a photo to your support conversation.\""
    }

    static let noAppForLink = "No app on this device can open that link."

    // MARK: - Loading

    /// A value for the URL's #fragment.
    static func fragmentEncoded(_ text: String) -> String {
        var allowed = CharacterSet.urlFragmentAllowed
        allowed.remove(charactersIn: "&=+#")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }

    /// The URL of a load after the first (Try again, a reload, a terminated web content
    /// process). No question and no visitor. With a user token it still says who is
    /// signed in, or the page reads the load as a sign-out and drops their chat:
    /// `{chat URL}?again=<n>#user=<jwt>`. The query is what makes it a load rather than
    /// a same-document jump; nothing reads it. Without a token, the plain URL.
    static func laterLoadURL(_ chatURL: URL, userToken: String?, count: Int) -> URL {
        let user = TelyBotUser.fragmentItems(userToken, encode: fragmentEncoded)
        guard !user.isEmpty,
              var parts = URLComponents(url: chatURL, resolvingAgainstBaseURL: false) else { return chatURL }
        parts.queryItems = (parts.queryItems ?? []) + [URLQueryItem(name: "again", value: String(count))]
        parts.percentEncodedFragment = user.joined(separator: "&")
        return parts.url ?? chatURL
    }

    /// Whether a redirect during a load may be followed in place (CONTRACT.md rule 2):
    /// the configured host or its `www.` twin, never from https down to http, on the same
    /// port (an upgrade from one scheme's default port to the other's is the same port),
    /// and to the chat page's own path or one below it.
    static func followsStartupRedirect(from chatURL: URL, to target: URL) -> Bool {
        TelyBotReplyFetch.followsRedirect(from: chatURL, to: target)
            && explicitPort(chatURL) == explicitPort(target)
            && (target.path == chatURL.path || target.path.hasPrefix(chatURL.path + "/"))
    }

    private static func explicitPort(_ url: URL) -> Int? {
        let standard = url.scheme?.lowercased() == "http" ? 80 : 443
        return url.port == standard ? nil : url.port
    }

    /// Reload a terminated web content process by itself once; dying again within a
    /// minute shows the retry screen instead of looping.
    static func reloadsAfterTermination(previous: Date?, now: Date) -> Bool {
        guard let previous = previous else { return true }
        return now.timeIntervalSince(previous) >= 60
    }

    // MARK: - Whose replies

    /// Who a `setUser` token says the customer is: its payload's `sub`, a string or a
    /// number, read WITHOUT verifying it (the server does that). `nil` for anything
    /// else: the customer is unknown.
    static func subject(_ token: String) -> String? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload += "=" }
        guard let data = Data(base64Encoded: payload),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        if let text = claims["sub"] as? String { return text.isEmpty ? nil : text }
        // A JSON true or false is an NSNumber too, and is not an id.
        guard let number = claims["sub"] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.stringValue
    }

    /// The short, one-way mark of whose the waiting replies are: it is what is kept in
    /// memory and on disk, never the id or the token. An unknown customer is the token
    /// itself, so only the very same token is the same customer. `nil` for no token.
    static func ownerMark(_ token: String?) -> String? {
        guard let token = token, !token.isEmpty else { return nil }
        let identity = subject(token).map { "sub:" + $0 } ?? "token:" + token
        let bytes = Array(identity.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        _ = CC_SHA256(bytes, CC_LONG(bytes.count), &digest)
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// Whether the waiting replies and the unread mark go. `stored`: the mark kept
    /// beside the waits; `previous` and `next`: the marks of the token replaced and the
    /// new one; `signedOut`: `clearUser()` was called.
    static func forgetsWaits(stored: String?, previous: String?, next: String?, signedOut: Bool) -> Bool {
        signedOut || (previous != nil && previous != next) || (stored != nil && stored != next)
    }

    // MARK: - Bridge

    /// Whether a script message's security origin is the chat's. `port` is 0 for the
    /// scheme's default, as `WKSecurityOrigin` reports it.
    static func isChatOrigin(scheme: String, host: String, port: Int, chatURL: URL) -> Bool {
        let standard = scheme.lowercased() == "http" ? 80 : 443
        return scheme.lowercased() == chatURL.scheme?.lowercased()
            && host.lowercased() == chatURL.host?.lowercased()
            && (port == 0 ? standard : port) == (chatURL.port ?? standard)
    }

    /// What the chrome is pinned to by a `telybot:theme` message.
    enum Appearance: Equatable { case device, light, dark }

    /// Only a fixed light or dark pins the chrome. "Match the visitor" (`auto`) must
    /// leave it following the device, or the web view's `prefers-color-scheme` freezes
    /// at what it was. `nil` for a message with no usable mode.
    static func appearance(mode: String?, setting: String?) -> Appearance? {
        guard mode == "light" || mode == "dark" else { return nil }
        if setting == "auto" { return .device }
        return mode == "dark" ? .dark : .light
    }

    /// `#rrggbb` as 0xRRGGBB. Anything else is "no accent".
    static func accent(_ value: String?) -> UInt32? {
        guard let value = value, value.utf8.count == 7, value.hasPrefix("#"),
              value.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return UInt32(value.dropFirst(), radix: 16)
    }

    // MARK: - Logging

    /// A URL as it may be logged: its scheme and host. A path, query or fragment can
    /// carry a phone number, a payment address or a token.
    static func loggable(_ url: URL) -> String {
        let scheme = url.scheme ?? "?"
        guard let host = url.host, !host.isEmpty else { return scheme + ":" }
        return scheme + "://" + host
    }
}

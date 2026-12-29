import XCTest
@testable import TelyBot

/// The chat screen's decisions.
final class TelyBotRulesTests: XCTestCase {

    private let chat = URL(string: "https://telybot.com/chat/tb_live_3f9a2c81")!

    // MARK: - The host app's own set-up

    func testAnAppWithoutTheCameraLineIsToldAtStart() {
        for info: [String: Any]? in [nil, [:], ["NSCameraUsageDescription": ""], ["NSCameraUsageDescription": "   "], ["NSCameraUsageDescription": 3]] {
            let said = TelyBotRules.missingCameraLine(info: info)
            XCTAssertNotNil(said, "no usable line in \(String(describing: info))")
            XCTAssertTrue(said?.contains("NSCameraUsageDescription") == true, "it names the key to add")
            XCTAssertTrue(said?.contains("Take Photo") == true, "and what the customer would have tapped")
        }
    }

    func testAnAppWithTheCameraLineIsToldNothing() {
        XCTAssertNil(TelyBotRules.missingCameraLine(info: ["NSCameraUsageDescription": "Attach a photo to your support conversation."]))
        XCTAssertEqual(TelyBotRules.cameraUsageKey, "NSCameraUsageDescription")
    }

    // MARK: - Later loads

    func testALaterLoadWithATokenSaysWhoIsSignedIn() {
        XCTAssertEqual(TelyBotRules.laterLoadURL(chat, userToken: "aaa.bbb.ccc", count: 1).absoluteString,
                       "https://telybot.com/chat/tb_live_3f9a2c81?again=1#user=aaa.bbb.ccc")
        let second = TelyBotRules.laterLoadURL(chat, userToken: "aaa.bbb.ccc", count: 2)
        XCTAssertEqual(second.absoluteString, "https://telybot.com/chat/tb_live_3f9a2c81?again=2#user=aaa.bbb.ccc")
        XCTAssertEqual(second.query, "again=2", "the token is never in the query")
        XCTAssertTrue(TelyBotConfiguration.staysInChat(second, chatURL: chat), "the query is ignored")
        XCTAssertTrue(TelyBotRules.followsStartupRedirect(from: chat, to: second))
    }

    func testALaterLoadWithoutATokenIsThePlainURL() {
        XCTAssertEqual(TelyBotRules.laterLoadURL(chat, userToken: nil, count: 3), chat)
        XCTAssertEqual(TelyBotRules.laterLoadURL(chat, userToken: "", count: 3), chat)
    }

    // MARK: - Redirects

    func testAStartupRedirectNeverDowngradesOrChangesPort() {
        func follows(_ a: String, _ b: String) -> Bool {
            TelyBotRules.followsStartupRedirect(from: URL(string: a)!, to: URL(string: b)!)
        }
        XCTAssertTrue(follows("https://example.com/c", "https://www.example.com/c"))
        XCTAssertTrue(follows("https://www.example.com/c", "https://example.com/c"))
        XCTAssertTrue(follows("http://localhost/c", "https://localhost/c"))
        XCTAssertTrue(follows("https://example.com/c", "https://example.com:443/c"))
        XCTAssertTrue(follows("http://localhost:3000/c", "https://localhost:3000/c"))
        XCTAssertFalse(follows("https://example.com/c", "http://example.com/c"))
        XCTAssertFalse(follows("https://example.com/c", "https://example.com:8443/c"))
        XCTAssertFalse(follows("http://localhost:3000/c", "http://localhost:4000/c"))
        XCTAssertFalse(follows("https://example.com/c", "https://other.example/c"))
    }

    func testAStartupRedirectStaysOnTheChatPagesPath() {
        let id = "tb_live_3f9a2c81"
        func follows(_ target: String, from: URL? = nil) -> Bool {
            TelyBotRules.followsStartupRedirect(from: from ?? chat, to: URL(string: target)!)
        }
        XCTAssertTrue(follows("https://www.telybot.com/chat/\(id)"))
        XCTAssertTrue(follows("https://www.telybot.com/chat/\(id)/"))
        XCTAssertTrue(follows("https://localhost/chat/\(id)", from: URL(string: "http://localhost/chat/\(id)")!))
        XCTAssertFalse(follows("https://www.telybot.com/"))
        XCTAssertFalse(follows("https://www.telybot.com/pricing"))
        XCTAssertFalse(follows("https://www.telybot.com/chat/\(id)X"))
        XCTAssertFalse(follows("https://www.telybot.com:8443/chat/\(id)"))
    }

    // MARK: - Web content process

    func testOneAutomaticReloadAMinute() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(TelyBotRules.reloadsAfterTermination(previous: nil, now: t))
        XCTAssertFalse(TelyBotRules.reloadsAfterTermination(previous: t, now: t.addingTimeInterval(59)))
        XCTAssertTrue(TelyBotRules.reloadsAfterTermination(previous: t, now: t.addingTimeInterval(60)))
    }

    // MARK: - Bridge and theme

    func testOnlyTheChatsOriginIsHeard() {
        XCTAssertTrue(TelyBotRules.isChatOrigin(scheme: "https", host: "telybot.com", port: 0, chatURL: chat))
        XCTAssertFalse(TelyBotRules.isChatOrigin(scheme: "http", host: "telybot.com", port: 0, chatURL: chat))
        XCTAssertFalse(TelyBotRules.isChatOrigin(scheme: "https", host: "evil.example", port: 0, chatURL: chat))
        XCTAssertFalse(TelyBotRules.isChatOrigin(scheme: "https", host: "telybot.com", port: 8443, chatURL: chat))
        let local = URL(string: "http://127.0.0.1:8971/chat/tb_live_3f9a2c81")!
        XCTAssertTrue(TelyBotRules.isChatOrigin(scheme: "http", host: "127.0.0.1", port: 8971, chatURL: local))
    }

    func testOnlyAFixedThemePinsTheChrome() {
        XCTAssertEqual(TelyBotRules.appearance(mode: "dark", setting: "auto"), .device)
        XCTAssertEqual(TelyBotRules.appearance(mode: "light", setting: "auto"), .device)
        XCTAssertEqual(TelyBotRules.appearance(mode: "dark", setting: "dark"), .dark)
        XCTAssertEqual(TelyBotRules.appearance(mode: "light", setting: "light"), .light)
        XCTAssertEqual(TelyBotRules.appearance(mode: "dark", setting: nil), .dark, "a page that does not say")
        XCTAssertNil(TelyBotRules.appearance(mode: "blue", setting: "auto"))
    }

    func testAccent() {
        XCTAssertEqual(TelyBotRules.accent("#1a2B3c"), 0x1a2b3c)
        for bad in ["", "red", "#fff", "#12345g", "#1234567", "+123456", nil] {
            XCTAssertNil(TelyBotRules.accent(bad))
        }
    }

    // MARK: - Failures and logging

    func testFailureMessagesAreTheAndroidOnes() {
        XCTAssertEqual(TelyBotFailure.forLoadError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet), .offline)
        XCTAssertEqual(TelyBotFailure.forLoadError(domain: NSURLErrorDomain, code: NSURLErrorServerCertificateUntrusted), .insecure)
        XCTAssertEqual(TelyBotFailure.forLoadError(domain: NSURLErrorDomain, code: NSURLErrorSecureConnectionFailed), .insecure)
        XCTAssertEqual(TelyBotFailure.forLoadError(domain: "WebKitErrorDomain", code: 102), .offline)
        XCTAssertEqual(TelyBotFailure.offline.message, "Chat isn't connecting. Check your internet connection and try again.")
        XCTAssertEqual(TelyBotFailure.unavailable.message, "Chat is unavailable right now. Please try again in a moment.")
        XCTAssertEqual(TelyBotFailure.insecure.message, "Chat couldn't be opened securely on this network.")
        XCTAssertEqual(TelyBotFailure.restarted.message, "Chat had to restart on this device. Please try again.")
    }

    func testALoggedURLIsSchemeAndHostOnly() {
        XCTAssertEqual(TelyBotRules.loggable(URL(string: "https://pay.example/x?phone=1#user=a.b.c")!), "https://pay.example")
        XCTAssertEqual(TelyBotRules.loggable(URL(string: "tel:+919876543210")!), "tel:")
        XCTAssertEqual(TelyBotRules.loggable(URL(string: "upi://pay?pa=someone@bank")!), "upi://pay")
        XCTAssertEqual(TelyBotRules.loggable(URL(string: "mailto:a@b.co")!), "mailto:")
    }
}

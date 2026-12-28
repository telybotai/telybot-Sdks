import XCTest
@testable import TelyBot

/// Whose the waiting replies are. The same table as the Android SDK's
/// `TelyBotOwnerTest`.
final class TelyBotOwnerTests: XCTestCase {

    /// A token whose payload is exactly `payload`, base64url without padding.
    private func token(_ payload: String, _ signature: String = "sig") -> String {
        let body = Data(payload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "eyJhbGciOiJIUzI1NiJ9." + body + "." + signature
    }

    private func mark(_ token: String?) -> String? { TelyBotRules.ownerMark(token) }

    /// `setUser(next)` over `previous` in one process: are the waits forgotten?
    private func forgets(_ previous: String?, _ next: String?, signedOut: Bool = false) -> Bool {
        TelyBotRules.forgetsWaits(stored: mark(previous), previous: mark(previous), next: mark(next), signedOut: signedOut)
    }

    func testTheTable() {
        let a = token(#"{"sub":"a","exp":1}"#)
        let fresh = token(#"{"sub":"a","exp":2}"#, "other")
        let b = token(#"{"sub":"b","exp":1}"#)
        XCTAssertFalse(forgets(a, fresh), "same sub, different token")
        XCTAssertFalse(forgets(a, a), "the same token")
        XCTAssertTrue(forgets(a, b), "another customer")
        XCTAssertTrue(forgets(a, nil), "setUser(nil)")
        XCTAssertTrue(forgets(a, nil, signedOut: true), "clearUser()")
        XCTAssertTrue(forgets(nil, nil, signedOut: true), "clearUser() forgets regardless")
        XCTAssertFalse(forgets(nil, nil), "setUser(nil) with nobody signed in or remembered")
        XCTAssertFalse(forgets(nil, a), "a visitor who signs in carries on")

        XCTAssertFalse(forgets(token(#"{"sub":42}"#), token(#"{"sub":42,"exp":9}"#)), "a number")
        XCTAssertFalse(forgets(token(#"{"sub":42}"#), token(#"{"sub":"42"}"#)), "a number reads as its string")
        XCTAssertTrue(forgets(token(#"{"sub":42}"#), token(#"{"sub":43}"#)))
    }

    func testAnUnknownCustomerIsOnlyTheSameByTheSameToken() {
        let unknown = [
            "aaa.bbb.ccc",                          // not JSON once decoded
            token("hello"),                         // not JSON
            token(#"["a"]"#),                       // not an object
            token(#"{"exp":1}"#),                   // no sub
            token(#"{"sub":""}"#),
            token(#"{"sub":true}"#),
            token(#"{"sub":null}"#),
            token(#"{"sub":{"id":1}}"#),
            "aaa.a.ccc"                             // a length no base64 has
        ]
        for t in unknown {
            XCTAssertNil(TelyBotRules.subject(t), t)
            XCTAssertFalse(forgets(t, t), "byte-identical: " + t)
            XCTAssertTrue(forgets(t, t + "x"), "any other string: " + t)
            XCTAssertTrue(forgets(t, token(#"{"sub":"a"}"#)), "then known: " + t)
            XCTAssertTrue(forgets(token(#"{"sub":"a"}"#), t), "from known: " + t)
        }
    }

    func testEveryPaddingLengthDecodes() {
        // Subjects a byte apart: payloads of every length mod 4 a token can have.
        for sub in ["a", "ab", "abc", "abcd", "u>?~é"] {
            XCTAssertEqual(TelyBotRules.subject(token(#"{"sub":"\#(sub)"}"#)), sub)
        }
    }

    func testTheMarkIsShortAndSaysNothing() {
        // Pinned on both platforms: the first 8 bytes of SHA-256("sub:42").
        XCTAssertEqual(mark(token(#"{"sub":42}"#)), "b9b6c0a6b1dbb3e6")
        XCTAssertNil(mark(nil))
        XCTAssertEqual(mark("aaa.bbb.ccc")?.count, 16)
    }

    // MARK: - A fresh process: only the mark on disk is left

    func testASignOutOrSwitchInAFreshProcessForgets() {
        let a = mark(token(#"{"sub":"a"}"#))
        let b = mark(token(#"{"sub":"b"}"#))

        // setUser / clearUser after the file was read.
        func after(_ next: String?, _ signedOut: Bool, _ stored: String?) -> Bool {
            var owner = TelyBotOwner()
            XCTAssertFalse(owner.read(stored: stored), "nothing said yet: left as it is")
            return owner.userSaid(previous: nil, next: next, signedOut: signedOut)
        }
        // …and before it (before initialize, or before the first unlock).
        func before(_ next: String?, _ signedOut: Bool, _ stored: String?) -> Bool {
            var owner = TelyBotOwner()
            let early = owner.userSaid(previous: nil, next: next, signedOut: signedOut)
            let late = owner.read(stored: stored)
            return early || late
        }
        for forgotten in [after, before] {
            XCTAssertTrue(forgotten(b, false, a), "setUser(B) over A's")
            XCTAssertFalse(forgotten(a, false, a), "A again")
            XCTAssertTrue(forgotten(nil, true, a), "clearUser()")
            XCTAssertTrue(forgotten(nil, true, nil), "clearUser(), a visitor's too")
            XCTAssertTrue(forgotten(nil, false, a), "setUser(nil) over A's")
            XCTAssertFalse(forgotten(nil, false, nil), "setUser(nil) leaves a visitor's")
            XCTAssertFalse(forgotten(b, false, nil), "a visitor's carries on into a sign-in")
        }
    }

    func testAClearBeforeTheReadIsNotUndoneByTheNextSignIn() {
        var owner = TelyBotOwner()
        XCTAssertTrue(owner.userSaid(previous: nil, next: nil, signedOut: true))
        XCTAssertFalse(owner.userSaid(previous: nil, next: "b", signedOut: false))
        XCTAssertTrue(owner.read(stored: nil))
        XCTAssertEqual(owner.mark, "b")
    }

    func testTheMarkKeptIsTheSignedInCustomers() {
        var owner = TelyBotOwner()
        XCTAssertFalse(owner.read(stored: "a"))
        owner.listed()
        XCTAssertNil(owner.mark, "a chat opened with nobody said is a visitor's")
        XCTAssertFalse(owner.userSaid(previous: nil, next: "a", signedOut: false))
        owner.listed()
        XCTAssertEqual(owner.mark, "a")
        XCTAssertFalse(owner.userSaid(previous: "a", next: "a", signedOut: false), "a refreshed token")
        XCTAssertEqual(owner.mark, "a")
        XCTAssertTrue(owner.userSaid(previous: "a", next: "b", signedOut: false))
        XCTAssertEqual(owner.mark, "b")
    }
}

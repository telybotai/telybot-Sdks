package com.telybot.sdk

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Whose the waiting replies are. The same table as ios/Tests/TelyBotTests/TelyBotOwnerTests.swift. */
class TelyBotOwnerTest {

    /** A token whose payload is exactly [payload], base64url without padding. */
    private fun token(payload: String, signature: String = "sig"): String {
        val body = java.util.Base64.getUrlEncoder().withoutPadding()
            .encodeToString(payload.toByteArray(Charsets.UTF_8))
        return "eyJhbGciOiJIUzI1NiJ9.$body.$signature"
    }

    private fun mark(token: String?) = TelyBotRules.ownerMark(token)

    /** `setUser(next)` over [previous] in one process: are the waits forgotten? */
    private fun forgets(previous: String?, next: String?, signedOut: Boolean = false) =
        TelyBotRules.forgetsWaits(mark(previous), mark(previous), mark(next), signedOut)

    @Test
    fun theTable() {
        val a = token("""{"sub":"a","exp":1}""")
        val fresh = token("""{"sub":"a","exp":2}""", "other")
        val b = token("""{"sub":"b","exp":1}""")
        assertFalse("same sub, different token", forgets(a, fresh))
        assertFalse("the same token", forgets(a, a))
        assertTrue("another customer", forgets(a, b))
        assertTrue("setUser(null)", forgets(a, null))
        assertTrue("clearUser()", forgets(a, null, signedOut = true))
        assertTrue("clearUser() forgets regardless", forgets(null, null, signedOut = true))
        assertFalse("setUser(null) with nobody signed in or remembered", forgets(null, null))
        assertFalse("a visitor who signs in carries on", forgets(null, a))

        assertFalse("a number", forgets(token("""{"sub":42}"""), token("""{"sub":42,"exp":9}""")))
        assertFalse("a number reads as its string", forgets(token("""{"sub":42}"""), token("""{"sub":"42"}""")))
        assertTrue(forgets(token("""{"sub":42}"""), token("""{"sub":43}""")))
    }

    @Test
    fun anUnknownCustomerIsOnlyTheSameByTheSameToken() {
        val unknown = listOf(
            "aaa.bbb.ccc",                          // not JSON once decoded
            token("hello"),                         // not JSON
            token("""["a"]"""),                     // not an object
            token("""{"exp":1}"""),                 // no sub
            token("""{"sub":""}"""),
            token("""{"sub":true}"""),
            token("""{"sub":null}"""),
            token("""{"sub":{"id":1}}"""),
            "aaa.a.ccc"                             // a length no base64 has
        )
        for (t in unknown) {
            assertNull(t, TelyBotRules.subject(t))
            assertFalse("byte-identical: $t", forgets(t, t))
            assertTrue("any other string: $t", forgets(t, t + "x"))
            assertTrue("then known: $t", forgets(t, token("""{"sub":"a"}""")))
            assertTrue("from known: $t", forgets(token("""{"sub":"a"}"""), t))
        }
    }

    @Test
    fun everyPaddingLengthDecodes() {
        // Subjects a byte apart: payloads of every length mod 4 a token can have.
        for (sub in listOf("a", "ab", "abc", "abcd", "u>?~é")) {
            assertEquals(sub, TelyBotRules.subject(token("""{"sub":"$sub"}""")))
        }
    }

    @Test
    fun theMarkIsShortAndSaysNothing() {
        // Pinned on both platforms: the first 8 bytes of SHA-256("sub:42").
        assertEquals("b9b6c0a6b1dbb3e6", mark(token("""{"sub":42}""")))
        assertNull(mark(null))
        assertEquals(16, mark("aaa.bbb.ccc")?.length)
    }

    // ------------------------------------------ a fresh process: only the mark on disk is left

    @Test
    fun aSignOutOrSwitchInAFreshProcessForgets() {
        val a = mark(token("""{"sub":"a"}"""))
        val b = mark(token("""{"sub":"b"}"""))

        // setUser / clearUser after the file was read.
        fun after(next: String?, signedOut: Boolean, stored: String?): Boolean {
            val owner = TelyBotOwner()
            assertFalse("nothing said yet: left as it is", owner.read(stored))
            return owner.userSaid(null, next, signedOut)
        }
        // …and before it (before init).
        fun before(next: String?, signedOut: Boolean, stored: String?): Boolean {
            val owner = TelyBotOwner()
            val early = owner.userSaid(null, next, signedOut)
            val late = owner.read(stored)
            return early || late
        }
        for (forgotten in listOf(::after, ::before)) {
            assertTrue("setUser(B) over A's", forgotten(b, false, a))
            assertFalse("A again", forgotten(a, false, a))
            assertTrue("clearUser()", forgotten(null, true, a))
            assertTrue("clearUser(), a visitor's too", forgotten(null, true, null))
            assertTrue("setUser(null) over A's", forgotten(null, false, a))
            assertFalse("setUser(null) leaves a visitor's", forgotten(null, false, null))
            assertFalse("a visitor's carries on into a sign-in", forgotten(b, false, null))
        }
    }

    @Test
    fun aClearBeforeTheReadIsNotUndoneByTheNextSignIn() {
        val owner = TelyBotOwner()
        assertTrue(owner.userSaid(null, null, true))
        assertFalse(owner.userSaid(null, "b", false))
        assertTrue(owner.read(null))
        assertEquals("b", owner.mark)
    }

    @Test
    fun theMarkKeptIsTheSignedInCustomers() {
        val owner = TelyBotOwner()
        assertFalse(owner.read("a"))
        owner.listed()
        assertNull("a chat opened with nobody said is a visitor's", owner.mark)
        assertFalse(owner.userSaid(null, "a", false))
        owner.listed()
        assertEquals("a", owner.mark)
        assertFalse("a refreshed token", owner.userSaid("a", "a", false))
        assertEquals("a", owner.mark)
        assertTrue(owner.userSaid("a", "b", false))
        assertEquals("b", owner.mark)
    }
}

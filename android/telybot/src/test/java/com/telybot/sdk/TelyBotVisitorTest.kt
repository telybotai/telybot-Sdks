package com.telybot.sdk

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** The cases of ios/Tests/TelyBotTests/TelyBotVisitorTests.swift. */
class TelyBotVisitorTest {

    private fun of(name: String? = null, phone: String? = null, email: String? = null) =
        TelyBotVisitor.of(name, phone, email)

    @Test
    fun userTokenShape() {
        val ok = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1MSJ9.abc_-123"
        assertEquals(ok, TelyBotUser.of(ok))
        assertEquals(ok, TelyBotUser.of("  $ok  "))
        for (bad in listOf("not a token", "a.b", "a.b.c!", "x".repeat(2001), "", null)) {
            assertNull(TelyBotUser.of(bad))
        }
        assertEquals("\"a.b.c\"", TelyBotUser.json("a.b.c"))
        assertEquals("\"\"", TelyBotUser.json(null))
    }

    @Test
    fun keepsWellFormedDetails() {
        val v = of("  Asha   Rao ", "+91 98765 43210", "asha@example.com")!!
        assertEquals("Asha Rao", v.name)
        assertEquals("+91 98765 43210", v.phone)
        assertEquals("asha@example.com", v.email)
    }

    @Test
    fun dropsWhatDoesNotLookLikeWhatItClaims() {
        assertNull(of("a".repeat(81), "call me", "x@y"))
        assertNull(of())
        assertNull(of(" \n\t ", "  ", ""))
        assertEquals("", of(phone = "12", email = "a@b.co")!!.phone)
        assertEquals("Line break and bell", of("Line\nbreak\tand\u0007bell")!!.name)
    }

    @Test
    fun nameIsKeptWholeOrDropped() {
        val eighty = "a".repeat(80)
        assertEquals(eighty, of(eighty)!!.name)
        val faces = "\uD83D\uDE00".repeat(80)
        assertEquals(faces, of(faces)!!.name)
        assertNull(of(faces + "\uD83D\uDE00"))
    }

    @Test
    fun nameKeepsJoinersSoftHyphensAndDirectionMarks() {
        val persian = "\u0639\u0644\u06CC\u200C\u0631\u0636\u0627"
        assertEquals(persian, of(persian)!!.name)
        val marks = "Ann\u00ADMarie \u200FX\u200DY"
        assertEquals(marks, of(marks)!!.name)
        assertEquals("A B C", of("A\u007FB\u00A0\u3000C")!!.name)
    }

    @Test
    fun phoneNeedsEightToFifteenDigits() {
        for (ok in listOf("1234 5678", "+1 (415) 555-0100", "123456789012345")) {
            assertEquals(ok, of(phone = ok)!!.phone)
        }
        for (bad in listOf(
            "1234567", "1234567890123456", "+0 1234 5678", "+(0) 1234 5678", "12345678 ext 9",
            "1-2-3-4-5-6-7-8" + " ".repeat(20) + "9"
        )) assertNull(bad, of(phone = bad))
    }

    @Test
    fun email() {
        assertEquals("a.b@mail.example.in", of(email = " a.b@mail.example.in ")!!.email)
        for (bad in listOf(
            "a@b.c", "a..b@example.com", "a@example..com", "@example.com", "a@.com", "a@b@c.com",
            "a b@c.com", "a@c.com."
        )) assertNull(bad, of(email = bad))
        val local = "a".repeat(254 - "@example.com".length)
        assertNotNull(of(email = "$local@example.com"))
        assertNull(of(email = "${local}a@example.com"))
    }

    @Test
    fun json() {
        val json = JSONObject(of("Asha & Co", null, "a+b@example.com")!!.json())
        assertEquals("Asha & Co", json.getString("name"))
        assertEquals("a+b@example.com", json.getString("email"))
        assertEquals("", json.getString("phone"))
    }
}

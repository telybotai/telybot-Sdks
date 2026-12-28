package com.telybot.sdk

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.URL

/** The cases of ios/Tests/TelyBotTests/TelyBotWaitsTests.swift that are Android's rules too. */
class TelyBotWaitsTest {

    private val c = "0b6f3c1e-2d4a-4b8e-9f10-1a2b3c4d5e6f"
    private val a0 = "2026-10-09T10:00:00.000Z"
    private val a1 = "2026-10-09T11:00:00.000Z"
    private val a2 = "2026-10-09T12:00:00.000Z"
    private val now = 1_800_000_000_000L

    private fun wait(at: String, page: String = at, told: String = at) = TelyBotWait(c, at, page, 1, told)

    private fun row(conversation: String, at: String, t: Long) =
        JSONObject().put("c", conversation).put("at", at).put("t", t)

    private fun incoming(at: String) = TelyBotWait.parse(JSONArray().put(row(c, at, now)), now)

    @Test
    fun parseKeepsThreeWellFormedRecentWaits() {
        val old = now - TelyBotWait.WAIT_TTL_MS - 1
        val list = JSONArray()
            .put(row(c, a0, now))
            .put(row("not-a-uuid", a0, now))
            .put(row(c, "10 o'clock", now))
            .put(row(c, a0, old))
            .put(row(c, a1, now))
        assertEquals(listOf(a0), TelyBotWait.parse(list, now).map { it.at })
        assertTrue(TelyBotWait.parse(null, now).isEmpty())
    }

    @Test
    fun aHiddenChatMovingOnLightsNothingByItselfButCallsForALook() {
        val prior = listOf(wait(a0))
        val hidden = incoming(a1)
        assertTrue(TelyBotWait.merge(prior, hidden, seen = false))
        assertEquals(a0, hidden[0].at)
        assertEquals(a1, hidden[0].page)
        assertEquals(a0, hidden[0].told)
        assertFalse(TelyBotWait.anyUnseen(hidden))

        // The same list again, or a chat we did not know of, is nothing new to look for.
        assertFalse(TelyBotWait.merge(hidden, incoming(a1), seen = false))
        assertFalse(TelyBotWait.merge(emptyList(), incoming(a1), seen = false))

        // The look found a person's reply at a1: unread until a chat is on screen.
        hidden[0].told = a1
        assertTrue(TelyBotWait.anyUnseen(hidden))
        TelyBotWait.markSeen(hidden)
        assertEquals(a1, hidden[0].at)
        assertFalse(TelyBotWait.anyUnseen(hidden))
    }

    @Test
    fun aChatThatHasNotRenderedHasShownNothing() {
        val unseen = listOf(wait(a0, a1, a1))
        TelyBotWait.markSeen(unseen, rendered = false)
        assertEquals("offline: the reply stays unseen", a0, unseen[0].at)
        assertTrue(TelyBotWait.anyUnseen(unseen))
        TelyBotWait.markSeen(unseen, rendered = true)
        assertFalse(TelyBotWait.anyUnseen(unseen))
    }

    @Test
    fun aHiddenChatDoesNotRaiseWhatWasTold() {
        val hidden = incoming(a2)
        TelyBotWait.merge(listOf(wait(a0, a1, a1)), hidden, seen = false)
        assertEquals(a1, hidden[0].told)
        assertEquals(a2, hidden[0].page)
    }

    @Test
    fun aChatOnScreenMovesWhatTheCustomerHasSeen() {
        val onScreen = incoming(a1)
        TelyBotWait.merge(listOf(wait(a0)), onScreen, seen = true)
        assertEquals(a1, onScreen[0].at)
        assertFalse(TelyBotWait.anyUnseen(onScreen))
    }

    @Test
    fun aNewWaitStartsSeenWherever() {
        val fresh = incoming(a1)
        TelyBotWait.merge(emptyList(), fresh, seen = false)
        assertEquals(listOf(a1, a1, a1), listOf(fresh[0].at, fresh[0].page, fresh[0].told))
        assertFalse(TelyBotWait.anyUnseen(fresh))
    }

    @Test
    fun whatTheCustomerWasToldSurvivesThePagesList() {
        val told = incoming(a0)
        TelyBotWait.merge(listOf(wait(a0, told = a2)), told, seen = true)
        assertEquals(a2, told[0].told)
        assertTrue(TelyBotWait.anyUnseen(told))
        val drawn = incoming(a2)
        TelyBotWait.merge(told, drawn, seen = true)
        assertFalse(TelyBotWait.anyUnseen(drawn))
    }

    @Test
    fun redirectsStayOnTheChatsOwnSite() {
        val origin = URL("https://example.com/api/business/v1/widget/tb_live_3f9a2c81/messages?conversationId=x")
        fun follows(to: String, from: URL = origin) = TelyBotWait.mayFollow(from, URL(to), from)
        assertTrue(follows("https://example.com/other"))
        assertTrue(follows("https://www.example.com/api"))
        assertTrue(follows("https://EXAMPLE.com/api"))
        assertFalse(follows("http://example.com/api"))
        assertFalse(follows("https://evil.example/api"))
        assertFalse(follows("https://example.com.evil.example/api"))
        assertFalse(follows("https://notexample.com/api"))
        assertFalse(follows("https://api.example.com/api"))
        assertTrue(follows("https://example.com/a", URL("http://www.example.com/a")))
    }
}

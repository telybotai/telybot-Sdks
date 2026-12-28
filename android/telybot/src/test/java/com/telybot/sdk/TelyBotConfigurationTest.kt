package com.telybot.sdk

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The rules of ios/Tests/TelyBotTests/TelyBotConfigurationTests.swift, on Android's side. */
class TelyBotConfigurationTest {

    private val chat = "https://telybot.com/chat/tb_live_835686cd7c9bf18b9f70c34f"
    private val path = "/chat/tb_live_835686cd7c9bf18b9f70c34f"

    private fun isChat(scheme: String, host: String, path: String, port: Int = -1) =
        TelyBotRules.isChatPage(scheme, host, port, path, "https", "telybot.com", -1, this.path)

    @Test
    fun plainHttpOnlyOnTheDevelopersOwnNetwork() {
        for (host in listOf(
            "localhost", "dev.localhost", "macbook.local", "127.0.0.1", "10.0.2.2", "172.16.0.4",
            "172.31.255.1", "192.168.1.5", "192.168.0.10", "10.0.0.0", "169.254.10.1", "[::1]", "::1", "fd12::1", "fe80::1"
        )) assertTrue(host, TelyBot.isLocalHost(host))
        for (host in listOf(
            "example.com", "telybot.com", "172.32.0.1", "8.8.8.8", "127.0.0.1.example.com",
            "localhost.example.com", "2001:db8::1", "010.1.1.1", "172.016.0.1", "0127.0.0.1"
        )) assertFalse(host, TelyBot.isLocalHost(host))
    }

    @Test
    fun onlyTheSharedSchemesLeaveForTheSystem() {
        for (s in listOf("http", "https", "HTTPS", "mailto", "tel", "sms", "whatsapp", "upi", "geo", "maps")) {
            assertTrue(s, TelyBot.isExternalScheme(s))
        }
        for (s in listOf("intent", "fb", "myapp", "itms-services", "file", "javascript", "data", "about", "")) {
            assertFalse(s, TelyBot.isExternalScheme(s))
        }
    }

    @Test
    fun internalSchemesAreBlockedSilently() {
        for (s in listOf("blob", "data", "javascript", "JavaScript", "BLOB", "Data")) {
            assertTrue(s, TelyBotRules.isSilentlyBlocked(s))
        }
        for (s in listOf("http", "https", "tel", "mailto", "sms", "whatsapp", "about")) {
            assertFalse(s, TelyBotRules.isSilentlyBlocked(s))
        }
    }

    @Test
    fun theChatPageStaysWhateverItsQueryOrFragment() {
        // Uri.path carries neither, so "?again=1#user=a.b.c" is the same path.
        assertTrue(isChat("https", "telybot.com", path))
        assertTrue(isChat("HTTPS", "TelyBot.com", path, 443))
        assertTrue(isChat("https", "telybot.com", "$path/"))
    }

    @Test
    fun everythingElseLeaves() {
        assertFalse(isChat("https", "telybot.com", "/"))
        assertFalse(isChat("https", "telybot.com", "/pricing"))
        assertFalse(isChat("https", "telybot.com", "/chat/tb_live_0000000000000000000000ff"))
        assertFalse(isChat("http", "telybot.com", path))
        assertFalse(isChat("https", "evil.example", path))
        assertFalse(isChat("https", "telybot.com", "${path}EXTRA"))
        assertFalse(isChat("https", "telybot.com", path, 8443))
    }

    @Test
    fun aFirstLoadRedirectMayOnlyReachTheConfiguredHostOrItsWwwForm() {
        fun same(host: String, chatHost: String = "telybot.com") =
            TelyBotRules.isSameSite("https", host, chatHost, "https")
        assertTrue(same("telybot.com"))
        assertTrue(same("WWW.telybot.com"))
        assertTrue(same("example.in", "www.example.in"))
        assertFalse(same("www.www.telybot.com"))
        assertFalse(same("evil.example"))
        assertFalse(same("telybot.com.evil.example"))
    }

    @Test
    fun aFirstLoadRedirectNeverGoesDownToHttp() {
        assertFalse(TelyBotRules.isSameSite("http", "telybot.com", "telybot.com", "https"))
        assertTrue(TelyBotRules.isSameSite("http", "localhost", "localhost", "http"))
        assertTrue(TelyBotRules.isSameSite("https", "localhost", "localhost", "http"))
        assertFalse(TelyBotRules.isSameSite("intent", "telybot.com", "telybot.com", "https"))
    }

    @Test
    fun aFirstLoadRedirectStaysOnTheChatPagesPathAndPort() {
        fun same(scheme: String, port: Int, path: String, chatScheme: String = "https", chatPort: Int = -1) =
            TelyBotRules.isSameChatPage(scheme, port, path, chatScheme, chatPort, "/chat/tb_live_0123456789abcdef")
        assertTrue(same("https", -1, "/chat/tb_live_0123456789abcdef"))
        assertTrue(same("https", 443, "/chat/tb_live_0123456789abcdef"))
        assertTrue(same("https", -1, "/chat/tb_live_0123456789abcdef/"))
        // http on its standard port up to https on its own is the same port.
        assertTrue(same("https", -1, "/chat/tb_live_0123456789abcdef", chatScheme = "http", chatPort = 80))
        assertFalse(same("https", -1, "/"))
        assertFalse(same("https", -1, "/pricing"))
        assertFalse(same("https", -1, "/chat/tb_live_0123456789abcdefX"))
        assertFalse(same("https", 8443, "/chat/tb_live_0123456789abcdef"))
        assertFalse(same("http", 4000, "/chat/tb_live_0123456789abcdef", chatScheme = "http", chatPort = 3000))
    }

    @Test
    fun aLaterLoadSaysWhoIsSignedIn() {
        assertEquals("$chat?again=1#user=aaa.bbb.ccc", TelyBotRules.laterLoadUrl(chat, "aaa.bbb.ccc", 1))
        assertEquals("$chat?again=2#user=aaa.bbb.ccc", TelyBotRules.laterLoadUrl(chat, "aaa.bbb.ccc", 2))
        assertEquals(chat, TelyBotRules.laterLoadUrl(chat, null, 3))
    }

    @Test
    fun onlyAFragmentChangeIsAJumpWithinThePage() {
        assertTrue(TelyBotRules.isFragmentJump("$chat#top", chat))
        assertTrue(TelyBotRules.isFragmentJump("$chat#b", "$chat#a"))
        assertFalse(TelyBotRules.isFragmentJump(chat, chat))
        assertFalse(TelyBotRules.isFragmentJump("$chat?t=1#top", chat))
        assertFalse(TelyBotRules.isFragmentJump("$chat#top", null))
    }

    @Test
    fun aDeadRendererIsReloadedOnceAMinute() {
        assertTrue(TelyBotRules.mayReloadAfterCrash(null, 0))
        assertFalse(TelyBotRules.mayReloadAfterCrash(1_000, 60_999))
        assertTrue(TelyBotRules.mayReloadAfterCrash(1_000, 61_000))
    }

    @Test
    fun theQuestionIsTrimmedAndCutToWholeCharacters() {
        assertEquals("Is this in stock?", TelyBotRules.question("  Is this in stock?\n"))
        assertEquals(null, TelyBotRules.question(" \n "))
        assertEquals(null, TelyBotRules.question(null))
        val face = "\uD83D\uDE00"
        assertEquals(face.repeat(500), TelyBotRules.question(" " + face.repeat(501)))
        assertEquals("a".repeat(500), TelyBotRules.question("a".repeat(600)))
    }

    @Test
    fun theFileChooserAsksForEveryAcceptedType() {
        val known = mapOf("pdf" to "application/pdf", "txt" to "text/plain")
        val page = "image/jpeg,image/png,image/webp,image/gif,application/pdf,.pdf,.docx,.txt,.csv,.md"
        assertEquals(
            listOf(
                "image/jpeg", "image/png", "image/webp", "image/gif", "application/pdf",
                "text/plain", "text/csv", "text/markdown"
            ),
            TelyBotRules.fileTypes(page.split(',')) { known[it] }
        )
        assertEquals(listOf("image/*"), TelyBotRules.fileTypes(listOf("image/*")) { null })
        assertEquals(emptyList<String>(), TelyBotRules.fileTypes(listOf("")) { null })
        assertEquals(emptyList<String>(), TelyBotRules.fileTypes(listOf(".zzz", "junk")) { null })
    }
}

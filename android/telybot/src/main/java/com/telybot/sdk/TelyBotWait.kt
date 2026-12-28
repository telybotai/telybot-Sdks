package com.telybot.sdk

import org.json.JSONArray
import java.net.URL

/**
 * One chat waiting for a person, and the rules of [TelyBotReplies] about it.
 *
 * @property at the place the customer has seen: the page's place as a chat ON SCREEN last
 *           reported it. The check asks for rows after it.
 * @property page the page's place as any chat last reported it, hidden ones included. A chat
 *           coming on screen shows the customer everything up to it.
 * @property told the newest reply the app has been told about, so a foreground does not tell it
 *           twice. Never below [at].
 */
internal class TelyBotWait(
    val conversation: String,
    var at: String,
    var page: String,
    val since: Long,
    var told: String
) {

    companion object {
        const val MAX_WAITS = 3
        const val WAIT_TTL_MS = 14L * 24 * 60 * 60 * 1000

        val CONVERSATION_SHAPE = Regex("^[0-9a-f-]{36}\$", RegexOption.IGNORE_CASE)
        /** The server's ISO time, as the page stores it. Compared as strings, as the page does. */
        val TIME_SHAPE = Regex("^[0-9T:.+\\-Z]{0,40}\$")

        /** The page's `telybot:waits` list: the first three, the malformed and old ones dropped. */
        fun parse(list: JSONArray?, now: Long): MutableList<TelyBotWait> {
            val parsed = mutableListOf<TelyBotWait>()
            if (list == null) return parsed
            for (i in 0 until minOf(list.length(), MAX_WAITS)) {
                val w = list.optJSONObject(i) ?: continue
                val c = w.optString("c")
                val at = w.optString("at")
                val since = w.optLong("t", 0L)
                if (!CONVERSATION_SHAPE.matches(c) || !TIME_SHAPE.matches(at)) continue
                if (since <= 0L || now - since >= WAIT_TTL_MS) continue
                parsed.add(TelyBotWait(c, at, at, since, at))
            }
            return parsed
        }

        /**
         * Carries our two marks from [prior] into the page's new list, [incoming]: what the app
         * was already told about survives, and a place a hidden chat reported ([seen] false)
         * does not count as seen. True when a hidden chat's page moved on.
         */
        fun merge(prior: List<TelyBotWait>, incoming: List<TelyBotWait>, seen: Boolean): Boolean {
            val before = prior.associateBy { it.conversation }
            var hiddenPageMoved = false
            for (w in incoming) {
                val p = before[w.conversation] ?: continue
                if (seen) {
                    w.told = maxOf(p.told, w.at)
                } else {
                    if (p.at < w.at) w.at = p.at
                    w.told = maxOf(p.told, w.at)
                    if (w.page > p.page) hiddenPageMoved = true
                }
            }
            return hiddenPageMoved
        }

        /**
         * A chat came on screen: what a hidden one drew is in front of the customer now. Only a
         * chat that has rendered draws anything.
         */
        fun markSeen(waits: List<TelyBotWait>, rendered: Boolean = true) {
            if (!rendered) return
            for (w in waits) if (w.page > w.at) w.at = w.page
        }

        fun anyUnseen(waits: List<TelyBotWait>): Boolean = waits.any { it.told > it.at }

        /** The same host as [start], or its www / apex twin; never from https down to http. */
        fun mayFollow(from: URL, to: URL, start: URL): Boolean {
            val scheme = to.protocol.lowercase()
            val upOrLevel = scheme == "https" || (scheme == "http" && from.protocol.equals("http", ignoreCase = true))
            if (!upOrLevel) return false
            val host = to.host.lowercase()
            val home = start.host.lowercase()
            return host == home || host == "www.$home" || home == "www.$host"
        }
    }
}

/**
 * Whose the waiting replies are, across [TelyBot.setUser], [TelyBot.clearUser] and the read of the
 * device's copy, in either order. Changed on the replies' worker only.
 */
internal class TelyBotOwner {
    /** The mark kept beside the waits; null for a visitor's. */
    @Volatile
    var mark: String? = null
        private set

    /** The app has called setUser or clearUser in this process, and with whom last. */
    private var said = false
    private var user: String? = null

    /** Told to forget before the device's copy was read: it goes when it is. */
    private var dropStored = false
    private var hasRead = false

    /** setUser or clearUser. True: forget the waits and the unread mark. */
    fun userSaid(previous: String?, next: String?, signedOut: Boolean): Boolean {
        val forget = TelyBotRules.forgetsWaits(mark, previous, next, signedOut)
        said = true
        user = next
        mark = next
        if (forget && !hasRead) dropStored = true
        return forget
    }

    /**
     * The device's copy was read, kept under [stored]. True: it is not this customer's. An app
     * that has said nothing keeps it as it is.
     */
    fun read(stored: String?): Boolean {
        val drop = dropStored || (said && TelyBotRules.forgetsWaits(stored, null, user, false))
        mark = if (said) user else stored
        dropStored = false
        hasRead = true
        return drop
    }

    /** The page listed its waits: they are whoever is signed in now. */
    fun listed() {
        mark = user
    }
}

package com.telybot.sdk

/**
 * Whether the full-screen chat is showing, from the moment [TelyBot.show] is called until it is
 * dismissed — not only while its Activity exists, which is a moment later. Not thread safe:
 * [TelyBot] guards it. `now` is in milliseconds on any steady clock.
 */
internal class TelyBotLaunches {

    private var lastId = 0
    private var pending = 0
    private var pendingSince = 0L
    private var open = false
    private val cancelled = HashSet<Int>()

    /** A question asked of a chat that was still on its way; see [arrived]. */
    private var question: String? = null

    /**
     * A launch counts for [TIMEOUT_MS] at most: Android drops a start from the background without
     * a word, and a chat that never arrives must not leave [TelyBot.show] dead.
     */
    private fun launching(now: Long): Boolean = pending != 0 && now - pendingSince < TIMEOUT_MS

    fun isShowing(now: Long): Boolean = open || launching(now)

    /** A new launch's id. Only when not [isShowing]. */
    fun begin(now: Long): Int {
        pending = ++lastId
        pendingSince = now
        question = null
        return pending
    }

    /** `startActivity` threw: nothing is on its way. */
    fun failed(id: Int) {
        if (pending == id) pending = 0
    }

    /** True if a launch is on its way, which then takes [text] with it. */
    fun hold(text: String, now: Long): Boolean {
        if (!launching(now)) return false
        question = text
        return true
    }

    /** `dismiss()` while a chat is on its way: it closes as it arrives. False if none is. */
    fun cancel(now: Long): Boolean {
        if (!launching(now)) return false
        cancelled.add(pending)
        pending = 0
        return true
    }

    /** True once, for a chat that was dismissed before it arrived. */
    fun wasCancelled(id: Int): Boolean = cancelled.remove(id)

    /** The chat of launch [id] is up. Returns the question it was asked on its way, if any. */
    fun arrived(id: Int): String? {
        open = true
        if (pending != id) return null
        pending = 0
        return question.also { question = null }
    }

    /** The chat on screen is closing. A newer one may still be on its way. */
    fun close() {
        open = false
    }

    private companion object {
        private const val TIMEOUT_MS = 5_000L
    }
}

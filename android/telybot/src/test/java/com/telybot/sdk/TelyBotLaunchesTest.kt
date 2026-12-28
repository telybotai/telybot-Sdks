package com.telybot.sdk

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** show() and dismiss() as iOS has them: showing from the one, not showing from the other. */
class TelyBotLaunchesTest {

    private val launches = TelyBotLaunches()

    @Test
    fun showingFromShowUntilTheChatCloses() {
        val id = launches.begin(0)
        assertTrue(launches.isShowing(1))
        assertFalse(launches.wasCancelled(id))
        assertNull(launches.arrived(id))
        assertTrue(launches.isShowing(60_000))
        launches.close()
        assertFalse(launches.isShowing(60_001))
    }

    @Test
    fun dismissRightAfterShowClosesTheChatAsItArrives() {
        val first = launches.begin(0)
        assertTrue(launches.cancel(1))
        assertFalse(launches.isShowing(2))
        // show() again at once: a chat of its own, which the first one's arrival does not touch.
        val second = launches.begin(3)
        assertTrue(launches.wasCancelled(first))
        assertFalse(launches.wasCancelled(first))
        assertFalse(launches.wasCancelled(second))
        assertTrue(launches.isShowing(4))
    }

    @Test
    fun aQuestionAskedOfAChatOnItsWayGoesWithIt() {
        val id = launches.begin(0)
        assertTrue(launches.hold("Is this in stock?", 1))
        assertEquals("Is this in stock?", launches.arrived(id))
        assertFalse(launches.hold("Another", 2))
    }

    @Test
    fun aLaunchThatNeverArrivesExpires() {
        launches.begin(0)
        assertTrue(launches.isShowing(4_999))
        assertFalse(launches.isShowing(5_000))
        assertFalse(launches.cancel(5_000))
    }

    @Test
    fun aStartThatThrewLeavesNothingBehind() {
        launches.failed(launches.begin(0))
        assertFalse(launches.isShowing(1))
    }

    @Test
    fun aClosingChatLeavesANewerLaunchShowing() {
        launches.arrived(launches.begin(0))
        launches.close()
        launches.begin(1)
        launches.close()
        assertTrue(launches.isShowing(2))
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.os.SystemClock
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.test.platform.app.InstrumentationRegistry
import com.osfans.trime.daemon.RimeDaemon
import com.osfans.trime.ime.keyboard.KeyboardView
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Two thumbs overlapping on the real keyboard: every letter pressed is typed, in the order the fingers landed. */
class LetterOverlapTest {
    private data class Point(val x: Float, val y: Float)

    @Test fun overlappingLettersAreNotLostWhenAFingerDriftsOrLandsBesideItsKey() = runBlocking {
        val ins = InstrumentationRegistry.getInstrumentation()
        val store = AiStore.get(ins.targetContext)
        val old = store.config
        val session = RimeDaemon.createSession("letter-overlap-test")
        try {
            store.update { it.copy(enabled = false) }
            TestKeyboard.open(ins)
            session.runOnReady { clearComposition(); setRuntimeOption("ascii_mode", true) }
            val keys = TestKeyboard.keys()
            fun key(letter: Char) = keys.first { it.code == KeyEvent.KEYCODE_A + (letter - 'a') }
            fun center(letter: Char) = key(letter).let { Point(it.x + it.w / 2f, it.y + it.h / 2f) }
            val dp = ins.targetContext.resources.displayMetrics.density

            // English letters stay in the engine until a space, so they can be read back there.
            suspend fun typed(older: List<Point>, newer: List<Point>, cancelNewer: Boolean = false): String {
                session.runOnReady { clearComposition() }
                overlap(older, newer, cancelNewer)
                Thread.sleep(400)
                return session.runOnReady { rawInputCached }.lowercase()
            }

            val g = center('g')
            val o = center('o')
            assertEquals("plain overlap", "go", typed(listOf(g), listOf(o)))
            // A thumb rolling off its key while the other one is down.
            val below = Point(g.x, g.y + key('g').h / 2f + 14 * dp)
            assertEquals("older finger drifts", "go", typed(listOf(g, below), listOf(o)))
            val beside = Point(o.x, o.y + key('o').h / 2f + 14 * dp)
            assertEquals("newer finger drifts", "go", typed(listOf(g), listOf(o, beside)))
            // The indent left of A belongs to A, also when it is more than a slop away from the key.
            val a = key('a')
            val indent = Point(a.x - 12 * dp, a.y + a.h / 2f)
            assertTrue("the second row is indented", indent.x > 0)
            assertEquals("newer finger in the indent", "oa", typed(listOf(o), listOf(indent)))
            assertEquals("older finger in the indent", "ao", typed(listOf(indent), listOf(o)))
            // Only the system takes a touch back.
            assertEquals("canceled pointer", "g", typed(listOf(g), listOf(o), cancelNewer = true))
        } finally {
            session.runOnReady { clearComposition(); setRuntimeOption("ascii_mode", false) }
            store.update { old }
            RimeDaemon.destroySession("letter-overlap-test")
        }
    }

    /** Older finger down, newer finger down, both follow their path, older finger up, newer finger up. */
    private fun overlap(older: List<Point>, newer: List<Point>, cancelNewer: Boolean) {
        // Straight to the view: the system may not deliver an injected FLAG_CANCELED.
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val view = KeyboardView.visible()!!
        val origin = IntArray(2).also(view::getLocationOnScreen)
        val start = SystemClock.uptimeMillis()
        val up = MotionEvent.ACTION_POINTER_UP
        val second = 1 shl MotionEvent.ACTION_POINTER_INDEX_SHIFT

        fun send(action: Int, points: List<Pair<Int, Point>>, flags: Int = 0) {
            val properties = points.map { (id, _) ->
                MotionEvent.PointerProperties().apply { this.id = id; toolType = MotionEvent.TOOL_TYPE_FINGER }
            }
            val coordinates = points.map { (_, point) ->
                MotionEvent.PointerCoords().apply { x = point.x - origin[0]; y = point.y - origin[1]; pressure = 1f; size = 1f }
            }
            val event = MotionEvent.obtain(
                start, SystemClock.uptimeMillis(), action, points.size, properties.toTypedArray(), coordinates.toTypedArray(),
                0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, flags,
            )
            instrumentation.runOnMainSync { view.dispatchTouchEvent(event) }
            event.recycle()
            Thread.sleep(12)
        }

        send(MotionEvent.ACTION_DOWN, listOf(0 to older.first()))
        send(MotionEvent.ACTION_POINTER_DOWN or second, listOf(0 to older.first(), 1 to newer.first()))
        send(MotionEvent.ACTION_MOVE, listOf(0 to older.last(), 1 to newer.last()))
        if (cancelNewer) {
            send(up or second, listOf(0 to older.last(), 1 to newer.last()), MotionEvent.FLAG_CANCELED)
            send(MotionEvent.ACTION_UP, listOf(0 to older.last()))
        } else {
            send(up, listOf(0 to older.last(), 1 to newer.last()))
            send(MotionEvent.ACTION_UP, listOf(1 to newer.last()))
        }
    }
}

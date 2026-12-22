// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.app.Instrumentation
import android.content.Intent
import androidx.test.uiautomator.By
import androidx.test.uiautomator.StaleObjectException
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import com.osfans.trime.ime.keyboard.KeyboardView
import org.junit.Assert.assertTrue

internal object TestKeyboard {
    /** A fresh test editor with this keyboard open. */
    fun open(ins: Instrumentation) {
        val device = UiDevice.getInstance(ins)
        val packageName = ins.targetContext.packageName
        val service = "$packageName/com.osfans.trime.ime.core.TrimeInputMethodService"
        device.executeShellCommand("settings put secure show_ime_with_hard_keyboard 1")
        device.executeShellCommand("ime enable $service")
        device.executeShellCommand("ime set $service")
        ins.context.startActivity(
            Intent().setClassName(ins.context.packageName, TestEditorActivity::class.java.name)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        )
        assertTrue("no test editor", device.wait(Until.hasObject(By.desc("test-editor")), 10_000))
        // Every instrumentation run stops this package. For some seconds the system does not connect to the stopped
        // keyboard again, and it does not try later by itself: only the next tap on an editor makes it.
        val shown = (1..6).any {
            try {
                device.findObject(By.desc("test-editor"))?.click()
            } catch (_: StaleObjectException) {
                // The editor of the test before was still there and is being replaced.
            }
            device.wait(Until.hasObject(By.res(packageName, "keyboard_view")), 4_000)
        }
        assertTrue("no keyboard", shown)
    }

    /** The keyboard slides in: its keys are where they will be typed once they stopped moving. */
    fun keys(): List<KeyboardView.KeyRect> {
        var keys = KeyboardView.visible()!!.keyRectsOnScreen()
        for (attempt in 1..20) {
            Thread.sleep(300)
            val now = KeyboardView.visible()!!.keyRectsOnScreen()
            if (now == keys) break
            keys = now
        }
        return keys
    }
}
// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.app.Activity
import android.app.Application
import android.content.Intent
import android.os.Bundle
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import com.osfans.trime.R
import com.osfans.trime.daemon.RimeDaemon
import com.osfans.trime.data.prefs.AppPrefs
import com.osfans.trime.ui.setup.SetupActivity
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Test
import java.util.regex.Pattern

/** An upgrade from 1.12.15 or older opens the setup wizard at the backup step, the only one that is not done yet. */
class SetupWizardTest {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val prefs = AppPrefs.defaultInstance().learning

    @Test fun theBackupStepOpensWhenTheWindowGetsFocusBeforeThePageExists() {
        assumeFalse("this device has a backup password", BackupStore(ins.targetContext).hasPassword())
        val device = UiDevice.getInstance(ins)
        val packageName = ins.targetContext.packageName
        val service = "$packageName/com.osfans.trime.ime.core.TrimeInputMethodService"
        device.executeShellCommand("appops set $packageName MANAGE_EXTERNAL_STORAGE allow")
        device.executeShellCommand("ime enable $service")
        device.executeShellCommand("ime set $service")
        val asked = prefs.backupAsked.getValue()
        val encrypts = prefs.encryptBackup.getValue()
        var wizard: Activity? = null
        // The first start after an upgrade is slow enough for this to happen by itself.
        val early = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityResumed(activity: Activity) {
                if (activity is SetupActivity && wizard == null) {
                    wizard = activity
                    activity.onWindowFocusChanged(true)
                }
            }

            override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
            override fun onActivityStarted(activity: Activity) = Unit
            override fun onActivityPaused(activity: Activity) = Unit
            override fun onActivityStopped(activity: Activity) = Unit
            override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
            override fun onActivityDestroyed(activity: Activity) = Unit
        }
        val app = ins.targetContext.applicationContext as Application
        app.registerActivityLifecycleCallbacks(early)
        try {
            prefs.encryptBackup.setValue(true)
            prefs.backupAsked.setValue(false)
            ins.targetContext.startActivity(
                Intent(ins.targetContext, SetupActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
            )
            val button = Pattern.compile(Pattern.quote(ins.targetContext.getString(R.string.setup__backup)), Pattern.CASE_INSENSITIVE)
            assertTrue("the backup step is not shown", device.wait(Until.hasObject(By.text(button)), 15_000))
            assertNotNull(wizard)
        } finally {
            app.unregisterActivityLifecycleCallbacks(early)
            wizard?.let { ins.runOnMainSync(it::finish) }
            prefs.encryptBackup.setValue(encrypts)
            prefs.backupAsked.setValue(asked)
        }
    }

    /**
     * The first field after an upgrade is the password. Run this alone: only then is it the first to start the
     * keyboard and Rime, as in `-e class ...SetupWizardTest#aPasswordFieldThatStartsTheKeyboard...`.
     */
    @Test fun aPasswordFieldThatStartsTheKeyboardIsInEnglishAndTheNextFieldInChinese() = runBlocking {
        val device = UiDevice.getInstance(ins)
        val packageName = ins.targetContext.packageName
        val service = "$packageName/com.osfans.trime.ime.core.TrimeInputMethodService"
        device.executeShellCommand("settings put secure show_ime_with_hard_keyboard 1")
        device.executeShellCommand("ime enable $service")
        device.executeShellCommand("ime set $service")
        ins.context.startActivity(
            Intent().setClassName(ins.context.packageName, TestEditorActivity::class.java.name)
                .putExtra("password-first", true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        )
        // See TestKeyboard: the system may need another tap to connect to the keyboard of a package it just stopped.
        assertTrue("no test editor", device.wait(Until.hasObject(By.desc("test-password")), 10_000))
        val shown = (1..6).any {
            device.wait(Until.hasObject(By.res(packageName, "keyboard_view")), 4_000).also { if (!it) device.findObject(By.desc("test-password"))?.click() }
        }
        assertTrue("no keyboard", shown)
        val session = RimeDaemon.createSession("password-mode-test")

        suspend fun becomes(english: Boolean): Boolean {
            repeat(40) {
                if (session.runOnReady { getRuntimeOption("ascii_mode") } == english) return true
                delay(100)
            }
            return false
        }
        try {
            assertTrue("the password is typed on the Chinese keyboard", becomes(english = true))
            // The keyboard is replaced once Rime is ready.
            delay(1500)
            device.findObject(By.desc("test-editor")).click()
            assertTrue("still in English after the password field", becomes(english = false))
        } finally {
            session.runOnReady { setRuntimeOption("ascii_mode", false) }
            RimeDaemon.destroySession("password-mode-test")
        }
    }
}

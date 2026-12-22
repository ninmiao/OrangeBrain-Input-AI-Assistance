// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.app.Activity
import android.content.Intent
import android.widget.EditText
import android.widget.Switch
import androidx.core.content.edit
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import com.osfans.trime.data.prefs.AppPrefs
import com.osfans.trime.ui.main.PrefMainActivity
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeFalse
import org.junit.Before
import org.junit.Test
import java.util.regex.Pattern

/** 自定义模型 is introduced first, and nothing is turned on or asked for before the person agrees. */
class ModelIntroductionTest {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val device = UiDevice.getInstance(ins)
    private val prefs = AppPrefs.defaultInstance().learning
    private val store = BackupStore(ins.targetContext)
    private val shared = prefs.enabled.sharedPreferences
    private val keys = listOf(prefs.enabled.key, prefs.asked.key, prefs.encryptBackup.key)
    private var before: Map<String, Boolean> = emptyMap()

    @Before fun fresh() {
        assumeFalse("this device has a backup password", store.hasPassword())
        before = keys.filter(shared::contains).associateWith { shared.getBoolean(it, false) }
        forget()
        val packageName = ins.targetContext.packageName
        val service = "$packageName/com.osfans.trime.ime.core.TrimeInputMethodService"
        device.executeShellCommand("appops set $packageName MANAGE_EXTERNAL_STORAGE allow")
        device.executeShellCommand("pm grant $packageName android.permission.POST_NOTIFICATIONS")
        device.executeShellCommand("ime enable $service")
        device.executeShellCommand("ime set $service")
    }

    @After fun restore() {
        device.pressHome()
        if (keys.none(shared::contains) && before.isEmpty()) return
        forget()
        shared.edit(commit = true) { before.forEach { (key, value) -> putBoolean(key, value) } }
    }

    private fun forget() {
        CredentialStore(ins.targetContext, "orangecell-backup-v1", "backup-password.bin").clear()
        shared.edit(commit = true) { keys.forEach(::remove) }
    }

    private fun open(activity: Class<out Activity>) = ins.targetContext.startActivity(
        Intent(ins.targetContext, activity).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
    )

    private fun shown(text: String) = device.wait(Until.hasObject(By.text(text)), 10_000)

    /** Buttons of the system dialogs may be in capitals. */
    private fun click(text: String) {
        val target = device.wait(Until.findObject(By.text(Pattern.compile(Pattern.quote(text), Pattern.CASE_INSENSITIVE))), 10_000)
        assertNotNull("$text is not shown", target)
        target.click()
    }

    private fun enter(vararg passwords: String) {
        assertTrue(shown(PASSWORD_TITLE))
        val fields = device.findObjects(By.clazz(EditText::class.java))
        assertEquals(2, fields.size)
        fields.zip(passwords).forEach { (field, value) -> field.text = value }
        click("保存")
    }

    private fun state() = listOf(prefs.asked.getValue(), prefs.enabled.getValue(), store.ready)

    @Test fun thePasswordIsAskedOnlyAfterAgreeing() {
        open(PrefMainActivity::class.java)
        assertTrue("no introduction", shown("暂不打开"))
        assertFalse("the password is asked before the introduction was answered", device.hasObject(By.text(PASSWORD_TITLE)))
        assertEquals(listOf(false, false, false), state())

        click("打开")
        assertTrue(shown(PASSWORD_TITLE))
        click("取消")
        assertTrue("back to the introduction", shown("暂不打开"))
        assertEquals("cancelling the password turns nothing on", listOf(false, false, false), state())

        click("打开")
        enter("fixture-1", "fixture-1")
        assertTrue("the settings are behind it", shown("AI 云端候选"))
        assertEquals(listOf(true, true, true), state())
        assertTrue(store.encrypts)

        open(PrefMainActivity::class.java)
        assertTrue(shown("AI 云端候选"))
        assertFalse("introduced twice", device.wait(Until.hasObject(By.text("暂不打开")), 1_500))
    }

    @Test fun notNowIsFinalAndTheSwitchTurnsItOnLater() {
        open(PrefMainActivity::class.java)
        click("暂不打开")
        assertTrue(shown("AI 云端候选"))
        assertEquals(listOf(true, false, false), state())
        open(PrefMainActivity::class.java)
        assertTrue(shown("AI 云端候选"))
        assertFalse("asked again", device.wait(Until.hasObject(By.text("暂不打开")), 1_500))

        click("自定义模型")
        val switch = By.clazz(Switch::class.java).text("自定义模型")
        assertTrue(device.wait(Until.hasObject(switch), 10_000))
        assertFalse(device.findObject(switch).isChecked)
        assertFalse("backups are offered while it is off", device.hasObject(By.text("立即备份")))
        device.findObject(switch).click()
        assertTrue(shown(PASSWORD_TITLE))
        click("取消")
        assertTrue(device.wait(Until.hasObject(By.clazz(Switch::class.java).text("自定义模型").checked(false)), 5_000))
        assertFalse(prefs.enabled.getValue())

        device.findObject(switch).click()
        click("不加密备份")
        assertTrue(device.wait(Until.hasObject(By.clazz(Switch::class.java).text("自定义模型").checked(true)), 5_000))
        assertTrue(prefs.enabled.getValue() && store.ready && !store.encrypts)

        // Off and on again asks nothing: how backups are protected is already chosen.
        device.findObject(switch).click()
        assertTrue(device.wait(Until.hasObject(By.clazz(Switch::class.java).text("自定义模型").checked(false)), 5_000))
        assertFalse(prefs.enabled.getValue())
        device.findObject(switch).click()
        assertTrue(device.wait(Until.hasObject(By.clazz(Switch::class.java).text("自定义模型").checked(true)), 5_000))
        assertFalse(device.hasObject(By.clazz(EditText::class.java)))
    }

    @Test fun oldSettingsAreKeptOnlyWhereTheyWereChosen() {
        // Never chose a password: off until the introduction is answered, whatever was stored.
        prefs.enabled.setValue(true)
        store.adoptOldSettings()
        assertEquals(listOf(false, false, false), state())

        // Backups without a password were chosen, learning was never touched: it was on and stays on.
        forget()
        store.setPlain()
        store.adoptOldSettings()
        assertEquals(listOf(true, true, true), state())

        // The same with a password, and learning turned off by hand.
        forget()
        store.setPassword("fixture-1")
        prefs.enabled.setValue(false)
        store.adoptOldSettings()
        assertEquals(listOf(true, false, true), state())

        // Nothing changes once it was answered.
        store.turnModel(false)
        store.adoptOldSettings()
        assertEquals(listOf(true, false, true), state())
    }

    private companion object {
        const val PASSWORD_TITLE = "设置备份密码"
    }
}

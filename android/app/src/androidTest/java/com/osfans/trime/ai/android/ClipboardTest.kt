package com.osfans.trime.ai.android

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.*
import com.osfans.trime.data.prefs.AppPrefs
import com.osfans.trime.daemon.RimeDaemon
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test

class ClipboardTest {
    @Test fun currentClipboardPastesWithHistoryOffAndRefreshesAfterCopy()=runBlocking {
        val ins=InstrumentationRegistry.getInstrumentation();val device=UiDevice.getInstance(ins)
        val store=AiStore.get(ins.targetContext);val old=store.config
        val pref=AppPrefs.defaultInstance().clipboard.clipboardLimit;val oldLimit=pref.getValue()
        val session=RimeDaemon.createSession("clipboard-test")
        try {
            store.update { it.copy(enabled = false, assistantEnabled = true, consent = false) }
            pref.setValue(0)
            session.runOnReady {
                if (!selectSchema("rime_ai_simp")) {
                    deploy()
                    assertTrue("Pinyin schema did not deploy", selectSchema("rime_ai_simp"))
                }
                clearComposition()
                setRuntimeOption("ascii_mode", false)
            }
            fun openEditor(privateEditor: Boolean) {
                ins.context.startActivity(Intent().setClassName(ins.context.packageName, TestEditorActivity::class.java.name)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                    .putExtra("no-personalized-learning", privateEditor))
                assertTrue("Clipboard button did not appear", device.wait(Until.hasObject(By.desc("剪贴板")), 25000))
            }
            openEditor(privateEditor = false)
            fun copy(text:String) {ins.runOnMainSync {(ins.targetContext.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("fixture",text))}}
            fun paste(text:String) {
                device.findObject(By.desc("剪贴板")).click()
                assertTrue(device.wait(Until.hasObject(By.descStartsWith("当前复制：")),5000))
                device.findObject(By.descStartsWith("当前复制：")).click()
                if (!device.wait(Until.hasObject(By.desc("test-editor").text(text)),5000)) {
                    assertEquals("Pasting must preserve the current composition",text,device.findObject(By.desc("test-editor"))?.text)
                }
            }
            copy("剪贴板 Paste 123");paste("剪贴板 Paste 123")
            device.findObject(By.desc("test-editor")).text=""
            copy("第二次\n完整内容");paste("第二次\n完整内容")
            device.findObject(By.desc("test-editor")).text=""
            // Exercise actual key events and let editor selection callbacks settle between keys.
            device.findObject(By.desc("test-editor")).click()
            device.waitForIdle()
            session.runOnReady {clearComposition();assertTrue(selectSchema("rime_ai_simp"));setRuntimeOption("ascii_mode",false)}
            for (ch in "NIHAO") {
                device.pressKeyCode(android.view.KeyEvent.keyCodeFromString("KEYCODE_$ch"))
                device.waitForIdle()
            }
            assertEquals("nihao",session.run {rawInputCached})
            val firstCandidate = session.runOnReady { getCandidates(0, 1).single().text }
            copy(" + clipboard")
            paste("$firstCandidate + clipboard")
            assertEquals("",session.runOnReady {rawInputCached})

            device.pressHome()
            openEditor(privateEditor = true)
            assertTrue(device.wait(Until.hasObject(By.desc("AI 状态：隐私字段")), 5000))
            copy("Protected paste")
            paste("Protected paste")
        } finally {
            device.pressHome()
            session.runOnReady {clearComposition()};RimeDaemon.destroySession("clipboard-test")
            pref.setValue(oldLimit);store.update {old}
        }
    }
}

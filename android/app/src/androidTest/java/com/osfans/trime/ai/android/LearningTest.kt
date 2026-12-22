// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.os.SystemClock
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.Until
import com.osfans.trime.core.CandidateItem
import com.osfans.trime.core.RimeApi
import com.osfans.trime.core.TypingMemory
import com.osfans.trime.daemon.RimeDaemon
import com.osfans.trime.daemon.RimeSession
import com.osfans.trime.data.prefs.AppPrefs
import com.osfans.trime.ime.keyboard.KeyboardView
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.File

/** What the person chooses is learned on this device, offline, and survives a backup. */
class LearningTest {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val prefs = AppPrefs.defaultInstance().learning
    private lateinit var session: RimeSession
    private lateinit var before: Map<String, String>

    // Made-up words: no dictionary has them, so they can only come from learning. A new one each time, because a
    // word that was taught stays in the user dictionary.
    private val syllables = listOf("ju" to "橘", "nao" to "脑", "ke" to "颗", "xing" to "星", "lan" to "蓝", "mu" to "木", "he" to "河", "shan" to "山")
    private fun newWord(): List<Pair<String, String>> = List(4) { syllables.random() }

    /** Typed with the first letter doubled: only an input that is not the pinyin of the text is remembered as such. */
    private fun slip(word: List<Pair<String, String>>) = word.joinToString("") { it.first }.let { it.first() + it }

    @Before fun open() = runBlocking {
        session = RimeDaemon.createSession("learning-test")
        before = session.runOnReady {
            val saved = exportUserData()
            clearMemories()
            setLearning(true)
            clearComposition()
            setRuntimeOption("ascii_mode", false)
            setRuntimeOption("traditionalization", false)
            saved
        }
    }

    @After fun close() = runBlocking {
        session.runOnReady {
            clearComposition()
            settleLessons()
            clearMemories()
            importUserData(before.filterKeys { it == BackupFile.PERSONAL })
            setLearning(prefs.enabled.getValue())
        }
        RimeDaemon.destroySession("learning-test")
    }

    private suspend fun RimeApi.candidatesFor(letters: String, count: Int = 8): List<CandidateItem> {
        clearComposition()
        for (letter in letters) processKey(letter.code)
        return getCandidates(0, count).toList()
    }

    @Test fun aCorrectionThatWasPickedComesFirstTheNextTimes() = runBlocking {
        session.runOnReady {
            val whole = candidatesFor("zongguorenmin").first { it.text == "中国人民" }
            assertTrue("the pinyin it stands for is shown: $whole", whole.comment.contains("→"))

            // Taking what was first anyway needs no memory; picking a correction further down does.
            var typed = ""
            var picked: CandidateItem? = null
            for (letters in listOf("shijain", "shijiam", "zongyao", "gonfzuo", "pengypu", "shenti", "dianhau", "xihuna")) {
                typed = letters
                val shown = candidatesFor(letters)
                val index = shown.indices.firstOrNull { it > 0 && shown[it].comment.contains("→") } ?: continue
                picked = shown[index]
                assertTrue(selectCandidate(index))
                assertEquals("$picked covers the whole input", "", rawInputCached)
                break
            }
            val text = checkNotNull(picked) { "no correction below the first place" }.text
            settleLessons()
            assertEquals(listOf(TypingMemory(typed, text, 1)), memories())
            assertTrue(candidatesFor(typed).take(2).any { it.text == text })
        }
        Unit
    }

    @Test fun anAiResultBecomesAWordAndIsThereOffline() = runBlocking {
        val word = newWord()
        val right = word.joinToString("") { it.first }
        val text = word.joinToString("") { it.second }
        val typed = slip(word)
        session.runOnReady {
            assertFalse(candidatesFor(right, 30).any { it.text == text })
            clearComposition()
            learnChoice(typed, text)
            settleLessons()
            assertEquals(listOf(TypingMemory(typed, text, 1)), memories())
            assertEquals("the right pinyin finds the new word", text, candidatesFor(right).first().text)
            assertTrue("the same slip finds it too", candidatesFor(typed).take(2).any { it.text == text })
            clearComposition()
            learnChoice(typed, text)
            settleLessons()
            assertEquals("chosen twice: first", text, candidatesFor(typed).first().text)
        }
        Unit
    }

    @Test fun deletingTheTextRightAwayTakesTheLessonBack() = runBlocking {
        val word = newWord()
        val right = word.joinToString("") { it.first }
        val text = word.joinToString("") { it.second }
        session.runOnReady {
            learnChoice(slip(word), text)
            processKey(BACKSPACE)
            settleLessons()
            assertEquals(emptyList<TypingMemory>(), memories())
            assertFalse(candidatesFor(right, 30).any { it.text == text })
        }
        Unit
    }

    @Test fun aLessonIsKeptWithoutAnyFurtherTyping() = runBlocking {
        val word = newWord()
        session.runOnReady { learnChoice(slip(word), word.joinToString("") { it.second }) }
        Thread.sleep(6000)
        assertEquals(1, session.runOnReady { memories() }.size)
    }

    @Test fun nothingIsLearnedOrShownWhileLearningIsOff() = runBlocking {
        val word = newWord()
        val typed = slip(word)
        val text = word.joinToString("") { it.second }
        session.runOnReady {
            setLearning(false) // password fields, incognito fields, or the setting
            learnChoice(typed, text)
            val index = candidatesFor("nihao").indexOfFirst { it.text == "你好" }
            assertTrue(selectCandidate(index))
            settleLessons()
            assertEquals(emptyList<TypingMemory>(), memories())
            assertFalse(candidatesFor(typed, 30).any { it.text == text })
        }
        Unit
    }

    @Test fun anEncryptedBackupBringsEverythingBack() = runBlocking {
        val store = BackupStore(ins.targetContext)
        val oldEncrypt = prefs.encryptBackup.getValue()
        val oldAsked = prefs.backupAsked.getValue()
        val oldPassword = store.password()
        val oldLast = prefs.lastBackup.getValue()
        val word = newWord()
        val right = word.joinToString("") { it.first }
        val typed = slip(word)
        val text = word.joinToString("") { it.second }
        var file: File? = null
        try {
            store.setPassword(PASSWORD)
            assertTrue(store.encrypts && store.ready)
            session.runOnReady { learnChoice(typed, text) }
            file = store.create()
            val bytes = file.readBytes()
            assertTrue(BackupFile.isEncrypted(bytes))
            assertFalse(bytes.toString(Charsets.UTF_8).contains(text))
            assertThrows(BackupFile.Unreadable::class.java) { BackupFile.read(bytes, "wrong password") }

            val contents = BackupFile.read(bytes, PASSWORD)
            assertTrue(contents.files.getValue(BackupFile.PERSONAL).contains(text))
            assertTrue("the word is in a dictionary snapshot: ${contents.files.keys}",
                contents.files.any { (name, lines) -> name.endsWith(".userdb.txt") && lines.contains(text) })

            session.runOnReady { clearMemories() }
            assertEquals(1, store.restore(contents).memories)
            store.restore(contents)
            assertEquals("restoring twice adds nothing", listOf(TypingMemory(typed, text, 1)), session.runOnReady { memories() })
            assertEquals(text, session.runOnReady { candidatesFor(right).first().text })
        } finally {
            file?.delete()
            if (oldPassword != null) store.setPassword(oldPassword) else CredentialStore(ins.targetContext, "orangecell-backup-v1", "backup-password.bin").clear()
            prefs.encryptBackup.setValue(oldEncrypt)
            prefs.backupAsked.setValue(oldAsked)
            prefs.lastBackup.setValue(oldLast)
        }
        Unit
    }

    /** The same letters, tapped in the middle of P or at its edge towards O. */
    @Test fun whereAKeyWasHitDecidesWhatWasMeant() = runBlocking {
        val store = AiStore.get(ins.targetContext)
        val old = store.config
        try {
            store.update { it.copy(enabled = false) }
            TestKeyboard.open(ins)
            session.runOnReady { clearComposition(); setRuntimeOption("ascii_mode", false) }
            val keys = TestKeyboard.keys()
            fun type(letters: String, shift: (Int) -> Float) = type(keys, letters, shift)
            suspend fun result(): Pair<String, List<CandidateItem>> {
                Thread.sleep(500)
                return session.runOnReady { (rawInputCached to getCandidates(0, 5).toList()).also { clearComposition() } }
            }
            type("wpmen") { 0f }
            val middle = result()
            type("wpmen") { if (it == 1) -0.46f else 0f }
            val edge = result()
            assertEquals("wpmen", middle.first)
            assertEquals("wpmen", edge.first)
            assertEquals("a tap at the edge of P towards O: $edge", "我们", edge.second.first().text)
            // Two whole letters, both hit in the middle, stay what they are.
            type("nihao") { 0f }
            assertEquals("你好", result().second.first().text)
            assertNotEquals("P in its middle and at its edge are not the same", emptyList<CandidateItem>(), middle.second)
        } finally {
            store.update { old }
        }
    }

    /** Needs android/script/mock-api.py: whatever is typed, it answers 你好，世界. */
    @Test fun adoptingAnAiCandidateOnTheKeyboardTeachesIt() = runBlocking {
        val device = UiDevice.getInstance(ins)
        val store = AiStore.get(ins.targetContext)
        val old = store.config
        val policy = store.addPolicy("Learning fixture")
        try {
            val endpoint = "${TestNetwork.baseUrl}/v1/chat/completions"
            store.updatePolicyConfig(policy) { it.copy(endpoint = endpoint, model = "mock") }
            store.credentialsForPolicy(policy).save(endpoint, "emulator-test-key")
            store.selectPolicy(policy)
            store.update { it.copy(enabled = true, assistantEnabled = false, consent = true, automatic = true, traditional = false) }
            TestKeyboard.open(ins)
            session.runOnReady { clearComposition(); setRuntimeOption("ascii_mode", false) }
            val keys = TestKeyboard.keys()
            fun adopt() {
                type(keys, "nihaoshijei") { 0f }
                val answer = By.desc("AI 候选：你好，世界")
                assertTrue("no answer from the mock server", device.wait(Until.hasObject(answer), 15_000))
                device.findObject(answer).click()
                assertTrue(device.wait(Until.hasObject(By.desc("test-editor").textContains("你好，世界")), 5_000))
            }
            adopt()
            Thread.sleep(6_000)
            assertEquals(listOf("nihaoshijei"), session.runOnReady { memories() }.map { it.typed })
            // Off in the settings: adopting works as before and leaves nothing behind.
            session.runOnReady { clearMemories(); setLearning(false) }
            adopt()
            Thread.sleep(6_000)
            assertEquals(emptyList<TypingMemory>(), session.runOnReady { memories() })
        } finally {
            store.selectPolicy(old.selectedPolicyId)
            store.deletePolicy(policy)
            store.update { old }
        }
    }

    private fun type(keys: List<KeyboardView.KeyRect>, letters: String, shift: (Int) -> Float) = letters.forEachIndexed { i, letter ->
        val key = keys.first { it.code == KeyEvent.KEYCODE_A + (letter - 'a') }
        tap(key.x + key.w * (0.5f + shift(i)), key.y + key.h / 2f)
    }

    private fun tap(x: Float, y: Float) {
        val view = KeyboardView.visible()!!
        val origin = IntArray(2).also(view::getLocationOnScreen)
        val start = SystemClock.uptimeMillis()
        for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) {
            val event = MotionEvent.obtain(start, SystemClock.uptimeMillis(), action, x - origin[0], y - origin[1], 0)
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            ins.runOnMainSync { view.dispatchTouchEvent(event) }
            event.recycle()
            Thread.sleep(25)
        }
    }

    private companion object {
        const val BACKSPACE = 0xff08
        const val PASSWORD = "测试 password 1"
    }
}

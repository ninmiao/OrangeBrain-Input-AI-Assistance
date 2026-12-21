package com.osfans.trime.ai.android

import android.accessibilityservice.AccessibilityServiceInfo
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.accessibility.AccessibilityNodeInfo
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.*
import com.osfans.trime.daemon.RimeDaemon
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.delay
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.*
import org.junit.Test

class AssistantKeyboardTest {
 @Test fun assistantHasSeparateRoleAndCommitsOnlyItsText()=exercise(false)
 @Test fun correctionCanCommitWhileAssistantIsStillStreaming()=exercise(true)
 @Test fun correctionPressSurvivesAssistantUpdate()=exercise(true, acrossUpdate=true)
 @Test fun scrollPastLongAssistantAndCommitLastCorrection()=exercise(false, longReply=true)
 @Test fun manualAssistantRetriesWhenBothAutomaticModesAreOff()=exercise(false, manual=true)
 @Test fun directOnlyFollowsAnImeEditAndManualSelectionStillWorks()=exercise(false, direct=true)

 private fun exercise(correction:Boolean, manual:Boolean=false, direct:Boolean=false,
                      acrossUpdate:Boolean=false, longReply:Boolean=false)=runBlocking {
  val ins=InstrumentationRegistry.getInstrumentation();val d=UiDevice.getInstance(ins)
  val store=AiStore.get(ins.targetContext);val old=store.config
  val idle=Configurator.getInstance().waitForIdleTimeout;Configurator.getInstance().waitForIdleTimeout=0;d.wakeUp()
  val id=store.addPolicy("Assistant keyboard fixture")
  val s=RimeDaemon.createSession("assistant-keyboard-test")
  val originalSchema = s.runOnReady { selectedSchemaId() }
  val ascii = s.runOnReady { getRuntimeOption("ascii_mode") }
  val ime="${ins.targetContext.packageName}/com.osfans.trime.ime.core.TrimeInputMethodService"
  val previousIme = d.executeShellCommand("settings get secure default_input_method").trim()
  val previousShow = d.executeShellCommand("settings get secure show_ime_with_hard_keyboard").trim()
  try {
   val endpoint="${TestNetwork.baseUrl}/v1/chat/completions"
   val model = when {
    manual -> "assistant-retry-test"
    longReply -> "assistant-long-test"
    acrossUpdate -> "assistant-press-test"
    else -> "assistant-stream-test"
   }
   store.updatePolicyConfig(id){it.copy(endpoint=endpoint, model=model)}
   store.credentialsForPolicy(id).save(endpoint,"emulator-test-key");store.selectPolicy(id)
   store.update{it.withAiMode(if (manual) AiMode.NONE else AiMode.ASSISTANT).copy(consent=true,
     traditional=false, contextEnabled=!direct, timeoutMs=20000, debounceMs=250, functionKeys=listOf(FunctionKey.ASSISTANT.id))}
   s.runOnReady {
    clearComposition()
    if (originalSchema.isBlank()) deploy()
    assertTrue(selectSchema("orangecell_wanxiang"))
    setRuntimeOption("ascii_mode",false)
   }
   d.executeShellCommand("settings put secure show_ime_with_hard_keyboard 1")
   d.executeShellCommand("ime enable $ime");d.executeShellCommand("ime set $ime")
   val withoutExtraction = acrossUpdate && Build.VERSION.SDK_INT >= 31
   d.executeShellCommand("am start -W -f 0x10008000 --ez no-extracted-text $withoutExtraction -n ${ins.context.packageName}/${TestEditorActivity::class.java.name}")
   assertTrue(d.wait(Until.hasObject(By.desc("test-editor")),10000));d.findObject(By.desc("test-editor")).click()
   assertTrue(d.wait(Until.hasObject(By.res(ins.targetContext.packageName,"keyboard_view")),30000))
   s.runOnReady{clearComposition();setRuntimeOption("ascii_mode",false)}
   d.findObject(By.desc("test-editor")).text="";d.waitForIdle();delay(350)
   if (direct) {
    fun select(start: Int, end: Int) {
     val selected = By.desc("test-selection").text("selection:$start:$end")
     if (d.hasObject(selected)) return
     val automation = ins.uiAutomation
     automation.serviceInfo = automation.serviceInfo.apply {
      flags = flags or AccessibilityServiceInfo.FLAG_RETRIEVE_INTERACTIVE_WINDOWS
     }
     fun editor(node: AccessibilityNodeInfo?): AccessibilityNodeInfo? {
      node ?: return null
      if (node.contentDescription?.toString() == "test-editor") return node
      for (i in 0 until node.childCount) editor(node.getChild(i))?.let { return it }
      return null
     }
     val range = Bundle().apply {
      putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, start)
      putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, end)
     }
     val field = automation.windows.asSequence().mapNotNull { editor(it.root) }.firstOrNull()
      ?: editor(automation.rootInActiveWindow)
     assertNotNull("Test editor accessibility node is missing", field)
     field!!.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, range)
     assertTrue("Editor selection did not move to $start..$end", d.wait(Until.hasObject(selected), 5000))
    }
    suspend fun count() = Json.parseToJsonElement(
     HttpsDownload.get(TestNetwork.baseUrl + "/stats", 1024).toString(Charsets.UTF_8)
    ).jsonObject.getValue("requests").jsonPrimitive.int

    val text = "An existing sentence. Fresh input "
    s.runOnReady { setRuntimeOption("ascii_mode", true) }
    d.findObject(By.desc("test-editor")).text = text
    select(text.length, text.length)
    val initial = count()
    s.runOnReady {
     assertTrue(processMixedKey('x'.code))
     assertTrue(processMixedKey(0xff0d))
    }
    assertTrue(d.wait(Until.hasObject(By.desc("test-editor").text(text + "x")), 5000))
    val suggestion = By.desc("AI 纠错：What should I eat?")
    assertTrue("A successful IME text commit should request a candidate", d.wait(Until.hasObject(suggestion), 10000))
    assertTrue(count() > initial)
    assertTrue(d.wait(Until.hasObject(By.desc("AI 状态：已返回")), 5000))
    select(5, 5)
    assertTrue(d.wait(Until.gone(suggestion), 5000))
    val afterEdit = count()
    delay(1000)
    assertEquals("Changing only the caret requested a candidate for old text", afterEdit, count())
    assertEquals(text + "x", d.findObject(By.desc("test-editor")).text)
    select(0, 2)
    d.findObject(By.descStartsWith("AI 助手，状态：")).click()
    assertTrue("Explicitly selected text should still work", d.wait(Until.hasObject(suggestion), 10000))
    return@runBlocking
   }
   "chishenme".forEach {c->s.runOnReady{processKey(c.code)};delay(35)}
   if(manual) {
    val menu=By.desc("键盘功能菜单")
    assertTrue(d.wait(Until.hasObject(menu),5000))
    assertFalse(d.hasObject(By.descStartsWith("AI 纠错：")))
    d.findObject(menu).click()
    assertTrue(d.wait(Until.hasObject(By.desc("AI 助手")),5000))
    d.findObject(By.desc("AI 助手")).click()
    assertTrue(d.wait(Until.hasObject(By.desc("AI 纠错：纠错第1次")),5000))
    assertTrue(d.wait(Until.hasObject(By.desc("AI 状态：已返回")),5000))
    d.findObject(By.descStartsWith("AI 助手，状态：")).click()
    assertTrue(d.wait(Until.hasObject(By.desc("AI 纠错：纠错第2次")),5000))
    assertFalse(d.hasObject(By.desc("AI 助手：助手第1次")))
    assertTrue(d.wait(Until.hasObject(By.desc("AI 助手：助手第2次")),10000))
    assertFalse(d.hasObject(By.desc("AI 纠错：纠错第1次")))
    d.findObject(By.desc("AI 助手：助手第2次")).click()
    assertTrue(d.wait(Until.hasObject(By.desc("test-editor").text("助手第2次")),5000))
    return@runBlocking
   }
   assertTrue(d.wait(Until.hasObject(By.desc("AI 纠错：吃什么？")),10000))
   if (longReply) {
    assertTrue(d.wait(Until.hasObject(By.desc("AI 状态：已返回")), 5000))
    val row = d.findObject(By.desc("AI 候选列表，可左右滑动")).visibleBounds
    val raw = s.run { rawInputCached }
    val before = d.findObject(By.desc("test-editor")).text
    suspend fun reveal(selector: BySelector): UiObject2 {
     repeat(4) {
      d.findObject(selector)?.let { if (it.visibleBounds.width() >= row.width() / 5) return it }
      d.swipe(row.right - row.width() / 8, row.centerY(), row.centerX(), row.centerY(), 48)
      delay(350)
     }
     return requireNotNull(d.findObject(selector)) { "Candidate was not reachable by swiping" }
    }
    val reply = "今天可以吃一碗面。".repeat(8)
    val assistant = reveal(By.desc("AI 助手：$reply"))
    assertTrue(assistant.visibleBounds.width() <= (184 * ins.targetContext.resources.displayMetrics.density).toInt())
    assistant.click()
    assertTrue("Long reply should preview before insertion", d.wait(Until.hasObject(By.text(reply)), 5000))
    d.findObject(By.text("取消")).click()
    assertTrue(d.wait(Until.gone(By.text(reply)), 5000))
    val last = reveal(By.desc("AI 纠错：吃点什么？"))
    assertEquals(raw, s.run { rawInputCached })
    assertEquals(before, d.findObject(By.desc("test-editor")).text)
    last.click()
    assertTrue(d.wait(Until.hasObject(By.desc("test-editor").text("吃点什么？")), 5000))
    return@runBlocking
   }
   assertTrue(d.hasObject(By.text("助手：生成中…")))
   assertTrue(d.hasObject(By.desc("AI 状态：生成中…")))
   assertFalse(d.hasObject(By.desc("AI 助手：吃碗面吧。")))
   if (acrossUpdate) {
    val button = d.findObject(By.desc("AI 纠错：吃什么？")).visibleBounds
    val keys = d.findObject(By.res(ins.targetContext.packageName, "keyboard_view")).visibleBounds
    val density = ins.targetContext.resources.displayMetrics.density
    assertTrue("Candidate button is too short", button.height() >= (48 * density).toInt())
    assertTrue("Missing separation above letters", keys.top - button.bottom >= (8 * density).toInt())
    val raw = s.run { rawInputCached }
    d.click(button.centerX(), (button.bottom + keys.top) / 2)
    val start = SystemClock.uptimeMillis()
    fun touch(action: Int) {
     val event = MotionEvent.obtain(start, SystemClock.uptimeMillis(), action,
      button.centerX().toFloat(), button.centerY().toFloat(), 0)
     event.source = InputDevice.SOURCE_TOUCHSCREEN
     try { assertTrue(ins.uiAutomation.injectInputEvent(event, true)) } finally { event.recycle() }
    }
    touch(MotionEvent.ACTION_DOWN)
    try {
     assertTrue("Release must follow DOWN", d.hasObject(By.desc("AI 状态：生成中…")))
     // A wall-clock delay can elapse before a busy emulator injects DOWN.
     HttpsDownload.get(TestNetwork.baseUrl + "/candidate-down", 1024)
     assertTrue(d.wait(Until.hasObject(By.desc("AI 状态：已返回")), 8000))
     assertEquals("Blank area or DOWN typed a key", raw, s.run { rawInputCached })
    } finally {
     touch(MotionEvent.ACTION_UP)
    }
    assertTrue(d.wait(Until.hasObject(By.desc("test-editor").text("吃什么？")), 5000))
    assertTrue(d.wait(Until.gone(By.desc("AI 纠错：吃什么？")), 5000))
    return@runBlocking
   }
   if(correction) {
    d.findObject(By.desc("AI 纠错：吃什么？")).click()
    assertTrue(d.wait(Until.hasObject(By.desc("test-editor").text("吃什么？")),5000))
    delay(2500)
    assertEquals("吃什么？",d.findObject(By.desc("test-editor")).text)
    assertFalse(d.hasObject(By.desc("AI 助手：吃碗面吧。")))
    return@runBlocking
   }
   assertTrue(d.wait(Until.hasObject(By.desc("AI 助手：吃碗面吧。")),10000))
   assertTrue(d.wait(Until.hasObject(By.desc("AI 状态：已返回")),5000))
   d.findObject(By.desc("AI 助手：吃碗面吧。")).click()
   assertTrue(d.wait(Until.hasObject(By.desc("test-editor").text("吃碗面吧。")),5000))
  } finally {
   Configurator.getInstance().waitForIdleTimeout=idle
   s.runOnReady {
    clearComposition()
    if (originalSchema.isNotBlank()) selectSchema(originalSchema)
    setRuntimeOption("ascii_mode", ascii)
   }
   RimeDaemon.destroySession("assistant-keyboard-test")
   if (previousIme != ime && previousIme.contains('/')) d.executeShellCommand("ime set $previousIme")
   if (previousShow == "null") d.executeShellCommand("settings delete secure show_ime_with_hard_keyboard")
   else d.executeShellCommand("settings put secure show_ime_with_hard_keyboard $previousShow")
   store.selectPolicy(old.selectedPolicyId);store.deletePolicy(id);store.update{old}
  }
 }
}

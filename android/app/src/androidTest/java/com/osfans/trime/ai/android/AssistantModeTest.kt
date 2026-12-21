package com.osfans.trime.ai.android

import androidx.test.platform.app.InstrumentationRegistry
import com.osfans.trime.ai.*
import com.osfans.trime.daemon.RimeDaemon
import kotlinx.coroutines.delay
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import kotlinx.coroutines.runBlocking
import android.content.Intent
import androidx.test.uiautomator.*

class AssistantModeTest {
 @Test fun bothModesRequestAmbiguousInputButRespectConsent() = checkKeyboardModes(false)
 @Test fun multipleCorrectionsFromLocalFixtureWaitForSelection() = checkKeyboardModes(true)

 private fun checkKeyboardModes(withFixture: Boolean) = runBlocking {
  val ins = InstrumentationRegistry.getInstrumentation()
  val d = UiDevice.getInstance(ins)
  val store = AiStore.get(ins.targetContext)
  val old = store.config
  val session = RimeDaemon.createSession("mode-picker-test")
  val originalSchema = session.runOnReady { selectedSchemaId() }
  val ascii = session.runOnReady { getRuntimeOption("ascii_mode") }
  val ime = "${ins.targetContext.packageName}/com.osfans.trime.ime.core.TrimeInputMethodService"
  val previousIme = d.executeShellCommand("settings get secure default_input_method").trim()
  val previousShow = d.executeShellCommand("settings get secure show_ime_with_hard_keyboard").trim()
  val id = store.addPolicy("Offline mode test")
  try {
   val endpoint = TestNetwork.baseUrl + "/v1beta/interactions"
   store.updatePolicyConfig(id) { it.copy(endpoint = endpoint, model = "multiple-mode-test") }
   store.selectPolicy(id)
   assertFalse(store.credentials.hasCredential())
   if (withFixture) store.credentialsForPolicy(id).save(endpoint, "emulator-test-key")
   store.update {
    it.withAiMode(AiMode.ASSISTANT).copy(consent = true, contextEnabled = false, debounceMs = 250,
      functionKeys = listOf(FunctionKey.MODE.id))
   }
   session.runOnReady {
    clearComposition()
    if (originalSchema.isBlank()) deploy()
    assertTrue(selectSchema("orangecell_wanxiang"))
    setRuntimeOption("ascii_mode", false)
   }
   d.executeShellCommand("settings put secure show_ime_with_hard_keyboard 1")
   d.executeShellCommand("ime enable $ime")
   d.executeShellCommand("ime set $ime")
   d.executeShellCommand("am start -W -f 0x10008000 -n ${ins.context.packageName}/${TestEditorActivity::class.java.name}")
   assertTrue(d.wait(Until.hasObject(By.desc("test-editor")), 10000))
   d.findObject(By.desc("test-editor")).click()
   assertTrue(d.wait(Until.hasObject(By.desc("AI 模式")), 30000))
   session.runOnReady {
    clearComposition()
    setRuntimeOption("ascii_mode", false)
    for (letter in "xiangyu") processKey(letter.code)
   }
   delay(900)
   assertTrue(session.run { menuCached.candidates.count { it.text.length >= 2 } >= 2 })
   for (mode in listOf(AiMode.ASSISTANT, AiMode.CORRECTION)) {
    if (mode != store.config.aiMode) {
     d.findObject(By.desc("AI 模式")).click()
     assertTrue(d.wait(Until.hasObject(By.text(mode.title)), 5000))
     assertFalse(d.hasObject(By.textStartsWith("强制纠错")))
     d.findObject(By.text(mode.title)).click()
    }
    val expected = if (withFixture) "已返回" else AiFailure.MISSING_CREDENTIAL.label
    assertTrue("Expected $expected in $mode", d.wait(Until.hasObject(By.desc("AI 状态：$expected")), 8000))
    if (withFixture) {
     val prefix = if (mode.assistantEnabled) "AI 纠错：" else "AI 候选："
     assertTrue(d.wait(Until.hasObject(By.desc(prefix + "相遇")), 5000))
     assertEquals(mode.assistantEnabled, d.hasObject(By.desc("AI 助手：也可能是项羽")))
     if (!mode.assistantEnabled) for (word in listOf("项羽", "镶玉"))
      assertTrue("Missing $word", d.wait(Until.hasObject(By.desc(prefix + word)), 5000))
    }
    assertEquals(mode, store.config.aiMode)
    assertEquals("xiangyu", session.run { rawInputCached })
   }
   if (withFixture) {
    d.findObject(By.desc("AI 候选：镶玉")).click()
    assertTrue(d.wait(Until.hasObject(By.desc("test-editor").text("镶玉")), 5000))
    return@runBlocking
   }
   store.update { it.copy(consent = false) }
   assertTrue(d.wait(Until.hasObject(By.desc("AI 状态：未授权")), 5000))
   delay(600)
   assertEquals("未授权", AiRuntimeStatus.state.value)

   // Turning automatic AI off must not hide one-off requests from the menu.
   session.runOnReady { clearComposition() }
   store.update { it.withAiMode(AiMode.NONE).copy(consent = true) }
   assertTrue(d.wait(Until.gone(By.descStartsWith("AI 状态：")), 5000))
   d.findObject(By.desc("test-editor")).text = "午饭吃什么"
   assertTrue(d.wait(Until.hasObject(By.desc("键盘功能菜单")), 5000))
   d.findObject(By.desc("键盘功能菜单")).click()
   assertTrue(d.wait(Until.hasObject(By.desc("AI 助手")), 5000))
   d.findObject(By.desc("AI 助手")).click()
   assertTrue(d.wait(Until.hasObject(By.desc("AI 状态：${AiFailure.MISSING_CREDENTIAL.label}")), 5000))
   assertEquals(AiMode.NONE, store.config.aiMode)
  } finally {
   session.runOnReady {
    clearComposition()
    if (originalSchema.isNotBlank()) selectSchema(originalSchema)
    setRuntimeOption("ascii_mode", ascii)
   }
   RimeDaemon.destroySession("mode-picker-test")
   if (previousIme != ime && previousIme.contains('/')) d.executeShellCommand("ime set $previousIme")
   if (previousShow == "null") d.executeShellCommand("settings delete secure show_ime_with_hard_keyboard")
   else d.executeShellCommand("settings put secure show_ime_with_hard_keyboard $previousShow")
   store.credentialsForPolicy(id).clear()
   store.update { old }
  }
 }

 @Test fun modePickerShowsLegacyEffectiveModeAndPersistsEachSelection() {
  val ins=InstrumentationRegistry.getInstrumentation();val d=UiDevice.getInstance(ins)
  val store=AiStore.get(ins.targetContext);val old=store.config
  var activity:android.app.Activity?=null
  try {
   store.update{it.copy(enabled=true,assistantEnabled=true,automatic=false,consent=true)}
   activity=ins.startActivitySync(Intent(ins.targetContext,AiSettingsActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
   val picker=By.textStartsWith("AI 增强（自动）：")
   assertTrue(d.wait(Until.hasObject(By.text("AI 增强（自动）：关闭")),5000))
   val options = listOf("仅纠错", "纠错＋AI 助手", "关闭")
   for (title in options) {
    d.findObject(picker).click()
    for (option in options)
     assertTrue(d.wait(Until.hasObject(By.text(option)),5000))
    d.findObject(By.text(title)).click()
    assertTrue(d.wait(Until.hasObject(By.text("AI 增强（自动）：$title")),5000))
    val saved = AiStore(ins.targetContext).config
    assertEquals(title != "关闭", saved.enabled)
    assertEquals(title != "关闭", saved.automatic)
    assertEquals(title.contains("助手"), saved.assistantEnabled)
    assertEquals(title, saved.aiMode.title)
    assertTrue(saved.consent)
   }
  } finally {ins.runOnMainSync{activity?.finish()};store.update{old}}
 }
 @Test fun dualCandidatesAcrossThreeProviders()=runBlocking {
  for(chinese in listOf(true,false)) for(path in listOf("/v1/chat/completions","/v1/responses","/v1beta/interactions")) {
   val request=AiRequest(RequestStamp(1,1,1,1,1),AiInput("chishenme","午饭时间到了。",""),PromptPackage().compose(chinese,false,true),false,assistantEnabled=true)
   val result=ChatCompletionsClient().request(TestNetwork.baseUrl+path,"emulator-test-key","assistant-test",request)
   assertEquals(if(chinese) listOf("吃什么？","吃碗面吧。") else listOf("What should I eat?","Try a sandwich."),result.candidates)
  }
 }
 @Test fun defaultAndPersistedMode() {
  assertFalse(AiConfig().assistantEnabled)
  val context=InstrumentationRegistry.getInstrumentation().targetContext
  val store=AiStore.get(context);val old=store.config
  try {
   store.update { it.copy(assistantEnabled=false) };assertFalse(AiStore(context).config.assistantEnabled)
   assertTrue(store.prompt(store.config,true).contains("1至3个不同的完整纠错"))
   store.update { it.copy(assistantEnabled=true) };assertTrue(AiStore(context).config.assistantEnabled)
   assertTrue(store.prompt(store.config,true).contains("No requests for more info; Give your best result directly."))
  } finally {store.update {old}}
 }
 @Test fun allProvidersKeepApprovedDualContract() {
  for(chinese in listOf(true,false)) for(endpoint in listOf(ApiRouting.OPENAI,ApiRouting.OPENROUTER,ApiRouting.GEMINI)) {
   val prompt=PromptPackage().compose(chinese,false,true)
   val request=AiRequest(RequestStamp(1,1,1,1,1),LatencySamples.input(chinese,true,50,10),prompt,false,assistantEnabled=true)
   val payload=ChatCompletionsClient().payload("fixture-model",request,endpoint=endpoint).toString()
   assertTrue(payload.contains("No requests for more info; Give your best result directly."))
   assertFalse(payload.contains("默认一个候选"))
   assertTrue(prompt.contains(if(chinese) "Allow mixed Chinese and English" else "Use English only"))
  }
 }
 @Test fun duplicateAndTruncatedRolesStayOrdered() {
  fun decode(text:String,cut:Boolean=false)=NativeCore.invoke("decode",buildJsonObject {
   put("text",text);put("truncated",cut);put("assistantEnabled",true)
  }).jsonObject.getValue("candidates").jsonArray
  assertEquals(2,decode("[\"same\",\"same\"]").size)
  assertEquals(2,decode("```json\n[\"same\",\"same\"]\n```").size)
  assertEquals("first",decode("[\"first\",\"unfinished",true).single().jsonPrimitive.content)
 }
}

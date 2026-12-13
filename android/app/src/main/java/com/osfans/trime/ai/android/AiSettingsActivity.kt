// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.text.InputType
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.*
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.lifecycle.lifecycleScope
import com.google.android.material.snackbar.Snackbar
import com.osfans.trime.ai.*
import com.osfans.trime.data.prefs.AppPrefs
import kotlinx.coroutines.*
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject

class AiSettingsActivity : AppCompatActivity() {
    private val feedbackPreview = com.osfans.trime.ime.keyboard.KeyboardFeedbackPreview()
    private lateinit var store: AiStore
    private lateinit var page: SettingsPage
    private lateinit var status: TextView
    private var authenticated: (() -> Unit)? = null
    private var latencyJob: Job? = null
    private val policyId get() = intent.getStringExtra("policy")
    private val auth = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        val action = authenticated; authenticated = null
        if (it.resultCode == RESULT_OK) action?.invoke() else report("验证已取消")
    }
    private var serviceStatusView:TextView?=null
    // App update state lives outside render(), which rebuilds the page on every resume.
    private var versionView: TextView? = null
    private var updateButton: Button? = null
    private var updateState = "可检查更新"
    private var updateJob: Job? = null
    private var updateVersion: String? = null
    private var updateFile: java.io.File? = null
    private var installAfterPermission = false
    private fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN or WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        title = "OrangeCell"
        lifecycleScope.launch { AiRuntimeStatus.state.collect { value -> serviceStatusView?.text="AI 状态：$value" } }
        setContentView(TextView(this).apply { text = "加载设置…" })
        lifecycleScope.launch {
            store = withContext(Dispatchers.IO) { AiStore.get(this@AiSettingsActivity) }; render()
            if (savedInstanceState == null && policyId == null && !keyboardOnly) startUpdate(automatic = true)
        }
    }
    override fun onResume() {
        super.onResume(); if (::store.isInitialized) render()
        if (installAfterPermission && canInstallPackages()) { installAfterPermission = false; installUpdate() }
    }
    override fun onPause() { flushPending();feedbackPreview.close(); super.onPause() }
    private val keyboardOnly get() = intent.getBooleanExtra("keyboard", false)
    private fun render() {
        flushPending()
        val heading = when {
            keyboardOnly -> "键盘与按键反馈"
            policyId != null -> "Policy · ${store.config.policies.firstOrNull { it.id == policyId }?.name.orEmpty()}"
            else -> "AI 云端候选"
        }
        val previous = if (::page.isInitialized) page else null
        page = SettingsPage(this, heading)
        page.show(previous)
        when {
            keyboardOnly -> renderKeyboard()
            policyId != null -> renderPolicy(policyId!!)
            else -> renderMain()
        }
    }

    private fun renderMain() {
        val c = store.config
        val mode = c.aiMode
        fun allowCloud(enabled: Boolean, update: (AiConfig) -> AiConfig) {
            if (enabled && !c.consent) AlertDialog.Builder(this).setTitle("允许发送到云端 AI")
                .setMessage("AI 会把当前输入及已启用的前后文发送到所选服务商，可能产生 API 费用。强制模式会增加请求次数。")
                .setPositiveButton("允许") { _, _ -> save { update(it).copy(consent = true) } }
                .setNegativeButton("取消") { _, _ -> render() }.setOnCancelListener { render() }.show()
            else save(update)
        }
        page.section("云端访问")
        toggle("允许使用云端 AI（含手动请求）", c.consent) { value -> allowCloud(value) { it.copy(consent = value) } }
        button("AI 增强（自动）：${mode.title}") {
            val modes = AiMode.entries
            AlertDialog.Builder(this).setTitle("AI 增强（自动）")
                .setSingleChoiceItems(modes.map { it.title }.toTypedArray(), mode.ordinal) { dialog, index ->
                    dialog.dismiss()
                    val selected = modes[index]
                    if (selected != mode || (selected != AiMode.NONE && !c.consent)) {
                        allowCloud(selected != AiMode.NONE) { it.withAiMode(selected) }
                    }
                }.setNegativeButton("取消", null).show()
        }
        label(when {
            !c.consent -> "云端访问已关闭，手动和自动请求均已停用。"
            mode == AiMode.NONE -> "仅在点按助手或表情按钮时请求 AI。"
            mode.forceAi -> "停手后即使本地候选充足也会请求 AI，用量可能增加。隐私限制仍然生效。"
            else -> "没有上下文且本地已有多个候选时，会自动跳过请求。选择强制模式可取消这项判断。"
        })
        page.section("使用方案")
        val selected = c.policies.first { it.id == c.selectedPolicyId }
        status = page.note("当前 Policy：${selected.name}")
        for (policy in c.policies) {
            val row = page.line()
            val select = RadioButton(this).apply {
                text = "${policy.name}\n${policy.model}${if (ApiRouting.isOpenRouter(policy.endpoint)) " · ${policy.provider.ifBlank { "自动" }}" else ""}\n${store.policyParameterSummary(policy)}"
                textSize = 14f
                setTextColor(page.ink)
                setPadding(dp(6), dp(12), dp(4), dp(12))
                isChecked = policy.id == selected.id
                contentDescription = "选择 Policy ${policy.name}"
                setOnClickListener { work { withContext(Dispatchers.IO) { store.selectPolicy(policy.id) }; render() } }
            }
            row.addView(select, page.weight())
            row.addView(TextView(this).apply {
                text = "编辑"
                textSize = 15f
                setTextColor(page.accent)
                contentDescription = "编辑 ${policy.name}"
                gravity = android.view.Gravity.CENTER
                minWidth = dp(52)
                minHeight = dp(50)
                isFocusable = true
                setOnClickListener { openPolicy(policy.id) }
            })
            page.add(row, 10)
        }
        button("新增 Policy") { work {
            val id = withContext(Dispatchers.IO) { store.addPolicy("Policy ${store.config.policies.size + 1}") }
            openPolicy(id)
        } }
        label("点选方案即可切换。进入「编辑」可配置密钥、模型、提示词，或复制方案和测试延迟。")
        page.section("请求设置")
        val debounce = field("停手等待（毫秒，50–2000）", c.debounceMs.toString(), numeric = true)
        val timeout = field("请求超时（秒，1–60）", (c.timeoutMs / 1000).toString(), numeric = true)
        val target = field("当前输入上限（字符，1–300）", c.targetLimit.toString(), numeric = true)
        val budget = field("输出 token 软预算（1–65536）", c.outputTokenBudget.toString(), numeric = true)
        page.section("上下文")
        toggle("参考前后文", c.contextEnabled) { value -> save { it.copy(contextEnabled = value) } }
        val before = field("前文字符数（0–500）", c.beforeLength.toString(), numeric = true)
        val after = field("后文字符数（0–500）", c.afterLength.toString(), numeric = true)
        label("默认参考光标前 50 个字、后 0 个字。关闭后只发送当前输入。")
        autoSave(listOf(debounce,timeout,target,before,after,budget)) {
            store.update { it.copy(debounceMs=debounce.text.toString().toLong(),timeoutMs=timeout.text.toString().toInt()*1000,
                targetLimit=target.text.toString().toInt(),beforeLength=before.text.toString().toInt(),afterLength=after.text.toString().toInt(),outputTokenBudget=budget.text.toString().toInt()) }
        }
        page.section("相关设置")
        button("键盘与按键反馈") { startActivity(Intent(this, AiSettingsActivity::class.java).putExtra("keyboard", true)) }
        button("一键测速") { startActivity(Intent(this, BenchmarkActivity::class.java)) }
        button("重置 AI 请求") {
            store.update { it }
            AiRuntimeStatus.state.value = "已重置，待请求"
            report("已取消旧请求并重新加载 AI 配置")
        }
        serviceStatusView = label("AI 状态：${AiRuntimeStatus.state.value}")
        page.section("关于橘脑一颗")
        button("GitHub 主页") { startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(AppUpdater.REPOSITORY))) }
        updateButton = page.action(updateFile?.let { "安装 $updateVersion" } ?: "检查更新") {
            startUpdate(automatic = false)
        }.apply { isEnabled = updateJob?.isActive != true }
        versionView = label(versionText())
    }

    private fun renderKeyboard() {
        val c = store.config
        status = page.note("").apply { visibility = android.view.View.GONE }
        page.section("拼音输入")
        toggle("空格分词（中文键盘）", c.wordSegmentation) { value -> save { it.copy(wordSegmentation = value) } }
        label("开启后，空格只标记拼音分词位置，点选候选词才会输入。")
        val prefs = AppPrefs.defaultInstance().keyboard
        toggle("邻键纠错", prefs.nearKeyCorrection.getValue()) { enabled ->
            prefs.nearKeyCorrection.setValue(enabled)
            val word = if (enabled) "开启" else "关闭"
            report("正在重新部署词库以${word}邻键纠错…")
            lifecycleScope.launch {
                val result = runCatching { NearKeyCorrection.apply(enabled) }
                report(result.exceptionOrNull()?.let { "邻键纠错部署失败：${it.message}" } ?: "邻键纠错已$word")
            }
        }
        label("用本地词库补充邻键、字母颠倒、漏按和多按的候选。保留原拼音，点选后上屏。默认开启，切换后重新部署词库。")
        page.section("候选栏")
        val keys = FunctionKey.parse(c.functionKeys)
        button("候选栏功能键（${keys.size}/${FunctionKey.MAX}）：${keys.joinToString("、") { it.title }.ifEmpty { "无" }}") { editFunctionKeys() }
        label("功能键显示在 AI 候选栏最右端，最多 ${FunctionKey.MAX} 个，可以不放。所有功能也都在键盘左上角 ⋯ 菜单里。")
        page.section("外观")
        val colors = com.osfans.trime.ime.keyboard.KeyboardAccent.colors
        for ((title, pref) in listOf("浅色主题色" to prefs.lightAccent, "深色主题色" to prefs.darkAccent)) {
            fun swatch(index: Int, prefix: String = ""): CharSequence {
                val item = colors[index]
                val rgb = if (pref === prefs.darkAccent) item.dark else item.light
                return android.text.SpannableString("$prefix●  ${item.label}").apply {
                    setSpan(android.text.style.ForegroundColorSpan(rgb), prefix.length, prefix.length + 1,
                        android.text.Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
            }
            val index = colors.indexOfFirst { it.id == pref.getValue() }.coerceAtLeast(0)
            val picker = page.action(swatch(index, "$title · "))
            picker.setOnClickListener {
                val options = colors.indices.map { swatch(it) }.toTypedArray()
                AlertDialog.Builder(this).setTitle(title).setSingleChoiceItems(options, colors.indexOfFirst { it.id == pref.getValue() }) { dialog, selected ->
                    pref.setValue(colors[selected].id)
                    picker.text = swatch(selected, "$title · ")
                    dialog.dismiss()
                }.show()
            }
        }
        toggle("字母键盘顶部数字行", prefs.numberRowEnabled.getValue()) { prefs.numberRowEnabled.setValue(it); report("数字行设置已保存，下次打开键盘生效") }
        val heightLabel = label("键盘高度：${prefs.keyboardHeightDp.getValue()} dp")
        page.add(SeekBar(this).apply {
            contentDescription = "键盘高度"; max = 160; progress = prefs.keyboardHeightDp.getValue() - 180
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(bar: SeekBar, value: Int, fromUser: Boolean) { heightLabel.text = "键盘高度：${value + 180} dp" }
                override fun onStartTrackingTouch(bar: SeekBar) {}
                override fun onStopTrackingTouch(bar: SeekBar) { prefs.keyboardHeightDp.setValue(bar.progress + 180); report("键盘高度已保存，下次打开键盘生效") }
            })
        })
        page.section("按键反馈")
        toggle("按键震动", prefs.vibrateOnKeyPress.getValue()) { enabled ->
            prefs.vibrateOnKeyPress.setValue(enabled)
            if (enabled) feedbackPreview.vibrate(page.root)
            report(if (enabled) "按键震动已开启，已触发预览" else "按键震动已关闭")
        }
        toggle("按键音", prefs.soundOnKeyPress.getValue()) { enabled ->
            prefs.soundOnKeyPress.setValue(enabled)
            if (enabled) feedbackPreview.sound() else feedbackPreview.close()
            report(if (enabled) "按键音已开启，已触发试听" else "按键音已关闭")
        }
        toggle("按键放大弹出动画", prefs.popupKeyPressEnabled.getValue()) { prefs.popupKeyPressEnabled.setValue(it) }
        page.section("隐私")
        toggle(getString(com.osfans.trime.R.string.force_disable_privacy_keyboard), c.forceDisablePrivacyKeyboard) { value ->
            save { it.copy(forceDisablePrivacyKeyboard = value) }
        }
        label(getString(com.osfans.trime.R.string.force_disable_privacy_keyboard_summary))
    }

    /** Pick 0–5 function keys and their order (left to right). */
    private fun editFunctionKeys() {
        val chosen = FunctionKey.parse(store.config.functionKeys).toMutableList()
        val order = (chosen + FunctionKey.entries.filter { it !in chosen }).toMutableList()
        val list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(20), dp(8), dp(12), 0) }
        fun rebuild() {
            list.removeAllViews()
            order.forEachIndexed { index, key ->
                val row = LinearLayout(this).apply { gravity = android.view.Gravity.CENTER_VERTICAL }
                row.addView(CheckBox(this).apply {
                    text = key.title; isChecked = key in chosen
                    setOnCheckedChangeListener { box, on ->
                        if (on && chosen.size >= FunctionKey.MAX) {
                            box.isChecked = false
                            Toast.makeText(this@AiSettingsActivity, "最多 ${FunctionKey.MAX} 个功能键", Toast.LENGTH_SHORT).show()
                        } else if (on) chosen += key else chosen -= key
                    }
                }, LinearLayout.LayoutParams(0, -2, 1f))
                fun move(delta: Int) = Button(this).apply {
                    text = if (delta < 0) "▲" else "▼"; isAllCaps = false; minWidth = 0; minimumWidth = 0
                    isEnabled = index + delta in order.indices
                    contentDescription = (if (delta < 0) "上移 " else "下移 ") + key.title
                    setOnClickListener { order.removeAt(index); order.add(index + delta, key); rebuild() }
                }
                row.addView(move(-1), LinearLayout.LayoutParams(dp(48), -2))
                row.addView(move(1), LinearLayout.LayoutParams(dp(48), -2))
                list.addView(row)
            }
        }
        rebuild()
        AlertDialog.Builder(this).setTitle("候选栏功能键（从左到右）").setView(ScrollView(this).apply { addView(list) })
            .setPositiveButton("保存") { _, _ -> save { it.copy(functionKeys = order.filter { key -> key in chosen }.map { key -> key.id }) } }
            .setNeutralButton("恢复默认") { _, _ -> save { it.copy(functionKeys = FunctionKey.DEFAULT_IDS) } }
            .setNegativeButton("取消", null).show()
    }

    private fun duplicatePolicy(id: String) {
        val action: () -> Unit = { work {
            val copied = withContext(Dispatchers.IO) { store.duplicatePolicy(id) }
            render(); openPolicy(copied)
        } }
        if (store.credentialsForPolicy(id).hasCredential()) verify(action) else action()
    }
    private fun openPolicy(id: String) { startActivity(Intent(this, AiSettingsActivity::class.java).putExtra("policy", id)) }
    private fun renderPolicy(id: String) {
        val policy = store.config.policies.firstOrNull { it.id == id } ?: run { finish(); return }
        val c = store.configForPolicy(id); val pack = store.effective(c)
        status = label(if (id == store.config.selectedPolicyId) "正在使用" else "尚未选用；返回列表勾选即可切换")
        val name = field("Policy 名称", policy.name)
        button("复制此 Policy（含 Key）") { duplicatePolicy(id) }
        autoSave(listOf(name)) { store.renamePolicy(id,name.text.toString()) }
        label("连接与模型", 20f)
        label("接口：${c.endpoint}\n模型：${c.model}${if (ApiRouting.isOpenRouter(c.endpoint)) "\n供应商：${c.provider.ifBlank { "自动路由" }}" else ""}\nKey：${if (store.credentialsFor(c).hasCredential()) "已加密保存" else "尚未配置"}")
        button("测试当前 Policy 延迟") { testPolicyLatency(id) }
        button("一键测速（OpenAI / OpenRouter / Gemini）") { startActivity(Intent(this, BenchmarkActivity::class.java).putExtra("policy", id)) }
        button("验证身份并配置连接 / 密钥") { verify { editConnection(id) } }
        button("模型与参数（速度 / 推理强度）") { startActivity(Intent(this, ModelSettingsActivity::class.java).putExtra("policy", id)) }
        button("验证身份并清除本 Policy 密钥") { verify { work {
            withContext(Dispatchers.IO) { store.credentialsForPolicy(id).clear(); if (store.config.selectedPolicyId == id) store.update { it.withAiMode(AiMode.NONE) } }
            render(); report("本 Policy 密钥已清除")
        } } }
        label("提示词", 20f)
        label("版本 ${pack.version}。本 Policy 的修改独立保存；繁简随键盘切换，模型输出紧凑 JSON 候选数组。")
        button("编辑中英短提示词") {
            val edit = EditText(this).apply { setText(Json { prettyPrint = true; encodeDefaults = true }.encodeToString(pack)); minLines = 10; maxLines = 18; inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE; isSaveEnabled = false }
            val dialog = AlertDialog.Builder(this).setTitle("${policy.name} · 提示词").setView(ScrollView(this).apply { addView(edit) }).setPositiveButton("保存", null).setNegativeButton("取消", null).create()
            dialog.setOnShowListener { dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener { work {
                val changed = withContext(Dispatchers.Default) { PromptPackage.parse(edit.text.toString().toByteArray(Charsets.UTF_8)) }
                withContext(Dispatchers.IO) { store.updatePolicyConfig(id) { it.copy(localOverride = changed) } }
                dialog.dismiss(); render(); report("本 Policy 提示词已保存")
            } } }; dialog.show()
        }
        button("恢复本 Policy 内置提示词") { work { withContext(Dispatchers.IO) { store.updatePolicyConfig(id) { it.copy(active = null, localOverride = null) } }; render() } }
        label("样例与预览", 20f)
        val chinese = page.toggle("中文键盘（关闭为英文）", true)
        val sample = field("输入样例", LatencySamples.chinese, multiline = true)
        val output = label("")
        button("填入长输入测试样例") { sample.setText(if(chinese.isChecked) LatencySamples.chinese else LatencySamples.english) }
        label("测试使用本 Policy 的实际模型、参数、提供商和超时设置；填入样例后点击发送。")
        button("预览实际请求（不含 Key）") { work {
            val current = store.configForPolicy(id)
            val request=AiRequest(RequestStamp(0,0,0,0,0),Protocol.context(sample.text.toString(),LatencySamples.before(chinese.isChecked),LatencySamples.after(chinese.isChecked),current.contextEnabled,current.beforeLength,current.afterLength),store.prompt(current,chinese.isChecked),false,outputTokenBudget=current.outputTokenBudget,assistantEnabled=current.assistantEnabled)
            output.text=ChatCompletionsClient().payload(current.model,request,store.parameters(current),current.endpoint,current.provider).toString()
        } }
        button("连接测试 / 发送此样例") { work {
            val current = store.configForPolicy(id)
            val key = withContext(Dispatchers.IO) { store.credentialsFor(current).read(current.endpoint) } ?: error("Missing key")
            val request = AiRequest(RequestStamp(0, 0, current.generation, 0, current.generation), Protocol.context(sample.text.toString(),LatencySamples.before(chinese.isChecked),LatencySamples.after(chinese.isChecked),current.contextEnabled,current.beforeLength,current.afterLength), store.prompt(current, chinese.isChecked), current.completion, current.candidateCount,current.outputTokenBudget,current.assistantEnabled)
            val start = android.os.SystemClock.elapsedRealtime()
            val result = ChatCompletionsClient().request(current.endpoint, key, current.model, request, current.timeoutMs, store.parameters(current), current.provider)
            output.text = "${android.os.SystemClock.elapsedRealtime() - start} ms\n" + result.candidates.joinToString("\n\n") + if (result.completion.isNotBlank()) "\n补全：${result.completion}" else ""
            report("测试完成 · ${current.model}")
        } }
        if (store.config.policies.size > 1) button("删除此 Policy") {
            AlertDialog.Builder(this).setTitle("删除 ${policy.name}？").setMessage("将删除本 Policy 及其加密 Key。")
                .setPositiveButton("删除") { _, _ -> verify { work { withContext(Dispatchers.IO) { store.deletePolicy(id) }; finish() } } }
                .setNegativeButton("取消", null).show()
        }
    }
    private fun testPolicyLatency(id:String) {
        if(latencyJob?.isActive==true) { report("已有延迟测试正在进行"); return }
        val c=store.configForPolicy(id)
        val name=c.policies.first { it.id==id }.name
        latencyJob=lifecycleScope.launch {
            val start=android.os.SystemClock.elapsedRealtime()
            report("正在测试 $name…（一次请求）")
            try {
                val key=withContext(Dispatchers.IO) { store.credentialsFor(c).read(c.endpoint) } ?: error("请先为 $name 保存 Key")
                val request=AiRequest(RequestStamp(0,0,c.generation,0,c.generation),LatencySamples.input(true,c.contextEnabled,c.beforeLength,c.afterLength),store.prompt(c,true),c.completion,c.candidateCount,c.outputTokenBudget,c.assistantEnabled)
                val sent=android.os.SystemClock.elapsedRealtime()
                val result=ChatCompletionsClient().request(c.endpoint,key,c.model,request,c.timeoutMs,store.parameters(c),c.provider)
                val message="$name · ${c.model} · ${store.policyParameterSummary(c.policies.first { it.id==id })}\n${android.os.SystemClock.elapsedRealtime()-sent} ms（完整候选返回）\n${result.candidates.firstOrNull().orEmpty()}\n${result.usage?.summary().orEmpty()}"
                report(message)
            } catch(e:CancellationException) { throw e
            } catch(e:Exception) {
                val reason=when(e) { is ApiHttpException -> "HTTP ${e.status}"; is IllegalStateException -> e.message; else -> (e as? ApiTimeoutException)?.phase?.label ?: AiFailure.from(e).label }
                val message="$name · 测试失败：$reason（${android.os.SystemClock.elapsedRealtime()-start} ms）"
                report(message)
            }
        }
    }
    override fun onStop() { super.onStop(); latencyJob?.cancel() }
    private fun editConnection(id: String) {
        val c = store.configForPolicy(id)
        val container = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(16), 0, dp(16), 0) }
        fun input(name: String, value: String, password: Boolean = false): EditText {
            container.addView(TextView(this).apply { text = name; setPadding(0, dp(8), 0, 0) })
            return EditText(this).apply {
                hint = name; contentDescription = name; setText(value); isSingleLine = true; isSaveEnabled = false
                inputType = if (password) InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD else InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
                imeOptions = EditorInfo.IME_FLAG_FORCE_ASCII or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
                container.addView(this)
            }
        }
        val endpoint = input("完整 HTTPS API 地址（Responses / Chat / Interactions）", c.endpoint)
        val key = input("新 API Key（同域名留空保留）", "", true)
        val dialog = AlertDialog.Builder(this).setTitle("连接配置").setView(ScrollView(this).apply { addView(container) }).setPositiveButton("保存", null).setNegativeButton("取消", null).create()
        dialog.setOnShowListener { dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener { work {
            val url = endpoint.text.toString().trim()
            CredentialStore.origin(url)
            val secret = key.text.toString()
            withContext(Dispatchers.IO) {
                val credentials = store.credentialsForPolicy(id)
                require(secret.isNotBlank() || credentials.read(url) != null)
                if (secret.isNotBlank()) credentials.save(url, secret)
                store.updatePolicyConfig(id) { it.copy(endpoint = url) }
            }
            key.text.clear(); dialog.dismiss(); render(); report("连接配置已加密保存")
        } } }
        dialog.setOnDismissListener { key.text.clear() }; dialog.show()
    }
    private fun verify(action: () -> Unit) {
        val manager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!manager.isDeviceSecure) { report("请先设置系统锁屏 PIN、图案或密码"); return }
        authenticated = action
        auth.launch(manager.createConfirmDeviceCredentialIntent("OrangeCell 凭据", "验证身份以修改 Policy 密钥") ?: return)
    }
    private fun label(text: String, size: Float = 14f) = if (size >= 20f) page.section(text) else page.note(text)
    private fun field(name: String, value: String, numeric: Boolean = false, multiline: Boolean = false) =
        page.field(name, value, numeric, multiline)
    private fun button(text: CharSequence, action: () -> Unit) { page.action(text, action) }
    private fun toggle(text: String, checked: Boolean, action: (Boolean) -> Unit) { page.toggle(text, checked, action) }
    private var autoSaveJob:Job?=null
    private var pendingSave:(()->Unit)?=null
    private fun flushPending() { autoSaveJob?.cancel();val pending=pendingSave;pendingSave=null;if(pending!=null)try { pending() }catch(_:Exception) { if(::status.isInitialized)report("输入未完成或无效，保留原设置") } }

    private fun autoSave(fields:List<EditText>,save:()->Unit) {
        val watcher=object:android.text.TextWatcher {
            override fun beforeTextChanged(s:CharSequence?,start:Int,count:Int,after:Int){}
            override fun onTextChanged(s:CharSequence?,start:Int,before:Int,count:Int){}
            override fun afterTextChanged(s:android.text.Editable?) {
                pendingSave=save;autoSaveJob?.cancel();autoSaveJob=lifecycleScope.launch {
                    delay(350)
                    try { save();pendingSave=null;report("已自动保存并生效") }
                    catch(e:CancellationException){throw e}
                    catch(_:Exception) { report("尚未保存：请完成输入并检查数值范围；原设置仍有效") }
                }
            }
        };fields.forEach { it.addTextChangedListener(watcher) }
    }
    private fun report(text: String) {
        status.text = text
        status.visibility = android.view.View.VISIBLE
        // Keep policy names, diagnostics and model output in this protected window.
        if (text != "处理中…" && text != "已自动保存并生效" && page.root.isAttachedToWindow &&
            !status.getGlobalVisibleRect(android.graphics.Rect())) {
            Snackbar.make(page.root, text, Snackbar.LENGTH_SHORT).show()
        }
    }
    private fun versionText() = "版本 ${AppUpdater.currentVersion(this)} · $updateState"
    private fun showUpdate(state: String) {
        updateState = state
        versionView?.text = versionText()
        updateButton?.apply { isEnabled = updateJob?.isActive != true; text = updateFile?.let { "安装 $updateVersion" } ?: "检查更新" }
    }
    private val updatePrefs get() = getSharedPreferences("orangecell_update", Context.MODE_PRIVATE)
    // Opening the settings checks dist/SHA256SUMS; a newer APK is downloaded and verified in the
    // background, then handed to the Android installer only after the user agrees.
    private fun startUpdate(automatic: Boolean) {
        if (updateJob?.isActive == true) return
        if (updateFile?.isFile == true) { promptInstall(automatic = false); return }
        AppUpdater.unsupportedReason(this)?.let { if (!automatic) showUpdate(it) else showUpdate("自动更新不可用：$it"); return }
        val current = AppUpdater.currentVersion(this)
        updateJob = lifecycleScope.launch {
            showUpdate("正在检查更新…")
            try {
                val update = withContext(Dispatchers.IO) { AppUpdater.check(current) }
                if (!update.newer) { showUpdate("已是最新版本"); return@launch }
                showUpdate("发现新版本 ${update.version}，正在下载…")
                val file = withContext(Dispatchers.IO) {
                    AppUpdater.download(this@AiSettingsActivity, update) { bytes ->
                        lifecycleScope.launch { showUpdate("正在下载新版本… ${bytes / (1024 * 1024)} MB") }
                    }
                }
                updateVersion = update.version; updateFile = file
                showUpdate("新版本 ${update.version} 已下载")
                if (!automatic || updatePrefs.getString("declined", null) != update.version) promptInstall(automatic)
            } catch (e: CancellationException) { throw e
            } catch (e: Exception) { showUpdate("检查更新失败：${e.message ?: e.javaClass.simpleName}") }
        }
        updateJob?.invokeOnCompletion { lifecycleScope.launch { showUpdate(updateState) } }
    }
    private fun canInstallPackages() =
        android.os.Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()
    private fun promptInstall(automatic: Boolean) {
        if (isFinishing) return
        AlertDialog.Builder(this).setTitle("橘脑一颗 · 软件更新")
            .setMessage("新版本 $updateVersion 已下载，并已通过 SHA-256 校验。\n\n点「安装」后 Android 会弹出系统安装确认。" +
                if (canInstallPackages()) "" else "\n\n首次更新需要先允许橘脑一颗「安装未知应用」，会为你打开系统设置。")
            .setPositiveButton("安装") { _, _ -> installUpdate() }
            .setNegativeButton("稍后") { _, _ ->
                if (automatic) updatePrefs.edit().putString("declined", updateVersion).apply()
                showUpdate("新版本 $updateVersion 已下载，点「安装」即可更新")
            }.show()
    }
    private fun installUpdate() {
        val file = updateFile ?: return
        if (!canInstallPackages()) {
            installAfterPermission = true
            startActivity(Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                android.net.Uri.parse("package:$packageName")))
            showUpdate("请允许「安装未知应用」，返回后继续安装")
            return
        }
        try { startActivity(AppUpdater.installIntent(this, file)) }
        catch (e: Exception) { showUpdate("无法打开系统安装程序：${e.message}") }
    }
    private fun save(transform: (AiConfig) -> AiConfig) = work { withContext(Dispatchers.IO) { store.update(transform) }; render() }
    private fun work(action: suspend () -> Unit) { lifecycleScope.launch {
        report("处理中…")
        try { action() } catch (e: CancellationException) { throw e } catch (e: Exception) {
            report(when (e) {
                is ApiHttpException -> "API HTTP ${e.status}，请检查模型、参数及 Key"
                is java.io.InterruptedIOException, is ApiProviderException, is ApiTruncatedException, is ApiResponseException -> (e as? ApiTimeoutException)?.phase?.label ?: AiFailure.from(e).label
                is java.io.IOException -> "网络或文件访问失败"
                else -> "未保存：请检查地址、数字范围及内容格式"
            })
        }
    } }
}

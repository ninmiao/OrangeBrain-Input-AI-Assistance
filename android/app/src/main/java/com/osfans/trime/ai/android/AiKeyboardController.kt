// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.content.Intent
import android.text.InputType
import android.view.ContextThemeWrapper
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.ExtractedText
import android.view.inputmethod.ExtractedTextRequest
import android.view.inputmethod.InputConnection
import android.widget.*
import androidx.appcompat.app.AlertDialog
import androidx.lifecycle.lifecycleScope
import com.osfans.trime.ai.*
import com.osfans.trime.core.RimeMessage
import com.osfans.trime.daemon.RimeSession
import com.osfans.trime.ime.core.TrimeInputMethodService
import kotlinx.coroutines.*

class AiKeyboardController(private val service: TrimeInputMethodService, private val rime: RimeSession) {
    private val store = AiStore.get(service)
    private val scope = service.lifecycleScope
    private var session = 0L
    private var revision = 0L
    private var keyboardGeneration = 0L
    private var chinese = true
    private var active = false
    private var privacy = EditorPrivacy(InputType.TYPE_NULL, 0)
    private val sensitive get() = privacy.blocksEditorText
    private var directTarget: Target? = null
    private var observedSelection: Selection? = null
    private var suppress = false
    private var applying = false
    private var target: Target? = null
    private var ready: AiState.Ready? = null
    private var panel: LinearLayout? = null
    private var candidateRow: LinearLayout? = null
    private var candidateScroll: HorizontalScrollView? = null
    private var renderedStamp: RequestStamp? = null
    private var label: TextView? = null
    private var functionBar: LinearLayout? = null
    private val functionViews = mutableMapOf<FunctionKey, FunctionGlyphView>()
    private var shownKeys: List<FunctionKey>? = null
    // Which key shows the running request: automatic correction and the assistant share the sparkle.
    private enum class RequestKind { AUTO, ASSISTANT, EMOJI }
    private var lastKind = RequestKind.AUTO
    private var emojiStamp: RequestStamp? = null
    // A manual request (assistant or emoji key) owns the bar until real user input.
    private var manualHold = false
    // True from a manual tap until the request is visible as Loading, so the button reacts at once.
    private var awaitingStart = false
    private var candidateTextSize = 18.15f
    private var candidateHeightDp = MIN_CANDIDATE_HEIGHT_DP
    private var state: AiState = AiState.Idle
    private var captureJob: Job? = null
    private val clipboard = KeyboardClipboard(service,scope)
    private val client = ChatCompletionsClient()
    private val coordinator = AiRequestCoordinator(scope, { request ->
        val (config, connection) = withContext(Dispatchers.Main.immediate) {
            val current = store.config
            val editor = service.currentInputConnection
            if (editor == null || !isCurrentRequest(request, current)) throw CancellationException("Editor changed")
            current to editor
        }
        val key = withContext(Dispatchers.IO) { store.credentialsFor(config).read(config.endpoint) } ?: throw MissingCredentialException()
        withContext(Dispatchers.Main.immediate) {
            if (connection !== service.currentInputConnection || !isCurrentRequest(request, store.config)) {
                throw CancellationException("Editor changed")
            }
        }
        currentCoroutineContext().ensureActive()
        client.request(config.endpoint, key, config.model, request, config.timeoutMs, store.parameters(config), config.provider)
    }, { update -> state = update; ready = update as? AiState.Ready; if (update !is AiState.Idle) awaitingStart = false; render() })
    private val configJob = scope.launch {
        store.changes.collect {
            manualHold = false
            awaitingStart = false
            captureJob?.cancel()
            revision++
            coordinator.invalidate()
            if (active) syncScript()
            if (active && !suppress) refresh(false)
            render()
        }
    }

    private data class Selection(val start: Int, val end: Int)
    private data class Target(val input: AiInput, val composing: Boolean, val start: Int, val end: Int,
        val selection: Selection, val documentHash: Int, val manual: Boolean)

    private fun dp(n: Int) = (n * service.resources.displayMetrics.density).toInt()

    fun createView(): View {
        val context = ContextThemeWrapper(service, android.R.style.Theme_Material_Light)
        val style = com.osfans.trime.data.theme.ThemeManager.activeTheme.generalStyle
        candidateTextSize = style.candidateTextSize
        candidateHeightDp = style.candidateViewHeight.coerceAtLeast(MIN_CANDIDATE_HEIGHT_DP)
        val root = LinearLayout(context).apply {
            id = View.generateViewId()
            orientation = LinearLayout.HORIZONTAL
            gravity = android.view.Gravity.CENTER_VERTICAL
            setBackgroundColor(0xffd1d3d9.toInt())
            // Keep taps between the candidate strip and the top keyboard row off both targets.
            setPadding(0, 0, 0, dp(8))
        }
        label = TextView(context).apply { gravity = android.view.Gravity.CENTER; setPadding(dp(8), 0, dp(4), 0); textSize = 9f }
        root.addView(label, LinearLayout.LayoutParams(-2, dp(candidateHeightDp)))
        val content = LinearLayout(context).apply { gravity = android.view.Gravity.CENTER_VERTICAL }
        candidateRow = LinearLayout(context)
        content.addView(candidateRow, LinearLayout.LayoutParams(-2, -1))
        candidateScroll = HorizontalScrollView(context).apply {
            contentDescription = "AI 候选列表，可左右滑动"
            isHorizontalScrollBarEnabled = false
            isHorizontalFadingEdgeEnabled = true; setFadingEdgeLength(dp(12))
            addView(content, FrameLayout.LayoutParams(-2, -1))
        }
        root.addView(candidateScroll, LinearLayout.LayoutParams(0, dp(candidateHeightDp), 1f))
        functionBar = LinearLayout(context).apply { gravity = android.view.Gravity.CENTER_VERTICAL }
        root.addView(functionBar, LinearLayout.LayoutParams(-2, dp(candidateHeightDp)))
        panel = root
        shownKeys = null
        render()
        return root
    }

    /** Rebuilds the function keys only when the configured list changed. */
    private fun buildFunctionBar() {
        val bar = functionBar ?: return
        val keys = FunctionKey.parse(store.config.functionKeys)
        if (keys == shownKeys) return
        shownKeys = keys
        bar.removeAllViews(); functionViews.clear()
        if (keys.isNotEmpty()) bar.addView(View(bar.context).apply { setBackgroundColor(0x309098a0) },
            LinearLayout.LayoutParams(dp(1), dp(14)).apply { marginEnd = dp(2) })
        keys.forEach { key ->
            val view = FunctionGlyphView.create(bar.context, key).apply {
                setOnClickListener { perform(key) }
                if (key == FunctionKey.ASSISTANT || key == FunctionKey.EMOJI) setOnLongClickListener { cancelRequest() }
            }
            functionViews[key] = view
            bar.addView(view, LinearLayout.LayoutParams(dp(KEY_WIDTH_DP), dp(candidateHeightDp)))
        }
    }

    /** Runs a function key, from the bar or from the function menu. */
    fun perform(key: FunctionKey) {
        val view = functionViews[key]
        when (key) {
            FunctionKey.ASSISTANT -> requestAi(RequestKind.ASSISTANT, view as? AiStatusButton)
            FunctionKey.EMOJI -> requestAi(RequestKind.EMOJI, view as? AiStatusButton)
            FunctionKey.CLIPBOARD -> { view?.nudge(); openClipboard() }
            FunctionKey.SCRIPT -> { view?.nudge(); scope.launch { withContext(Dispatchers.IO) { store.update { it.copy(traditional = !it.traditional) } } } }
            FunctionKey.SETTINGS -> { view?.nudge(); openSettings() }
            FunctionKey.MODE -> { view?.nudge(); showModePicker() }
            FunctionKey.HIDE -> service.requestHideSelf(0)
        }
    }

    private fun showModePicker() {
        val modes = AiMode.entries
        val context = ContextThemeWrapper(service, com.osfans.trime.R.style.Theme_TrimeAppTheme)
        service.showDialog(
            AlertDialog.Builder(context, androidx.appcompat.R.style.Theme_AppCompat_DayNight_Dialog_Alert)
                .setTitle("AI 模式")
                .setSingleChoiceItems(modes.map { it.title }.toTypedArray(), store.config.aiMode.ordinal) { dialog, index ->
                    dialog.dismiss()
                    val mode = modes[index]
                    if (mode != AiMode.NONE && !store.config.consent) {
                        notice("请先在设置里允许使用云端 AI")
                        openSettings()
                    } else if (mode != store.config.aiMode) {
                        scope.launch {
                            try {
                                withContext(Dispatchers.IO) { store.update { it.withAiMode(mode) } }
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                notice("AI 模式保存失败")
                            }
                        }
                    }
                }
                .setNegativeButton("取消", null)
                .create(),
        )
    }

    private fun requestAi(kind: RequestKind, button: AiStatusButton?) {
        when {
            !permitsEditorText() -> notice("此输入框不允许发送到 AI")
            !store.config.consent -> {
                notice("请先在设置里允许使用云端 AI")
                openSettings()
            }
            // The same key again keeps its running request. Any other key takes over: the running
            // correction / assistant / emoji request is cancelled and its late replies are dropped.
            requestBusy() && kind == lastKind -> { button?.refuse(); notice("AI 请求中，请稍候（长按可取消）") }
            else -> {
                button?.nudge(); lastKind = kind; awaitingStart = true
                // Until the person types, edits or moves the caret, background Rime and editor
                // events must not start an automatic request that would replace this one.
                manualHold = true
                panel?.postDelayed({ if (awaitingStart) { awaitingStart = false; render() } }, 2500)
                revision++; refresh(true, emoji = kind == RequestKind.EMOJI); render()
            }
        }
    }

    private fun cancelRequest(): Boolean {
        if (!requestBusy()) return false
        awaitingStart = false; manualHold = false; captureJob?.cancel(); coordinator.invalidate()
        notice("已取消 AI 请求")
        return true
    }

    /**
     * The function keys as tiles for the ⋯ menu. Same tile as the Rime switches below them
     * (48 dp key-coloured square, name underneath, 96 dp cell, four per row), so both read as one grid.
     */
    fun functionMenu(onChosen: () -> Unit): View {
        val context = ContextThemeWrapper(service, android.R.style.Theme_Material_Light)
        val general = com.osfans.trime.data.theme.ThemeManager.activeTheme.generalStyle
        val textColor = com.osfans.trime.data.theme.ColorManager.getColor("key_text_color")
        val corner = general.roundCorner * service.resources.displayMetrics.density
        val grid = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
        FunctionKey.entries.chunked(4).forEach { row ->
            val line = LinearLayout(context).apply { orientation = LinearLayout.HORIZONTAL }
            row.forEach { key ->
                val cell = FrameLayout(context).apply {
                    isClickable = true; isFocusable = true
                    contentDescription = key.title
                    setOnClickListener { onChosen(); panel?.post { perform(key) } }
                }
                val tile = FrameLayout(context).apply {
                    background = com.osfans.trime.data.theme.ColorManager.getDecorDrawable(
                        "key_back_color", "key_border_color", dp(general.keyBorder), corner)
                    foreground = android.graphics.drawable.RippleDrawable(
                        android.content.res.ColorStateList.valueOf(0x24565CC6), null,
                        android.graphics.drawable.GradientDrawable().apply { setColor(android.graphics.Color.WHITE); cornerRadius = corner })
                }
                val glyph = FunctionGlyphView.create(context, key).apply {
                    isClickable = false; isFocusable = false; background = null
                    importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                    (this as? ScriptToggleButton)?.setTraditional(store.config.traditional, animate = false)
                }
                tile.addView(glyph, FrameLayout.LayoutParams(dp(48), dp(48), android.view.Gravity.CENTER))
                cell.addView(tile, FrameLayout.LayoutParams(dp(48), dp(48), android.view.Gravity.TOP or android.view.Gravity.CENTER_HORIZONTAL).apply { topMargin = dp(4) })
                cell.addView(TextView(context).apply {
                    text = key.title; textSize = 12f; gravity = android.view.Gravity.CENTER; setTextColor(textColor)
                }, FrameLayout.LayoutParams(-2, -2, android.view.Gravity.TOP or android.view.Gravity.CENTER_HORIZONTAL).apply { topMargin = dp(58) })
                line.addView(cell, LinearLayout.LayoutParams(0, dp(96), 1f))
            }
            repeat(4 - row.size) { line.addView(View(context), LinearLayout.LayoutParams(0, dp(96), 1f)) }
            grid.addView(line, LinearLayout.LayoutParams(-1, -2))
        }
        return grid
    }

    private fun openClipboard() {
        val expected = session
        val connection = service.currentInputConnection ?: return
        fun canPaste() = active && session == expected && connection === service.currentInputConnection
        if (!canPaste()) return
        clipboard.open(::canPaste) { text ->
            if (!canPaste()) return@open
            suppress = true; directTarget = null; captureJob?.cancel(); coordinator.invalidate(); revision++
            applying = true
            service.postRimeJob {
                try {
                    if (!withContext(Dispatchers.Main.immediate) { canPaste() }) return@postRimeJob
                    if (rawInputCached.isNotEmpty()) commitComposition()
                    withContext(Dispatchers.Main.immediate) {
                        if (canPaste()) {
                            connection.finishComposingText()
                            connection.commitText(text, 1)
                        }
                    }
                } finally {
                    withContext(NonCancellable + Dispatchers.Main.immediate) {
                        if (session == expected) { applying = false; target = null; revision++ }
                    }
                }
            }
        }
    }
    private fun openSettings() { service.startActivity(Intent(service, AiSettingsActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    private fun notice(message: String) = Toast.makeText(service, message, Toast.LENGTH_SHORT).show()
    private fun requestBusy() = awaitingStart || state is AiState.Loading || ready?.result?.streaming == true
    private fun render() {
        val c = store.config
        // The ⋯ menu can still request a one-off reply with automatic AI switched off.
        val showManual = manualHold && (requestBusy() || ready != null || state is AiState.Failed)
        panel?.visibility = if (c.enabled || c.assistantEnabled || showManual) View.VISIBLE else View.GONE
        buildFunctionBar()
        (functionViews[FunctionKey.SCRIPT] as? ScriptToggleButton)?.setTraditional(c.traditional)
        val privacyStatus = privacy.showsPrivacyKeyboard(c.forceDisablePrivacyKeyboard)
        val indicator = when {
            privacyStatus -> "隐私字段"
            sensitive -> "AI 已停用"
            !c.consent -> "未授权"
            state is AiState.Loading -> "请求中…"
            state is AiState.Failed -> (state as AiState.Failed).detail
            ready?.result?.streamError?.isNotEmpty() == true -> "部分返回"
            ready?.result?.streaming == true -> "生成中…"
            ready != null -> "已返回"
            !c.automatic || (!c.enabled && !c.assistantEnabled) -> "手动触发"
            else -> "待请求"
        }
        val phase = when {
            sensitive || !c.consent -> AiStatusButton.Phase.IDLE
            state is AiState.Failed || ready?.result?.streamError?.isNotEmpty() == true -> AiStatusButton.Phase.FAILED
            state is AiState.Loading || awaitingStart -> AiStatusButton.Phase.WAITING
            ready?.result?.streaming == true -> AiStatusButton.Phase.STREAMING
            ready != null -> AiStatusButton.Phase.DONE
            else -> AiStatusButton.Phase.IDLE
        }
        val emojiShown = lastKind == RequestKind.EMOJI
        (functionViews[FunctionKey.ASSISTANT] as? AiStatusButton)?.apply {
            setPhase(if (emojiShown) AiStatusButton.Phase.IDLE else phase)
            contentDescription = "AI 助手，状态：$indicator。" + if (requestBusy()) "长按取消请求" else "点击召唤助手"
        }
        (functionViews[FunctionKey.EMOJI] as? AiStatusButton)?.apply {
            setPhase(if (emojiShown) phase else AiStatusButton.Phase.IDLE)
            contentDescription = "AI 表情。" + if (requestBusy() && emojiShown) "长按取消请求" else "点击按当前输入生成表情"
        }
        label?.text = "●"
        label?.contentDescription = "AI 状态：$indicator"
        label?.setTextColor(when {
            state is AiState.Failed || ready?.result?.streamError?.isNotEmpty()==true -> 0xffb3261e.toInt()
            state is AiState.Loading || ready?.result?.streaming==true -> 0xff986500.toInt()
            ready!=null -> 0xff267348.toInt()
            else -> 0xff626872.toInt()
        })
        label?.setOnClickListener { android.widget.Toast.makeText(service,"AI：$indicator",android.widget.Toast.LENGTH_SHORT).show() }
        AiRuntimeStatus.state.value=indicator
        val row = candidateRow ?: return
        val visible = ready?.takeUnless { sensitive }
        if (renderedStamp != visible?.request?.stamp) {
            candidateScroll?.scrollTo(0, 0)
            row.removeAllViews()
            renderedStamp = visible?.request?.stamp
        }
        var count = 0
        label?.visibility = if (sensitive && !privacyStatus) View.GONE else View.VISIBLE
        visible?.let { result ->
            val stamp = result.request.stamp
            val emoji = stamp == emojiStamp
            fun add(text: String, completion: Boolean, role: String = "") {
                val description = (if (emoji) "AI 表情：" else if (completion) "AI 补全：" else if (role.isNotEmpty()) "AI $role：" else "AI 候选：") + text
                val index = count++
                val old = row.getChildAt(index)
                // A stream update between DOWN and UP must not detach an unchanged touch target.
                if (old is Button && old.contentDescription == description) return
                if (old != null) row.removeViewAt(index)
                row.addView(Button(row.context).apply {
                    isAllCaps = false
                    contentDescription = description
                    this.text = (if (completion) "补全：" else if (role.isNotEmpty()) "$role：" else "") + text.take(45) + if (text.length > 45) "…" else ""
                    textSize = candidateTextSize
                    setTextColor(0xff151515.toInt())
                    elevation = 0f; stateListAnimator = null
                    val pressMask = android.graphics.drawable.GradientDrawable().apply {
                        setColor(android.graphics.Color.WHITE)
                        cornerRadius = 4 * resources.displayMetrics.density
                    }
                    background = android.graphics.drawable.RippleDrawable(
                        android.content.res.ColorStateList.valueOf(0x24525966), null, pressMask)
                    if (!emoji) typeface = com.osfans.trime.data.theme.FontManager.getTypeface("candidate_font")
                    minHeight = 0; minimumHeight = 0; includeFontPadding = false; isSingleLine = true
                    // Keep later corrections within a short swipe even for a paragraph-long reply.
                    if (role == "助手") {
                        maxWidth = dp(184)
                        ellipsize = android.text.TextUtils.TruncateAt.END
                    }
                    setPadding((8 * resources.displayMetrics.density).toInt(), 0, (8 * resources.displayMetrics.density).toInt(), 0)
                    layoutParams = LinearLayout.LayoutParams(-2, -1)
                    setOnClickListener {
                        fun choose() = adopt(stamp, index, text, completion)
                        // The button context is a platform Material theme; the AndroidX dialog needs an
                        // AppCompat one or it throws on create (long English replies hit this path).
                        val clipped = layout?.let { it.lineCount > 0 && it.getEllipsisCount(0) > 0 } == true
                        if (text.length > 45 || clipped) service.showDialog(AlertDialog.Builder(
                            ContextThemeWrapper(service, com.osfans.trime.R.style.Theme_TrimeAppTheme),
                            androidx.appcompat.R.style.Theme_AppCompat_DayNight_Dialog_Alert).setTitle(if (completion) "补全" else "AI 候选")
                            .setMessage(text).setPositiveButton("采用") { _, _ -> choose() }.setNegativeButton("取消", null).create())
                        else choose()
                    }
                }, index)
            }
            fun placeholder(text: String) {
                val index = count++
                val old = row.getChildAt(index)
                if (old is TextView && old !is Button && old.text == text) return
                if (old != null) row.removeViewAt(index)
                row.addView(TextView(row.context).apply {
                    this.text = text
                    textSize = candidateTextSize;setTextColor(0xff777777.toInt());gravity=android.view.Gravity.CENTER
                    setPadding(12,0,12,0);layoutParams=LinearLayout.LayoutParams(-2,-1)
                }, index)
            }
            if (emoji) {
                result.result.candidates.forEach { add(it, false) }
                if (result.result.streaming) placeholder("表情生成中…")
                return@let
            }
            result.result.candidates.forEachIndexed { index, text -> add(text, false, if (result.request.assistantEnabled) (if (index == 1) "助手" else "纠错") else "") }
            if (result.request.assistantEnabled && result.result.candidates.size == 1)
                placeholder(if (result.result.streaming) "助手：生成中…" else "助手：未完成")
            if (result.result.completion.isNotBlank()) add(result.result.completion, true)
        }
        if (row.childCount > count) row.removeViews(count, row.childCount - count)
    }

    fun start(info: EditorInfo) {
        session++; revision++; active = true; suppress = false; applying = false; manualHold = false
        privacy = privacyFor(info)
        clipboard.close()
        awaitingStart = false
        directTarget = null; target = null; captureJob?.cancel()
        observedSelection = Selection(info.initialSelStart, info.initialSelEnd).takeIf { it.start >= 0 && it.end >= 0 }
        chinese = !rime.run { statusCached.isAsciiMode }
        syncScript()
        keyboardGeneration++
        emojiStamp = null
        coordinator.invalidate()
        render()
    }

    fun finish() {
        clipboard.close()
        active = false; session++; revision++; manualHold = false; awaitingStart = false
        captureJob?.cancel(); coordinator.invalidate()
        target = null; directTarget = null; observedSelection = null
    }
    fun destroy() { finish(); configJob.cancel() }

    private fun privacyFor(info: EditorInfo) = EditorPrivacy(
        info.inputType, info.imeOptions, ownEditor = info.packageName == service.packageName,
    )

    private fun permitsEditorText(): Boolean {
        if (!active || sensitive) return false
        val current = service.currentInputEditorInfo ?: return false
        return !privacyFor(current).blocksEditorText
    }

    private fun currentStamp(config: AiConfig) =
        RequestStamp(session, revision, config.generation, keyboardGeneration, config.generation)

    private fun isCurrentRequest(request: AiRequest, config: AiConfig): Boolean =
        config.consent && permitsEditorText() && request.stamp == currentStamp(config)

    private fun syncScript() {
        val traditional = store.config.traditional
        service.postRimeJob {
            if (getRuntimeOption("traditionalization") != traditional) setRuntimeOption("traditionalization", traditional)
        }
    }
    fun userInput() {
        // A key can be navigation or a modifier. Only a successful text commit arms direct mode.
        suppress = false; directTarget = null; revision++; manualHold = false
        captureJob?.cancel(); coordinator.invalidate()
    }

    fun textCommitted(connection: InputConnection, text: String) {
        directTarget = null
        val config = store.config
        if (!permitsEditorText() || !config.consent || suppress || applying || manualHold || !config.automatic ||
            (!config.enabled && !config.assistantEnabled) ||
            connection !== service.currentInputConnection || text.isEmpty()) return
        directTarget = captureDirect(readEditor(connection), connection, manual = false)
            ?.takeIf { it.input.input.endsWith(text) }
        if (directTarget != null) {
            revision++
            refresh(false)
        }
    }

    fun selectionChanged(start: Int, end: Int, composingStart: Int, composingEnd: Int) {
        val selection = Selection(start, end)
        if (selection == observedSelection) return
        observedSelection = selection
        if (selection == target?.selection || selection == directTarget?.selection) return
        // The caret really moved, so a manual request no longer matches the text.
        manualHold = false
        directTarget = null
        revision++
        captureJob?.cancel(); coordinator.invalidate()
        // An IME preedit update can report its caret after the Rime event that
        // scheduled it. Refresh only while the caret still belongs to that preedit.
        if (!suppress && !applying && start == end && composingStart >= 0 &&
            end in composingStart..composingEnd && rime.run { rawInputCached.isNotEmpty() }) {
            refresh(false)
        }
    }
    fun rimeChanged(message: RimeMessage<*>) {
        // Keys and candidate taps clear manualHold first (userInput), so what reaches here while it is
        // set is Rime echoing its own state, which must not replace the manual request.
        if (applying || !active || manualHold) return
        if (message is RimeMessage.CompositionMessage || message is RimeMessage.StatusMessage ||
            message is RimeMessage.CommitTextMessage || message is RimeMessage.OptionMessage) {
            val language = !rime.run { statusCached.isAsciiMode }
            if (language != chinese) {
                chinese = language; keyboardGeneration++; suppress = false; directTarget = null
            }
            revision++; coordinator.invalidate()
            if (!suppress) refresh(false)
        }
    }

    private fun capture(manual: Boolean, requireCurrentSelection: Boolean = false): Target? {
        val c = store.config
        if (!permitsEditorText() || !c.consent ||
            (!manual && !c.enabled && !c.assistantEnabled)) return null
        val connection = service.currentInputConnection ?: return null
        val raw = rime.run { rawInputCached }
        if (raw.isNotEmpty()) {
            if (raw.length > c.targetLimit) return null
            // Confirmed segments are part of this composition, not surrounding editor text.
            val preedit = rime.run { compositionCached.preedit }.orEmpty()
            val input = if (chinese && preedit.any { it in '\u3400'..'\u9fff' }) preedit else raw
            val textBefore=if(c.contextEnabled && c.beforeLength>0)connection.getTextBeforeCursor(c.beforeLength*2+maxOf(preedit.length,raw.length),0)?.toString().orEmpty() else ""
            val suffix=listOf(preedit,raw).filter { it.isNotEmpty() }.firstOrNull { textBefore.endsWith(it) }
            // Trime keeps a displayed preedit in the editor; never send it twice as context.
            val before=if(suffix!=null) textBefore.removeSuffix(suffix) else textBefore
            val after=if(c.contextEnabled && c.afterLength>0)connection.getTextAfterCursor(c.afterLength*2,0)?.toString().orEmpty() else ""
            val snapshot=Protocol.context(if(c.wordSegmentation && chinese) input.replace('\'', ' ') else input,before,after,c.contextEnabled,c.beforeLength,c.afterLength)
            // A delayed selection callback cannot establish the live caret for a write.
            val selection = liveSelection(connection) ?: if (requireCurrentSelection) return null
                else observedSelection ?: return null
            return Target(snapshot, true, 0, 0, selection, 0, manual)
        }
        if (!manual && directTarget == null) return null
        val direct = captureDirect(readEditor(connection), connection, manual) ?: return null
        return direct.takeIf { manual || it == directTarget }
    }

    private fun readEditor(connection: InputConnection): ExtractedText? = try {
        connection.getExtractedText(ExtractedTextRequest().apply { hintMaxChars = 2048 }, 0)
    } catch (_: RuntimeException) {
        null
    }

    private fun liveSelection(connection: InputConnection): Selection? {
        readEditor(connection)?.let {
            if (it.startOffset >= 0 && it.selectionStart >= 0 && it.selectionEnd >= 0)
                return Selection(it.startOffset + it.selectionStart, it.startOffset + it.selectionEnd)
        }
        // Some editors don't support extracted text. Require a fresh absolute offset here too.
        if (android.os.Build.VERSION.SDK_INT < 31) return null
        val window = try {
            connection.getSurroundingText(0, 0, 0)
        } catch (_: RuntimeException) {
            null
        } ?: return null
        if (window.offset < 0 || window.selectionStart !in 0..window.text.length ||
            window.selectionEnd !in 0..window.text.length) return null
        return Selection(window.offset + window.selectionStart, window.offset + window.selectionEnd)
    }

    private fun captureDirect(extracted: ExtractedText?, connection: InputConnection, manual: Boolean): Target? {
        extracted ?: return null
        val c = store.config
        // Fail closed for partial windows: absolute offsets are otherwise ambiguous across editors.
        if (extracted.startOffset != 0 || extracted.partialStartOffset != -1) return null
        val text = extracted.text?.toString() ?: return null
        val a = extracted.selectionStart
        val b = extracted.selectionEnd
        if (a !in 0..text.length || b !in 0..text.length) return null
        val end = maxOf(a, b)
        val range = EditorRanges.capture(text, a, b, c.targetLimit, manual) ?: return null
        val start = range.start
        val input = range.original
        if (a != b && connection.getSelectedText(0)?.toString() != input) return null
        val snapshot = Protocol.context(input, text.substring(0, start), text.substring(end),
            c.contextEnabled, c.beforeLength, c.afterLength)
        return Target(snapshot, false, start, end, Selection(a, b), text.hashCode(), manual)
    }

    private fun refresh(manual: Boolean, emoji: Boolean = false) {
        captureJob?.cancel()
        coordinator.invalidate()
        captureJob = scope.launch {
            yield() // let the corresponding editor commit and cached Rime state settle
            val c = store.config
            if (!manual && !c.automatic) return@launch
            target = capture(manual)
            val snapshot = target?.takeIf { it.input.input.isNotBlank() } ?: run {
                if (manual && active) notice("请先输入或选中文字")
                awaitingStart = false; render()
                return@launch
            }
            val assistant = manual || c.assistantEnabled
            if (!manual) lastKind = RequestKind.AUTO
            // An emoticon request reuses the assistant transport: its own prompt, up to five items, no roles.
            val request = AiRequest(currentStamp(c), snapshot.input,
                if (emoji) EMOJI_PROMPT else store.prompt(c, chinese, assistant), !emoji && c.completion,
                if (emoji) 5 else c.candidateCount, c.outputTokenBudget, assistant, maxCandidates = if (emoji) 5 else 0)
            emojiStamp = if (emoji) request.stamp else null
            coordinator.submit(request, true, sensitive, if (manual) 0L else c.debounceMs)
        }
    }

    private fun adopt(stamp: RequestStamp, index: Int, text: String, completion: Boolean) {
        val snapshot = target ?: return
        val connection = service.currentInputConnection ?: return
        fun canApply(): Boolean {
            // A queued click or an old preview dialog must not cancel a newer request.
            val live = ready?.takeIf { it.request.stamp == stamp } ?: return false
            val candidate = if (completion) live.result.completion else live.result.candidates.getOrNull(index)
            if (text != candidate || connection !== service.currentInputConnection) return false
            manualHold = false
            if (!isCurrentRequest(live.request, store.config) ||
                capture(snapshot.manual, requireCurrentSelection = true) != snapshot) {
                coordinator.invalidate()
                notice("无法确认当前输入位置，请重新选择")
                return false
            }
            return true
        }
        // Only a correction of the letters teaches typing, not an answer, a completion or an emoticon.
        val correction = !completion && stamp != emojiStamp &&
            !(index == 1 && ready?.request?.assistantEnabled == true)
        if (snapshot.composing) {
            service.postRimeJob {
                // Check once on Main after waiting for Rime, immediately before the write.
                var attempted = false
                try {
                    val committed = withContext(Dispatchers.Main.immediate) {
                        if (!canApply()) return@withContext false
                        attempted = true
                        applying = true
                        val accepted = try {
                            connection.commitText(text, 1)
                        } catch (_: RuntimeException) {
                            false
                        }
                        if (accepted) {
                            suppress = true; directTarget = null
                            revision++; target = null; coordinator.invalidate()
                        } else notice("当前输入框未接受候选，请重试")
                        accepted
                    }
                    if (committed && withContext(Dispatchers.Main.immediate) {
                            session == stamp.editorSession && connection === service.currentInputConnection
                        }) {
                        if (correction) learnChoice(rawInputCached, text)
                        clearComposition()
                    }
                } finally {
                    if (attempted) withContext(NonCancellable + Dispatchers.Main.immediate) {
                        if (session == stamp.editorSession) applying = false
                    }
                }
            }
        } else {
            if (!canApply()) return
            // Emoticons go after committed text. Corrections replace the verified range.
            val emoji = stamp == emojiStamp
            val start = if (emoji) snapshot.end else snapshot.start
            applying = true; suppress = true; directTarget = null; coordinator.invalidate()
            connection.beginBatchEdit()
            try {
                val positioned = snapshot.selection == Selection(start, snapshot.end) ||
                    connection.setSelection(start, snapshot.end)
                if (!positioned || (!emoji && connection.getSelectedText(0)?.toString() != snapshot.input.input) ||
                    !connection.commitText(text, 1)) {
                    if (positioned) connection.setSelection(snapshot.selection.start, snapshot.selection.end)
                    notice("当前输入框未接受候选，请重试")
                }
            } catch (_: RuntimeException) {
                notice("当前输入框未接受候选，请重试")
            } finally { connection.endBatchEdit(); applying = false; revision++; target = null }
        }
    }

    private companion object {
        const val MIN_CANDIDATE_HEIGHT_DP = 48
        const val KEY_WIDTH_DP = 38
        /** Five emoticons in different styles: four kaomoji and one emoji. */
        const val EMOJI_PROMPT = "i is input; b/a context. Return only a JSON array of 5 strings: emoticons for the mood or meaning of i (use b/a if i is empty or unclear). Give each a different style, such as cute, smug, crying, excited or deadpan. Exactly one item is a standard emoji (one or a short sequence); the other four are kaomoji, e.g. (,,・ω・,,) or („ಡωಡ„). No words, no explanations."
    }
}

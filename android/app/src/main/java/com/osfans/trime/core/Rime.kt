// SPDX-FileCopyrightText: 2015 - 2024 Rime community
//
// SPDX-License-Identifier: GPL-3.0-or-later

package com.osfans.trime.core

import com.osfans.trime.BuildConfig
import com.osfans.trime.data.base.DataManager
import com.osfans.trime.data.opencc.OpenCCDictManager
import com.osfans.trime.util.appContext
import com.osfans.trime.util.isStorageAvailable
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import timber.log.Timber
import java.io.File

/**
 * Rime JNI and instance methods
 *
 * @see [librime](https://github.com/rime/librime)
 */
class Rime :
    RimeApi,
    RimeLifecycleOwner {
    private val lifecycleImpl = RimeLifecycleImpl()
    override val lifecycle get() = lifecycleImpl

    override val messageFlow = messageFlow_.asSharedFlow()

    override val stateFlow get() = lifecycle.currentStateFlow

    override val isReady: Boolean
        get() = lifecycle.currentStateFlow.value == RimeLifecycle.State.READY

    override var schemaCached = RimeSchema(".default")
        private set

    override var statusCached = RimeProto.Status()
        private set

    override var compositionCached = RimeProto.Context.Composition()
        private set

    override var menuCached = RimeProto.Context.Menu()
        private set

    override var rawInputCached = ""
        private set

    private val dispatcher =
        RimeDispatcher(
            object : RimeDispatcher.RimeController {
                override fun nativeStartup() {
                    startRime(false)
                    lifecycleImpl.emitState(RimeLifecycle.State.READY)
                }

                override fun nativeFinalize() {
                    exitRime()
                }
            },
        )

    init {
        if (lifecycle.currentStateFlow.value != RimeLifecycle.State.STOPPED) {
            throw IllegalStateException("Rime has already been created!")
        }
    }

    private suspend inline fun <T> withRimeContext(crossinline block: suspend () -> T): T = withContext(dispatcher) {
        block()
    }

    override suspend fun isEmpty(): Boolean = withRimeContext {
        getCurrentRimeSchema() == ".default" // 無方案
    }

    override suspend fun deploy() = withRimeContext {
        exitRime()
        startRime(true)
        joinRimeMaintenance()
    }

    override suspend fun syncUserData(): Boolean = withRimeContext {
        syncRimeUserData()
    }

    override suspend fun setLearning(enabled: Boolean) = withRimeContext { setRimeLearning(enabled) }

    override suspend fun noteTap(letter: Int, costs: FloatArray) = withRimeContext { noteRimeTap(letter, costs) }

    override suspend fun learnChoice(raw: String, text: String) = withRimeContext {
        learnRimeChoice(raw.toByteArray(), text.toByteArray())
        keepLessons()
    }

    override suspend fun settleLessons(): Unit = withRimeContext { settleRimeLessons(true) }

    override suspend fun memories(): List<TypingMemory> = withRimeContext {
        getRimeMemories().toString(Charsets.UTF_8).lineSequence().map { it.split('\t') }.filter { it.size == 3 }
            .map { (typed, text, count) -> TypingMemory(typed, text, count.toIntOrNull() ?: 1) }.toList()
    }

    override suspend fun forgetMemory(memory: TypingMemory): Boolean = withRimeContext {
        forgetRimeMemory(memory.typed.toByteArray(), memory.text.toByteArray())
    }

    override suspend fun clearMemories(): Boolean = withRimeContext { clearRimeMemories() }

    override suspend fun exportUserData(): Map<String, String> = withRimeContext {
        joinRimeMaintenance() // it also works on the user dictionaries, and no session exists until it is done
        val files = linkedMapOf("personal.tsv" to dumpRimePersonal().toString(Charsets.UTF_8))
        val schema = getCurrentRimeSchema()
        for (path in backupRimeUserDicts()) File(path).takeIf { it.isFile }?.let { files[it.name] = it.readText() }
        reopen(schema)
        files
    }

    override suspend fun importUserData(files: Map<String, String>): Int = withRimeContext {
        joinRimeMaintenance()
        var words = 0
        val schema = getCurrentRimeSchema()
        files["personal.tsv"]?.let { mergeRimePersonal(it.toByteArray()) }
        val folder = File(appContext.cacheDir, "restore").apply { mkdirs() }
        try {
            for ((name, text) in files) {
                if (!name.endsWith(".userdb.txt")) continue
                val file = File(folder, File(name).name).apply { writeText(text) }
                check(restoreRimeUserDict(file.path)) { "词库合并失败" }
                words += text.lineSequence().count { it.isNotBlank() && !it.startsWith("#") }
            }
        } finally {
            folder.deleteRecursively()
            reopen(schema)
        }
        words
    }

    /** Copying a user dictionary closes the session; the next one keeps the schema the user was typing with. */
    private fun reopen(schema: String) {
        if (schema.isNotBlank() && schema != ".default" && getCurrentRimeSchema() != schema) selectRimeSchema(schema)
        emitResponse()
    }

    private var lessons: Job? = null

    /** A lesson waits a few seconds: deleting the text right away takes it back. */
    private fun keepLessons() {
        if (lessons?.isActive == true || !hasRimeLessons()) return
        lessons = lifecycleImpl.lifecycleScope.launch {
            var more = true
            while (more) {
                delay(LESSON_CHECK_MS)
                more = try {
                    withRimeContext { settleRimeLessons(false) }
                } catch (_: IllegalStateException) {
                    false // Rime stopped; it kept everything on its way out
                }
            }
        }
    }

    override suspend fun processKey(
        value: Int,
        modifiers: UInt,
        isVirtual: Boolean,
    ): Boolean = withRimeContext {
        processKeyInner(value, modifiers.toInt(), isVirtual)
    }

    override suspend fun processKey(
        value: KeyValue,
        modifiers: KeyModifiers,
        isVirtual: Boolean,
    ): Boolean = withRimeContext {
        processKeyInner(value.value, modifiers.toInt(), isVirtual)
    }

    override suspend fun simulateKeySequence(sequence: String): Boolean = withRimeContext {
        Timber.d("simulateKeySequence: $sequence")
        if (simulateRimeKeySequence(sequence)) {
            val commit = getRimeCommit()
            val input = getRimeRawInput()
            if (!commit.text.isNullOrEmpty() || input.isNotEmpty()) {
                emitResponse { commit }
                true
            } else {
                emitResponse { RimeProto.Commit(sequence) }
                false
            }
        } else {
            false
        }.also { Timber.d("simulateKeySequence ${if (it) "success" else "failed"}") }
    }

    // Called only for non-sensitive text editors. Keep letters and digits in one composition.
    override suspend fun processMixedKey(value: Int): Boolean = withRimeContext {
        val raw = getRimeRawInput()
        val english = getRimeStatus().isAsciiMode
        val mixed = raw.any { it in '0'..'9' } || (english && raw.isNotEmpty())
        val digit = value in 48..57
        if (!mixed && !digit && !(english && value in 33..126)) return@withRimeContext false
        if (value == 0xff0d && raw.isNotEmpty()) {
            clearRimeComposition(); emitResponse { RimeProto.Commit(raw) }; return@withRimeContext true
        }
        val caret = getRimeCaretPos().coerceIn(0, raw.length)
        var next = raw
        var pos = caret
        when {
            value == 0xff08 && raw.isNotEmpty() -> if (caret > 0) { next = raw.removeRange(caret-1,caret); pos-- }
            value == 0xffff && raw.isNotEmpty() -> if (caret < raw.length) next = raw.removeRange(caret,caret+1)
            value in 32..126 -> { if (raw.length >= 300) return@withRimeContext true; next=raw.substring(0,caret)+value.toChar()+raw.substring(caret);pos++ }
            else -> return@withRimeContext false
        }
        if (next.isEmpty()) clearRimeComposition() else { if (!setRimeRawInput(next)) return@withRimeContext false;setRimeCaretPos(pos) }
        emitResponse(); true
    }

    override suspend fun selectCandidate(idx: Int): Boolean = withRimeContext {
        selectRimeCandidate(idx).also { if (it) emitResponse() }
    }

    override suspend fun forgetCandidate(idx: Int): Boolean = withRimeContext {
        forgetRimeCandidate(idx).also { if (it) emitResponse() }
    }

    override suspend fun selectPagedCandidate(idx: Int): Boolean = withRimeContext {
        selectRimeCandidateOnCurrentPage(idx).also { if (it) emitResponse() }
    }

    override suspend fun deletedPagedCandidate(idx: Int): Boolean = withRimeContext {
        deleteRimeCandidateOnCurrentPage(idx).also { if (it) emitResponse() }
    }

    override suspend fun changeCandidatePage(backward: Boolean): Boolean = withRimeContext {
        changeRimeCandidatePage(backward).also { if (it) emitResponse() }
    }

    override suspend fun moveCursorPos(position: Int) = withRimeContext {
        setRimeCaretPos(position)
        emitResponse()
    }

    override suspend fun availableSchemata(): Array<SchemaItem> = withRimeContext { getAvailableRimeSchemaList() }

    override suspend fun enabledSchemata(): Array<SchemaItem> = withRimeContext { getSelectedRimeSchemaList() }

    override suspend fun setEnabledSchemata(schemaIds: Array<String>) = withRimeContext { selectRimeSchemas(schemaIds) }

    override suspend fun selectedSchemata(): Array<SchemaItem> = withRimeContext { getRimeSchemaList() }

    override suspend fun selectedSchemaId(): String = withRimeContext { getCurrentRimeSchema() }

    override suspend fun selectSchema(schemaId: String) = withRimeContext { selectRimeSchema(schemaId) }

    override suspend fun currentSchema(): RimeSchema = withRimeContext {
        RimeSchema(getCurrentRimeSchema())
    }

    override suspend fun commitComposition(): Boolean = withRimeContext { commitRimeComposition().also { if (it) emitResponse() } }

    override suspend fun clearComposition() = withRimeContext {
        clearRimeComposition()
        emitResponse()
    }

    override suspend fun setRuntimeOption(
        option: String,
        value: Boolean,
    ): Unit = withRimeContext {
        setRimeOption(option, value)
    }

    // The keyboard reads options synchronously while drawing. When Rime is not running (no
    // storage access yet, or stopped for a redeploy) the dispatcher refuses work; answer "off"
    // instead of crashing the input method.
    override suspend fun getRuntimeOption(option: String): Boolean = try {
        withRimeContext { getRimeOption(option) }
    } catch (e: IllegalStateException) {
        Timber.w("Rime option '$option' read while Rime is not running: ${e.message}")
        false
    }

    override suspend fun getCandidates(
        startIndex: Int,
        limit: Int,
    ): Array<CandidateItem> = withRimeContext {
        getRimeCandidates(startIndex, limit)
    }

    private fun startRime(fullCheck: Boolean) {
        DataManager.sync()
        val sharedDataDir = DataManager.sharedDataDir.absolutePath
        val userDataDir = DataManager.userDataDir.absolutePath
        Timber.d(
            """
            Starting rime with:
            sharedDataDir: $sharedDataDir
            userDataDir: $userDataDir
            fullCheck: $fullCheck
            """.trimIndent(),
        )
        startupRime(sharedDataDir, userDataDir, BuildConfig.BUILD_VERSION_NAME, fullCheck)
    }

    private fun processKeyInner(value: Int, modifiers: Int, isVirtual: Boolean): Boolean {
        // Return commits only the letters up to the caret; the ones after it would be lost.
        if (value == 0xff0d && modifiers == 0) {
            val end = getRimeRawInput().length
            if (getRimeCaretPos() < end) setRimeCaretPos(end)
        }
        val handled = processRimeKey(value, modifiers)
        emitResponse()
        if (!handled) {
            handleRimeMessage(
                9, // RimeMessage.MessageType.Key,
                arrayOf(value, modifiers, isVirtual),
            )
        }
        return handled
    }

    private fun emitResponse(
        commit: (() -> RimeProto.Commit) = { getRimeCommit() },
    ) {
        val committed = commit.invoke()
        handleRimeMessage(4, arrayOf(committed))
        if (!committed.text.isNullOrEmpty()) keepLessons()
        val context = getRimeContext()
        handleRimeMessage(5, arrayOf(context.composition))
        handleRimeMessage(6, arrayOf(context.menu))
        handleRimeMessage(7, arrayOf(getRimeStatus()))
        val candidates = getRimeCandidates(0, 16)
        val knownTotal = if (candidates.size < 16) candidates.size else -1
        handleRimeMessage(
            8,
            arrayOf(knownTotal, candidates),
        )
    }

    private fun handleRimeMessage(it: RimeMessage<*>) {
        when (it) {
            is RimeMessage.SchemaMessage -> {
                statusCached = getRimeStatus()
                schemaCached = RimeSchema(it.data.id)
            }
            is RimeMessage.OptionMessage -> {
                // Option change won't trigger response update
                statusCached = getRimeStatus()
                updateSchemaCached(statusCached)
            }
            is RimeMessage.DeployMessage -> {
                if (it.data == RimeMessage.DeployMessage.State.Start) {
                    OpenCCDictManager.buildOpenCCDict()
                }
            }
            is RimeMessage.CompositionMessage -> {
                compositionCached = it.data
                rawInputCached = getRimeRawInput()
            }
            is RimeMessage.CandidateMenuMessage -> menuCached = it.data
            is RimeMessage.StatusMessage -> {
                statusCached = it.data
                updateSchemaCached(it.data)
            }
            else -> {}
        }
    }

    private fun updateSchemaCached(status: RimeProto.Status) {
        val (schemaId, schemaName) = status
        // Engine response update won't send SchemaMessage, but usually update RimeStatus
        if (schemaId != schemaCached.schemaId) {
            schemaCached = RimeSchema(schemaId)
            // notify downstream consumers that schema has changed
            messageFlow_.tryEmit(
                RimeMessage.SchemaMessage(
                    SchemaItem(schemaId, schemaName),
                ),
            )
        }
    }

    fun startup() {
        if (lifecycle.currentStateFlow.value != RimeLifecycle.State.STOPPED) {
            Timber.w("Skip starting rime: not at stopped state!")
            return
        }
        if (appContext.isStorageAvailable()) {
            registerRimeMessageHandler(::handleRimeMessage)
            lifecycleImpl.emitState(RimeLifecycle.State.STARTING)
            dispatcher.start()
        }
    }

    fun finalize() {
        if (lifecycle.currentStateFlow.value != RimeLifecycle.State.READY) {
            Timber.w("Skip stopping rime: not at ready state!")
            return
        }
        lifecycleImpl.emitState(RimeLifecycle.State.STOPPING)
        Timber.i("Rime finalize()")
        dispatcher.stop().let {
            if (it.isNotEmpty()) {
                Timber.w("${it.size} job(s) didn't get a chance to run!")
            }
        }
        lifecycleImpl.emitState(RimeLifecycle.State.STOPPED)
        unregisterRimeMessageHandler(::handleRimeMessage)
    }

    companion object {
        private const val LESSON_CHECK_MS = 1000L

        private val messageFlow_ =
            MutableSharedFlow<RimeMessage<*>>(
                extraBufferCapacity = 15,
                onBufferOverflow = BufferOverflow.DROP_OLDEST,
            )

        private val rimeMessageHandlers = ArrayList<(RimeMessage<*>) -> Unit>()

        init {
            System.loadLibrary("rime_jni")
        }

        // init
        @JvmStatic
        external fun startupRime(
            sharedDir: String,
            userDir: String,
            versionName: String,
            fullCheck: Boolean,
        )

        @JvmStatic
        external fun exitRime()

        @JvmStatic
        external fun joinRimeMaintenance()

        @JvmStatic
        external fun deployRimeSchemaFile(schemaFile: String): Boolean

        @JvmStatic
        external fun deployRimeConfigFile(
            fileName: String,
            versionKey: String,
        ): Boolean

        @JvmStatic
        external fun syncRimeUserData(): Boolean

        // learning and backup (librime_jni/learning.h)
        @JvmStatic
        external fun setRimeLearning(enabled: Boolean)

        @JvmStatic
        external fun noteRimeTap(letter: Int, costs: FloatArray)

        @JvmStatic
        external fun learnRimeChoice(raw: ByteArray, text: ByteArray)

        @JvmStatic
        external fun settleRimeLessons(all: Boolean): Boolean

        @JvmStatic
        external fun hasRimeLessons(): Boolean

        @JvmStatic
        external fun getRimeMemories(): ByteArray

        @JvmStatic
        external fun forgetRimeMemory(typed: ByteArray, text: ByteArray): Boolean

        @JvmStatic
        external fun clearRimeMemories(): Boolean

        @JvmStatic
        external fun dumpRimePersonal(): ByteArray

        @JvmStatic
        external fun mergeRimePersonal(contents: ByteArray): Boolean

        @JvmStatic
        external fun backupRimeUserDicts(): Array<String>

        @JvmStatic
        external fun restoreRimeUserDict(file: String): Boolean

        // input
        @JvmStatic
        external fun processRimeKey(
            keycode: Int,
            mask: Int,
        ): Boolean

        @JvmStatic
        external fun commitRimeComposition(): Boolean

        @JvmStatic
        external fun clearRimeComposition()

        // output
        @JvmStatic
        external fun getRimeCommit(): RimeProto.Commit

        @JvmStatic
        external fun getRimeContext(): RimeProto.Context

        @JvmStatic
        external fun getRimeStatus(): RimeProto.Status

        // runtime options
        @JvmStatic
        external fun setRimeOption(
            option: String,
            value: Boolean,
        )

        @JvmStatic
        external fun getRimeOption(option: String): Boolean

        @JvmStatic
        external fun getRimeSchemaList(): Array<SchemaItem>

        @JvmStatic
        external fun getCurrentRimeSchema(): String

        @JvmStatic
        external fun selectRimeSchema(schemaId: String): Boolean

        // testing
        @JvmStatic
        external fun simulateRimeKeySequence(keySequence: String): Boolean

        @JvmStatic
        external fun getRimeRawInput(): String

        @JvmStatic
        external fun setRimeRawInput(input: String): Boolean

        @JvmStatic
        external fun getRimeCaretPos(): Int

        @JvmStatic
        external fun setRimeCaretPos(caretPos: Int)

        @JvmStatic
        external fun selectRimeCandidateOnCurrentPage(index: Int): Boolean

        @JvmStatic
        external fun deleteRimeCandidateOnCurrentPage(index: Int): Boolean

        @JvmStatic
        external fun selectRimeCandidate(index: Int): Boolean

        @JvmStatic
        external fun forgetRimeCandidate(index: Int): Boolean

        @JvmStatic
        external fun changeRimeCandidatePage(backward: Boolean): Boolean

        @JvmStatic
        external fun getAvailableRimeSchemaList(): Array<SchemaItem>

        @JvmStatic
        external fun getSelectedRimeSchemaList(): Array<SchemaItem>

        @JvmStatic
        external fun selectRimeSchemas(schemaIds: Array<String>): Boolean

        @JvmStatic
        external fun getRimeCandidates(
            startIndex: Int,
            limit: Int,
        ): Array<CandidateItem>

        @JvmStatic
        fun handleRimeMessage(
            type: Int,
            params: Array<Any>,
        ) {
            val message = RimeMessage.nativeCreate(type, params)
            Timber.d("Handling $message")
            rimeMessageHandlers.forEach { it.invoke(message) }
            messageFlow_.tryEmit(message)
        }

        private fun registerRimeMessageHandler(handler: (RimeMessage<*>) -> Unit) {
            if (rimeMessageHandlers.contains(handler)) return
            rimeMessageHandlers.add(handler)
        }

        private fun unregisterRimeMessageHandler(handler: (RimeMessage<*>) -> Unit) {
            rimeMessageHandlers.remove(handler)
        }
    }
}

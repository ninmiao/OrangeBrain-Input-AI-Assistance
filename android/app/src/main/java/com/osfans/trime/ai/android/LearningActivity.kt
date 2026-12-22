// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.app.Activity
import android.os.Bundle
import android.text.InputType
import android.text.format.DateFormat
import android.text.format.Formatter
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.lifecycle.lifecycleScope
import com.osfans.trime.core.TypingMemory
import com.osfans.trime.daemon.RimeDaemon
import com.osfans.trime.data.prefs.AppPrefs
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.util.Date

/** 自定义模型: whether the keyboard learns from corrections, what it learned, and copies of it in the user's own folder. */
class LearningActivity : AppCompatActivity() {
    private val prefs = AppPrefs.defaultInstance().learning
    private lateinit var store: BackupStore
    private lateinit var page: SettingsPage
    private lateinit var status: TextView
    private var memories: List<TypingMemory> = emptyList()
    private var busy = false

    private val openFile = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) work("正在读取备份…") {
            val bytes = withContext(Dispatchers.IO) {
                contentResolver.openInputStream(uri)!!.use { input ->
                    val output = ByteArrayOutputStream()
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        output.write(buffer, 0, count)
                        require(output.size() <= MAX_BYTES) { "文件太大" }
                    }
                    output.toByteArray()
                }
            }
            restore(bytes)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = BackupStore(this)
        render()
        lifecycleScope.launch { reload() }
    }

    private suspend fun reload() {
        memories = runCatching { withRime { memories() } }.getOrDefault(emptyList())
        render()
    }

    private suspend fun <T> withRime(block: suspend com.osfans.trime.core.RimeApi.() -> T): T {
        val session = RimeDaemon.createSession(SESSION)
        return try {
            session.runOnReady(block)
        } finally {
            RimeDaemon.destroySession(SESSION)
        }
    }

    private fun render() {
        val previous = if (::page.isInitialized) page else null
        val on = prefs.enabled.getValue()
        page = SettingsPage(this, "自定义模型")
        with(page) {
            section("记住您的输入习惯")
            toggle("自定义模型", on, ::turn)
            note("选了纠错候选或 AI 纠错结果后，记住这个词、您常按错的键，以及这串字母对应的文字。下次打出同样的错，不用等 AI。全部保存在本机，不上传，也不发给 AI；密码框和无痕输入框不学习。上屏后马上删掉，就不会记住。")
            if (!on) note("关闭时不记您的选择和错按，不使用已经记住的内容，也不自动备份。已有的内容和备份文件都保留。要从备份恢复，请先打开。常用词仍会排到前面，那是词库自带的功能，不受这个开关影响。")

            section("学到的内容")
            action(if (memories.isEmpty()) "记住的输入：暂无" else "记住的输入：${memories.size} 条") { if (memories.isNotEmpty()) showMemories() }
            action("清空学到的错按和输入") { confirmClear() }
            note("清空不影响词库里已经学会的词。")
            if (!on) {
                status = note("")
                return@with
            }

            section("备份")
            status = note(statusText())
            action("立即备份") { backUp() }
            action("从备份恢复") { chooseBackup() }
            toggle("每周自动备份一次", prefs.weeklyBackup.getValue()) { prefs.weeklyBackup.setValue(it) }
            note("备份包含自学习词库和学到的习惯，不含 AI 密钥。文件存放在 ${store.folder.path}，保留最近 5 份，卸载应用后仍在。恢复是合并，不会覆盖现有的词。")

            section("备份密码")
            toggle("加密备份", store.encrypts) { on -> changeEncryption(on) }
            action(if (store.hasPassword()) "更改备份密码" else "设置备份密码") { askNewPassword(this@LearningActivity, store) { render(); report("备份密码已保存") } }
            note("换手机或在电脑上恢复时需要这个密码。忘记后无法找回，加密的备份也无法打开。更改密码只影响以后的备份。")
        }
        page.show(previous)
    }

    private fun statusText(): String {
        val last = prefs.lastBackup.getValue()
        val time = if (last == 0L) "还没有备份过" else "上次备份：${DateFormat.getMediumDateFormat(this).format(Date(last))} ${DateFormat.getTimeFormat(this).format(Date(last))}"
        return if (store.ready) time else "$time。请先设置备份密码。"
    }

    private fun report(message: String) {
        status.text = message
        status.announceForAccessibility(message)
    }

    private fun work(message: String, block: suspend () -> Unit) {
        if (busy) return
        busy = true
        report(message)
        lifecycleScope.launch {
            try {
                block()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                report(e.message?.takeIf { it.any { ch -> ch in '\u4e00'..'\u9fff' } } ?: "操作没有完成，请重试")
            } finally {
                busy = false
            }
        }
    }

    /** The first time, how backups are protected is chosen before anything is learned. */
    private fun turn(on: Boolean) {
        fun done() {
            store.turnModel(on)
            render()
        }
        if (!on || store.ready) done() else askNewPassword(this, store, plain = ::done, onCancel = { render() }, done = ::done)
    }

    private fun changeEncryption(on: Boolean) {
        if (!on) {
            AlertDialog.Builder(this).setTitle("不加密备份？")
                .setMessage("备份里有您常打的词，可能包括人名和地址。任何拿到文件的人都能看到内容。")
                .setPositiveButton("不加密") { _, _ -> store.setPlain(); render() }
                .setNegativeButton("取消") { _, _ -> render() }
                .setOnCancelListener { render() }.show()
        } else if (store.hasPassword()) {
            prefs.encryptBackup.setValue(true)
            render()
        } else {
            askNewPassword(this, store, onCancel = { render() }) { render(); report("备份密码已保存") }
        }
    }

    private fun backUp() {
        if (!store.ready) {
            askNewPassword(this, store) { render(); backUp() }
            return
        }
        work("正在备份…") {
            val file = store.create()
            report("已备份：${file.name}（${Formatter.formatShortFileSize(this, file.length())}）")
        }
    }

    private fun chooseBackup() {
        val files = store.list()
        val names = files.map { "${it.name}\n${Formatter.formatShortFileSize(this, it.length())}" } + "选择其他文件…"
        AlertDialog.Builder(this).setTitle("从备份恢复").setItems(names.toTypedArray()) { _, index ->
            val file = files.getOrNull(index)
            if (file == null) openFile.launch(arrayOf("*/*"))
            else work("正在读取备份…") { restore(withContext(Dispatchers.IO) { file.readBytes() }) }
        }.setNegativeButton("取消", null).show()
    }

    /** Tries the saved password first, so restoring on the same phone asks nothing. */
    private suspend fun restore(bytes: ByteArray) {
        val encrypted = BackupFile.isEncrypted(bytes)
        val saved = if (encrypted) withContext(Dispatchers.IO) { store.password() } else null
        val contents = if (encrypted && saved == null) null else withContext(Dispatchers.Default) {
            try {
                BackupFile.read(bytes, saved)
            } catch (e: BackupFile.Unreadable) {
                if (encrypted) null else throw e
            }
        }
        if (contents != null) apply(contents) else askPassword(bytes)
    }

    private fun askPassword(bytes: ByteArray) {
        val input = passwordField(this, "备份密码")
        report("这份备份需要密码")
        AlertDialog.Builder(this).setTitle("输入这份备份的密码").setView(padded(this, input))
            .setPositiveButton("恢复") { _, _ ->
                busy = false
                work("正在解密…") { apply(withContext(Dispatchers.Default) { BackupFile.read(bytes, input.text.toString()) }) }
            }.setNegativeButton("取消", null).show()
    }

    private suspend fun apply(contents: BackupFile.Contents) {
        report("正在合并…")
        val result = store.restore(contents)
        reload()
        report("已合并 ${result.words} 个词、${result.memories} 条输入")
    }

    private fun showMemories() {
        val shown = memories.take(500)
        AlertDialog.Builder(this).setTitle("记住的输入（点一条可删除）")
            .setItems(shown.map { "${it.typed} → ${it.text}（${it.count} 次）" }.toTypedArray()) { _, index ->
                val entry = shown[index]
                AlertDialog.Builder(this).setMessage("不再记住「${entry.typed} → ${entry.text}」？")
                    .setPositiveButton("删除") { _, _ ->
                        lifecycleScope.launch { withRime { forgetMemory(entry) }; reload() }
                    }.setNegativeButton("取消", null).show()
            }.setPositiveButton("关闭", null).show()
    }

    private fun confirmClear() {
        AlertDialog.Builder(this).setTitle("清空学到的内容？").setMessage("会删除常按错的键和记住的输入。词库里已经学会的词不受影响。")
            .setPositiveButton("清空") { _, _ ->
                lifecycleScope.launch { withRime { clearMemories() }; reload(); report("已清空") }
            }.setNegativeButton("取消", null).show()
    }

    companion object {
        private const val SESSION = "learning-settings"
        private const val MAX_BYTES = 64 * 1024 * 1024
        const val MIN_PASSWORD = 6

        private fun passwordField(activity: Activity, caption: String) = EditText(activity).apply {
            hint = caption
            contentDescription = caption
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            isSaveEnabled = false
        }

        private fun padded(activity: Activity, vararg views: EditText) = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            val side = (20 * resources.displayMetrics.density).toInt()
            setPadding(side, side / 2, side, 0)
            views.forEach { addView(it) }
        }

        /** Asked when 自定义模型 is turned on, and from its settings page. */
        fun askNewPassword(activity: Activity, store: BackupStore, plain: (() -> Unit)? = null, onCancel: () -> Unit = {}, done: () -> Unit) {
            val first = passwordField(activity, "密码（至少 $MIN_PASSWORD 位）")
            val second = passwordField(activity, "再输入一次")
            val builder = AlertDialog.Builder(activity, androidx.appcompat.R.style.Theme_AppCompat_DayNight_Dialog_Alert)
                .setTitle("设置备份密码")
                .setMessage("用来加密自学习词库的备份。请记好，忘记后无法找回。" + if (plain != null) "\n\n不加密时，拿到备份文件的人都能看到您常打的词。" else "")
                .setView(padded(activity, first, second))
                .setPositiveButton("保存", null)
                .setNegativeButton("取消") { _, _ -> onCancel() }
                .setOnCancelListener { onCancel() }
            if (plain != null) builder.setNeutralButton("不加密备份") { _, _ -> store.setPlain(); plain() }
            val dialog = builder.create()
            dialog.setOnShowListener {
                dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
                    val value = first.text.toString()
                    when {
                        value.length < MIN_PASSWORD -> first.error = "至少 $MIN_PASSWORD 位"
                        value != second.text.toString() -> second.error = "两次输入不一致"
                        else -> {
                            try {
                                store.setPassword(value)
                                dialog.dismiss()
                                done()
                            } catch (_: Exception) {
                                first.error = "无法保存密码，请重试"
                            }
                        }
                    }
                }
            }
            dialog.show()
        }
    }
}

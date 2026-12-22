// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.content.Context
import com.osfans.trime.daemon.RimeDaemon
import com.osfans.trime.data.base.DataManager
import com.osfans.trime.data.prefs.AppPrefs
import com.osfans.trime.util.isStorageAvailable
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import timber.log.Timber
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Backups of the user dictionaries and of what the keyboard learned, in the user's own folder. */
class BackupStore(private val context: Context) {
    private val prefs = AppPrefs.defaultInstance().learning
    private val vault = CredentialStore(context.applicationContext, "orangecell-backup-v1", "backup-password.bin")

    val folder get() = File(DataManager.userDataDir, "backup")

    /** Backups are encrypted unless the user turned that off, and need a password first. */
    val encrypts get() = prefs.encryptBackup.getValue()
    fun password(): String? = vault.open(LABEL)
    fun hasPassword() = vault.hasCredential()
    val ready get() = !encrypts || hasPassword()

    fun setPassword(value: String) {
        vault.seal(LABEL, value)
        prefs.encryptBackup.setValue(true)
    }

    fun setPlain() = prefs.encryptBackup.setValue(false)

    /** The answer to the introduction page, or the switch in the settings. On only once [ready]. */
    fun turnModel(on: Boolean) {
        prefs.enabled.setValue(on && ready)
        prefs.asked.setValue(true)
    }

    /**
     * Up to 1.12.16 learning was on without asking. Whoever chose a password, or backups without one, keeps it as it
     * was. For everyone else it is off until they answer the introduction page.
     */
    fun adoptOldSettings() {
        if (prefs.asked.getValue()) return
        val stored = prefs.enabled.run { sharedPreferences.contains(key) }
        if (ready) turnModel(!stored || prefs.enabled.getValue()) else if (stored) prefs.enabled.setValue(false)
    }

    fun list(): List<File> = folder.listFiles { file -> file.isFile && file.extension == BackupFile.EXTENSION }
        .orEmpty().sortedByDescending { it.lastModified() }

    suspend fun create(): File = work.withLock {
        withContext(Dispatchers.IO) {
            val password = if (encrypts) checkNotNull(password()) { "请先设置备份密码" } else null
            val files = withRime { exportUserData() }.filterKeys(BackupFile::allowed)
            val now = System.currentTimeMillis()
            val contents = BackupFile.Contents("android", AppUpdater.currentVersion(context), now / 1000, files)
            val bytes = BackupFile.write(contents, password)
            check(folder.isDirectory || folder.mkdirs()) { "无法创建备份文件夹" }
            val name = "OrangeCell-android-${SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US).format(Date(now))}"
            val part = File(folder, "$name.part")
            val file = File(folder, "$name.${BackupFile.EXTENSION}")
            try {
                part.writeBytes(bytes)
                check(part.renameTo(file)) { "无法写入备份文件" }
            } finally {
                part.delete()
            }
            prefs.lastBackup.setValue(now)
            // Only this device's own files are thinned out; a backup copied here from elsewhere stays.
            list().filter { it.name.startsWith("OrangeCell-android-") }.drop(KEPT).forEach { it.delete() }
            file
        }
    }

    data class Restored(val words: Int, val memories: Int)

    /** Adds the backup to what is here. Reading the same file twice changes nothing. */
    suspend fun restore(contents: BackupFile.Contents): Restored = work.withLock {
        withContext(Dispatchers.IO) {
            require(contents.files.isNotEmpty()) { "备份里没有词库" }
            val words = withRime { importUserData(contents.files) }
            val memories = contents.files[BackupFile.PERSONAL].orEmpty().lineSequence().count { it.startsWith("text\t") }
            Restored(words, memories)
        }
    }

    /** Once a week, when the keyboard goes away, while 自定义模型 is on. */
    suspend fun createIfDue() {
        val last = prefs.lastBackup.getValue()
        if (!prefs.enabled.getValue() || !prefs.weeklyBackup.getValue() || !ready || !context.isStorageAvailable()) return
        if (System.currentTimeMillis() - last < WEEK_MS) return
        runCatching { create() }.onFailure { Timber.w("Weekly backup failed: ${it.javaClass.simpleName}") }
    }

    private suspend fun <T> withRime(block: suspend com.osfans.trime.core.RimeApi.() -> T): T {
        val name = "backup"
        val session = RimeDaemon.createSession(name)
        return try {
            session.runOnReady(block)
        } finally {
            RimeDaemon.destroySession(name)
        }
    }

    private companion object {
        const val LABEL = "orangecell-backup-password"
        const val KEPT = 5
        const val WEEK_MS = 7 * 24 * 3600 * 1000L
        val work = Mutex()
    }
}

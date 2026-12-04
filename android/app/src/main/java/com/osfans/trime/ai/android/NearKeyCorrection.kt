// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import com.osfans.trime.daemon.RimeDaemon
import com.osfans.trime.data.base.DataManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * The 「邻键纠错」 setting: librime's near-key corrector (`translator/enable_correction`), which also
 * matches a letter typed on its left or right neighbour in the same row. The shipped schemas turn it on;
 * turning it off writes `orangecell_options.yaml` (patched into every OrangeCell schema) and redeploys.
 */
object NearKeyCorrection {
    const val FILE = "orangecell_options.yaml"
    private const val OFF = "patch:\n  translator/enable_correction: false\n"

    /** Writes or removes the patch file. Returns true when it changed (a deploy is needed). */
    fun write(directory: File, enabled: Boolean): Boolean {
        val file = File(directory, FILE)
        val current = if (file.isFile) file.readText() else null
        val wanted = if (enabled) null else OFF
        if (current == wanted) return false
        if (wanted == null) file.delete() else file.writeText(wanted)
        return true
    }

    suspend fun apply(enabled: Boolean) = withContext(Dispatchers.IO) {
        if (!write(DataManager.userDataDir, enabled)) return@withContext
        val name = "near-key-correction"
        val session = RimeDaemon.createSession(name)
        try {
            session.runOnReady { deploy() }
        } finally {
            RimeDaemon.destroySession(name)
        }
    }
}

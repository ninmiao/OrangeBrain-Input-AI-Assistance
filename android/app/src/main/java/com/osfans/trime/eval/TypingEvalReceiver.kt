// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.eval

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import com.osfans.trime.ai.android.NearKeyCorrection
import com.osfans.trime.daemon.RimeDaemon
import com.osfans.trime.data.prefs.AppPrefs
import com.osfans.trime.ime.keyboard.KeyboardView
import com.osfans.trime.ime.keyboard.LetterTap
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * The typing error-rate harness (tests/typing-eval/run_android.py) talks to the keyboard through this receiver.
 * It is guarded by android.permission.DUMP, which adb shell holds and ordinary apps cannot get, so only a
 * connected computer can use it. It reads test inputs from and writes results to the app's own external
 * files folder (Android/data/<package>/files/eval); it never looks at what the person types.
 *
 *   --es action run      [--es cases cases.jsonl] [--es out results.jsonl] [--ei topk 5] [--es correction on|off]
 *        Feeds each case's keys to Rime in a separate session and records the top candidates (decoder level).
 *        Nothing is learned and nothing learned is used. A case may hold "taps" (x, y per letter) after a first line
 *        {"centers": [x, y for a..z]}: then the keys carry their coordinates, as on the keyboard.
 *   --es action geometry [--es out geometry.json]
 *        The visible letter panel's key rectangles in screen pixels (for real taps, touch level).
 *   --es action read     [--es out read.json] [--ei topk 5] [--ez clear true]
 *        What the keyboard holds now: Rime's raw input (the letters the taps produced) and the candidates.
 *
 * Every action writes "<out>.done" ("ok" or "error: …") last, so the host can poll for it.
 */
class TypingEvalReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val dir = context.getExternalFilesDir("eval")?.apply { mkdirs() } ?: return
        val action = intent.getStringExtra("action") ?: "run"
        val out = intent.getStringExtra("out") ?: when (action) {
            "geometry" -> "geometry.json"
            "read" -> "read.json"
            else -> "results.jsonl"
        }
        val done = File(dir, "$out.done").apply { delete() }
        // The work outlives onReceive: the input method service keeps the process alive meanwhile.
        scope.launch {
            val result = runCatching {
                when (action) {
                    "run" -> run(dir, intent, out)
                    "geometry" -> geometry(dir, out)
                    "read" -> read(dir, intent, out)
                    else -> error("unknown action $action")
                }
            }
            done.writeText(result.exceptionOrNull()?.let { "error: ${it.javaClass.simpleName}: ${it.message}" } ?: "ok")
        }
    }

    private suspend fun run(dir: File, intent: Intent, out: String) {
        val topK = intent.getIntExtra("topk", 5)
        intent.getStringExtra("correction")?.let { mode ->
            require(mode == "on" || mode == "off") { "correction must be on or off" }
            AppPrefs.defaultInstance().keyboard.nearKeyCorrection.setValue(mode == "on")
            NearKeyCorrection.apply(mode == "on")
        }
        val lines = File(dir, intent.getStringExtra("cases") ?: "cases.jsonl").readLines()
            .filter { it.isNotBlank() }.map { JSONObject(it) }
        val centers = lines.firstOrNull()?.optJSONArray("centers")?.floats()
        val cases = lines.filter { it.has("id") }
        val tmp = File(dir, "$out.tmp")
        val session = RimeDaemon.createSession(SESSION)
        try {
            tmp.bufferedWriter().use { writer ->
                session.runOnReady {
                    if (selectedSchemaId().isBlank()) deploy()
                    val schema = selectedSchemaId()
                    check(schema.isNotBlank() && schema != ".default") { "Rime schema is not ready" }
                    val ascii = getRuntimeOption("ascii_mode")
                    setRuntimeOption("ascii_mode", false)
                    setLearning(false)
                    for (case in cases) {
                        clearComposition()
                        val keys = case.getString("input")
                        val start = SystemClock.elapsedRealtimeNanos()
                        val taps = case.optJSONArray("taps")?.floats()
                        for ((i, c) in keys.withIndex()) {
                            if (taps != null && centers != null) {
                                LetterTap.of(c, taps[2 * i], taps[2 * i + 1], centers)?.let { noteTap(it.letter, it.costs) }
                            }
                            processKey(c.code)
                        }
                        val candidates = getCandidates(0, topK).map { it.text }
                        val micros = (SystemClock.elapsedRealtimeNanos() - start) / 1000
                        writer.write(
                            JSONObject().put("id", case.getString("id")).put("input", keys).put("schema", schema)
                                .put("candidates", JSONArray(candidates)).put("us", micros).toString(),
                        )
                        writer.newLine()
                    }
                    clearComposition()
                    setLearning(AppPrefs.defaultInstance().learning.enabled.getValue())
                    setRuntimeOption("ascii_mode", ascii)
                }
            }
        } finally {
            RimeDaemon.destroySession(SESSION)
        }
        check(tmp.renameTo(File(dir, out).apply { delete() })) { "could not write $out" }
    }

    private fun JSONArray.floats() = FloatArray(length()) { getDouble(it).toFloat() }

    private suspend fun geometry(dir: File, out: String) {
        val keys = withContext(Dispatchers.Main) { KeyboardView.visible()?.keyRectsOnScreen() } ?: error("no keyboard on screen")
        val array = JSONArray()
        for (k in keys) {
            array.put(JSONObject().put("code", k.code).put("label", k.label).put("x", k.x).put("y", k.y).put("w", k.w).put("h", k.h))
        }
        File(dir, out).writeText(JSONObject().put("keys", array).toString())
    }

    private suspend fun read(dir: File, intent: Intent, out: String) {
        val topK = intent.getIntExtra("topk", 5)
        val clear = intent.getBooleanExtra("clear", true)
        val session = RimeDaemon.getFirstSessionOrNull() ?: error("no keyboard session")
        val (raw, candidates) = session.runOnReady {
            val raw = rawInputCached
            val candidates = getCandidates(0, topK).map { it.text }
            if (clear) clearComposition()
            raw to candidates
        }
        File(dir, out).writeText(JSONObject().put("raw", raw).put("candidates", JSONArray(candidates)).toString())
    }

    private companion object {
        const val SESSION = "typing-eval"
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    }
}

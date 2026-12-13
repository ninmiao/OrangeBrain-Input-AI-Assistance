// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import io.kotest.core.spec.style.FunSpec
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue

class AiModeTest : FunSpec({
    test("legacy settings never opt into forced requests") {
        val legacy = Json.decodeFromString<AiConfig>("""{"enabled":true,"assistantEnabled":true}""")
        assertFalse(legacy.forceAi)
        assertEquals(AiMode.ASSISTANT, legacy.aiMode)
        assertEquals(AiMode.CORRECTION, legacy.copy(assistantEnabled = false).aiMode)
        assertEquals(AiMode.NONE, legacy.copy(automatic = false).aiMode)
        assertEquals(AiMode.NONE, AiConfig().aiMode)
    }

    test("all transitions persist and preserve unrelated settings and consent") {
        val base = AiConfig(consent = false, debounceMs = 450, contextEnabled = false)
        for (from in AiMode.entries) for (to in AiMode.entries) {
            val updated = base.withAiMode(from).withAiMode(to)
            val saved = Json.decodeFromString<AiConfig>(Json.encodeToString(updated))
            assertEquals(to, saved.aiMode)
            assertEquals(to == AiMode.FORCE_ASSISTANT || to == AiMode.FORCE_CORRECTION, saved.forceAi)
            assertEquals(to == AiMode.ASSISTANT || to == AiMode.FORCE_ASSISTANT, saved.assistantEnabled)
            assertEquals(to != AiMode.NONE, saved.enabled)
            assertEquals(to != AiMode.NONE, saved.automatic)
            assertFalse(saved.consent)
            assertFalse(saved.contextEnabled)
            assertEquals(450L, saved.debounceMs)
        }
    }

    test("policy selection does not change the requested mode") {
        val forced = AiConfig(consent = true).withAiMode(AiMode.FORCE_ASSISTANT)
        val changed = AiPolicy("test", "Test", forced.endpoint, forced.model).applyTo(forced)
        assertTrue(changed.consent)
        assertEquals(AiMode.FORCE_ASSISTANT, changed.aiMode)
    }
})

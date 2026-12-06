// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.text.InputType
import android.view.inputmethod.EditorInfo
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import io.kotest.core.spec.style.FunSpec

class EditorPrivacyTest : FunSpec({
    test("ordinaryMultilineTextRemainsPublicWithUnrelatedFlags") {
        val privacy = EditorPrivacy(
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS,
            EditorInfo.IME_FLAG_FORCE_ASCII or EditorInfo.IME_FLAG_NO_EXTRACT_UI,
        )
        assertFalse(privacy.blocksEditorText)
        assertFalse(privacy.showsPrivacyKeyboard(forceDisabled = false))
        assertTrue(privacy.showsRawInput(forceDisabled = false))
    }

    test("theOverrideRestoresOptionalUiWhileKeepingEditorTextProtected") {
        val noLearning = EditorPrivacy(InputType.TYPE_CLASS_TEXT, EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING)
        assertTrue(noLearning.blocksEditorText)
        assertTrue(noLearning.showsPrivacyKeyboard(forceDisabled = false))
        assertFalse(noLearning.showsPrivacyKeyboard(forceDisabled = true))
        assertFalse(noLearning.showsRawInput(forceDisabled = false))
        assertTrue(noLearning.showsRawInput(forceDisabled = true))

        val ownEditor = EditorPrivacy(InputType.TYPE_CLASS_TEXT, 0, ownEditor = true)
        assertTrue(ownEditor.blocksEditorText)
        assertTrue(ownEditor.showsPrivacyKeyboard(forceDisabled = false))
        assertFalse(ownEditor.showsPrivacyKeyboard(forceDisabled = true))
        assertTrue(ownEditor.showsRawInput(forceDisabled = false))
    }

    test("passwordsAndNonTextKeepPrivacyUiWithTheOverride") {
        val types = listOf(
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD,
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD,
            InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD,
            InputType.TYPE_CLASS_PHONE,
            InputType.TYPE_CLASS_DATETIME,
            InputType.TYPE_NULL,
        )
        for (inputType in types) {
            val privacy = EditorPrivacy(inputType, 0)
            assertTrue(privacy.blocksEditorText)
            assertTrue(privacy.showsPrivacyKeyboard(forceDisabled = false))
            assertTrue(privacy.showsPrivacyKeyboard(forceDisabled = true))
            assertFalse(privacy.showsRawInput(forceDisabled = true))
        }
    }

    test("theOverrideDefaultsOffAndSurvivesConfigSerialization") {
        val json = Json { encodeDefaults = true; ignoreUnknownKeys = true }
        assertFalse(AiConfig().forceDisablePrivacyKeyboard)
        val previous = json.decodeFromString<AiConfig>("{}").copy(wordSegmentation = false)
        assertFalse(previous.forceDisablePrivacyKeyboard)
        val enabled = previous.copy(forceDisablePrivacyKeyboard = true)
        val reloaded = json.decodeFromString<AiConfig>(json.encodeToString(enabled))
        assertTrue(reloaded.forceDisablePrivacyKeyboard)
        assertFalse(reloaded.wordSegmentation)
        assertTrue(enabled.snapshotForTestPolicy().applyTo(reloaded).forceDisablePrivacyKeyboard)
    }

})

private fun AiConfig.snapshotForTestPolicy() = AiPolicy("other", "Other", endpoint, model)

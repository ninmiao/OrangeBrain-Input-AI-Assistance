// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import android.text.InputType
import android.view.inputmethod.EditorInfo

internal class EditorPrivacy(inputType: Int, imeOptions: Int, ownEditor: Boolean = false) {
    private val nonText = (inputType and InputType.TYPE_MASK_CLASS) != InputType.TYPE_CLASS_TEXT
    private val credential = when (inputType and InputType.TYPE_MASK_VARIATION) {
        InputType.TYPE_TEXT_VARIATION_PASSWORD,
        InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
        InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD -> true
        else -> false
    }
    private val noLearning = (imeOptions and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING) != 0
    private val requiredPrivacyUi = nonText || credential

    val blocksEditorText: Boolean = requiredPrivacyUi || noLearning || ownEditor

    fun showsPrivacyKeyboard(forceDisabled: Boolean): Boolean =
        requiredPrivacyUi || (blocksEditorText && !forceDisabled)

    // The raw-input hint is local presentation. Editor text access uses blocksEditorText.
    fun showsRawInput(forceDisabled: Boolean): Boolean =
        !requiredPrivacyUi && (!noLearning || forceDisabled)
}

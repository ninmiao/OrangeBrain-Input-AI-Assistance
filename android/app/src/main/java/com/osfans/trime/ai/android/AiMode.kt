// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

/** Both the settings page and the keyboard menu edit the same global mode. */
enum class AiMode(
    val title: String,
    val assistantEnabled: Boolean = false,
) {
    NONE("关闭"),
    CORRECTION("仅纠错"),
    ASSISTANT("纠错＋AI 助手", assistantEnabled = true),
}

val AiConfig.aiMode: AiMode
    get() = when {
        !automatic || (!enabled && !assistantEnabled) -> AiMode.NONE
        assistantEnabled -> AiMode.ASSISTANT
        else -> AiMode.CORRECTION
    }

/** Consent is separate. Selecting a mode never grants permission to send text. */
fun AiConfig.withAiMode(mode: AiMode) = copy(
    enabled = mode != AiMode.NONE,
    automatic = mode != AiMode.NONE,
    assistantEnabled = mode.assistantEnabled,
)

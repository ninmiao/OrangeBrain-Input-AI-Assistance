// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

/** Both the settings page and the keyboard menu edit the same global mode. */
enum class AiMode(
    val title: String,
    val assistantEnabled: Boolean = false,
    val forceAi: Boolean = false,
) {
    NONE("无"),
    CORRECTION("仅纠错"),
    ASSISTANT("AI 助手＋纠错", assistantEnabled = true),
    FORCE_CORRECTION("强制纠错", forceAi = true),
    FORCE_ASSISTANT("强制纠错＋AI 助手", assistantEnabled = true, forceAi = true),
}

val AiConfig.aiMode: AiMode
    get() = when {
        !automatic || (!enabled && !assistantEnabled) -> AiMode.NONE
        assistantEnabled -> if (forceAi) AiMode.FORCE_ASSISTANT else AiMode.ASSISTANT
        else -> if (forceAi) AiMode.FORCE_CORRECTION else AiMode.CORRECTION
    }

/** Consent is separate. Selecting a mode never grants permission to send text. */
fun AiConfig.withAiMode(mode: AiMode) = copy(
    enabled = mode != AiMode.NONE,
    automatic = mode != AiMode.NONE,
    assistantEnabled = mode.assistantEnabled,
    forceAi = mode.forceAi,
)

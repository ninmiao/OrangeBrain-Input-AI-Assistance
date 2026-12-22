// SPDX-FileCopyrightText: 2015 - 2024 Rime community
//
// SPDX-License-Identifier: GPL-3.0-or-later

package com.osfans.trime.ui.setup

import android.app.Activity
import android.content.Context
import com.osfans.trime.R
import com.osfans.trime.ai.android.BackupStore
import com.osfans.trime.ai.android.LearningActivity
import com.osfans.trime.util.InputMethodUtils
import com.osfans.trime.util.appContext
import com.osfans.trime.util.isStorageAvailable
import com.osfans.trime.util.requestExternalStoragePermission

enum class SetupPage {
    Permissions,
    Enable,
    Select,
    Backup,
    ;

    fun getStepText(context: Context) = context.getText(
        when (this) {
            Permissions -> R.string.setup__step_one
            Enable -> R.string.setup__step_two
            Select -> R.string.setup__step_three
            Backup -> R.string.setup__step_four
        },
    )

    fun getHintText(context: Context) = context.getText(
        when (this) {
            Permissions -> R.string.setup__request_permmision_hint
            Enable -> R.string.setup__enable_ime_hint
            Select -> R.string.setup__select_ime_hint
            Backup -> R.string.setup__backup_hint
        },
    )

    fun getButtonText(context: Context) = context.getText(
        when (this) {
            Permissions -> R.string.setup__request_permmision
            Enable -> R.string.setup__enable_ime
            Select -> R.string.setup__select_ime
            Backup -> R.string.setup__backup
        },
    )

    /** [done] runs when the step finishes without the window losing focus to a system screen. */
    fun getButtonAction(context: Context, done: () -> Unit) {
        when (this) {
            Permissions -> context.requestExternalStoragePermission()
            Enable -> InputMethodUtils.showImeEnablerActivity(context)
            Select -> InputMethodUtils.showImePicker()
            Backup -> LearningActivity.askNewPassword(context as Activity, BackupStore(context), plain = done, done = done)
        }
    }

    fun isDone() = when (this) {
        Permissions -> appContext.isStorageAvailable()
        Enable -> InputMethodUtils.checkIsTrimeEnabled()
        Select -> InputMethodUtils.checkIsTrimeSelected()
        Backup -> BackupStore(appContext).decided
    }

    companion object {
        fun SetupPage.isLastPage() = this == entries.last()

        fun Int.isLastPage() = this == entries.size - 1

        fun hasUndonePage() = entries.any { !it.isDone() }

        fun firstUndonePage() = entries.firstOrNull { !it.isDone() }
    }
}

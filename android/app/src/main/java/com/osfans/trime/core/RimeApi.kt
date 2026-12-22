// SPDX-FileCopyrightText: 2015 - 2024 Rime community
//
// SPDX-License-Identifier: GPL-3.0-or-later

package com.osfans.trime.core

import kotlinx.coroutines.flow.SharedFlow

/** Letters typed before, and the text chosen for them. */
data class TypingMemory(val typed: String, val text: String, val count: Int)

interface RimeApi {
    val messageFlow: SharedFlow<RimeMessage<*>>

    val stateFlow: SharedFlow<RimeLifecycle.State>

    val isReady: Boolean

    val schemaCached: RimeSchema

    val statusCached: RimeProto.Status

    val compositionCached: RimeProto.Context.Composition

    val menuCached: RimeProto.Context.Menu

    val rawInputCached: String

    suspend fun isEmpty(): Boolean

    suspend fun deploy()

    suspend fun syncUserData(): Boolean

    /** Whether choices are learned from, and what was learned is used, in the current editor. */
    suspend fun setLearning(enabled: Boolean)

    /** The position of the letter that [processKey] receives next, see [com.osfans.trime.ime.keyboard.LetterTap]. */
    suspend fun noteTap(letter: Int, costs: FloatArray)

    /** The user picked the AI correction [text] for the letters [raw]. */
    suspend fun learnChoice(raw: String, text: String)

    /** Keeps everything learned so far (the keyboard is going away). */
    suspend fun settleLessons()

    suspend fun memories(): List<TypingMemory>

    suspend fun forgetMemory(memory: TypingMemory): Boolean

    suspend fun clearMemories(): Boolean

    /** File name to text: a snapshot of every user dictionary and what was learned about typing. */
    suspend fun exportUserData(): Map<String, String>

    /** Merges files from [exportUserData]; returns how many dictionary words they hold. */
    suspend fun importUserData(files: Map<String, String>): Int

    suspend fun processKey(
        value: Int,
        modifiers: UInt = 0u,
        isVirtual: Boolean = true,
    ): Boolean

    suspend fun processKey(
        value: KeyValue,
        modifiers: KeyModifiers,
        isVirtual: Boolean = true,
    ): Boolean

    suspend fun simulateKeySequence(
        sequence: String,
    ): Boolean

    suspend fun processMixedKey(value: Int): Boolean

    suspend fun selectCandidate(idx: Int): Boolean

    suspend fun forgetCandidate(idx: Int): Boolean

    suspend fun selectPagedCandidate(idx: Int): Boolean

    suspend fun deletedPagedCandidate(idx: Int): Boolean

    suspend fun changeCandidatePage(backward: Boolean): Boolean

    suspend fun moveCursorPos(position: Int)

    suspend fun availableSchemata(): Array<SchemaItem>

    suspend fun enabledSchemata(): Array<SchemaItem>

    suspend fun setEnabledSchemata(schemaIds: Array<String>): Boolean

    suspend fun selectedSchemata(): Array<SchemaItem>

    suspend fun selectedSchemaId(): String

    suspend fun selectSchema(schemaId: String): Boolean

    suspend fun currentSchema(): RimeSchema

    suspend fun commitComposition(): Boolean

    suspend fun clearComposition()

    suspend fun setRuntimeOption(
        option: String,
        value: Boolean,
    )

    suspend fun getRuntimeOption(option: String): Boolean

    suspend fun getCandidates(
        startIndex: Int,
        limit: Int,
    ): Array<CandidateItem>
}

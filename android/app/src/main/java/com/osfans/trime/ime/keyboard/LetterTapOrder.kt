// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ime.keyboard

/** Orders confirmed letter taps by contact. A held touch may block only up to the first release deadline. */
internal class LetterTapOrder<T>(private val maximumWait: Long) {
    private data class Tap<T>(val id: Int, var value: T? = null, var completedAt: Long? = null)

    private val taps = mutableListOf<Tap<T>>()
    private val releasedFromOrdering = mutableSetOf<Int>()
    val deadline: Long?
        get() = taps.mapNotNull { it.completedAt }.minOrNull()?.plus(maximumWait)

    fun begin(id: Int) {
        taps.add(Tap(id))
    }

    fun finish(id: Int, value: T, now: Long): List<T> {
        if (releasedFromOrdering.remove(id)) return listOf(value)
        val tap = taps.firstOrNull { it.id == id && it.completedAt == null } ?: return emptyList()
        tap.value = value
        tap.completedAt = now
        return drain()
    }

    fun cancel(id: Int): List<T> {
        releasedFromOrdering.remove(id)
        taps.removeAll { it.id == id && it.completedAt == null }
        return drain()
    }

    fun expire(now: Long): List<T> {
        val result = mutableListOf<T>()
        while (true) {
            val pendingDeadline = deadline ?: break
            if (pendingDeadline > now) break
            val firstCompleted = taps.indexOfFirst { it.completedAt != null }
            releasedFromOrdering.addAll(taps.take(firstCompleted).map { it.id })
            taps.subList(0, firstCompleted).clear()
            result.addAll(drain())
        }
        return result
    }

    fun settle(): List<T> {
        val ready = taps.mapNotNull { it.value }
        taps.clear()
        releasedFromOrdering.clear()
        return ready
    }

    private fun drain(): List<T> {
        val ready = taps.takeWhile { it.completedAt != null }.mapNotNull { it.value }
        taps.subList(0, ready.size).clear()
        return ready
    }
}

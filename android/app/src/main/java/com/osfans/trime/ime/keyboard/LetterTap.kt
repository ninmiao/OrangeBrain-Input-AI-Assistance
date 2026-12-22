// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ime.keyboard

/**
 * Where a letter was tapped, as one cost per letter: 0 for the key that was hit, more the further away a key is.
 * The spelling correction uses it to tell a finger between two keys from one in the middle of a key.
 */
class LetterTap(val letter: Int, val costs: FloatArray) {
    companion object {
        private const val SCATTER = 0.30f // of a key pitch: how far fingers usually land from the middle
        private const val VERTICAL = 1.2f // they scatter this much more up and down
        const val FAR = 20f

        /** The tap being dispatched, for the key job posted in the same call (main thread only). */
        var current: LetterTap? = null

        /** [centers] holds x, y for a..z in pixels; a missing letter has NaN. */
        fun of(letter: Char, x: Float, y: Float, centers: FloatArray): LetterTap? {
            val hit = letter - 'a'
            if (hit !in 0..25 || centers.size != 52) return null
            val homeX = centers[2 * hit]
            val homeY = centers[2 * hit + 1]
            if (homeX.isNaN()) return null
            var pitch = Float.MAX_VALUE
            for (i in 0..25) if (i != hit && centers[2 * i + 1] == homeY) pitch = minOf(pitch, kotlin.math.abs(centers[2 * i] - homeX))
            if (pitch == Float.MAX_VALUE || pitch <= 0f) return null
            fun cost(i: Int): Float {
                val dx = (x - centers[2 * i]) / pitch
                val dy = (y - centers[2 * i + 1]) / pitch / VERTICAL
                return (dx * dx + dy * dy) / (2 * SCATTER * SCATTER)
            }
            val own = cost(hit)
            return LetterTap(letter.code, FloatArray(26) { i ->
                if (centers[2 * i].isNaN()) FAR else (cost(i) - own).coerceIn(0f, FAR)
            })
        }
    }
}

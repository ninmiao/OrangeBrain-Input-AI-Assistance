// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ime.keyboard

internal data class KeyboardAccent(val id: String, val label: String, val light: Int, val dark: Int) {
    companion object {
        private val tabby = KeyboardAccent("tabby", "橘猫", 0xffe58b42.toInt(), 0xfff5ac69.toInt())
        val colors: List<KeyboardAccent> by lazy {
            KeyboardAccent::class.java.getResourceAsStream("/ui/accents.csv")?.bufferedReader()?.useLines { lines ->
                lines.mapNotNull { row ->
                    val fields = row.split(',')
                    if (fields.size != 4) return@mapNotNull null
                    val light = fields[2].toIntOrNull(16) ?: return@mapNotNull null
                    val dark = fields[3].toIntOrNull(16) ?: return@mapNotNull null
                    KeyboardAccent(fields[0], fields[1], light or 0xff000000.toInt(), dark or 0xff000000.toInt())
                }.toList()
            }.orEmpty().ifEmpty { listOf(tabby) }
        }
        fun named(id: String) = colors.firstOrNull { it.id == id } ?: tabby
    }
}

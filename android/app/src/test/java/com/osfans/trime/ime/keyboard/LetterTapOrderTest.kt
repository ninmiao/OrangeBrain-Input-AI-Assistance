// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ime.keyboard

import io.kotest.core.spec.style.StringSpec
import io.kotest.matchers.shouldBe

class LetterTapOrderTest : StringSpec({
    "reverse release preserves contact order" {
        val order = LetterTapOrder<Char>(45)
        order.begin(7)
        order.begin(3)
        order.finish(3, 'i', 100) shouldBe emptyList<Char>()
        order.finish(7, 'n', 121) shouldBe listOf('n', 'i')
        order.deadline shouldBe null
    }

    "timeout and cancellation unblock exactly once" {
        val order = LetterTapOrder<Char>(45)
        order.begin(7)
        order.begin(3)
        order.finish(3, 'b', 100)
        order.expire(144) shouldBe emptyList<Char>()
        order.expire(145) shouldBe listOf('b')
        order.begin(1)
        order.finish(1, 'c', 146) shouldBe listOf('c')
        order.finish(7, 'a', 150) shouldBe listOf('a')
        order.finish(7, 'a', 151) shouldBe emptyList<Char>()

        order.begin(0)
        order.begin(2)
        order.finish(2, 'e', 160)
        order.cancel(0) shouldBe listOf('e')
    }

    "control barrier drops unfinished letters" {
        val order = LetterTapOrder<Char>(45)
        order.begin(0)
        order.begin(1)
        order.finish(1, 'b', 100)
        order.settle() shouldBe listOf('b')
        order.finish(0, 'a', 101) shouldBe emptyList<Char>()
        order.deadline shouldBe null
    }
})

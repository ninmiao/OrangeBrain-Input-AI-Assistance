// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import com.osfans.trime.ime.keyboard.LetterTap
import io.kotest.assertions.throwables.shouldThrow
import io.kotest.core.spec.style.FunSpec
import io.kotest.matchers.collections.shouldContainExactly
import io.kotest.matchers.shouldBe
import io.kotest.matchers.shouldNotBe
import java.io.File

class BackupFileTest : FunSpec({
    // Gradle runs unit tests in the module folder.
    val fixtures = generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "tests/backup") }.first { it.isDirectory }
    val password = "橘脑 Cafe\u0301 123"

    test("reads the files shared by every platform") {
        val plain = File(fixtures, "plain.ocbackup").readBytes()
        val encrypted = File(fixtures, "encrypted.ocbackup").readBytes()
        BackupFile.isEncrypted(plain) shouldBe false
        BackupFile.isEncrypted(encrypted) shouldBe true
        val contents = BackupFile.read(plain, null)
        BackupFile.read(encrypted, password) shouldBe contents
        contents.files.keys shouldContainExactly setOf("personal.tsv", "orangecell_wanxiang.userdb.txt")
        contents.files.getValue("personal.tsv").contains("zongguo\t中国\t2") shouldBe true
        contents.created shouldBe 1766000000
    }

    test("refuses a wrong password, a changed byte and other files") {
        val encrypted = File(fixtures, "encrypted.ocbackup").readBytes()
        shouldThrow<BackupFile.Unreadable> { BackupFile.read(encrypted, "wrong") }
        shouldThrow<BackupFile.Unreadable> { BackupFile.read(encrypted, null) }
        for (at in listOf(12, 30, 60, encrypted.size - 1)) {
            val changed = encrypted.copyOf().also { it[at] = (it[at].toInt() xor 1).toByte() }
            shouldThrow<BackupFile.Unreadable> { BackupFile.read(changed, password) }
        }
        shouldThrow<BackupFile.Unreadable> { BackupFile.isEncrypted("something else, long enough to have a header".toByteArray()) }
        shouldThrow<BackupFile.Unreadable> { BackupFile.isEncrypted(ByteArray(3)) }
    }

    test("writes what it reads, never the same bytes twice") {
        val contents = BackupFile.Contents("android", "1.0", 7, mapOf("personal.tsv" to "a\t\"中\"\n", "x.userdb.txt" to "𠮷\n"))
        val first = BackupFile.write(contents, password, rounds = 1000)
        BackupFile.read(first, password) shouldBe contents
        first.toList() shouldNotBe BackupFile.write(contents, password, rounds = 1000).toList()
        String(first, Charsets.ISO_8859_1).contains("personal") shouldBe false
        BackupFile.read(BackupFile.write(contents, null), null) shouldBe contents
    }

    test("keeps only dictionary snapshots and the personal file") {
        listOf("personal.tsv", "orangecell_wanxiang.userdb.txt", "rime_ice.userdb.txt").all(BackupFile::allowed) shouldBe true
        listOf("../a.userdb.txt", "a/b.userdb.txt", "a\\b.userdb.txt", "default.yaml", ".userdb.txt", "").none(BackupFile::allowed) shouldBe true
        val contents = BackupFile.Contents("x", "1", 0, mapOf("../evil.userdb.txt" to "x", "personal.tsv" to "y"))
        BackupFile.read(BackupFile.write(contents, null), null).files.keys shouldContainExactly setOf("personal.tsv")
    }

    test("the key is the same without the system PBKDF2 (before Android 8)") {
        val salt = ByteArray(16) { it.toByte() }
        BackupFile.slowKey("橘脑 Café", salt, 50).toList() shouldBe BackupFile.key("橘脑 Cafe\u0301", salt, 50).toList()
    }

    test("a tap between two keys is close to both, one in the middle only to its own") {
        val centers = FloatArray(52) { Float.NaN }
        "qwertyuiop".forEachIndexed { i, c -> centers[2 * (c - 'a')] = 50f + 100 * i; centers[2 * (c - 'a') + 1] = 70f }
        "asdfghjkl".forEachIndexed { i, c -> centers[2 * (c - 'a')] = 100f + 100 * i; centers[2 * (c - 'a') + 1] = 210f }
        val o = 850f
        val edge = LetterTap.of('o', o + 48, 70f, centers)!!
        val middle = LetterTap.of('o', o, 70f, centers)!!
        edge.costs['o' - 'a'] shouldBe 0f
        (edge.costs['p' - 'a'] < 0.5f) shouldBe true
        (edge.costs['i' - 'a'] > 8f) shouldBe true
        (middle.costs['p' - 'a'] in 5f..6f) shouldBe true
        middle.costs['q' - 'a'] shouldBe LetterTap.FAR
        middle.costs['z' - 'a'] shouldBe LetterTap.FAR
        LetterTap.of('z', 0f, 0f, centers) shouldBe null
    }
})

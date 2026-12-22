// SPDX-License-Identifier: GPL-3.0-or-later
package com.osfans.trime.ai.android

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import java.nio.ByteBuffer
import java.security.GeneralSecurityException
import java.security.NoSuchAlgorithmException
import java.security.SecureRandom
import java.text.Normalizer
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * The `.ocbackup` file, the same on Android, Windows and iOS (docs/ai/personal-model-design.md, section 4):
 * "OCBK1\n", mode (0 plain, 1 password), PBKDF2 rounds (4 bytes, big-endian), salt (16), nonce (12), then the
 * JSON payload, encrypted with AES-256-GCM when there is a password. The header is authenticated too.
 */
object BackupFile {
    const val EXTENSION = "ocbackup"
    const val PERSONAL = "personal.tsv"
    private const val ROUNDS = 600_000
    private const val HEADER = 39
    private const val TAG = 16
    private const val LIMIT = 64 * 1024 * 1024
    private val MAGIC = "OCBK1\n".toByteArray(Charsets.US_ASCII)
    private val DICTIONARY = Regex("[A-Za-z0-9_-][A-Za-z0-9_.-]{0,80}\\.userdb\\.txt")

    class Unreadable(message: String) : Exception(message)

    data class Contents(val platform: String, val version: String, val created: Long, val files: Map<String, String>)

    fun allowed(name: String) = name == PERSONAL || DICTIONARY.matches(name)

    fun isEncrypted(bytes: ByteArray): Boolean {
        if (bytes.size <= HEADER || bytes.size > LIMIT || !MAGIC.indices.all { bytes[it] == MAGIC[it] }) {
            throw Unreadable("这不是橘脑一颗的备份文件")
        }
        return when (bytes[MAGIC.size].toInt()) {
            0 -> false
            1 -> true
            else -> throw Unreadable("这份备份来自更新的版本，请先更新应用")
        }
    }

    fun write(contents: Contents, password: String?, rounds: Int = ROUNDS, random: SecureRandom = SecureRandom()): ByteArray {
        val payload = buildJsonObject {
            put("format", JsonPrimitive(1))
            put("app", JsonPrimitive("OrangeCell"))
            put("platform", JsonPrimitive(contents.platform))
            put("version", JsonPrimitive(contents.version))
            put("created", JsonPrimitive(contents.created))
            put("files", buildJsonObject { contents.files.forEach { (name, text) -> put(name, JsonPrimitive(text)) } })
        }.toString().toByteArray(Charsets.UTF_8)
        val salt = ByteArray(16)
        val nonce = ByteArray(12)
        if (password != null) {
            require(password.isNotEmpty())
            random.nextBytes(salt)
            random.nextBytes(nonce)
        }
        val header = ByteBuffer.allocate(HEADER).put(MAGIC).put(if (password == null) 0 else 1)
            .putInt(if (password == null) 0 else rounds).put(salt).put(nonce).array()
        if (password == null) return header + payload
        return header + cipher(Cipher.ENCRYPT_MODE, password, rounds, salt, nonce, header).doFinal(payload)
    }

    fun read(bytes: ByteArray, password: String?): Contents {
        val encrypted = isEncrypted(bytes)
        val header = bytes.copyOfRange(0, HEADER)
        var body = bytes.copyOfRange(HEADER, bytes.size)
        if (encrypted) {
            if (password.isNullOrEmpty()) throw Unreadable("这份备份有密码")
            val fields = ByteBuffer.wrap(header, MAGIC.size + 1, HEADER - MAGIC.size - 1)
            val rounds = fields.int
            if (rounds !in 1_000..10_000_000 || body.size < TAG) throw Unreadable("备份文件已损坏")
            val salt = ByteArray(16).also { fields.get(it) }
            val nonce = ByteArray(12).also { fields.get(it) }
            body = try {
                cipher(Cipher.DECRYPT_MODE, password, rounds, salt, nonce, header).doFinal(body)
            } catch (_: GeneralSecurityException) {
                throw Unreadable("密码不对，或者文件已损坏")
            }
        }
        return try {
            val root = Json.parseToJsonElement(body.toString(Charsets.UTF_8)).jsonObject
            fun text(name: String) = root[name]?.jsonPrimitive?.contentOrNull.orEmpty()
            require(text("app") == "OrangeCell")
            if (root["format"]?.jsonPrimitive?.longOrNull != 1L) throw Unreadable("这份备份来自更新的版本，请先更新应用")
            val files = (root["files"] as JsonObject).mapValues { it.value.jsonPrimitive.content }.filterKeys(::allowed)
            Contents(text("platform"), text("version"), root["created"]?.jsonPrimitive?.longOrNull ?: 0, files)
        } catch (e: Unreadable) {
            throw e
        } catch (_: RuntimeException) {
            throw Unreadable("备份文件已损坏")
        }
    }

    private fun cipher(mode: Int, password: String, rounds: Int, salt: ByteArray, nonce: ByteArray, header: ByteArray) =
        Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(mode, SecretKeySpec(key(password, salt, rounds), "AES"), GCMParameterSpec(TAG * 8, nonce))
            updateAAD(header)
        }

    /** PBKDF2-HMAC-SHA256 over the password's NFC form in UTF-8: the same accents and characters on every system. */
    internal fun key(password: String, salt: ByteArray, rounds: Int): ByteArray {
        val normal = Normalizer.normalize(password, Normalizer.Form.NFC)
        return try {
            SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                .generateSecret(PBEKeySpec(normal.toCharArray(), salt, rounds, 256)).encoded
        } catch (_: NoSuchAlgorithmException) { // before Android 8
            slowKey(normal, salt, rounds)
        }
    }

    internal fun slowKey(password: String, salt: ByteArray, rounds: Int): ByteArray {
        val mac = Mac.getInstance("HmacSHA256").apply { init(SecretKeySpec(password.toByteArray(Charsets.UTF_8), "HmacSHA256")) }
        var block = mac.doFinal(salt + byteArrayOf(0, 0, 0, 1))
        val result = block.copyOf()
        repeat(rounds - 1) {
            block = mac.doFinal(block)
            for (i in result.indices) result[i] = (result[i].toInt() xor block[i].toInt()).toByte()
        }
        return result
    }
}

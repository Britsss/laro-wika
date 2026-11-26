package com.larowika.session

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** One atomic encrypted session in noBackupFilesDir. Never logs credentials. */
class SecureSessionPlugin(godot: Godot) : GodotPlugin(godot) {
    override fun getPluginName() = "SecureSession"
    private val alias = "larowika.session.v1"
    private fun file() = AtomicFile(File(context.noBackupFilesDir, "lw-session-v1"))
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true).build())
        }.generateKey()
    }
    @UsedByGodot @Synchronized
    fun saveSession(value: String): Boolean {
        if (value.toByteArray(Charsets.UTF_8).size > 32768) return false
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key())
            cipher.updateAAD(context.packageName.toByteArray(Charsets.UTF_8))
            val encrypted = byteArrayOf(1) + cipher.iv + cipher.doFinal(value.toByteArray(Charsets.UTF_8))
            val target = file()
            val stream = target.startWrite()
            try { stream.write(encrypted); target.finishWrite(stream) }
            catch (error: Exception) { target.failWrite(stream); throw error }
            true
        } catch (_: Exception) { false }
    }
    @UsedByGodot @Synchronized
    fun loadSession(): String = try {
        val bytes = file().readFully()
        require(bytes.size in 30..65536 && bytes[0] == 1.toByte())
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(1, 13)))
        cipher.updateAAD(context.packageName.toByteArray(Charsets.UTF_8))
        cipher.doFinal(bytes.copyOfRange(13, bytes.size)).toString(Charsets.UTF_8)
    } catch (_: Exception) { clearSession(); "" }
    @UsedByGodot @Synchronized
    fun clearSession(): Boolean = try { file().delete(); true } catch (_: Exception) { false }

    // Separate files and AAD: a learning envelope can never be used as credentials.
    private fun learningFile(partition: String): AtomicFile {
        require(partition.matches(Regex("[a-f0-9]{64}")))
        return AtomicFile(File(context.noBackupFilesDir, "lw-learning-v1-$partition"))
    }
    @UsedByGodot @Synchronized
    fun saveLearning(partition: String, value: String): Boolean = try {
        val plain = value.toByteArray(Charsets.UTF_8)
        require(plain.size <= 32 * 1024 * 1024)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        cipher.updateAAD("${context.packageName}:learning:v1:$partition".toByteArray(Charsets.UTF_8))
        val encrypted = byteArrayOf(1) + cipher.iv + cipher.doFinal(plain)
        val target = learningFile(partition)
        val stream = target.startWrite()
        try { stream.write(encrypted); target.finishWrite(stream) }
        catch (error: Exception) { target.failWrite(stream); throw error }
        true
    } catch (_: Exception) { false }

    @UsedByGodot @Synchronized
    fun loadLearning(partition: String): String = try {
        val target = learningFile(partition)
        require(target.baseFile.length() <= 32 * 1024 * 1024 + 64)
        val bytes = target.readFully()
        require(bytes.size >= 30 && bytes[0] == 1.toByte())
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(1, 13)))
        cipher.updateAAD("${context.packageName}:learning:v1:$partition".toByteArray(Charsets.UTF_8))
        cipher.doFinal(bytes.copyOfRange(13, bytes.size)).toString(Charsets.UTF_8)
    } catch (_: Exception) { "" } // Never destroy pending work on a read/decryption failure.

    @UsedByGodot @Synchronized
    fun clearLearning(partition: String): Boolean = try { learningFile(partition).delete(); true } catch (_: Exception) { false }
    @UsedByGodot @Synchronized
    fun hasLearning(partition: String): Boolean = try {
        val target = learningFile(partition).baseFile
        target.exists() || File(target.path + ".bak").exists()
    } catch (_: Exception) { true }
}

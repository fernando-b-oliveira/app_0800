package br.com.msgas.app_ifs_flutter

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Gerencia cifragem em repouso (AES-256-GCM via AndroidKeyStore) e persistência atômica GZIP.
 */
object SecureVaultCrypto {
    private const val KEYSTORE_ALIAS = "msgas_ifs_cookies_v1"
    private const val SECURE_PREFS = "msgas_secure_vault"

    fun obterOuCriarChaveKeystore(): SecretKey? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        return try {
            val ks = KeyStore.getInstance("AndroidKeyStore")
            ks.load(null)
            val existing = ks.getKey(KEYSTORE_ALIAS, null) as? SecretKey
            if (existing != null) return existing
            val kg = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            val spec = KeyGenParameterSpec.Builder(
                KEYSTORE_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
            kg.init(spec)
            kg.generateKey()
        } catch (_: Exception) {
            null
        }
    }

    fun salvarSegredoCifrado(context: Context, chave: String, valor: String): Boolean {
        if (chave.isBlank()) return false
        val prefs = context.getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE)
        val key = obterOuCriarChaveKeystore()
        return if (key != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(Cipher.ENCRYPT_MODE, key)
                val iv = cipher.iv
                val cipherBytes = cipher.doFinal(valor.toByteArray(StandardCharsets.UTF_8))
                val combinada = ByteArray(1 + iv.size + cipherBytes.size)
                combinada[0] = iv.size.toByte()
                System.arraycopy(iv, 0, combinada, 1, iv.size)
                System.arraycopy(cipherBytes, 0, combinada, 1 + iv.size, cipherBytes.size)
                val encoded = "v1:" + Base64.encodeToString(combinada, Base64.NO_WRAP)
                prefs.edit().putString(chave, encoded).apply()
                true
            } catch (_: Exception) {
                false
            }
        } else {
            val b64 = "v0:" + Base64.encodeToString(valor.toByteArray(StandardCharsets.UTF_8), Base64.NO_WRAP)
            prefs.edit().putString(chave, b64).apply()
            true
        }
    }

    fun lerSegredoCifrado(context: Context, chave: String): String? {
        if (chave.isBlank()) return null
        val prefs = context.getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE)
        val raw = prefs.getString(chave, null) ?: return null
        if (raw.startsWith("v0:")) {
            return try {
                String(Base64.decode(raw.substring(3), Base64.DEFAULT), StandardCharsets.UTF_8)
            } catch (_: Exception) {
                null
            }
        }
        if (!raw.startsWith("v1:") || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        val key = obterOuCriarChaveKeystore() ?: return null
        return try {
            val data = Base64.decode(raw.substring(3), Base64.DEFAULT)
            val ivLen = data[0].toInt() and 0xFF
            val iv = data.copyOfRange(1, 1 + ivLen)
            val enc = data.copyOfRange(1 + ivLen, data.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
            String(cipher.doFinal(enc), StandardCharsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    fun removerSegredoCifrado(context: Context, chave: String): Boolean {
        if (chave.isBlank()) return false
        context.getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE).edit().remove(chave).apply()
        return true
    }

    fun decodificarGzipOuTexto(bytes: ByteArray): String? {
        if (bytes.isEmpty()) return null
        val ehGzip = bytes.size >= 2 && bytes[0] == 0x1f.toByte() && bytes[1] == 0x8b.toByte()
        return if (ehGzip) {
            GZIPInputStream(bytes.inputStream()).use { gis ->
                gis.readBytes().toString(Charsets.UTF_8)
            }
        } else {
            bytes.toString(Charsets.UTF_8)
        }
    }

    fun lerTextoGzipOuPlano(principal: File, backup: File?): String? {
        for (f in listOfNotNull(principal, backup)) {
            if (!f.exists() || f.length() <= 0) continue
            try {
                val bytes = FileInputStream(f).use { it.readBytes() }
                val texto = decodificarGzipOuTexto(bytes)
                if (!texto.isNullOrBlank()) return texto
            } catch (_: Exception) {
            }
        }
        return null
    }

    fun gravarTextoGzipAtomico(destino: File, backup: File?, json: String): Map<String, Any> {
        return try {
            destino.parentFile?.mkdirs()
            val tmp = File(destino.parentFile, "${destino.name}.tmp")
            FileOutputStream(tmp).use { fos ->
                GZIPOutputStream(fos).use { gos ->
                    gos.write(json.toByteArray(Charsets.UTF_8))
                }
            }
            if (backup != null && destino.exists() && destino.length() > 0) {
                try {
                    destino.copyTo(backup, overwrite = true)
                } catch (_: Exception) {
                }
            }
            if (destino.exists()) {
                destino.delete()
            }
            val renomeou = tmp.renameTo(destino)
            if (!renomeou) {
                tmp.copyTo(destino, overwrite = true)
                tmp.delete()
            }
            mapOf(
                "ok" to true,
                "tamanhoBytes" to destino.length(),
                "caminho" to destino.absolutePath
            )
        } catch (e: Exception) {
            mapOf(
                "ok" to false,
                "tamanhoBytes" to 0,
                "caminho" to destino.absolutePath,
                "erro" to (e.message ?: "Erro ao gravar arquivo")
            )
        }
    }
}

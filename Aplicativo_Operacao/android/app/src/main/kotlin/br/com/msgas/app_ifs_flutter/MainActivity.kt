package br.com.msgas.app_ifs_flutter

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.app.PictureInPictureParams
import android.content.res.Configuration
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.os.Environment
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Rational
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val CHANNEL = "br.com.msgas.placas/camera"
    private val CHANNEL_COFRE = "br.com.msgas.placas/cofre_dispositivo"
    private val CHANNEL_MODO_FOCO = "br.com.msgas.placas/modo_foco"

    private val REQ_CAMERA_PERM = 5001
    private val REQ_TAKE_PHOTO = 5002
    private val REQ_PICK_GALLERY = 5003
    private val REQ_PICK_PDF = 5004

    private val REQ_MANAGE_STORAGE = 5010
    private val REQ_LEGACY_STORAGE = 5011
    private val REQ_EXPORT_BACKUP_SAF = 5012
    private val REQ_IMPORT_BACKUP_SAF = 5013
    private val REQ_DEVICE_AUTH = 5020
    private val REQ_POST_NOTIF = 5025

    private var pendingResult: MethodChannel.Result? = null
    private var pendingPermResult: MethodChannel.Result? = null
    private var pendingPdfResult: MethodChannel.Result? = null
    private var photoTempFile: File? = null

    private var pendingStoragePermResult: MethodChannel.Result? = null
    private var pendingSafResult: MethodChannel.Result? = null
    private var pendingDeviceAuthResult: MethodChannel.Result? = null
    private var pendingNotifPermResult: MethodChannel.Result? = null
    private var pendingBackupJson: String? = null
    private var syncWakeLock: PowerManager.WakeLock? = null
    private var cofreChannel: MethodChannel? = null
    private var modoFocoChannel: MethodChannel? = null
    private var modoFocoArmado = false
    private var modoFocoPipArmado = false
    private var suprimirPipPorIntentExterno = false
    private var focoTitulo = ""
    private var focoSubtitulo = ""
    private var jaPediuNotifNaSessao = false
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private val KEYSTORE_ALIAS = "msgas_ifs_cookies_v1"
    private val SECURE_PREFS = "msgas_secure_vault"

    private val iconesAliases = linkedMapOf(
        "msgas_chama" to ".IconeMsgasChama",
        "msgas_branco" to ".IconeMsgasBranco",
        "ifs_roxo" to ".IconeIfsRoxo",
        "ifs_msgas" to ".IconeIfsMsgas",
        "campo_radar" to ".IconeCampoRadar",
        "rds_manometro" to ".IconeRdsManometro"
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "solicitarPermissaoCamera" -> {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA)
                            == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(true)
                        } else {
                            pendingPermResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.CAMERA),
                                REQ_CAMERA_PERM
                            )
                        }
                    }
                    "tirarFotoCameraNativa" -> {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA)
                            != PackageManager.PERMISSION_GRANTED
                        ) {
                            pendingResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.CAMERA),
                                REQ_CAMERA_PERM + 10
                            )
                        } else {
                            iniciarIntentCamera(result)
                        }
                    }
                    "escolherFotoGaleriaNativa" -> {
                        iniciarIntentGaleria(result)
                    }
                    "escolherPdfNativo" -> {
                        iniciarIntentPdf(result)
                    }
                    else -> result.notImplemented()
                }
            }

        val channelModoFoco = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_MODO_FOCO)
        modoFocoChannel = channelModoFoco
        channelModoFoco.setMethodCallHandler { call, result ->
            when (call.method) {
                "configurarModoFoco" -> {
                    modoFocoArmado = call.argument<Boolean>("ativo") == true
                    modoFocoPipArmado = call.argument<Boolean>("pipAtivo") == true
                    focoTitulo = call.argument<String>("titulo") ?: ""
                    focoSubtitulo = call.argument<String>("subtitulo") ?: ""
                    if (modoFocoArmado) {
                        SyncForegroundService.iniciarFoco(this, focoTitulo, focoSubtitulo)
                    } else {
                        SyncForegroundService.parar(this)
                    }
                    result.success(true)
                }
                "estaEmPip" -> {
                    val emPip = Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && isInPictureInPictureMode
                    result.success(emPip)
                }
                "suprimirProximoPip" -> {
                    suprimirPipPorIntentExterno = true
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        val channelCofre = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_COFRE)
        cofreChannel = channelCofre
        DevicePowerNotificationHelper.registrarMonitorRede(this) {
            runOnUiThread {
                try {
                    cofreChannel?.invokeMethod("redeDisponivel", null)
                } catch (_: Exception) {
                }
            }
        }
        channelCofre.setMethodCallHandler { call, result ->
                when (call.method) {
                    "obterInfoDispositivo" -> {
                        rodarEmIo(result) { obterMapaInfoDispositivo() }
                    }
                    "solicitarPermissaoArmazenamento" -> {
                        solicitarPermissaoArmazenamentoNativa(result)
                    }
                    "lerCofreInterno" -> {
                        rodarEmIo(result) { SecureVaultCrypto.lerTextoGzipOuPlano(arquivoCofreInterno(), null) }
                    }
                    "gravarCofreInterno" -> {
                        val json = call.argument<String>("json") ?: "{}"
                        rodarEmIo(result) { SecureVaultCrypto.gravarTextoGzipAtomico(arquivoCofreInterno(), null, json) }
                    }
                    "lerCofreExterno" -> {
                        if (!temPermissaoArmazenamento()) {
                            result.success(null)
                        } else {
                            rodarEmIo(result) {
                                val arq = arquivoCofreExterno()
                                val bak = arquivoCofreExternoBak()
                                val legado = File(pastaCofreExterno(), "cofre_dispositivo.json")
                                SecureVaultCrypto.lerTextoGzipOuPlano(arq, bak)
                                    ?: SecureVaultCrypto.lerTextoGzipOuPlano(legado, null)
                            }
                        }
                    }
                    "gravarCofreExterno" -> {
                        val json = call.argument<String>("json") ?: "{}"
                        if (!temPermissaoArmazenamento()) {
                            result.success(mapOf(
                                "ok" to false,
                                "tamanhoBytes" to 0,
                                "caminho" to arquivoCofreExterno().absolutePath,
                                "erro" to "Sem permissao de armazenamento externo"
                            ))
                        } else {
                            rodarEmIo(result) {
                                SecureVaultCrypto.gravarTextoGzipAtomico(arquivoCofreExterno(), arquivoCofreExternoBak(), json)
                            }
                        }
                    }
                    "lerArquivoLocal" -> {
                        val nome = call.argument<String>("nome") ?: ""
                        rodarEmIo(result) { lerArquivoFatiado(nome) }
                    }
                    "gravarArquivoLocalAtomico" -> {
                        val nome = call.argument<String>("nome") ?: ""
                        val conteudo = call.argument<String>("conteudo") ?: ""
                        rodarEmIo(result) { gravarArquivoFatiadoAtomico(nome, conteudo) }
                    }
                    "salvarSegredoCifrado" -> {
                        val chave = call.argument<String>("chave") ?: ""
                        val valor = call.argument<String>("valor") ?: ""
                        rodarEmIo(result) { SecureVaultCrypto.salvarSegredoCifrado(this, chave, valor) }
                    }
                    "lerSegredoCifrado" -> {
                        val chave = call.argument<String>("chave") ?: ""
                        rodarEmIo(result) { SecureVaultCrypto.lerSegredoCifrado(this, chave) }
                    }
                    "removerSegredoCifrado" -> {
                        val chave = call.argument<String>("chave") ?: ""
                        rodarEmIo(result) { SecureVaultCrypto.removerSegredoCifrado(this, chave) }
                    }
                    "exportarBackupManualJson" -> {
                        val json = call.argument<String>("json") ?: "{}"
                        val nome = call.argument<String>("nomeSugerido") ?: "MSGAS_Backup_Dispositivo.json"
                        iniciarExportBackupSaf(json, nome, result)
                    }
                    "importarBackupManualJson" -> {
                        iniciarImportBackupSaf(result)
                    }
                    "exportarExcelDispositivo" -> {
                        val payloadJson = call.argument<String>("payloadJson") ?: "{}"
                        rodarEmIo(result) {
                            val pasta = if (temPermissaoArmazenamento()) {
                                File(pastaCofreExterno(), "exports")
                            } else {
                                File(externalCacheDir ?: cacheDir, "exports")
                            }
                            ExcelBackupExporter.gerarExcelOpenXml(payloadJson, pasta)
                        }
                    }
                    "compartilharArquivo" -> {
                        val caminho = call.argument<String>("caminho") ?: ""
                        val mime = call.argument<String>("mimeType") ?: "application/octet-stream"
                        val titulo = call.argument<String>("titulo") ?: "Compartilhar arquivo"
                        result.success(compartilharArquivoViaProvider(caminho, mime, titulo))
                    }
                    "salvarFotoLocalOs" -> {
                        val caminhoOrigem = call.argument<String>("caminhoOrigem") ?: ""
                        val woNo = call.argument<Number>("woNo")?.toInt() ?: 0
                        val itemId = call.argument<Number>("itemId")?.toInt() ?: 0
                        rodarEmIo(result) { salvarFotoLocalOs(caminhoOrigem, woNo, itemId) }
                    }
                    "normalizarFotoExifLocal" -> {
                        val caminhoOrigem = call.argument<String>("caminhoOrigem") ?: ""
                        rodarEmIo(result) { normalizarFotoExifLocal(caminhoOrigem) }
                    }
                    "compartilharParaTeams" -> {
                        val texto = call.argument<String>("texto") ?: ""
                        val caminhosRaw = call.argument<List<*>>("caminhosFotos") ?: emptyList<Any>()
                        val caminhos = caminhosRaw.mapNotNull { it?.toString() }
                        val titulo = call.argument<String>("titulo") ?: "Relatório OS MSGÁS"
                        result.success(compartilharParaTeams(texto, caminhos, titulo))
                    }
                    "trocarIconeApp" -> {
                        val iconeId = call.argument<String>("iconeId") ?: "msgas_chama"
                        result.success(aplicarIconeApp(iconeId))
                    }
                    "obterIconeAtivo" -> {
                        result.success(obterIconeAtivoId())
                    }
                    "biometriaDisponivel" -> {
                        result.success(verificarAutenticacaoDispositivoDisponivel())
                    }
                    "autenticarDispositivo" -> {
                        val titulo = call.argument<String>("titulo") ?: "Desbloquear MSGÁS"
                        val subtitulo = call.argument<String>("subtitulo") ?: "Use sua digital ou senha do celular"
                        autenticarComDispositivo(titulo, subtitulo, result)
                    }
                    "manterSyncBolso" -> {
                        val ativo = call.argument<Boolean>("ativo") ?: false
                        gerenciarWakeLockSync(ativo)
                        if (ativo) {
                            SyncForegroundService.iniciar(this)
                        } else {
                            SyncForegroundService.parar(this)
                        }
                        result.success(true)
                    }
                    "obterStatusEnergiaENotificacoes" -> {
                        result.success(
                            mapOf(
                                "bateriaSemRestricao" to DevicePowerNotificationHelper.estaSemRestricaoBateria(this),
                                "notificacoesPermitidas" to DevicePowerNotificationHelper.notificacoesPermitidas(this),
                                "sdkInt" to Build.VERSION.SDK_INT
                            )
                        )
                    }
                    "solicitarBateriaSemRestricao" -> {
                        result.success(DevicePowerNotificationHelper.solicitarSemRestricaoBateria(this))
                    }
                    "solicitarPermissaoNotificacoes" -> {
                        val abrirConfigSeNegado = call.argument<Boolean>("abrirConfigSeNegado") ?: false
                        if (DevicePowerNotificationHelper.notificacoesPermitidas(this)) {
                            result.success(true)
                        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            if (!jaPediuNotifNaSessao ||
                                ActivityCompat.shouldShowRequestPermissionRationale(
                                    this,
                                    Manifest.permission.POST_NOTIFICATIONS
                                )
                            ) {
                                jaPediuNotifNaSessao = true
                                pendingNotifPermResult = result
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                    REQ_POST_NOTIF
                                )
                            } else {
                                if (abrirConfigSeNegado) {
                                    DevicePowerNotificationHelper.abrirConfiguracoesNotificacao(this)
                                }
                                result.success(false)
                            }
                        } else {
                            if (abrirConfigSeNegado) {
                                DevicePowerNotificationHelper.abrirConfiguracoesNotificacao(this)
                            }
                            result.success(false)
                        }
                    }
                    "abrirConfigNotificacoes" -> {
                        result.success(DevicePowerNotificationHelper.abrirConfiguracoesNotificacao(this))
                    }
                    "mostrarNotificacaoLocal" -> {
                        val id = call.argument<Number>("id")?.toInt() ?: 30001
                        val titulo = call.argument<String>("titulo") ?: "MSGÁS"
                        val corpo = call.argument<String>("corpo") ?: ""
                        val subTexto = call.argument<String>("subTexto")
                        val prioridadeAlta = call.argument<Boolean>("prioridadeAlta") ?: true
                        result.success(
                            DevicePowerNotificationHelper.mostrarNotificacao(
                                this,
                                id,
                                titulo,
                                corpo,
                                subTexto,
                                prioridadeAlta
                            )
                        )
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ==================== CÂMERA NATIVA VIA FILEPROVIDER ====================

    private fun iniciarIntentCamera(result: MethodChannel.Result) {
        try {
            pendingResult = result
            val file = File(externalCacheDir ?: cacheDir, "placa_${System.currentTimeMillis()}.jpg")
            file.parentFile?.mkdirs()
            photoTempFile = file
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            suprimirPipPorIntentExterno = true
            startActivityForResult(intent, REQ_TAKE_PHOTO)
        } catch (e: Exception) {
            suprimirPipPorIntentExterno = false
            pendingResult = null
            result.error("CAMERA_ERR", e.message, null)
        }
    }

    private fun gerenciarWakeLockSync(ativo: Boolean) {
        try {
            if (ativo) {
                val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
                val wl = syncWakeLock ?: pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "msgas:SyncBolso").also {
                    it.setReferenceCounted(false)
                    syncWakeLock = it
                }
                if (!wl.isHeld) {
                    wl.acquire(60_000L)
                }
            } else {
                syncWakeLock?.let { if (it.isHeld) it.release() }
            }
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        DevicePowerNotificationHelper.desregistrarMonitorRede(this)
        SyncForegroundService.parar(this)
        gerenciarWakeLockSync(false)
        ioExecutor.shutdown()
        super.onDestroy()
    }

    private fun <T> rodarEmIo(result: MethodChannel.Result, block: () -> T) {
        ioExecutor.execute {
            try {
                val out = block()
                runOnUiThread { result.success(out) }
            } catch (e: Exception) {
                runOnUiThread { result.error("IO_ERR", e.message ?: "Erro interno de E/S", null) }
            }
        }
    }

    private fun iniciarIntentGaleria(result: MethodChannel.Result) {
        try {
            pendingResult = result
            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                type = "image/*"
                addCategory(Intent.CATEGORY_OPENABLE)
            }
            suprimirPipPorIntentExterno = true
            startActivityForResult(Intent.createChooser(intent, "Escolher foto da placa"), REQ_PICK_GALLERY)
        } catch (e: Exception) {
            suprimirPipPorIntentExterno = false
            pendingResult = null
            result.error("GALLERY_ERR", e.message, null)
        }
    }

    private fun iniciarIntentPdf(result: MethodChannel.Result) {
        try {
            pendingPdfResult = result
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                type = "application/pdf"
                addCategory(Intent.CATEGORY_OPENABLE)
            }
            suprimirPipPorIntentExterno = true
            startActivityForResult(intent, REQ_PICK_PDF)
        } catch (e: Exception) {
            suprimirPipPorIntentExterno = false
            pendingPdfResult = null
            result.error("PDF_ERR", e.message, null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (requestCode == REQ_CAMERA_PERM) {
            pendingPermResult?.success(granted)
            pendingPermResult = null
        } else if (requestCode == REQ_CAMERA_PERM + 10) {
            val res = pendingResult
            if (granted && res != null) {
                iniciarIntentCamera(res)
            } else {
                pendingResult = null
                res?.success(null)
            }
        } else if (requestCode == REQ_LEGACY_STORAGE) {
            val res = pendingStoragePermResult
            pendingStoragePermResult = null
            res?.success(temPermissaoArmazenamento())
        } else if (requestCode == REQ_POST_NOTIF) {
            val res = pendingNotifPermResult
            pendingNotifPermResult = null
            res?.success(granted)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == REQ_MANAGE_STORAGE) {
            val res = pendingStoragePermResult
            pendingStoragePermResult = null
            res?.success(temPermissaoArmazenamento())
            return
        }

        if (requestCode == REQ_EXPORT_BACKUP_SAF) {
            val res = pendingSafResult
            val json = pendingBackupJson
            pendingSafResult = null
            pendingBackupJson = null
            if (resultCode == Activity.RESULT_OK && data?.data != null && json != null) {
                try {
                    contentResolver.openOutputStream(data.data!!)?.use { out ->
                        out.write(json.toByteArray(Charsets.UTF_8))
                    }
                    res?.success(true)
                } catch (e: Exception) {
                    res?.success(false)
                }
            } else {
                res?.success(false)
            }
            return
        }

        if (requestCode == REQ_IMPORT_BACKUP_SAF) {
            val res = pendingSafResult
            pendingSafResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                try {
                    val bytes = contentResolver.openInputStream(data.data!!)?.use { it.readBytes() }
                    if (bytes == null || bytes.isEmpty()) {
                        res?.success(null)
                    } else {
                        val txt = SecureVaultCrypto.decodificarGzipOuTexto(bytes)
                        res?.success(txt)
                    }
                } catch (e: Exception) {
                    res?.success(null)
                }
            } else {
                res?.success(null)
            }
            return
        }

        if (requestCode == REQ_DEVICE_AUTH) {
            val res = pendingDeviceAuthResult
            pendingDeviceAuthResult = null
            res?.success(resultCode == Activity.RESULT_OK)
            return
        }

        if (requestCode == REQ_PICK_PDF) {
            val res = pendingPdfResult
            pendingPdfResult = null
            if (res == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                res.success(null)
                return
            }
            try {
                val uri = data.data!!
                var nomeOriginal = "documento.pdf"
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) {
                        val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) {
                            val n = c.getString(idx)
                            if (!n.isNullOrBlank()) nomeOriginal = n
                        }
                    }
                }
                val limiteExpiracao = System.currentTimeMillis() - 3_600_000L
                cacheDir.listFiles()?.forEach { f ->
                    if (f.name.startsWith("pdf_pick_") && f.lastModified() < limiteExpiracao) {
                        f.delete()
                    }
                }
                val tempPdf = File(cacheDir, "pdf_pick_${System.currentTimeMillis()}.pdf")
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(tempPdf).use { output ->
                        input.copyTo(output)
                    }
                }
                if (!tempPdf.exists() || tempPdf.length() <= 0L) {
                    res.success(null)
                    return
                }
                res.success(
                    mapOf(
                        "path" to tempPdf.absolutePath,
                        "nomeOriginal" to nomeOriginal,
                        "tamanhoBytes" to tempPdf.length()
                    )
                )
            } catch (e: Exception) {
                res.error("PDF_READ_ERR", e.message ?: "Falha ao ler PDF", null)
            }
            return
        }

        if (requestCode != REQ_TAKE_PHOTO && requestCode != REQ_PICK_GALLERY) return

        val res = pendingResult
        pendingResult = null
        if (res == null) return

        if (resultCode != Activity.RESULT_OK) {
            res.success(null)
            return
        }

        try {
            var bmp: Bitmap? = null
            if (requestCode == REQ_TAKE_PHOTO) {
                val f = photoTempFile
                if (f != null && f.exists() && f.length() > 0) {
                    val orientacao = lerOrientacaoExifArquivo(f)
                    val decodificado = BitmapFactory.decodeFile(f.absolutePath)
                    bmp = decodificado?.let { aplicarOrientacaoExif(it, orientacao) }
                    f.delete()
                }
                if (bmp == null && data?.extras != null) {
                    @Suppress("DEPRECATION")
                    bmp = data.extras?.get("data") as? Bitmap
                }
            } else if (requestCode == REQ_PICK_GALLERY) {
                val uri = data?.data
                if (uri != null) {
                    val tempPick = File(cacheDir, "pick_tmp_${System.currentTimeMillis()}.jpg")
                    try {
                        contentResolver.openInputStream(uri)?.use { input ->
                            FileOutputStream(tempPick).use { output ->
                                input.copyTo(output)
                            }
                        }
                        if (tempPick.exists() && tempPick.length() > 0L) {
                            val orientacao = lerOrientacaoExifArquivo(tempPick)
                            val decodificado = BitmapFactory.decodeFile(tempPick.absolutePath)
                            bmp = decodificado?.let { aplicarOrientacaoExif(it, orientacao) }
                        }
                    } finally {
                        if (tempPick.exists()) tempPick.delete()
                    }
                }
            }

            if (bmp == null) {
                res.success(null)
                return
            }

            val b64 = comprimirBitmapParaDataUrl(bmp!!)
            res.success(b64)
        } catch (e: Exception) {
            res.success(null)
        }
    }

    private fun comprimirBitmapParaDataUrl(original: Bitmap): String {
        val maxDim = max(original.width, original.height)
        val scale = if (maxDim > 1600) 1600f / maxDim.toFloat() else 1f
        val w = (original.width * scale).roundToInt().coerceAtLeast(1)
        val h = (original.height * scale).roundToInt().coerceAtLeast(1)
        val resized = if (scale < 1f) Bitmap.createScaledBitmap(original, w, h, true) else original

        val out = ByteArrayOutputStream()
        resized.compress(Bitmap.CompressFormat.JPEG, 82, out)
        val bytes = out.toByteArray()
        val b64 = Base64.encodeToString(bytes, Base64.NO_WRAP)
        return "data:image/jpeg;base64,$b64"
    }

    // ==================== COFRE PERMANENTE DO DISPOSITIVO ====================

    private fun arquivoCofreInterno(): File = File(filesDir, "cofre_dispositivo.json.gz")

    private fun pastaCofreExterno(): File {
        val docs = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS)
        return File(docs, "MSGAS_Servico_Campo")
    }

    private fun validarNomeArquivoSeguro(nome: String): String {
        val limpo = nome.replace(Regex("[^a-zA-Z0-9._-]"), "_").trim('.')
        return limpo.ifEmpty { "dados.json" }
    }

    private fun arquivoFatiado(nome: String): File {
        val pasta = File(filesDir, "dados_app")
        if (!pasta.exists()) pasta.mkdirs()
        return File(pasta, validarNomeArquivoSeguro(nome))
    }

    private fun lerArquivoFatiado(nome: String): String? {
        if (nome.isBlank()) return null
        val arq = arquivoFatiado(nome)
        val bak = File(arq.parentFile, "${arq.name}.bak")
        val raw = SecureVaultCrypto.lerTextoGzipOuPlano(arq, bak) ?: return null
        return decifrarPayloadOuPlano(raw)
    }

    private fun gravarArquivoFatiadoAtomico(nome: String, conteudo: String): Boolean {
        if (nome.isBlank()) return false
        val arq = arquivoFatiado(nome)
        val bak = File(arq.parentFile, "${arq.name}.bak")
        val tmp = File(arq.parentFile, "${arq.name}.tmp")
        val payloadFinal = cifrarPayloadAes(conteudo)
        return try {
            arq.parentFile?.mkdirs()
            FileOutputStream(tmp).use { fos ->
                fos.write(payloadFinal.toByteArray(StandardCharsets.UTF_8))
                fos.fd.sync()
            }
            if (arq.exists() && arq.length() > 0L) {
                try {
                    arq.copyTo(bak, overwrite = true)
                } catch (_: Exception) {
                }
            }
            if (arq.exists()) arq.delete()
            if (!tmp.renameTo(arq)) {
                tmp.copyTo(arq, overwrite = true)
                tmp.delete()
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun cifrarPayloadAes(valor: String): String {
        val key = SecureVaultCrypto.obterOuCriarChaveKeystore()
        if (key != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(Cipher.ENCRYPT_MODE, key)
                val iv = cipher.iv
                val cipherBytes = cipher.doFinal(valor.toByteArray(StandardCharsets.UTF_8))
                val combinada = ByteArray(1 + iv.size + cipherBytes.size)
                combinada[0] = iv.size.toByte()
                System.arraycopy(iv, 0, combinada, 1, iv.size)
                System.arraycopy(cipherBytes, 0, combinada, 1 + iv.size, cipherBytes.size)
                return "ENC1:" + Base64.encodeToString(combinada, Base64.NO_WRAP)
            } catch (_: Exception) {
                return valor
            }
        }
        return valor
    }

    private fun decifrarPayloadOuPlano(raw: String): String? {
        if (!raw.startsWith("ENC1:")) return raw
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        val key = SecureVaultCrypto.obterOuCriarChaveKeystore() ?: return null
        return try {
            val data = Base64.decode(raw.substring(5), Base64.DEFAULT)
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

    private fun verificarAutenticacaoDispositivoDisponivel(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val bm = getSystemService(BiometricManager::class.java)
                val status = bm?.canAuthenticate(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK or
                        BiometricManager.Authenticators.DEVICE_CREDENTIAL
                )
                if (status == BiometricManager.BIOMETRIC_SUCCESS) return true
            }
            val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                km?.isDeviceSecure == true
            } else {
                km?.isKeyguardSecure == true
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun autenticarComDispositivo(
        titulo: String,
        subtitulo: String,
        result: MethodChannel.Result
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val builder = BiometricPrompt.Builder(this)
                    .setTitle(titulo)
                    .setSubtitle(subtitulo)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    builder.setAllowedAuthenticators(
                        BiometricManager.Authenticators.BIOMETRIC_WEAK or
                            BiometricManager.Authenticators.DEVICE_CREDENTIAL
                    )
                } else {
                    @Suppress("DEPRECATION")
                    builder.setDeviceCredentialAllowed(true)
                }
                val prompt = builder.build()
                var respondido = false
                prompt.authenticate(
                    CancellationSignal(),
                    mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(authResult: BiometricPrompt.AuthenticationResult?) {
                            if (!respondido) {
                                respondido = true
                                result.success(true)
                            }
                        }

                        override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                            if (!respondido) {
                                respondido = true
                                result.success(false)
                            }
                        }
                    }
                )
                return
            } catch (_: Exception) {
                // Fallback para KeyguardManager abaixo
            }
        }
        try {
            val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            @Suppress("DEPRECATION")
            val intent = km?.createConfirmDeviceCredentialIntent(titulo, subtitulo)
            if (intent != null) {
                pendingDeviceAuthResult = result
                startActivityForResult(intent, REQ_DEVICE_AUTH)
            } else {
                result.success(false)
            }
        } catch (_: Exception) {
            result.success(false)
        }
    }

    private fun arquivoCofreExterno(): File = File(pastaCofreExterno(), "cofre_dispositivo.json.gz")

    private fun arquivoCofreExternoBak(): File = File(pastaCofreExterno(), "cofre_dispositivo.bak.json.gz")

    private fun temPermissaoArmazenamento(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }
    }

    private fun solicitarPermissaoArmazenamentoNativa(result: MethodChannel.Result) {
        if (temPermissaoArmazenamento()) {
            result.success(true)
            return
        }
        pendingStoragePermResult = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                    data = Uri.parse("package:$packageName")
                }
                startActivityForResult(intent, REQ_MANAGE_STORAGE)
            } catch (_: Exception) {
                try {
                    val intent = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
                    startActivityForResult(intent, REQ_MANAGE_STORAGE)
                } catch (_: Exception) {
                    pendingStoragePermResult = null
                    result.success(false)
                }
            }
        } else {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.WRITE_EXTERNAL_STORAGE,
                    Manifest.permission.READ_EXTERNAL_STORAGE
                ),
                REQ_LEGACY_STORAGE
            )
        }
    }

    private fun modeloDispositivo(): String {
        val fab = (Build.MANUFACTURER ?: "").trim()
        val mod = (Build.MODEL ?: "").trim()
        if (fab.isEmpty()) return mod.ifEmpty { "Android" }
        return if (mod.lowercase(Locale.ROOT).startsWith(fab.lowercase(Locale.ROOT))) {
            mod
        } else {
            "$fab $mod"
        }
    }

    private fun obterMapaInfoDispositivo(): Map<String, Any> {
        val interno = arquivoCofreInterno()
        val externo = arquivoCofreExterno()
        val tamInt = if (interno.exists()) interno.length() else 0L
        val perm = temPermissaoArmazenamento()
        val tamExt = if (perm && externo.exists()) externo.length() else 0L
        return mapOf(
            "modelo" to modeloDispositivo(),
            "sdkInt" to Build.VERSION.SDK_INT,
            "temPermissaoArmazenamento" to perm,
            "caminhoCofre" to externo.absolutePath,
            "tamanhoBytesInterno" to tamInt,
            "tamanhoBytesExterno" to tamExt,
            "iconeAtivo" to obterIconeAtivoId()
        )
    }

    private fun iniciarExportBackupSaf(json: String, nomeSugerido: String, result: MethodChannel.Result) {
        try {
            pendingSafResult = result
            pendingBackupJson = json
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/json"
                putExtra(Intent.EXTRA_TITLE, nomeSugerido)
            }
            startActivityForResult(intent, REQ_EXPORT_BACKUP_SAF)
        } catch (_: Exception) {
            pendingSafResult = null
            pendingBackupJson = null
            result.success(false)
        }
    }

    private fun iniciarImportBackupSaf(result: MethodChannel.Result) {
        try {
            pendingSafResult = result
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
            }
            startActivityForResult(intent, REQ_IMPORT_BACKUP_SAF)
        } catch (_: Exception) {
            pendingSafResult = null
            result.success(null)
        }
    }

    // ==================== TROCA DE ÍCONE DO APLICATIVO ====================

    private fun aplicarIconeApp(iconeId: String): Boolean {
        val alvoAlias = iconesAliases[iconeId] ?: return false
        return try {
            val pm = packageManager
            val alvoComp = ComponentName(packageName, "$packageName$alvoAlias")
            pm.setComponentEnabledSetting(
                alvoComp,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )
            for ((id, alias) in iconesAliases) {
                if (id == iconeId) continue
                val comp = ComponentName(packageName, "$packageName$alias")
                pm.setComponentEnabledSetting(
                    comp,
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP
                )
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun obterIconeAtivoId(): String {
        val pm = packageManager
        for ((id, alias) in iconesAliases) {
            if (id == "msgas_chama") continue
            val comp = ComponentName(packageName, "$packageName$alias")
            val st = pm.getComponentEnabledSetting(comp)
            if (st == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                return id
            }
        }
        return "msgas_chama"
    }

    // ==================== EXPORTAÇÃO XLSX REAL (OPENXML ZIP) ====================

    private fun compartilharArquivoViaProvider(caminho: String, mimeType: String, titulo: String): Boolean {
        return try {
            val file = File(caminho)
            if (!file.exists()) return false
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, titulo))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun lerOrientacaoExifArquivo(arquivo: File): Int {
        return try {
            ExifInterface(arquivo.absolutePath).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }
    }

    private fun aplicarOrientacaoExif(original: Bitmap, orientation: Int): Bitmap {
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.postRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.postRotate(270f)
                matrix.postScale(-1f, 1f)
            }
            else -> return original
        }
        val rotacionado = Bitmap.createBitmap(
            original,
            0,
            0,
            original.width,
            original.height,
            matrix,
            true
        )
        if (rotacionado !== original) {
            original.recycle()
        }
        return rotacionado
    }

    private fun normalizarArquivoFotoExif(
        origem: File,
        destino: File,
        maxLado: Int = 2048,
        qualidade: Int = 88
    ): Boolean {
        val orientacao = lerOrientacaoExifArquivo(origem)
        if (orientacao == ExifInterface.ORIENTATION_NORMAL ||
            orientacao == ExifInterface.ORIENTATION_UNDEFINED
        ) {
            return false
        }
        var bmp: Bitmap? = null
        var orientado: Bitmap? = null
        var escalado: Bitmap? = null
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(origem.absolutePath, bounds)
            var sampleSize = 1
            val maior = max(bounds.outWidth, bounds.outHeight)
            while (maior / sampleSize > maxLado * 2) {
                sampleSize *= 2
            }
            val opts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
            bmp = BitmapFactory.decodeFile(origem.absolutePath, opts) ?: return false
            orientado = aplicarOrientacaoExif(bmp, orientacao)
            val maxDim = max(orientado.width, orientado.height)
            escalado = if (maxDim > maxLado) {
                val scale = maxLado.toFloat() / maxDim.toFloat()
                val w = (orientado.width * scale).roundToInt().coerceAtLeast(1)
                val h = (orientado.height * scale).roundToInt().coerceAtLeast(1)
                Bitmap.createScaledBitmap(orientado, w, h, true)
            } else {
                orientado
            }
            destino.parentFile?.mkdirs()
            FileOutputStream(destino).use { fos ->
                escalado.compress(Bitmap.CompressFormat.JPEG, qualidade, fos)
            }
            try {
                val exifDest = ExifInterface(destino.absolutePath)
                exifDest.setAttribute(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL.toString()
                )
                exifDest.saveAttributes()
            } catch (_: Exception) {
            }
            destino.exists() && destino.length() > 0L
        } catch (_: Exception) {
            false
        } finally {
            try {
                if (escalado != null && escalado !== orientado && !escalado.isRecycled) escalado.recycle()
                if (orientado != null && orientado !== bmp && !orientado.isRecycled) orientado.recycle()
                if (bmp != null && !bmp.isRecycled) bmp.recycle()
            } catch (_: Exception) {
            }
        }
    }

    private fun normalizarFotoExifLocal(caminhoOrigem: String): String {
        if (caminhoOrigem.isBlank()) return caminhoOrigem
        val orig = File(caminhoOrigem)
        if (!orig.exists() || orig.length() <= 0L) return caminhoOrigem
        val destino = File(
            cacheDir,
            "exif_norm_${System.currentTimeMillis()}_${orig.nameWithoutExtension}.jpg"
        )
        return if (normalizarArquivoFotoExif(orig, destino)) {
            destino.absolutePath
        } else {
            caminhoOrigem
        }
    }

    private fun salvarFotoLocalOs(caminhoOrigem: String, woNo: Int, itemId: Int): String {
        if (caminhoOrigem.isBlank()) return ""
        return try {
            val orig = File(caminhoOrigem)
            if (!orig.exists() || orig.length() <= 0L) return caminhoOrigem
            val pasta = File(filesDir, "fotos_os")
            if (!pasta.exists()) pasta.mkdirs()
            val extRaw = orig.extension.lowercase(Locale.ROOT)
            val ext = if (extRaw in setOf("jpg", "jpeg", "png", "webp")) extRaw else "jpg"
            val sufId = if (itemId > 0) itemId.toString() else System.currentTimeMillis().toString()
            val destino = File(pasta, "OS_${woNo}_foto_${sufId}.$ext")
            if (orig.absolutePath != destino.absolutePath) {
                val normalizou = ext in setOf("jpg", "jpeg") && normalizarArquivoFotoExif(orig, destino)
                if (!normalizou) {
                    FileInputStream(orig).use { input ->
                        FileOutputStream(destino).use { output ->
                            input.copyTo(output)
                        }
                    }
                }
            }
            if (destino.exists() && destino.length() > 0L) destino.absolutePath else caminhoOrigem
        } catch (_: Exception) {
            caminhoOrigem
        }
    }

    private fun compartilharParaTeams(
        texto: String,
        caminhosFotos: List<String>,
        titulo: String
    ): Map<String, Any> {
        val uris = ArrayList<Uri>()
        try {
            val cm = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
            if (cm != null && texto.isNotEmpty()) {
                cm.setPrimaryClip(ClipData.newPlainText(titulo, texto))
            }

            for (caminho in caminhosFotos) {
                if (caminho.isBlank()) continue
                val file = File(caminho)
                if (!file.exists() || file.length() <= 0L) continue
                val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
                uris.add(uri)
            }

            fun montarIntent(pacoteAlvo: String?): Intent {
                val intent = if (uris.isEmpty()) {
                    Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_SUBJECT, titulo)
                        putExtra(Intent.EXTRA_TEXT, texto)
                    }
                } else if (uris.size == 1) {
                    Intent(Intent.ACTION_SEND).apply {
                        type = "image/*"
                        putExtra(Intent.EXTRA_SUBJECT, titulo)
                        putExtra(Intent.EXTRA_TEXT, texto)
                        putExtra(Intent.EXTRA_STREAM, uris[0])
                        clipData = ClipData.newUri(contentResolver, titulo, uris[0])
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                } else {
                    Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                        type = "image/*"
                        putExtra(Intent.EXTRA_SUBJECT, titulo)
                        putExtra(Intent.EXTRA_TEXT, texto)
                        putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                        val clip = ClipData.newUri(contentResolver, titulo, uris[0])
                        for (i in 1 until uris.size) {
                            clip.addItem(ClipData.Item(uris[i]))
                        }
                        clipData = clip
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                }
                if (pacoteAlvo != null) {
                    intent.setPackage(pacoteAlvo)
                }
                return intent
            }

            val teamsPkg = "com.microsoft.teams"
            val intentTeams = montarIntent(teamsPkg)
            if (intentTeams.resolveActivity(packageManager) != null) {
                startActivity(intentTeams)
                return mapOf(
                    "ok" to true,
                    "abriuTeamsDireto" to true,
                    "qtdFotos" to uris.size
                )
            }

            val intentChooser = Intent.createChooser(montarIntent(null), titulo)
            startActivity(intentChooser)
            return mapOf(
                "ok" to true,
                "abriuTeamsDireto" to false,
                "qtdFotos" to uris.size
            )
        } catch (e: Exception) {
            return mapOf(
                "ok" to false,
                "erro" to (e.message ?: "Falha ao compartilhar para o Teams"),
                "qtdFotos" to uris.size
            )
        }
    }

    override fun onResume() {
        super.onResume()
        suprimirPipPorIntentExterno = false
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (!modoFocoArmado || !modoFocoPipArmado || suprimirPipPorIntentExterno) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)
        ) {
            try {
                val builder = PictureInPictureParams.Builder()
                    .setAspectRatio(Rational(16, 9))
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    builder.setSeamlessResizeEnabled(true)
                }
                enterPictureInPictureMode(builder.build())
            } catch (_: Exception) {
            }
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        try {
            modoFocoChannel?.invokeMethod("pipMudou", mapOf("emPip" to isInPictureInPictureMode))
        } catch (_: Exception) {
        }
    }

}

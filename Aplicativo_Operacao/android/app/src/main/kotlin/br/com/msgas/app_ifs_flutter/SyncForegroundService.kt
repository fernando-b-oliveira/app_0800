package br.com.msgas.app_ifs_flutter

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

class SyncForegroundService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val autoStopRunnable = Runnable {
        Log.d(TAG, "Timeout de segurança de sync em segundo plano atingido; encerrando serviço.")
        encerrarLimpo()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            encerrarLimpo()
            return START_NOT_STICKY
        }

        val modoFoco = intent?.getBooleanExtra(EXTRA_MODO_FOCO, false) == true
        val tituloFoco = intent?.getStringExtra(EXTRA_TITULO).orEmpty()
        val subtituloFoco = intent?.getStringExtra(EXTRA_SUBTITULO).orEmpty()

        garantirCanal()
        val notif = criarNotificacao(modoFoco, tituloFoco, subtituloFoco)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIF_ID,
                    notif,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                )
            } else {
                startForeground(NOTIF_ID, notif)
            }
        } catch (e: Exception) {
            Log.w(TAG, "Falha ao promover serviço para foreground: ${e.message}")
            stopSelf()
            return START_NOT_STICKY
        }

        handler.removeCallbacks(autoStopRunnable)
        if (!modoFoco) {
            handler.postDelayed(autoStopRunnable, MAX_SYNC_DURATION_MS)
        }
        return if (modoFoco) START_STICKY else START_NOT_STICKY
    }

    private fun encerrarLimpo() {
        handler.removeCallbacks(autoStopRunnable)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (e: Exception) {
            Log.d(TAG, "Ignorando erro ao remover notificação foreground: ${e.message}")
        }
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(autoStopRunnable)
        super.onDestroy()
    }

    private fun garantirCanal() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        val canal = NotificationChannel(
            CHANNEL_ID,
            "Sincronização de OS e 1º Ponto",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Mantém o envio de OS e 1º ponto ativo com a tela apagada até concluir."
            setShowBadge(false)
        }
        nm.createNotificationChannel(canal)
    }

    private fun criarNotificacao(modoFoco: Boolean = false, tituloFoco: String = "", subtituloFoco: String = ""): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val pendingIntent = if (launchIntent != null) {
            PendingIntent.getActivity(this, 102, launchIntent, piFlags)
        } else {
            null
        }
        val titulo = if (modoFoco) {
            if (tituloFoco.isNotBlank()) "Em Foco · $tituloFoco" else "MSGÁS · Tarefa em Foco"
        } else {
            "MSGÁS · Enviando no bolso"
        }
        val texto = if (modoFoco) {
            if (subtituloFoco.isNotBlank()) "$subtituloFoco · Proteção ativa em 2º plano" else "Proteção ativa em 2º plano — toque para retornar"
        } else {
            "Sincronizando OS / 1º ponto com o IFS10..."
        }
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(titulo)
            .setContentText(texto)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(if (modoFoco) NotificationCompat.PRIORITY_DEFAULT else NotificationCompat.PRIORITY_LOW)
            .apply { if (pendingIntent != null) setContentIntent(pendingIntent) }
            .build()
    }

    companion object {
        private const val TAG = "SyncFgService"
        private const val CHANNEL_ID = "msgas_sync_bolso"
        private const val NOTIF_ID = 41002
        private const val MAX_SYNC_DURATION_MS = 90_000L
        private const val ACTION_STOP = "br.com.msgas.app_ifs_flutter.STOP_SYNC_FG"
        private const val EXTRA_MODO_FOCO = "modo_foco"
        private const val EXTRA_TITULO = "foco_titulo"
        private const val EXTRA_SUBTITULO = "foco_subtitulo"

        fun iniciar(context: Context) {
            try {
                val intent = Intent(context, SyncForegroundService::class.java)
                ContextCompat.startForegroundService(context, intent)
            } catch (e: Exception) {
                Log.d(TAG, "Não foi possível iniciar SyncForegroundService: ${e.message}")
            }
        }

        fun iniciarFoco(context: Context, titulo: String, subtitulo: String) {
            try {
                val intent = Intent(context, SyncForegroundService::class.java).apply {
                    putExtra(EXTRA_MODO_FOCO, true)
                    putExtra(EXTRA_TITULO, titulo)
                    putExtra(EXTRA_SUBTITULO, subtitulo)
                }
                ContextCompat.startForegroundService(context, intent)
            } catch (e: Exception) {
                Log.d(TAG, "Não foi possível iniciar SyncForegroundService em Modo Foco: ${e.message}")
            }
        }

        fun parar(context: Context) {
            try {
                context.stopService(Intent(context, SyncForegroundService::class.java))
            } catch (e: Exception) {
                Log.d(TAG, "Não foi possível parar SyncForegroundService: ${e.message}")
            }
        }
    }
}

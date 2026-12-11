package br.com.msgas.app_ifs_flutter

import android.Manifest
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

object DevicePowerNotificationHelper {
    const val CHANNEL_OS_ID = "msgas_os_confirmacoes"

    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var estavaSemRede = false
    private var ultimoAvisoRedeMs = 0L

    fun estaSemRestricaoBateria(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return true
        }
        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return false
        return pm.isIgnoringBatteryOptimizations(context.packageName)
    }

    fun solicitarSemRestricaoBateria(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return true
        }
        if (!estaSemRestricaoBateria(activity)) {
            try {
                val intent = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:${activity.packageName}")
                )
                activity.startActivity(intent)
                return true
            } catch (_: Exception) {
            }
            try {
                activity.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                return true
            } catch (_: Exception) {
            }
        }
        return abrirDetalhesApp(activity)
    }

    fun notificacoesPermitidas(context: Context): Boolean {
        val habilitadoSistema = NotificationManagerCompat.from(context).areNotificationsEnabled()
        if (!habilitadoSistema) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            return ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        }
        return true
    }

    fun abrirConfiguracoesNotificacao(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                }
                activity.startActivity(intent)
                return true
            } catch (_: Exception) {
            }
        }
        return abrirDetalhesApp(activity)
    }

    private fun abrirDetalhesApp(activity: Activity): Boolean {
        return try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:${activity.packageName}")
            )
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    fun garantirCanalNotificacao(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val existente = nm.getNotificationChannel(CHANNEL_OS_ID)
        if (existente != null) return
        val canal = NotificationChannel(
            CHANNEL_OS_ID,
            "Confirmações de OS e Sincronização",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Avisos no topo quando uma OS é aberta ou sincronizada no IFS10"
            enableVibration(true)
        }
        nm.createNotificationChannel(canal)
    }

    fun mostrarNotificacao(
        context: Context,
        id: Int,
        titulo: String,
        corpo: String,
        subTexto: String?,
        prioridadeAlta: Boolean
    ): Boolean {
        if (!notificacoesPermitidas(context)) return false
        garantirCanalNotificacao(context)

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pendingIntent = PendingIntent.getActivity(context, id, launchIntent, flags)

        val builder = NotificationCompat.Builder(context, CHANNEL_OS_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(titulo)
            .setContentText(corpo)
            .setStyle(NotificationCompat.BigTextStyle().bigText(corpo))
            .setPriority(
                if (prioridadeAlta) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_DEFAULT
            )
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setAutoCancel(true)
            .setDefaults(NotificationCompat.DEFAULT_SOUND or NotificationCompat.DEFAULT_VIBRATE)
            .setContentIntent(pendingIntent)

        if (!subTexto.isNullOrBlank()) {
            builder.setSubText(subTexto)
        }

        return try {
            NotificationManagerCompat.from(context).notify(id, builder.build())
            true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    fun registrarMonitorRede(context: Context, onRedeDisponivel: () -> Unit) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
        desregistrarMonitorRede(context)

        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onLost(network: Network) {
                estavaSemRede = true
            }

            override fun onAvailable(network: Network) {
                val caps = cm.getNetworkCapabilities(network)
                if (caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true) {
                    tentarDisparar(onRedeDisponivel)
                }
            }

            override fun onCapabilitiesChanged(network: Network, networkCapabilities: NetworkCapabilities) {
                if (networkCapabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)) {
                    tentarDisparar(onRedeDisponivel)
                }
            }
        }
        try {
            cm.registerDefaultNetworkCallback(cb)
            networkCallback = cb
        } catch (_: Exception) {
            networkCallback = null
        }
    }

    @Synchronized
    private fun tentarDisparar(onRedeDisponivel: () -> Unit) {
        val agora = System.currentTimeMillis()
        if (!estavaSemRede && ultimoAvisoRedeMs != 0L) return
        if (ultimoAvisoRedeMs != 0L && (agora - ultimoAvisoRedeMs) < 4000L) return
        estavaSemRede = false
        ultimoAvisoRedeMs = agora
        onRedeDisponivel()
    }

    fun desregistrarMonitorRede(context: Context) {
        val cb = networkCallback ?: return
        networkCallback = null
        try {
            val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            cm?.unregisterNetworkCallback(cb)
        } catch (_: Exception) {
        }
    }
}

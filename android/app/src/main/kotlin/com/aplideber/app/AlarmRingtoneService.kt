package com.aplideber.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import java.io.File

/**
 * Servicio en primer plano que hace sonar la alarma en bucle con el uso
 * USAGE_ALARM (suena aunque el teléfono esté en modo silencio de notificaciones),
 * mantiene la CPU despierta con un WakeLock y lanza la pantalla de alarma
 * (AlarmRingActivity) mediante un full-screen intent.
 */
class AlarmRingtoneService : Service() {
  private var player: MediaPlayer? = null
  private var wakeLock: PowerManager.WakeLock? = null
  private var currentId = -1
  private val handler = Handler(Looper.getMainLooper())
  private val autoStop = Runnable {
    stopAlert()
    stopSelf()
  }

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    if (intent?.action == AlarmScheduler.ACTION_STOP) {
      val requestedId = intent.getIntExtra(AlarmScheduler.EXTRA_ID, -1)
      if (requestedId == -1 || requestedId == currentId) {
        stopAlert()
        stopSelf()
      }
      return START_NOT_STICKY
    }

    // Si ya sonaba otra alarma, la nueva la reemplaza.
    stopPlayback()
    currentId = intent?.getIntExtra(AlarmScheduler.EXTRA_ID, startId) ?: startId
    acquireWakeLock()
    createChannel(this)
    val notification = buildNotification(intent)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
      startForeground(
        notificationId(currentId),
        notification,
        ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
      )
    } else {
      startForeground(notificationId(currentId), notification)
    }
    isRinging = true
    startRingtone(intent)
    handler.removeCallbacks(autoStop)
    handler.postDelayed(autoStop, AUTO_STOP_MS)
    return START_NOT_STICKY
  }

  private fun acquireWakeLock() {
    if (wakeLock?.isHeld == true) return
    val power = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
    wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ApliDeber:AlarmRinging").apply {
      setReferenceCounted(false)
      acquire(AUTO_STOP_MS + 30_000L)
    }
  }

  private fun buildNotification(intent: Intent?): Notification {
    val title = intent?.getStringExtra(AlarmScheduler.EXTRA_TITLE)?.ifBlank { null }
      ?: "Alarma de tarea"
    val body = intent?.getStringExtra(AlarmScheduler.EXTRA_BODY)?.ifBlank { null }
      ?: "Es hora de tu tarea."
    return buildAlarmNotification(this, currentId, title, body, ongoing = true)
  }

  private fun startRingtone(intent: Intent?) {
    val sound = intent?.getBooleanExtra(AlarmScheduler.EXTRA_SOUND, true) != false
    val vibration = intent?.getBooleanExtra(AlarmScheduler.EXTRA_VIBRATION, true) != false
    val tone = intent?.getStringExtra(AlarmScheduler.EXTRA_TONE)?.ifBlank { null } ?: "alarma"
    val path = intent?.getStringExtra(AlarmScheduler.EXTRA_PATH)

    if (sound && tone != "silencioso") {
      val candidates = mutableListOf<Uri>()
      if (!path.isNullOrBlank() && File(path).exists()) candidates.add(Uri.fromFile(File(path)))
      if (tone != "custom") {
        candidates.add(Uri.parse("android.resource://$packageName/raw/$tone"))
      }
      candidates.add(Uri.parse("android.resource://$packageName/raw/alarma"))
      RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)?.let { candidates.add(it) }
      for (uri in candidates) {
        if (playLooping(uri)) break
      }
    }
    if (vibration) {
      val rawPattern = intent?.getLongArrayExtra(AlarmScheduler.EXTRA_PATTERN)
        ?.takeIf { it.isNotEmpty() }
        ?: longArrayOf(0, 450, 200, 450, 200, 900)
      vibrate(rawPattern)
    }
  }

  private fun playLooping(uri: Uri): Boolean =
    try {
      val mediaPlayer = MediaPlayer()
      mediaPlayer.setDataSource(applicationContext, uri)
      mediaPlayer.setAudioAttributes(
        AudioAttributes.Builder()
          .setUsage(AudioAttributes.USAGE_ALARM)
          .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
          .build(),
      )
      mediaPlayer.isLooping = true
      mediaPlayer.prepare()
      mediaPlayer.start()
      player = mediaPlayer
      true
    } catch (error: Exception) {
      android.util.Log.e(TAG, "No se pudo reproducir $uri", error)
      false
    }

  private fun getVibrator(): Vibrator? =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
        ?.defaultVibrator
    } else {
      @Suppress("DEPRECATION")
      getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
    }

  private fun vibrate(pattern: LongArray) {
    val vibrator = getVibrator() ?: return
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
    } else {
      @Suppress("DEPRECATION")
      vibrator.vibrate(pattern, 0)
    }
  }

  private fun stopPlayback() {
    player?.let { mediaPlayer ->
      try {
        if (mediaPlayer.isPlaying) mediaPlayer.stop()
        mediaPlayer.release()
      } catch (error: Exception) {
        android.util.Log.e(TAG, "No se pudo detener la alarma en segundo plano", error)
      }
    }
    player = null
    getVibrator()?.cancel()
  }

  private fun stopAlert() {
    handler.removeCallbacks(autoStop)
    stopPlayback()
    isRinging = false
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
      stopForeground(STOP_FOREGROUND_REMOVE)
    } else {
      @Suppress("DEPRECATION")
      stopForeground(true)
    }
    wakeLock?.let { if (it.isHeld) it.release() }
    wakeLock = null
    sendBroadcast(Intent(ACTION_RINGING_STOPPED).setPackage(packageName))
  }

  override fun onDestroy() {
    stopAlert()
    super.onDestroy()
  }

  companion object {
    private const val TAG = "AlarmRingtoneService"

    /** Canal nuevo con IMPORTANCE_HIGH: los canales no se pueden modificar una vez creados. */
    const val CHANNEL_ID = "aplideber_alarm_ring_v2"
    const val ACTION_RINGING_STOPPED = "com.aplideber.app.ALARM_RINGING_STOPPED"

    /** Deja de sonar sola a los 5 minutos si nadie la detiene. */
    private const val AUTO_STOP_MS = 5 * 60 * 1000L

    @Volatile
    var isRinging: Boolean = false
      private set

    private fun notificationId(id: Int) = 700_000 + (id and 0xFFFFF)

    fun createChannel(context: Context) {
      if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
      val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
      if (manager.getNotificationChannel(CHANNEL_ID) != null) return
      val channel = NotificationChannel(
        CHANNEL_ID,
        "Alarmas de tareas",
        NotificationManager.IMPORTANCE_HIGH,
      ).apply {
        description = "Alarma que suena a la hora de la tarea aunque la app esté cerrada."
        // El sonido lo reproduce el servicio en bucle; el canal va en silencio.
        setSound(null, null)
        enableVibration(false)
        setBypassDnd(true)
        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
      }
      manager.createNotificationChannel(channel)
    }

    fun buildAlarmNotification(
      context: Context,
      id: Int,
      title: String,
      body: String,
      ongoing: Boolean,
    ): Notification {
      val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
      val ringIntent = Intent(context, AlarmRingActivity::class.java).apply {
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
        putExtra(AlarmScheduler.EXTRA_ID, id)
        putExtra(AlarmScheduler.EXTRA_TITLE, title)
        putExtra(AlarmScheduler.EXTRA_BODY, body)
      }
      val ringPending = PendingIntent.getActivity(context, id, ringIntent, flags)

      val stopIntent = Intent(context, AlarmReceiver::class.java).apply {
        action = AlarmScheduler.ACTION_STOP
        putExtra(AlarmScheduler.EXTRA_ID, id)
      }
      val stopPending = PendingIntent.getBroadcast(context, id, stopIntent, flags)

      val builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
          Notification.Builder(context, CHANNEL_ID)
        } else {
          @Suppress("DEPRECATION")
          Notification.Builder(context)
            .setPriority(Notification.PRIORITY_MAX)
            .setDefaults(Notification.DEFAULT_ALL)
        }
      return builder
        .setSmallIcon(R.drawable.ic_stat_notify)
        .setContentTitle(title)
        .setContentText(body)
        .setStyle(Notification.BigTextStyle().bigText(body))
        .setContentIntent(ringPending)
        .setFullScreenIntent(ringPending, true)
        .setOngoing(ongoing)
        .setAutoCancel(!ongoing)
        .setVisibility(Notification.VISIBILITY_PUBLIC)
        .setCategory(Notification.CATEGORY_ALARM)
        .addAction(android.R.drawable.ic_lock_idle_alarm, "Detener", stopPending)
        .build()
    }

    /** Si Android no deja iniciar el servicio, al menos mostramos la alarma. */
    fun postFallbackNotification(context: Context, source: Intent) {
      try {
        createChannel(context)
        val id = source.getIntExtra(AlarmScheduler.EXTRA_ID, 0)
        val title = source.getStringExtra(AlarmScheduler.EXTRA_TITLE) ?: "Alarma de tarea"
        val body = source.getStringExtra(AlarmScheduler.EXTRA_BODY) ?: "Es hora de tu tarea."
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(notificationId(id), buildAlarmNotification(context, id, title, body, ongoing = false))
      } catch (error: Exception) {
        android.util.Log.e(TAG, "No se pudo mostrar la notificación de alarma", error)
      }
    }
  }
}

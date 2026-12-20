package com.aplideber.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import java.io.File

class AlarmRingtoneService : Service() {
  private var player: MediaPlayer? = null
  private var currentId = -1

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

    currentId = intent?.getIntExtra(AlarmScheduler.EXTRA_ID, startId) ?: startId
    createChannel()
    startForeground(
      maxOf(1, currentId),
      buildNotification(intent),
    )
    startRingtone(intent)
    return START_NOT_STICKY
  }

  private fun createChannel() {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
    val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    if (manager.getNotificationChannel(CHANNEL_ID) != null) return
    val channel = NotificationChannel(
      CHANNEL_ID,
      "Alarmas de tareas",
      NotificationManager.IMPORTANCE_MAX,
    ).apply {
      description = "Alarma exacta que suena aunque la app esté cerrada."
      setSound(null, null)
      enableVibration(false)
      lockscreenVisibility = Notification.VISIBILITY_PUBLIC
    }
    manager.createNotificationChannel(channel)
  }

  private fun buildNotification(intent: Intent?): Notification {
    val title = intent?.getStringExtra(AlarmScheduler.EXTRA_TITLE) ?: "Alarma de tarea"
    val body = intent?.getStringExtra(AlarmScheduler.EXTRA_BODY) ?: "Es hora de tu tarea."
    val payload = intent?.getStringExtra(AlarmScheduler.EXTRA_PAYLOAD).orEmpty()
    val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    val openIntent = Intent(this, MainActivity::class.java).apply {
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
      putExtra("alarmPayload", payload)
    }
    val openPending = PendingIntent.getActivity(this, currentId, openIntent, flags)

    val stopIntent = Intent(this, AlarmReceiver::class.java).apply {
      action = AlarmScheduler.ACTION_STOP
      putExtra(AlarmScheduler.EXTRA_ID, currentId)
    }
    val stopPending = PendingIntent.getBroadcast(this, currentId, stopIntent, flags)

    val builder =
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        Notification.Builder(this, CHANNEL_ID)
      } else {
        @Suppress("DEPRECATION")
        Notification.Builder(this)
      }
    return builder
      .setSmallIcon(R.drawable.ic_stat_notify)
      .setContentTitle(title)
      .setContentText(body)
      .setStyle(Notification.BigTextStyle().bigText(body))
      .setContentIntent(openPending)
      .setFullScreenIntent(openPending, true)
      .setOngoing(true)
      .setAutoCancel(false)
      .setVisibility(Notification.VISIBILITY_PUBLIC)
      .setCategory(Notification.CATEGORY_ALARM)
      .setPriority(Notification.PRIORITY_MAX)
      .addAction(android.R.drawable.ic_media_pause, "Detener", stopPending)
      .build()
  }

  private fun startRingtone(intent: Intent?) {
    val sound = intent?.getBooleanExtra(AlarmScheduler.EXTRA_SOUND, true) != false
    val vibration = intent?.getBooleanExtra(AlarmScheduler.EXTRA_VIBRATION, true) != false
    val tone = intent?.getStringExtra(AlarmScheduler.EXTRA_TONE) ?: "alarma"
    val path = intent?.getStringExtra(AlarmScheduler.EXTRA_PATH)

    if (sound && tone != "silencioso") {
      val uri =
        if (!path.isNullOrBlank()) {
          Uri.fromFile(File(path))
        } else {
          Uri.parse("android.resource://$packageName/raw/$tone")
        }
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
      } catch (error: Exception) {
        android.util.Log.e(TAG, "No se pudo reproducir la alarma en segundo plano", error)
      }
    }
    if (vibration) {
      val rawPattern =
        intent?.getLongArrayExtra(AlarmScheduler.EXTRA_PATTERN)
          ?: longArrayOf(0, 450, 200, 450, 200, 900)
      vibrate(rawPattern)
    }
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

  private fun stopAlert() {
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
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
      stopForeground(STOP_FOREGROUND_REMOVE)
    } else {
      @Suppress("DEPRECATION")
      stopForeground(true)
    }
  }

  override fun onDestroy() {
    stopAlert()
    super.onDestroy()
  }

  companion object {
    private const val TAG = "AlarmRingtoneService"
    private const val CHANNEL_ID = "aplideber_exact_alarms"
  }
}

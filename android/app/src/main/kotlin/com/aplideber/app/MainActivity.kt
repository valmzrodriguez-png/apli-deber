package com.aplideber.app

import android.annotation.SuppressLint
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.AlarmClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
  private var player: MediaPlayer? = null

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "start" -> {
            stopAlert()
            val sound = call.argument<Boolean>("sound") ?: true
            val vibration = call.argument<Boolean>("vibration") ?: true
            val tone = call.argument<String>("tone") ?: "alarma"
            val path = call.argument<String>("path")
            val pattern =
              (call.argument<List<Number>>("pattern") ?: DEFAULT_PATTERN)
                .map { it.toLong() }
                .toLongArray()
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
                    .build()
                )
                mediaPlayer.isLooping = true
                mediaPlayer.prepare()
                mediaPlayer.start()
                player = mediaPlayer
              } catch (error: Exception) {
                android.util.Log.e(TAG, "No se pudo reproducir la alarma", error)
              }
            }
            if (vibration) vibrate(pattern)
            result.success(null)
          }
          "stop" -> {
            stopAlert()
            result.success(null)
          }
          "openNotificationSettings" -> {
            if (openNotificationSettings()) {
              result.success(null)
            } else {
              result.error("SETTINGS_ERROR", "No se pudieron abrir los ajustes.", null)
            }
          }
          "openExactAlarmSettings" -> {
            openExactAlarmSettings()
            result.success(null)
          }
          else -> result.notImplemented()
        }
      }
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FocusBlocker.CHANNEL)
      .setMethodCallHandler { call, result ->
        FocusBlocker.handle(applicationContext, call, result)
      }
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_ALARM_CHANNEL)
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "open" -> openSystemAlarm(call, result)
          else -> result.notImplemented()
        }
      }
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AlarmScheduler.CHANNEL)
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "schedule" -> scheduleAlarm(call, result)
          "cancel" -> {
            AlarmScheduler.cancel(
              applicationContext,
              call.argument<Int>("alarmId") ?: 0,
            )
            result.success(null)
          }
          "cancelAll" -> {
            AlarmScheduler.cancelAll(
              applicationContext,
              call.argument<List<Int>>("alarmIds") ?: emptyList(),
            )
            result.success(null)
          }
          "stop" -> {
            AlarmScheduler.stopRingtone(applicationContext)
            result.success(null)
          }
          "permissionState" -> result.success(permissionState())
          "openNotificationSettings" -> result.success(openNotificationSettings())
          "openExactAlarmSettings" -> result.success(openExactAlarmSettings())
          "openFullScreenSettings" -> result.success(openFullScreenSettings())
          "requestIgnoreBatteryOptimizations" ->
            result.success(requestIgnoreBatteryOptimizations())
          else -> result.notImplemented()
        }
      }
  }

  private fun scheduleAlarm(call: MethodCall, result: MethodChannel.Result) {
    val triggerAt = call.argument<Number>("triggerAtMillis")?.toLong() ?: 0L
    if (triggerAt <= System.currentTimeMillis()) {
      result.error("PAST_TIME", "La hora de la alarma ya pasó.", null)
      return
    }
    val args = Bundle().apply {
      putInt(AlarmScheduler.EXTRA_ID, call.argument<Int>("alarmId") ?: 0)
      putLong(AlarmScheduler.EXTRA_TRIGGER_AT, triggerAt)
      putString(AlarmScheduler.EXTRA_TITLE, call.argument<String>("title"))
      putString(AlarmScheduler.EXTRA_BODY, call.argument<String>("body"))
      putString(AlarmScheduler.EXTRA_PAYLOAD, call.argument<String>("payload"))
      putBoolean(AlarmScheduler.EXTRA_SOUND, call.argument<Boolean>("sound") ?: true)
      putBoolean(AlarmScheduler.EXTRA_VIBRATION, call.argument<Boolean>("vibration") ?: true)
      putString(AlarmScheduler.EXTRA_TONE, call.argument<String>("tone") ?: "alarma")
      putString(AlarmScheduler.EXTRA_PATH, call.argument<String>("path"))
      putLongArray(
        AlarmScheduler.EXTRA_PATTERN,
        (call.argument<List<Number>>("pattern") ?: emptyList())
          .map { it.toLong() }
          .toLongArray(),
      )
    }
    try {
      val mode = AlarmScheduler.schedule(applicationContext, args)
      result.success(mapOf("mode" to mode))
    } catch (error: Exception) {
      android.util.Log.e(TAG, "No se pudo programar la alarma", error)
      result.error("SCHEDULE_FAILED", error.message, null)
    }
  }

  // ---------------------------------------------------------------------------
  // Permisos que necesita la alarma interna
  // ---------------------------------------------------------------------------

  private fun permissionState(): Map<String, Boolean> {
    val notificationManager =
      getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    val notifications =
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
        notificationManager.areNotificationsEnabled()
      } else {
        true
      }
    val fullScreen =
      if (Build.VERSION.SDK_INT >= 34) {
        notificationManager.canUseFullScreenIntent()
      } else {
        true
      }
    val power = getSystemService(Context.POWER_SERVICE) as? PowerManager
    val battery =
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
        power?.isIgnoringBatteryOptimizations(packageName) ?: true
      } else {
        true
      }
    return mapOf(
      "notifications" to notifications,
      "exactAlarms" to AlarmScheduler.canScheduleExact(this),
      "fullScreen" to fullScreen,
      "batteryOptimization" to battery,
    )
  }

  private fun tryStart(intent: Intent): Boolean =
    try {
      startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
      true
    } catch (error: Exception) {
      android.util.Log.w(TAG, "No se pudo abrir ${intent.action}", error)
      false
    }

  private fun appDetails(): Intent =
    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))

  private fun openNotificationSettings(): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
      if (tryStart(intent)) return true
    }
    return tryStart(appDetails())
  }

  private fun openExactAlarmSettings(): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM)
        .setData(Uri.parse("package:$packageName"))
      if (tryStart(intent)) return true
    }
    return tryStart(appDetails())
  }

  private fun openFullScreenSettings(): Boolean {
    if (Build.VERSION.SDK_INT >= 34) {
      val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
        .setData(Uri.parse("package:$packageName"))
      if (tryStart(intent)) return true
    }
    return openNotificationSettings()
  }

  @SuppressLint("BatteryLife")
  private fun requestIgnoreBatteryOptimizations(): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
      val request = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
        .setData(Uri.parse("package:$packageName"))
      if (tryStart(request)) return true
      if (tryStart(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))) return true
    }
    return tryStart(appDetails())
  }

  // ---------------------------------------------------------------------------
  // App de Reloj del sistema (AlarmClock.ACTION_SET_ALARM)
  // ---------------------------------------------------------------------------

  private fun openSystemAlarm(call: MethodCall, result: MethodChannel.Result) {
    val hour = call.argument<Int>("hour")
    val minute = call.argument<Int>("minute")
    if (hour == null || minute == null || hour !in 0..23 || minute !in 0..59) {
      result.error("INVALID_TIME", "La hora de la tarea no es válida.", null)
      return
    }
    val label =
      call.argument<String>("label")
        ?.trim()
        ?.take(120)
        ?.ifBlank { "Tarea de ApliDeber" }
        ?: "Tarea de ApliDeber"
    val skipUi = call.argument<Boolean>("skipUi") ?: false

    fun setAlarmIntent(pkg: String?) =
      Intent(AlarmClock.ACTION_SET_ALARM).apply {
        putExtra(AlarmClock.EXTRA_HOUR, hour)
        putExtra(AlarmClock.EXTRA_MINUTES, minute)
        putExtra(AlarmClock.EXTRA_MESSAGE, label)
        putExtra(AlarmClock.EXTRA_SKIP_UI, skipUi)
        putExtra(AlarmClock.EXTRA_VIBRATE, true)
        if (pkg != null) setPackage(pkg)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      }

    // No usamos resolveActivity(): Honor/Huawei, Xiaomi o Samsung a veces
    // devuelven null aunque sí tengan Reloj. Intentamos abrirlo directamente
    // y capturamos ActivityNotFoundException.
    val status = if (skipUi) "created" else "opened"
    if (tryStartClock(setAlarmIntent(null))) {
      result.success(mapOf("status" to status))
      return
    }
    for (pkg in KNOWN_CLOCK_PACKAGES) {
      if (tryStartClock(setAlarmIntent(pkg))) {
        result.success(mapOf("status" to status))
        return
      }
    }
    val list = Intent(AlarmClock.ACTION_SHOW_ALARMS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    if (tryStartClock(list)) {
      result.success(mapOf("status" to "openedList"))
      return
    }
    result.error(
      "NO_CLOCK_APP",
      "No se pudo abrir la app de Reloj de este teléfono.",
      null,
    )
  }

  private fun tryStartClock(intent: Intent): Boolean =
    try {
      startActivity(intent)
      true
    } catch (error: ActivityNotFoundException) {
      false
    } catch (error: SecurityException) {
      android.util.Log.w(TAG, "El Reloj rechazó la petición", error)
      false
    } catch (error: Exception) {
      android.util.Log.e(TAG, "No se pudo abrir la app de Reloj", error)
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

  private fun stopAlert() {
    player?.let { mediaPlayer ->
      try {
        if (mediaPlayer.isPlaying) mediaPlayer.stop()
        mediaPlayer.release()
      } catch (error: Exception) {
        android.util.Log.e(TAG, "No se pudo detener la alarma", error)
      }
    }
    player = null
    getVibrator()?.cancel()
  }

  override fun onDestroy() {
    stopAlert()
    super.onDestroy()
  }

  companion object {
    private const val TAG = "AlarmAlert"
    private const val CHANNEL = "com.aplideber.app/alarm_alert"
    private const val SYSTEM_ALARM_CHANNEL = "com.aplideber.app/system_alarm"
    private val DEFAULT_PATTERN = listOf(0L, 450L, 200L, 450L, 200L, 900L)

    /** Apps de Reloj de los fabricantes más comunes (por si falla el intent implícito). */
    private val KNOWN_CLOCK_PACKAGES = listOf(
      "com.google.android.deskclock",
      "com.android.deskclock",
      "com.sec.android.app.clockpackage",
      "com.hihonor.deskclock",
      "com.huawei.deskclock",
      "com.miui.clock",
      "com.oneplus.deskclock",
      "com.coloros.alarmclock",
      "com.oplus.alarmclock",
      "com.vivo.alarmclock",
      "com.motorola.blur.alarmclock",
      "com.lge.clock",
      "com.asus.deskclock",
      "com.transsion.deskclock",
    )
  }
}

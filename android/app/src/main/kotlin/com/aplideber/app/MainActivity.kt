package com.aplideber.app

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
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
              (call.argument<List<Int>>("pattern") ?: DEFAULT_PATTERN)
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
            val intent =
              Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
              }
            try {
              startActivity(intent)
              result.success(null)
            } catch (error: Exception) {
              result.error("SETTINGS_ERROR", error.message, null)
            }
          }
          "openExactAlarmSettings" -> {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
              val intent =
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                  data = Uri.parse("package:$packageName")
                  addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
              try {
                startActivity(intent)
                result.success(null)
              } catch (error: Exception) {
                result.error("SETTINGS_ERROR", error.message, null)
              }
            } else {
              result.success(null)
            }
          }
          else -> result.notImplemented()
        }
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
    private val DEFAULT_PATTERN = listOf(0L, 450L, 200L, 450L, 200L, 900L)
  }
}

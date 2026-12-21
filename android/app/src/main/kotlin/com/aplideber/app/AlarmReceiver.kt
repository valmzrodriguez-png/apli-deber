package com.aplideber.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class AlarmReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    when (intent.action) {
      AlarmScheduler.ACTION_START -> {
        val id = intent.getIntExtra(AlarmScheduler.EXTRA_ID, -1)
        AlarmScheduler.markFired(context, id)
        val service = Intent(context.applicationContext, AlarmRingtoneService::class.java).apply {
          action = AlarmScheduler.ACTION_START
          replaceExtras(intent.extras)
        }
        try {
          // Las alarmas exactas (setAlarmClock) tienen exención para iniciar
          // servicios en primer plano desde segundo plano (Android 12+).
          if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(service)
          } else {
            context.startService(service)
          }
        } catch (error: Exception) {
          android.util.Log.e("AlarmReceiver", "No se pudo iniciar el servicio de alarma", error)
          AlarmRingtoneService.postFallbackNotification(context, intent)
        }
      }
      AlarmScheduler.ACTION_STOP -> {
        AlarmScheduler.stopRingtone(
          context,
          intent.getIntExtra(AlarmScheduler.EXTRA_ID, -1),
        )
      }
    }
  }
}

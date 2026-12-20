package com.aplideber.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class AlarmReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    when (intent.action) {
      AlarmScheduler.ACTION_START -> {
        val service = Intent(context.applicationContext, AlarmRingtoneService::class.java).apply {
          action = AlarmScheduler.ACTION_START
          replaceExtras(intent.extras)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
          context.startForegroundService(service)
        } else {
          context.startService(service)
        }
      }
      AlarmScheduler.ACTION_STOP -> {
        context.startService(Intent(context.applicationContext, AlarmRingtoneService::class.java).apply {
          action = AlarmScheduler.ACTION_STOP
          replaceExtras(intent.extras)
        })
      }
    }
  }
}

package com.aplideber.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle

object AlarmScheduler {
  const val CHANNEL = "com.aplideber.app/alarm_scheduler"
  const val ACTION_START = "com.aplideber.app.ALARM_START"
  const val ACTION_STOP = "com.aplideber.app.ALARM_STOP"

  const val EXTRA_ID = "alarmId"
  const val EXTRA_TITLE = "title"
  const val EXTRA_BODY = "body"
  const val EXTRA_PAYLOAD = "payload"
  const val EXTRA_SOUND = "sound"
  const val EXTRA_VIBRATION = "vibration"
  const val EXTRA_TONE = "tone"
  const val EXTRA_PATH = "path"
  const val EXTRA_PATTERN = "pattern"
  const val EXTRA_TRIGGER_AT = "triggerAtMillis"

  fun schedule(context: Context, args: Bundle) {
    val id = args.getInt(EXTRA_ID)
    val triggerAt = args.getLong(EXTRA_TRIGGER_AT)
    val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
    val intent = Intent(context.applicationContext, AlarmReceiver::class.java).apply {
      action = ACTION_START
      replaceExtras(args)
    }
    val pending = PendingIntent.getBroadcast(
      context.applicationContext,
      id,
      intent,
      PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
    try {
      when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.M ->
          manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        else -> manager.setExact(AlarmManager.RTC_WAKEUP, triggerAt, pending)
      }
    } catch (error: SecurityException) {
      android.util.Log.w("AlarmScheduler", "Exact alarm denied, using inexact", error)
      manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
    }
  }

  fun cancel(context: Context, id: Int) {
    val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
    val intent = Intent(context.applicationContext, AlarmReceiver::class.java).apply {
      action = ACTION_START
    }
    val pending = PendingIntent.getBroadcast(
      context.applicationContext,
      id,
      intent,
      PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
    manager.cancel(pending)
    context.startService(Intent(context.applicationContext, AlarmRingtoneService::class.java).apply {
      action = ACTION_STOP
      putExtra(EXTRA_ID, id)
    })
  }

  fun cancelAll(context: Context, ids: List<Int>) {
    ids.distinct().forEach { cancel(context, it) }
  }

  fun stopRingtone(context: Context) {
    context.startService(Intent(context.applicationContext, AlarmRingtoneService::class.java).apply {
      action = ACTION_STOP
    })
  }
}

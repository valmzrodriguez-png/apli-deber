package com.aplideber.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import org.json.JSONArray
import org.json.JSONObject

/**
 * Alarmas propias de ApliDeber basadas en AlarmManager.
 *
 * - Usa setAlarmClock(): es el modo que Android trata como "alarma de reloj",
 *   sale de Doze, muestra el icono de alarma en la barra y permite arrancar
 *   el servicio en primer plano que reproduce el sonido.
 * - Guarda cada alarma en SharedPreferences para volver a programarla tras
 *   reiniciar el teléfono o actualizar la app (AlarmManager las borra).
 */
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

  private const val PREFS = "aplideber_native_alarms"
  private const val KEY_ALARMS = "alarms"
  private const val TAG = "AlarmScheduler"

  /** Devuelve "exact" si quedó como alarma exacta o "inexact" si Android lo impidió. */
  fun schedule(context: Context, args: Bundle): String {
    val app = context.applicationContext
    val id = args.getInt(EXTRA_ID)
    val triggerAt = args.getLong(EXTRA_TRIGGER_AT)
    save(app, args)
    return setAlarm(app, id, triggerAt, args)
  }

  private fun setAlarm(context: Context, id: Int, triggerAt: Long, args: Bundle): String {
    val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
      ?: return "inexact"
    val pending = startPendingIntent(context, id, args)
    if (canScheduleExact(context)) {
      try {
        val showIntent = PendingIntent.getActivity(
          context,
          id,
          Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
          PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        manager.setAlarmClock(AlarmManager.AlarmClockInfo(triggerAt, showIntent), pending)
        return "exact"
      } catch (error: SecurityException) {
        android.util.Log.w(TAG, "setAlarmClock denegado, probando setExactAndAllowWhileIdle", error)
      }
      try {
        manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        return "exact"
      } catch (error: SecurityException) {
        android.util.Log.w(TAG, "Alarma exacta denegada, usando modo inexacto", error)
      }
    }
    manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
    return "inexact"
  }

  private fun startPendingIntent(context: Context, id: Int, args: Bundle?): PendingIntent {
    val intent = Intent(context, AlarmReceiver::class.java).apply {
      action = ACTION_START
      if (args != null) replaceExtras(args)
    }
    return PendingIntent.getBroadcast(
      context,
      id,
      intent,
      PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
  }

  fun canScheduleExact(context: Context): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
    val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return false
    return manager.canScheduleExactAlarms()
  }

  fun cancel(context: Context, id: Int) {
    val app = context.applicationContext
    remove(app, id)
    val manager = app.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
    manager.cancel(startPendingIntent(app, id, null))
    stopRingtone(app, id)
  }

  fun cancelAll(context: Context, ids: List<Int>) {
    ids.distinct().forEach { cancel(context, it) }
  }

  fun stopRingtone(context: Context, id: Int = -1) {
    if (!AlarmRingtoneService.isRinging) return
    try {
      context.startService(Intent(context.applicationContext, AlarmRingtoneService::class.java).apply {
        action = ACTION_STOP
        putExtra(EXTRA_ID, id)
      })
    } catch (error: Exception) {
      android.util.Log.w(TAG, "No se pudo detener el servicio de alarma", error)
    }
  }

  /** Vuelve a programar las alarmas guardadas (tras reinicio o actualización). */
  fun rescheduleAll(context: Context) {
    val app = context.applicationContext
    val now = System.currentTimeMillis()
    val all = load(app)
    val keep = JSONArray()
    for (index in 0 until all.length()) {
      val json = all.optJSONObject(index) ?: continue
      val triggerAt = json.optLong(EXTRA_TRIGGER_AT)
      // Si el teléfono estuvo apagado a la hora de la alarma, suena al encender
      // (hasta 1 hora de retraso); si pasó más tiempo, se descarta.
      if (triggerAt < now - 60 * 60 * 1000L) continue
      val args = fromJson(json)
      val at = maxOf(triggerAt, now + 5_000L)
      setAlarm(app, json.optInt(EXTRA_ID), at, args)
      keep.put(json)
    }
    prefs(app).edit().putString(KEY_ALARMS, keep.toString()).apply()
  }

  fun markFired(context: Context, id: Int) = remove(context.applicationContext, id)

  private fun prefs(context: Context) =
    context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

  private fun load(context: Context): JSONArray =
    try {
      JSONArray(prefs(context).getString(KEY_ALARMS, "[]") ?: "[]")
    } catch (error: Exception) {
      JSONArray()
    }

  @Synchronized
  private fun save(context: Context, args: Bundle) {
    val id = args.getInt(EXTRA_ID)
    val next = JSONArray()
    val current = load(context)
    for (index in 0 until current.length()) {
      val item = current.optJSONObject(index) ?: continue
      if (item.optInt(EXTRA_ID) != id) next.put(item)
    }
    next.put(toJson(args))
    prefs(context).edit().putString(KEY_ALARMS, next.toString()).apply()
  }

  @Synchronized
  private fun remove(context: Context, id: Int) {
    val next = JSONArray()
    val current = load(context)
    for (index in 0 until current.length()) {
      val item = current.optJSONObject(index) ?: continue
      if (item.optInt(EXTRA_ID) != id) next.put(item)
    }
    prefs(context).edit().putString(KEY_ALARMS, next.toString()).apply()
  }

  private fun toJson(args: Bundle): JSONObject = JSONObject().apply {
    put(EXTRA_ID, args.getInt(EXTRA_ID))
    put(EXTRA_TRIGGER_AT, args.getLong(EXTRA_TRIGGER_AT))
    put(EXTRA_TITLE, args.getString(EXTRA_TITLE).orEmpty())
    put(EXTRA_BODY, args.getString(EXTRA_BODY).orEmpty())
    put(EXTRA_PAYLOAD, args.getString(EXTRA_PAYLOAD).orEmpty())
    put(EXTRA_SOUND, args.getBoolean(EXTRA_SOUND, true))
    put(EXTRA_VIBRATION, args.getBoolean(EXTRA_VIBRATION, true))
    put(EXTRA_TONE, args.getString(EXTRA_TONE) ?: "alarma")
    put(EXTRA_PATH, args.getString(EXTRA_PATH).orEmpty())
    val pattern = JSONArray()
    args.getLongArray(EXTRA_PATTERN)?.forEach { pattern.put(it) }
    put(EXTRA_PATTERN, pattern)
  }

  private fun fromJson(json: JSONObject): Bundle = Bundle().apply {
    putInt(EXTRA_ID, json.optInt(EXTRA_ID))
    putLong(EXTRA_TRIGGER_AT, json.optLong(EXTRA_TRIGGER_AT))
    putString(EXTRA_TITLE, json.optString(EXTRA_TITLE))
    putString(EXTRA_BODY, json.optString(EXTRA_BODY))
    putString(EXTRA_PAYLOAD, json.optString(EXTRA_PAYLOAD))
    putBoolean(EXTRA_SOUND, json.optBoolean(EXTRA_SOUND, true))
    putBoolean(EXTRA_VIBRATION, json.optBoolean(EXTRA_VIBRATION, true))
    putString(EXTRA_TONE, json.optString(EXTRA_TONE, "alarma"))
    putString(EXTRA_PATH, json.optString(EXTRA_PATH))
    val raw = json.optJSONArray(EXTRA_PATTERN) ?: JSONArray()
    putLongArray(EXTRA_PATTERN, LongArray(raw.length()) { raw.optLong(it) })
  }
}

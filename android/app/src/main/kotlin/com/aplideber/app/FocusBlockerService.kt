package com.aplideber.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.animation.Animation
import android.view.animation.TranslateAnimation
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Modo estudio sin AccessibilityService (que Android marca como "ajuste
 * restringido" en APKs instalados fuera de la Play Store).
 *
 * Servicio en primer plano que cada ~0,7 s mira con [UsageStatsManager] qué
 * app está al frente. Si es una app bloqueada, dibuja encima una capa a
 * pantalla completa (permiso SYSTEM_ALERT_WINDOW) con el gato pidiendo
 * concentración. La capa se quita sola al salir de esa app o al terminar el
 * tiempo, y el servicio se detiene cuando acaba la sesión.
 */
class FocusBlockerService : Service() {
  private val handler = Handler(Looper.getMainLooper())
  private var foregroundPackage = ""
  private var lastQueryAt = 0L
  private var lastEventAt = 0L
  private var overlay: View? = null
  private var remaining: TextView? = null

  private val poll = object : Runnable {
    override fun run() {
      val left = FocusBlocker.endsAt(this@FocusBlockerService) - System.currentTimeMillis()
      if (left <= 0) {
        stopSelf()
        return
      }
      updateForegroundPackage()
      if (FocusBlocker.isBlocked(this@FocusBlockerService, foregroundPackage)) {
        showOverlay()
        // Se relee: el aviso pudo sumar el castigo a la sesión.
        val left = FocusBlocker.endsAt(this@FocusBlockerService) - System.currentTimeMillis()
        remaining?.text = "Quedan %d:%02d de estudio".format(left / 60000, (left / 1000) % 60)
      } else {
        hideOverlay()
      }
      handler.postDelayed(this, POLL_MS)
    }
  }

  override fun onBind(intent: Intent?): IBinder? = null

  override fun onCreate() {
    super.onCreate()
    goForeground()
  }

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    goForeground()
    handler.removeCallbacks(poll)
    lastQueryAt = System.currentTimeMillis() - 60_000
    handler.post(poll)
    return START_STICKY
  }

  override fun onDestroy() {
    handler.removeCallbacks(poll)
    hideOverlay()
    super.onDestroy()
  }

  /** Lee los eventos de uso desde la última consulta y guarda la última app que pasó al frente. */
  @Suppress("DEPRECATION")
  private fun updateForegroundPackage() {
    val usage = getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager ?: return
    val now = System.currentTimeMillis()
    val events = runCatching { usage.queryEvents(lastQueryAt - 2_000, now) }.getOrNull() ?: return
    lastQueryAt = now
    val event = UsageEvents.Event()
    // Las consultas se solapan: ignora lo ya procesado para no repetir avisos.
    val processedUntil = lastEventAt
    while (events.hasNextEvent()) {
      events.getNextEvent(event)
      if (
        event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND &&
        event.timeStamp > processedUntil &&
        event.timeStamp >= lastEventAt
      ) {
        lastEventAt = event.timeStamp
        foregroundPackage = event.packageName ?: foregroundPackage
      }
    }
  }

  private fun showOverlay() {
    if (overlay != null || !Settings.canDrawOverlays(this)) return
    val density = resources.displayMetrics.density
    fun dp(value: Int) = (value * density).toInt()

    val cat = TextView(this).apply {
      text = "😾"
      textSize = 96f
      gravity = Gravity.CENTER
      startAnimation(
        TranslateAnimation(0f, 0f, 0f, -dp(14).toFloat()).apply {
          duration = 650
          repeatMode = Animation.REVERSE
          repeatCount = Animation.INFINITE
        },
      )
    }
    val bubble = TextView(this).apply {
      text = "Miau, estás estudiando, concéntrate"
      textSize = 22f
      setTextColor(Color.parseColor("#2D3436"))
      gravity = Gravity.CENTER
      setPadding(dp(20), dp(16), dp(20), dp(16))
      background = GradientDrawable().apply {
        setColor(Color.WHITE)
        cornerRadius = dp(22).toFloat()
      }
    }
    val catName = TextView(this).apply {
      text = "— ${FocusBlocker.catName(this@FocusBlockerService)}"
      textSize = 15f
      setTextColor(Color.parseColor("#DFE6E9"))
      gravity = Gravity.CENTER
      setPadding(0, dp(10), 0, 0)
    }
    val warning = TextView(this).apply {
      textSize = 16f
      setTextColor(Color.parseColor("#FFEAA7"))
      gravity = Gravity.CENTER
      setPadding(0, dp(18), 0, 0)
    }
    val left = TextView(this).apply {
      textSize = 15f
      setTextColor(Color.parseColor("#DFE6E9"))
      gravity = Gravity.CENTER
      setPadding(0, dp(18), 0, dp(24))
    }
    val back = Button(this).apply {
      text = "Volver a ApliDeber"
      setOnClickListener { openApp() }
    }
    val home = Button(this).apply {
      text = "Ir al inicio"
      setOnClickListener { goHome() }
    }
    val view = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      gravity = Gravity.CENTER
      setPadding(dp(28), dp(28), dp(28), dp(28))
      setBackgroundColor(Color.parseColor("#2D2A4A"))
      addView(cat)
      addView(bubble)
      addView(catName)
      addView(warning)
      addView(left)
      addView(back)
      addView(home)
    }
    val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
    } else {
      @Suppress("DEPRECATION")
      WindowManager.LayoutParams.TYPE_PHONE
    }
    val params = WindowManager.LayoutParams(
      WindowManager.LayoutParams.MATCH_PARENT,
      WindowManager.LayoutParams.MATCH_PARENT,
      type,
      WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
      PixelFormat.OPAQUE,
    )
    val added = runCatching {
      (getSystemService(Context.WINDOW_SERVICE) as WindowManager).addView(view, params)
    }.isSuccess
    if (added) {
      overlay = view
      remaining = left
      val perPenalty = FocusBlocker.WARNINGS_PER_PENALTY
      val step = FocusBlocker.registerWarning(this) % perPenalty
      warning.text = if (step == 0) {
        "¡Castigo! Van $perPenalty avisos: +${FocusBlocker.PENALTY_MINUTES} min de estudio"
      } else {
        "Aviso $step de $perPenalty · al tercero, +${FocusBlocker.PENALTY_MINUTES} min"
      }
    }
  }

  private fun hideOverlay() {
    val view = overlay ?: return
    runCatching { (getSystemService(Context.WINDOW_SERVICE) as WindowManager).removeView(view) }
    overlay = null
    remaining = null
  }

  private fun openApp() {
    hideOverlay()
    foregroundPackage = packageName
    runCatching {
      startActivity(
        Intent(this, MainActivity::class.java)
          .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
      )
    }
  }

  private fun goHome() {
    hideOverlay()
    foregroundPackage = ""
    runCatching {
      startActivity(
        Intent(Intent.ACTION_MAIN)
          .addCategory(Intent.CATEGORY_HOME)
          .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
      )
    }
  }

  private fun goForeground() {
    val manager = getSystemService(NotificationManager::class.java)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      manager.createNotificationChannel(
        NotificationChannel(CHANNEL_ID, "Modo estudio", NotificationManager.IMPORTANCE_LOW),
      )
    }
    val open = PendingIntent.getActivity(
      this,
      0,
      Intent(this, MainActivity::class.java),
      PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
    val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Notification.Builder(this, CHANNEL_ID)
    } else {
      @Suppress("DEPRECATION")
      Notification.Builder(this)
    }
    val notification = builder
      .setSmallIcon(applicationInfo.icon)
      .setContentTitle("Modo estudio activo")
      .setContentText("${FocusBlocker.catName(this)} vigila tus distracciones 🐾")
      .setOngoing(true)
      .setContentIntent(open)
      .build()
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
      startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
    } else {
      startForeground(NOTIFICATION_ID, notification)
    }
  }

  companion object {
    private const val CHANNEL_ID = "focus_mode"
    private const val NOTIFICATION_ID = 4711
    private const val POLL_MS = 700L
  }
}

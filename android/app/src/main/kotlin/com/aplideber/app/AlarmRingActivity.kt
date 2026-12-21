package com.aplideber.app

import android.app.Activity
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.text.DateFormat
import java.util.Date

/**
 * Pantalla de alarma nativa: se muestra sobre la pantalla de bloqueo y
 * enciende la pantalla. No depende de Flutter, así funciona con la app cerrada.
 */
class AlarmRingActivity : Activity() {
  private var alarmId = -1
  private var stoppedReceiver: BroadcastReceiver? = null

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    showOverLockScreen()
    alarmId = intent.getIntExtra(AlarmScheduler.EXTRA_ID, -1)
    val title = intent.getStringExtra(AlarmScheduler.EXTRA_TITLE)?.ifBlank { null }
      ?: "Alarma de tarea"
    val body = intent.getStringExtra(AlarmScheduler.EXTRA_BODY).orEmpty()
    setContentView(buildLayout(title, body))

    // Si la alarma se detiene desde la notificación, cerramos esta pantalla.
    stoppedReceiver = object : BroadcastReceiver() {
      override fun onReceive(context: Context, intent: Intent) = finish()
    }
    val filter = IntentFilter(AlarmRingtoneService.ACTION_RINGING_STOPPED)
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      registerReceiver(stoppedReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
    } else {
      @Suppress("UnspecifiedRegisterReceiverFlag")
      registerReceiver(stoppedReceiver, filter)
    }
  }

  private fun showOverLockScreen() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
      setShowWhenLocked(true)
      setTurnScreenOn(true)
    } else {
      @Suppress("DEPRECATION")
      window.addFlags(
        WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
          WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
          WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD,
      )
    }
    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
  }

  private fun dp(value: Int): Int =
    TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value.toFloat(), resources.displayMetrics)
      .toInt()

  private fun buildLayout(title: String, body: String): LinearLayout {
    val root = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      gravity = Gravity.CENTER
      setBackgroundColor(Color.parseColor("#2E2470"))
      setPadding(dp(28), dp(48), dp(28), dp(48))
    }
    root.addView(TextView(this).apply {
      text = DateFormat.getTimeInstance(DateFormat.SHORT).format(Date())
      setTextColor(Color.WHITE)
      setTextSize(TypedValue.COMPLEX_UNIT_SP, 64f)
      typeface = Typeface.DEFAULT_BOLD
      gravity = Gravity.CENTER
    })
    root.addView(TextView(this).apply {
      text = "⏰ Alarma de tarea"
      setTextColor(Color.argb(200, 255, 255, 255))
      setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
      gravity = Gravity.CENTER
      setPadding(0, dp(12), 0, dp(8))
    })
    root.addView(TextView(this).apply {
      text = title
      setTextColor(Color.WHITE)
      setTextSize(TypedValue.COMPLEX_UNIT_SP, 30f)
      typeface = Typeface.DEFAULT_BOLD
      gravity = Gravity.CENTER
    })
    if (body.isNotBlank()) {
      root.addView(TextView(this).apply {
        text = body
        setTextColor(Color.argb(220, 255, 255, 255))
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        gravity = Gravity.CENTER
        setPadding(0, dp(12), 0, 0)
      })
    }
    root.addView(Button(this).apply {
      text = "Detener alarma"
      setTextColor(Color.parseColor("#2E2470"))
      setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
      background = GradientDrawable().apply {
        cornerRadius = dp(32).toFloat()
        setColor(Color.WHITE)
      }
      setOnClickListener { stopAndClose(openApp = false) }
    }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(64)).apply {
      topMargin = dp(48)
    })
    root.addView(Button(this).apply {
      text = "Detener y abrir ApliDeber"
      setTextColor(Color.WHITE)
      setBackgroundColor(Color.TRANSPARENT)
      setOnClickListener { stopAndClose(openApp = true) }
    }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(56)).apply {
      topMargin = dp(12)
    })
    return root
  }

  private fun stopAndClose(openApp: Boolean) {
    AlarmScheduler.stopRingtone(this, alarmId)
    if (openApp) {
      val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && keyguard?.isKeyguardLocked == true) {
        keyguard.requestDismissKeyguard(this, null)
      }
      startActivity(
        Intent(this, MainActivity::class.java)
          .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
      )
    }
    finish()
  }

  @Deprecated("Deprecated in Java")
  override fun onBackPressed() {
    // El botón atrás no apaga la alarma por accidente: hay que pulsar "Detener".
  }

  override fun onDestroy() {
    stoppedReceiver?.let {
      try {
        unregisterReceiver(it)
      } catch (_: Exception) {
      }
    }
    super.onDestroy()
  }
}

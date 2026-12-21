package com.aplideber.app

import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Estado compartido del Modo estudio entre Flutter y [FocusBlockerService].
 * Se guarda en SharedPreferences nativas para que el servicio siga bloqueando
 * aunque la app esté cerrada.
 *
 * Permisos que usa (ninguno es "ajuste restringido" como la accesibilidad):
 *  - Acceso a datos de uso (UsageStatsManager): saber qué app está al frente.
 *  - Mostrar sobre otras apps (SYSTEM_ALERT_WINDOW): dibujar al gato encima.
 */
object FocusBlocker {
  const val CHANNEL = "com.aplideber.app/focus"
  private const val PREFS = "aplideber_focus"
  private const val KEY_ENDS_AT = "endsAt"
  private const val KEY_PACKAGES = "packages"
  private const val KEY_CAT_NAME = "catName"

  fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "installedApps" -> result.success(installedApps(context))
      "permissions" -> result.success(
        mapOf(
          "usageAccess" to hasUsageAccess(context),
          "overlay" to Settings.canDrawOverlays(context),
          "sdkInt" to Build.VERSION.SDK_INT,
        ),
      )
      "openUsageAccessSettings" -> result.success(
        open(context, Settings.ACTION_USAGE_ACCESS_SETTINGS, withPackage = true) ||
          open(context, Settings.ACTION_USAGE_ACCESS_SETTINGS, withPackage = false),
      )
      "openOverlaySettings" -> result.success(
        open(context, Settings.ACTION_MANAGE_OVERLAY_PERMISSION, withPackage = true) ||
          open(context, Settings.ACTION_MANAGE_OVERLAY_PERMISSION, withPackage = false),
      )
      "openAppDetailsSettings" -> result.success(
        open(context, Settings.ACTION_APPLICATION_DETAILS_SETTINGS, withPackage = true),
      )
      "start" -> {
        val packages = call.argument<List<String>>("packages") ?: emptyList()
        val endsAt = call.argument<Number>("endsAt")?.toLong() ?: 0L
        val catName = call.argument<String>("catName") ?: "Gatito"
        prefs(context).edit()
          .putLong(KEY_ENDS_AT, endsAt)
          .putStringSet(KEY_PACKAGES, packages.toSet())
          .putString(KEY_CAT_NAME, catName)
          .commit()
        val canBlock = packages.isNotEmpty() && hasUsageAccess(context) &&
          Settings.canDrawOverlays(context) && endsAt > System.currentTimeMillis()
        val service = Intent(context, FocusBlockerService::class.java)
        if (canBlock) {
          runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
              context.startForegroundService(service)
            } else {
              context.startService(service)
            }
          }
        } else {
          context.stopService(service)
        }
        result.success(canBlock)
      }
      "stop" -> {
        prefs(context).edit().putLong(KEY_ENDS_AT, 0L).commit()
        context.stopService(Intent(context, FocusBlockerService::class.java))
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }

  fun endsAt(context: Context): Long = prefs(context).getLong(KEY_ENDS_AT, 0L)

  fun catName(context: Context): String =
    prefs(context).getString(KEY_CAT_NAME, "Gatito") ?: "Gatito"

  /** true si el modo estudio está activo y [packageName] está bloqueada. */
  fun isBlocked(context: Context, packageName: String): Boolean {
    if (packageName.isEmpty() || packageName == context.packageName) return false
    if (System.currentTimeMillis() >= endsAt(context)) return false
    return prefs(context).getStringSet(KEY_PACKAGES, emptySet())
      ?.contains(packageName) == true
  }

  private fun prefs(context: Context) =
    context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

  private fun installedApps(context: Context): List<Map<String, String>> {
    val pm = context.packageManager
    val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
    return pm.queryIntentActivities(launcher, 0)
      .map { it.activityInfo }
      .filter { it.packageName != context.packageName }
      .distinctBy { it.packageName }
      .map {
        mapOf(
          "packageName" to it.packageName,
          "label" to it.loadLabel(pm).toString(),
        )
      }
      .sortedBy { it["label"]?.lowercase() }
  }

  private fun hasUsageAccess(context: Context): Boolean {
    val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
    val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
      appOps.unsafeCheckOpNoThrow(
        AppOpsManager.OPSTR_GET_USAGE_STATS,
        Process.myUid(),
        context.packageName,
      )
    } else {
      @Suppress("DEPRECATION")
      appOps.checkOpNoThrow(
        AppOpsManager.OPSTR_GET_USAGE_STATS,
        Process.myUid(),
        context.packageName,
      )
    }
    return if (mode == AppOpsManager.MODE_DEFAULT) {
      context.checkCallingOrSelfPermission(android.Manifest.permission.PACKAGE_USAGE_STATS) ==
        PackageManager.PERMISSION_GRANTED
    } else {
      mode == AppOpsManager.MODE_ALLOWED
    }
  }

  private fun open(context: Context, action: String, withPackage: Boolean): Boolean {
    val intent = Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    if (withPackage) intent.data = Uri.parse("package:${context.packageName}")
    return runCatching { context.startActivity(intent) }.isSuccess
  }
}

package com.aplideber.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray

class TodayTasksWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.today_tasks_widget)
            val date = widgetData.getString("today_date", "Hoy") ?: "Hoy"
            val total = widgetData.getInt("today_total", 0)
            val pending = widgetData.getInt("today_pending", 0)
            val rawTasks = widgetData.getString("today_tasks_json", "[]") ?: "[]"
            val userName = widgetData.getString("widget_user", "") ?: ""
            val backgroundColor = widgetData.getInt("widget_bg_color", 0xFF5B4BDB.toInt())
            val widgetSize = widgetData.getString("widget_size", "medium") ?: "medium"
            val showTasks = widgetData.getBoolean("widget_show_tasks", true)
            val showProgress = widgetData.getBoolean("widget_show_progress", true)
            val showUser = widgetData.getBoolean("widget_show_user", true)

            views.setInt(R.id.widget_root, "setBackgroundColor", backgroundColor)
            views.setTextViewText(
                R.id.widget_title,
                if (showUser && userName.isNotEmpty()) "Hola, $userName" else "ApliDeber"
            )
            views.setTextViewText(R.id.widget_date, date)
            views.setTextColor(R.id.widget_title, Color.WHITE)
            views.setTextColor(R.id.widget_date, Color.argb(210, 255, 255, 255))

            val progressText = if (total == 0) {
                "Sin tareas para hoy"
            } else {
                "${total - pending} de $total completadas"
            }
            views.setTextViewText(R.id.widget_progress, progressText)
            views.setTextColor(R.id.widget_progress, Color.WHITE)
            views.setViewVisibility(
                R.id.widget_progress,
                if (showProgress) View.VISIBLE else View.GONE
            )

            val limit = when (widgetSize) {
                "compact" -> 2
                "expanded" -> 6
                else -> 4
            }
            val builder = StringBuilder()
            try {
                val tasks = JSONArray(rawTasks)
                if (tasks.length() == 0) {
                    builder.append("No tienes tareas programadas.")
                } else {
                    val count = minOf(tasks.length(), limit)
                    for (index in 0 until count) {
                        val task = tasks.getJSONObject(index)
                        val time = task.optString("time", "")
                        val subject = task.optString("subject", "")
                        val title = task.optString("title", "")
                        val completed = task.optBoolean("completed", false)
                        val group = task.optBoolean("group", false)
                        builder.append(if (completed) "[Hecha] " else "- ")
                        if (time.isNotEmpty()) {
                            builder.append(time).append(" ")
                        }
                        builder.append(title)
                        if (subject.isNotEmpty()) {
                            builder.append(" · ").append(subject)
                        }
                        if (group) {
                            builder.append(" [Grupal]")
                        }
                        if (index < count - 1) {
                            builder.append("\n")
                        }
                    }
                    if (tasks.length() > count) {
                        builder.append("\n+")
                            .append(tasks.length() - count)
                            .append(" más...")
                    }
                }
            } catch (error: Exception) {
                builder.append("Abre ApliDeber para ver tus tareas.")
            }
            views.setTextViewText(R.id.widget_tasks, builder.toString())
            views.setTextColor(R.id.widget_tasks, Color.argb(235, 255, 255, 255))
            views.setInt(R.id.widget_tasks, "setMaxLines", limit)
            views.setViewVisibility(
                R.id.widget_tasks,
                if (showTasks) View.VISIBLE else View.GONE
            )

            val intent = Intent(context, MainActivity::class.java)
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}

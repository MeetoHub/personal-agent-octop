package com.octop.mobile.core.notify

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.octop.mobile.core.model.AgendaItem

/**
 * 把日程里的提醒时间排成系统闹钟。
 *
 * 每次拿到最新日程（或勾选/取消勾选后）调一次 [sync]：先撤掉旧的，再按当前列表重排。
 * 没单独设提醒的，按截止时间提醒——用户要的是"没做就提醒我"。
 */
object AgendaReminders {
    private const val PREFS = "octop_agenda_alarms"
    private const val KEY_IDS = "ids"

    fun sync(ctx: Context, items: List<AgendaItem>) {
        val mgr = ctx.getSystemService(AlarmManager::class.java) ?: return
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.getStringSet(KEY_IDS, emptySet()).orEmpty().forEach { id ->
            mgr.cancel(pending(ctx, id, "", ""))
        }

        val keep = mutableSetOf<String>()
        val now = System.currentTimeMillis()
        items.forEach { item ->
            if (item.done) return@forEach
            val at = if (item.remindAt > 0L) item.remindAt else item.dueAt
            if (at <= now) return@forEach
            val text = item.note.trim().ifBlank { "该做：${item.title}" }
            mgr.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                at,
                pending(ctx, item.id, item.title, text)
            )
            keep += item.id
        }
        prefs.edit().putStringSet(KEY_IDS, keep).apply()
    }

    private fun pending(ctx: Context, id: String, title: String, text: String): PendingIntent {
        val intent = Intent(ctx, AgendaReminderReceiver::class.java).apply {
            putExtra("id", id)
            putExtra("title", title)
            putExtra("text", text)
        }
        return PendingIntent.getBroadcast(
            ctx,
            id.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}

/** 闹钟到点的接收器：发一条「日程提醒」通知。 */
class AgendaReminderReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val id = intent.getStringExtra("id").orEmpty()
        val title = intent.getStringExtra("title")?.takeIf { it.isNotBlank() } ?: "日程提醒"
        val text = intent.getStringExtra("text")?.takeIf { it.isNotBlank() } ?: title
        TaskNotifier.notifyAgenda(ctx, id.ifBlank { title }, title, text)
    }
}

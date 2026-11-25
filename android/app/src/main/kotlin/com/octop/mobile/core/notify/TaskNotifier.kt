package com.octop.mobile.core.notify

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.octop.mobile.MainActivity

/**
 * 任务完成通知。
 *
 * 只在 App 不在前台时发：用户正盯着聊天页的时候再弹一条，是噪音。
 * 单独一个 DEFAULT 重要性的通道（常驻服务那个是 LOW，不会响也不会震）。
 */
object TaskNotifier {
    private const val CHANNEL_ID = "octop_task_done"
    private const val NOTI_ID = 2001
    private const val AGENDA_CHANNEL_ID = "octop_agenda"
    private const val PUSH_CHANNEL_ID = "octop_push"
    private const val TICKET_CHANNEL_ID = "octop_ticket"

    private fun ensurePushChannel(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val mgr = ctx.getSystemService(NotificationManager::class.java) ?: return
        if (mgr.getNotificationChannel(PUSH_CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            PUSH_CHANNEL_ID,
            "定时推送",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "早报、晚报等定时内容"
            enableVibration(true)
        }
        mgr.createNotificationChannel(channel)
    }

    /** 服务端主动推送（定时简报等）。同一线程复用同一张通知。 */
    fun notifyPush(ctx: Context, threadId: String, title: String, text: String) {
        if (text.isBlank()) return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensurePushChannel(ctx)
        val intent = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("octop_thread_id", threadId)
        }
        val pending = PendingIntent.getActivity(
            ctx,
            threadId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(ctx, PUSH_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(pending)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        runCatching {
            NotificationManagerCompat.from(ctx).notify(threadId.hashCode(), notification)
        }
    }

    private fun ensureTicketChannel(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val mgr = ctx.getSystemService(NotificationManager::class.java) ?: return
        if (mgr.getNotificationChannel(TICKET_CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            TICKET_CHANNEL_ID,
            "任务进展",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "需要你回答、等你审阅、卡住或完成的任务"
            enableVibration(true)
        }
        mgr.createNotificationChannel(channel)
    }

    /** 工单进展：点开直接进 Ticket Detail。同一张工单复用同一张通知。 */
    fun notifyTicket(ctx: Context, ticketId: String, title: String, text: String) {
        if (text.isBlank()) return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureTicketChannel(ctx)
        val intent = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("ticket_id", ticketId)
        }
        val id = "ticket:$ticketId".hashCode()
        val pending = PendingIntent.getActivity(
            ctx,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(ctx, TICKET_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(pending)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        runCatching { NotificationManagerCompat.from(ctx).notify(id, notification) }
    }

    private fun ensureAgendaChannel(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val mgr = ctx.getSystemService(NotificationManager::class.java) ?: return
        if (mgr.getNotificationChannel(AGENDA_CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            AGENDA_CHANNEL_ID,
            "日程提醒",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "到点提醒你要做的事"
            enableVibration(true)
        }
        mgr.createNotificationChannel(channel)
    }

    /** 到点提醒一条日程。id 用条目的 id，保证同一条不会叠好几张。 */
    fun notifyAgenda(ctx: Context, id: String, title: String, text: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureAgendaChannel(ctx)
        val intent = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(
            ctx, id.hashCode(), intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(ctx, AGENDA_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(pending)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        runCatching { NotificationManagerCompat.from(ctx).notify(id.hashCode(), notification) }
    }

    private fun ensureChannel(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val mgr = ctx.getSystemService(NotificationManager::class.java) ?: return
        if (mgr.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "任务完成",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "管家把一件事做完时提醒你"
            enableVibration(true)
        }
        mgr.createNotificationChannel(channel)
    }

    fun notifyDone(ctx: Context, title: String, text: String) {
        if (text.isBlank()) return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        ensureChannel(ctx)

        val intent = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(
            ctx,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(ctx, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(pending)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()
        runCatching { NotificationManagerCompat.from(ctx).notify(NOTI_ID, notification) }
    }
}

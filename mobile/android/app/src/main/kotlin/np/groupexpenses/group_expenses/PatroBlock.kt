package np.groupexpenses.group_expenses

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import java.util.Calendar

/**
 * "Today's date in the notification bar", drawn as a block like a wall patro: a big Nepali date number, the month and
 * weekday, the English date, the next festival and the day's ukhan. The app hands over the next two weeks; an alarm
 * just after each midnight swaps in the new day, so it stays right even if the app isn't opened.
 */
object PatroBlock {
    private const val PREFS = "patro_block"
    private const val ID = 690100
    private const val CHANNEL = "patro_date"

    fun save(ctx: Context, daysJson: String) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("days", daysJson).putBoolean("on", true).apply()
        show(ctx)
    }

    fun clear(ctx: Context) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean("on", false).apply()
        (ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(ID)
        alarm(ctx)?.let { (ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(it) }
    }

    /** Shows today's block (if the person has it on) and sets the alarm for just after the next midnight. */
    fun show(ctx: Context) {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.getBoolean("on", false)) return
        val days = try { JSONArray(prefs.getString("days", "[]")) } catch (e: Exception) { JSONArray() }
        val now = System.currentTimeMillis()
        var today: org.json.JSONObject? = null
        for (i in 0 until days.length()) {
            val d = days.getJSONObject(i)
            if (d.getLong("start") <= now) today = d
        }
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (today == null || now - today.getLong("start") > 36L * 3600 * 1000) {
            nm.cancel(ID) // Out of days: the app refreshes the list next time it opens.
            return
        }
        val small = RemoteViews(ctx.packageName, R.layout.patro_small)
        val big = RemoteViews(ctx.packageName, R.layout.patro_big)
        for (v in listOf(small, big)) {
            v.setTextViewText(R.id.patro_day, today.optString("day"))
            v.setTextViewText(R.id.patro_title, today.optString("title"))
            v.setTextViewText(R.id.patro_sub, today.optString("sub"))
        }
        val event = today.optString("event")
        big.setTextViewText(R.id.patro_event, event)
        big.setViewVisibility(R.id.patro_event, if (event.isEmpty()) View.GONE else View.VISIBLE)
        big.setTextViewText(R.id.patro_ukhan, "“" + today.optString("ukhan") + "”")
        val meaning = today.optString("meaning")
        big.setTextViewText(R.id.patro_meaning, meaning)
        big.setViewVisibility(R.id.patro_meaning, if (meaning.isEmpty()) View.GONE else View.VISIBLE)

        val iconName = today.optString("icon")
        var icon = ctx.resources.getIdentifier(iconName, "drawable", ctx.packageName)
        if (icon == 0) icon = ctx.applicationInfo.icon
        val open = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
        val tap = PendingIntent.getActivity(ctx, ID, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = NotificationCompat.Builder(ctx, CHANNEL)
            .setSmallIcon(icon)
            .setColor(0xFFE8A33D.toInt())
            .setStyle(NotificationCompat.DecoratedCustomViewStyle())
            .setCustomContentView(small)
            .setCustomBigContentView(big)
            .setContentTitle(today.optString("title"))
            .setContentText(today.optString("sub"))
            .setOngoing(true)
            .setAutoCancel(false)
            .setShowWhen(false)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setContentIntent(tap)
            .build()
        try { nm.notify(ID, n) } catch (e: SecurityException) { return }
        schedule(ctx)
    }

    private fun alarm(ctx: Context): PendingIntent? = PendingIntent.getBroadcast(
        ctx, ID, Intent(ctx, PatroReceiver::class.java).setAction("np.jhamgat.PATRO_TICK"),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    private fun schedule(ctx: Context) {
        val c = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 1); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = alarm(ctx) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, c.timeInMillis, pi)
        else am.set(AlarmManager.RTC_WAKEUP, c.timeInMillis, pi)
    }
}

/** Just after midnight, after a restart and after an update: show the new day's block. */
class PatroReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) = PatroBlock.show(ctx)
}

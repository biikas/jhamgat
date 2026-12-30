package np.jhamgat.bubbles;

import android.app.Notification;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Person;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ShortcutInfo;
import android.content.pm.ShortcutManager;
import android.graphics.drawable.Icon;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.service.notification.StatusBarNotification;


import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Chat bubbles (Android 11+). The chat notification is posted by flutter_local_notifications as usual (messages,
 * Reply and Mark as read); this then re-posts it as a conversation (long-lived shortcut) with bubble metadata, so
 * Android can float it over other apps. Re-posting is silent (only alert once).
 */
public class BubblesPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private Context ctx;
    private MethodChannel channel;

    @Override
    public void onAttachedToEngine(FlutterPluginBinding binding) {
        ctx = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "jhamgat/bubbles");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "attach":
                    Integer nid = call.argument("notificationId");
                    Integer gid = call.argument("groupId");
                    String title = call.argument("title");
                    String activity = call.argument("activity");
                    result.success(nid != null && gid != null && attach(nid, gid, title == null ? "Jhamgat" : title, activity));
                    break;
                case "preference":
                    result.success(preference());
                    break;
                case "openSettings":
                    openSettings();
                    result.success(null);
                    break;
                default:
                    result.notImplemented();
            }
        } catch (Exception e) {
            result.success(false);
        }
    }

    private boolean attach(int nid, int gid, String title, String activity) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R || activity == null) return false;
        NotificationManager nm = ctx.getSystemService(NotificationManager.class);
        StatusBarNotification sbn = null;
        for (StatusBarNotification s : nm.getActiveNotifications()) {
            if (s.getId() == nid) sbn = s;
        }
        if (sbn == null) return false;

        String sid = "chat_" + gid;
        Icon icon = Icon.createWithResource(ctx, ctx.getApplicationInfo().icon);
        Person person = new Person.Builder().setName(title).setKey(sid).setIcon(icon).build();

        // A conversation needs a long-lived shortcut; tapping it opens the chat in the app.
        Intent open = ctx.getPackageManager().getLaunchIntentForPackage(ctx.getPackageName());
        if (open == null) return false;
        open.setAction(Intent.ACTION_VIEW);
        open.putExtra("groupId", gid);
        ShortcutInfo shortcut = new ShortcutInfo.Builder(ctx, sid)
                .setShortLabel(title)
                .setLongLived(true)
                .setIcon(icon)
                .setIntent(open)
                .setPerson(person)
                .build();
        ShortcutManager sm = ctx.getSystemService(ShortcutManager.class);
        if (sm != null) sm.pushDynamicShortcut(shortcut);

        // What opens inside the bubble: one chat, in its own small window.
        Intent bubble = new Intent(Intent.ACTION_VIEW, Uri.parse("jhamgat://bubble/" + gid));
        bubble.setClassName(ctx.getPackageName(), activity);
        bubble.putExtra("groupId", gid);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ? PendingIntent.FLAG_MUTABLE : 0);
        PendingIntent pi = PendingIntent.getActivity(ctx, 700000 + gid, bubble, flags);
        Notification.BubbleMetadata meta = new Notification.BubbleMetadata.Builder(pi, icon)
                .setDesiredHeight(640)
                .build();

        Notification.Builder b = Notification.Builder.recoverBuilder(ctx, sbn.getNotification());
        b.setShortcutId(sid);
        b.setBubbleMetadata(meta);
        b.setOnlyAlertOnce(true);
        nm.notify(sbn.getTag(), nid, b.build());
        return true;
    }

    private String preference() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return Build.VERSION.SDK_INT >= Build.VERSION_CODES.R ? "selected" : "unsupported";
        }
        NotificationManager nm = ctx.getSystemService(NotificationManager.class);
        switch (nm.getBubblePreference()) {
            case NotificationManager.BUBBLE_PREFERENCE_ALL: return "all";
            case NotificationManager.BUBBLE_PREFERENCE_SELECTED: return "selected";
            default: return "none";
        }
    }

    private void openSettings() {
        Intent i;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            i = new Intent(Settings.ACTION_APP_NOTIFICATION_BUBBLE_SETTINGS);
        } else {
            i = new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS);
        }
        i.putExtra(Settings.EXTRA_APP_PACKAGE, ctx.getPackageName());
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        ctx.startActivity(i);
    }
}

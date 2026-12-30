package np.groupexpenses.push;

import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.activity.ActivityItem;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Turns Activity items into phone notifications. The Activity feed stays the source of truth; push is a best-effort
 * copy that respects each person's settings (categories, quiet hours, hidden amounts on the lock screen).
 * Sending happens after the database commit, off the request thread, so a slow or failing FCM never affects the app.
 */
@Slf4j
@Service
public class PushService {
    /** Android notification channels; the app creates the same ids with matching sounds. */
    // v2 channels (2026-10-09): Android fixes a channel's sound when it's first created, so a new sound needs new ids.
    public static final String CH_MONEY = "money2", CH_PLANS = "plans2", CH_CHAT = "chat2", CH_GROUPS = "groups2",
            CH_COMMUNITY = "community2", CH_QUIET = "quiet", CH_NEWS = "news";
    public static final String SOUND = "jhamgat_soft";

    /** Notification sounds people can choose in the app; each has its own set of Android channels. */
    public static final java.util.Set<String> TONES = java.util.Set.of("system", "bowl", "bansuri", "marimba", "chime", "bubble", "ting");

    /**
     * The message as this device should get it: its chosen sound's channel ("money2_bowl") and sound file. Devices with
     * no choice (and older apps) get the message unchanged. Quiet-hours messages stay silent.
     */
    @SuppressWarnings("unchecked")
    static Map<String, Object> forDevice(Map<String, Object> msg, String tone) {
        if (tone == null || !TONES.contains(tone)) return msg;
        Map<String, Object> copy = new LinkedHashMap<>(msg);
        Object a = msg.get("android");
        if (a instanceof Map<?, ?> am && am.get("notification") instanceof Map<?, ?> nm) {
            Map<String, Object> n = new LinkedHashMap<>((Map<String, Object>) nm);
            Object ch = n.get("channel_id");
            if (ch != null && !CH_QUIET.equals(ch)) {
                n.put("channel_id", ch + "_" + tone);
                n.put("sound", "system".equals(tone) ? "default" : "jhamgat_" + tone);
            }
            Map<String, Object> android = new LinkedHashMap<>((Map<String, Object>) am);
            android.put("notification", n);
            copy.put("android", android);
        }
        if (msg.get("data") instanceof Map<?, ?> dm && dm.get("channel") != null && !CH_QUIET.equals(dm.get("channel"))) {
            Map<String, Object> data = new LinkedHashMap<>((Map<String, Object>) dm);
            data.put("channel", data.get("channel") + "_" + tone);
            copy.put("data", data);
        }
        return copy;
    }

    private final FcmSender fcm;
    private final PushTokenRepository tokens;
    private final UserRepository users;
    private final np.groupexpenses.insights.UninstallRecorder uninstalls;
    private final ZoneId zone;
    private final ExecutorService pool = Executors.newFixedThreadPool(2, r -> {
        Thread t = new Thread(r, "push-sender");
        t.setDaemon(true);
        return t;
    });

    /** On undeploy, stop the sender threads, or every redeploy leaves an old copy of the app in memory. */
    @jakarta.annotation.PreDestroy
    void stop() {
        pool.shutdown();
    }

    public PushService(FcmSender fcm, PushTokenRepository tokens, UserRepository users,
                       np.groupexpenses.insights.UninstallRecorder uninstalls, @Value("${app.admin.zone:Asia/Kathmandu}") String zone) {
        this.fcm = fcm;
        this.tokens = tokens;
        this.users = users;
        this.uninstalls = uninstalls;
        this.zone = ZoneId.of(zone);
    }

    public boolean isEnabled() {
        return fcm.isEnabled();
    }

    /** Call whenever an Activity item is created. Chat messages go through {@link #onChatMessage} instead. */
    public void onActivity(ActivityItem a) {
        if (!fcm.isEnabled() || a == null || a.getUserId() == null) return;
        if ("MESSAGES".equals(a.getCategory())) return; // chat has its own conversation-style notification
        if (Objects.equals(a.getUserId(), a.getActorId())) return; // never notify people about their own actions
        // Copy what we need now: the entity may change before the background send runs.
        Snapshot s = new Snapshot(a.getId(), a.getUserId(), a.getCategory(), a.getType(), a.getTitle(), a.getBody(),
                a.getGroupId(), a.getRefType(), a.getRefId(), a.isActionRequired());
        Runnable send = () -> pool.execute(() -> deliver(s));
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    send.run();
                }
            });
        } else {
            send.run();
        }
    }

    /** Sends a test notification now (ignores categories and quiet hours, so the sound is always heard). */
    public int sendTest(Long userId) {
        if (!fcm.isEnabled()) return 0;
        User u = users.findById(userId).orElse(null);
        if (u == null) return 0;
        Snapshot s = new Snapshot(0L, userId, "PAYMENTS", "TEST", "Notifications are working 🎉",
                "This is how Jhamgat will tell you about bills, payments, plans and messages.", null, null, null, false);
        Map<String, Object> msg = message(u, s);
        @SuppressWarnings("unchecked")
        Map<String, Object> n = (Map<String, Object>) ((Map<String, Object>) msg.get("android")).get("notification");
        n.put("channel_id", CH_MONEY);
        n.put("sound", SOUND);
        n.put("visibility", "PUBLIC");
        n.put("tag", "test");
        @SuppressWarnings("unchecked")
        Map<String, Object> data = (Map<String, Object>) msg.get("data");
        data.put("channel", CH_MONEY);
        int ok = 0;
        for (PushToken t : tokens.findByUserId(userId)) {
            FcmSender.Result r;
            try {
                r = sendWithRetry(t.getToken(), forDevice(msg, t.getTone()));
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                break;
            }
            if (r == FcmSender.Result.SENT) ok++;
            if (r == FcmSender.Result.UNREGISTERED) uninstalls.gone(t);
        }
        return ok;
    }

    /**
     * A chat message for one recipient. Sent as a data message so the app builds a WhatsApp-style notification itself:
     * the recent messages of the group stacked in one notification, with Reply and Mark as read buttons.
     */
    public void onChatMessage(Long recipientId, Long groupId, String groupName, Long senderId, String senderName,
                              Long messageId, String text) {
        if (!fcm.isEnabled() || recipientId == null || recipientId.equals(senderId)) return;
        Runnable send = () -> pool.execute(() -> deliverChat(recipientId, groupId, groupName, senderId, senderName, messageId, text));
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    send.run();
                }
            });
        } else {
            send.run();
        }
    }

    void deliverChat(Long recipientId, Long groupId, String groupName, Long senderId, String senderName, Long messageId, String text) {
        try {
            User u = users.findById(recipientId).orElse(null);
            if (u == null || u.getDeletedAt() != null || !u.isNotifyMessages()) return;
            var list = tokens.findByUserId(u.getId());
            if (list.isEmpty()) return;
            Map<String, Object> data = new LinkedHashMap<>();
            data.put("kind", "chat");
            data.put("category", "MESSAGES");
            data.put("groupId", String.valueOf(groupId));
            data.put("groupName", nz(groupName));
            data.put("senderId", senderId == null ? "" : String.valueOf(senderId));
            data.put("senderName", nz(senderName));
            data.put("messageId", String.valueOf(messageId));
            data.put("text", nz(text));
            data.put("channel", CH_CHAT); // chat always rings; quiet hours are for reminders only
            data.put("hideOnLockScreen", String.valueOf(u.isMaskLockScreen()));
            Map<String, Object> msg = new LinkedHashMap<>();
            msg.put("data", data);
            msg.put("android", Map.of("priority", "high", "ttl", "86400s", "collapse_key", "chat-" + groupId));
            for (PushToken t : list) {
                FcmSender.Result r = sendWithRetry(t.getToken(), msg);
                log.info("push {}: user {} CHAT group {} message {}", r, recipientId, groupId, messageId);
                if (r == FcmSender.Result.UNREGISTERED) uninstalls.gone(t);
            }
        } catch (Exception e) {
            log.warn("Chat push failed for user {}: {}", recipientId, e.getMessage());
        }
    }

    /**
     * A call-signal push (incoming call, call ended): data only, high priority, short-lived, so the app can ring
     * with a full-screen notification or stop ringing. Ignores message settings: a call is always wanted.
     */
    public void onCallSignal(Long recipientId, Map<String, Object> data, int ttlSeconds) {
        if (!fcm.isEnabled() || recipientId == null) return;
        Runnable send = () -> pool.execute(() -> {
            try {
                Map<String, Object> msg = new LinkedHashMap<>();
                Map<String, Object> d = new LinkedHashMap<>();
                data.forEach((k, v) -> d.put(k, v == null ? "" : String.valueOf(v)));
                msg.put("data", d);
                msg.put("android", Map.of("priority", "high", "ttl", ttlSeconds + "s"));
                for (PushToken t : tokens.findByUserId(recipientId)) {
                    FcmSender.Result r = sendWithRetry(t.getToken(), msg);
                    log.info("push {}: user {} {} call {}", r, recipientId, d.get("kind"), d.get("callId"));
                    if (r == FcmSender.Result.UNREGISTERED) uninstalls.gone(t);
                }
            } catch (Exception e) {
                log.warn("Call push failed for user {}: {}", recipientId, e.getMessage());
            }
        });
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    send.run();
                }
            });
        } else {
            send.run();
        }
    }

    record Snapshot(Long id, Long userId, String category, String type, String title, String body, Long groupId,
                    String refType, Long refId, boolean actionRequired) {}

    void deliver(Snapshot s) {
        try {
            User u = users.findById(s.userId()).orElse(null);
            if (u == null || u.getDeletedAt() != null || !wanted(u, s)) {
                log.info("push skipped: user {} {} (setting off or account gone)", s.userId(), s.type());
                return;
            }
            var list = tokens.findByUserId(u.getId());
            if (list.isEmpty()) {
                log.info("push skipped: user {} {} (no registered phone)", s.userId(), s.type());
                return;
            }
            Map<String, Object> msg = message(u, s);
            for (PushToken t : list) {
                FcmSender.Result r = sendWithRetry(t.getToken(), forDevice(msg, t.getTone()));
                log.info("push {}: user {} {} activity {}", r, s.userId(), s.type(), s.id());
                if (r == FcmSender.Result.UNREGISTERED) uninstalls.gone(t); // app uninstalled or token rotated
            }
        } catch (Exception e) {
            log.warn("Push delivery failed for activity {}: {}", s.id(), e.getMessage());
        }
    }

    /** Network hiccups and FCM's occasional 5xx: try twice more, a few seconds apart. */
    private FcmSender.Result sendWithRetry(String token, Map<String, Object> msg) throws InterruptedException {
        FcmSender.Result r = fcm.send(token, msg);
        for (int attempt = 1; r == FcmSender.Result.FAILED && attempt <= 2; attempt++) {
            Thread.sleep(2000L * attempt);
            r = fcm.send(token, msg);
        }
        return r;
    }

    /** The person's notification settings (Profile → Notifications) decide what reaches the phone. */
    static boolean wanted(User u, Snapshot s) {
        String c = s.category() == null ? "" : s.category();
        return switch (c) {
            case "PLANS" -> u.isNotifyPlans();
            case "MESSAGES" -> u.isNotifyMessages();
            case "EXPENSES" -> u.isNotifyExpenses();
            case "PAYMENTS" -> "REMINDER".equals(s.type()) ? u.isNotifyReminders() : u.isNotifyPayments();
            default -> true; // group membership changes and replies to your own posts
        };
    }

    static String channel(String category) {
        return switch (category == null ? "" : category) {
            case "PAYMENTS", "EXPENSES" -> CH_MONEY;
            case "PLANS" -> CH_PLANS;
            case "MESSAGES" -> CH_CHAT;
            case "COMMUNITY" -> CH_COMMUNITY;
            case "NEWS" -> CH_NEWS; // announcements from the Jhamgat team (admin panel)
            default -> CH_GROUPS;
        };
    }

    boolean quietNow(User u) {
        int h = ZonedDateTime.now(zone).getHour();
        int a = u.getQuietStartHour(), b = u.getQuietEndHour();
        if (a == b) return false;
        return a < b ? (h >= a && h < b) : (h >= a || h < b);
    }

    Map<String, Object> message(User u, Snapshot s) {
        // Quiet hours only soften friends' reminders; real events (bills, payments, messages) always ring.
        // People who want silence at night use their phone's Do Not Disturb, like with any messaging app.
        boolean quiet = "REMINDER".equals(s.type()) && quietNow(u);
        String channel = quiet ? CH_QUIET : channel(s.category());
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("activityId", String.valueOf(s.id()));
        data.put("category", nz(s.category()));
        data.put("type", nz(s.type()));
        data.put("refType", nz(s.refType()));
        data.put("refId", s.refId() == null ? "" : String.valueOf(s.refId()));
        data.put("groupId", s.groupId() == null ? "" : String.valueOf(s.groupId()));
        data.put("channel", channel);

        Map<String, Object> notification = new LinkedHashMap<>();
        notification.put("channel_id", channel);
        // Chat collapses to one notification per group (like the Activity feed); everything else stands alone.
        notification.put("tag", "MESSAGES".equals(s.category()) && s.groupId() != null ? "chat-" + s.groupId() : "a-" + s.id());
        notification.put("icon", "ic_notification");
        notification.put("color", "#0A8F78");
        // PRIVATE: on a secure lock screen Android shows "Contents hidden" instead of names and amounts.
        notification.put("visibility", u.isMaskLockScreen() ? "PRIVATE" : "PUBLIC");
        if (!quiet) {
            notification.put("sound", SOUND);
            notification.put("default_vibrate_timings", true);
        }
        notification.put("notification_priority", s.actionRequired() ? "PRIORITY_HIGH" : "PRIORITY_DEFAULT");

        Map<String, Object> android = new LinkedHashMap<>();
        android.put("priority", "high");
        android.put("ttl", "MESSAGES".equals(s.category()) ? "86400s" : "604800s");
        android.put("notification", notification);

        Map<String, Object> msg = new LinkedHashMap<>();
        msg.put("notification", Map.of("title", nz(s.title()), "body", nz(s.body())));
        msg.put("data", data);
        msg.put("android", android);
        return msg;
    }

    private static String nz(String s) {
        return s == null ? "" : s;
    }
}

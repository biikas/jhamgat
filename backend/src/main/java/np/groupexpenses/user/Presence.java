package np.groupexpenses.user;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.auth.AuthSession;
import np.groupexpenses.auth.AuthSessionRepository;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Online and last seen, like WhatsApp. Every signed-in request marks the person active (the app only talks to the
 * server while it's open). "Online" = active in the last 40 s. After a restart, last seen falls back to the newest
 * sign-in session's last use (kept to the minute).
 */
@Component
@RequiredArgsConstructor
public class Presence {
    static final Duration ONLINE = Duration.ofSeconds(40);

    private final AuthSessionRepository sessions;
    private final Map<Long, Instant> active = new ConcurrentHashMap<>();

    /** Marks the person active; true when they just came online (were away for more than 40 s). */
    public boolean touch(Long userId) {
        if (userId == null) return false;
        Instant now = Instant.now();
        Instant before = active.put(userId, now);
        return before == null || before.isBefore(now.minus(ONLINE));
    }

    public Instant lastSeen(Long userId) {
        Instant mem = active.get(userId);
        if (mem != null) return mem;
        Instant db = sessions.findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(userId).stream().findFirst()
                .map(AuthSession::getLastSeenAt).orElse(null);
        if (db != null) active.putIfAbsent(userId, db);
        return db;
    }

    public boolean online(Long userId) {
        Instant t = active.get(userId);
        return t != null && t.isAfter(Instant.now().minus(ONLINE));
    }

    /** {online, lastSeenAt} for one person. */
    public Map<String, Object> view(Long userId) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("online", online(userId));
        m.put("lastSeenAt", lastSeen(userId));
        return m;
    }
}

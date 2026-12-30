package np.groupexpenses.auth;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Hashing;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * QR sign-in for Jhamgat Web, like WhatsApp's linked devices.
 *
 * <ol>
 *   <li>The browser asks for a link request. It gets a QR code ({@code jhamgat-link:<id>.<qrSecret>}) to show and a
 *       separate poll secret it keeps to itself. Both are random 256-bit values; only their SHA-256 is kept, in memory,
 *       for 60 seconds.</li>
 *   <li>The signed-in phone scans it, sees which browser and IP is asking, and approves.</li>
 *   <li>The browser's next poll (which needs the poll secret, never shown on screen) gets a brand-new session token,
 *       once. A photo of the QR code alone can't sign anyone in, and a code works once.</li>
 * </ol>
 */
@Service
@RequiredArgsConstructor
public class DeviceLinkService {
    public static final Duration QR_LIFETIME = Duration.ofSeconds(60);
    public static final Duration WEB_SESSION_LIFETIME = Duration.ofDays(7);
    public static final int MAX_WEB_DEVICES = 4;
    public static final int MAX_DESKTOPS = 4;
    private static final int MAX_PENDING = 5000;
    private static final int STARTS_PER_IP_PER_MINUTE = 12;
    public static final String QR_PREFIX = "jhamgat-link:";

    private final AuthSessionRepository sessions;
    private final ActivityService activity;

    private final Map<String, Pending> pending = new ConcurrentHashMap<>();
    private final Map<String, AtomicInteger> startsByIp = new ConcurrentHashMap<>();
    private volatile long rateWindow = 0;

    enum State { WAITING, APPROVED }

    static final class Pending {
        final String qrHash, pollHash, browser, ip, userAgent;
        final Instant expiresAt;
        final boolean desktop;
        volatile State state = State.WAITING;
        volatile Long userId, approverSessionId;

        Pending(String qrHash, String pollHash, String browser, String ip, String userAgent, Instant expiresAt, boolean desktop) {
            this.qrHash = qrHash; this.pollHash = pollHash; this.browser = browser; this.ip = ip;
            this.userAgent = userAgent; this.expiresAt = expiresAt; this.desktop = desktop;
        }
    }

    public Map<String, Object> start(String ip, String userAgent, boolean desktop) {
        long minute = System.currentTimeMillis() / 60_000;
        if (minute != rateWindow) { rateWindow = minute; startsByIp.clear(); }
        if (startsByIp.computeIfAbsent(ip == null ? "?" : ip, k -> new AtomicInteger()).incrementAndGet() > STARTS_PER_IP_PER_MINUTE
                || pending.size() >= MAX_PENDING) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "SLOW_DOWN", "Too many tries. Wait a minute and refresh.");
        }
        String id = Hashing.randomToken().substring(0, 22);
        String qrSecret = Hashing.randomToken();
        String pollSecret = Hashing.randomToken();
        Instant exp = Instant.now().plus(QR_LIFETIME);
        pending.put(id, new Pending(Hashing.sha256(qrSecret), Hashing.sha256(pollSecret),
                desktop ? desktopName(userAgent) : browserName(userAgent), ip, userAgent, exp, desktop));
        return Map.of("linkId", id, "qr", QR_PREFIX + id + "." + qrSecret, "pollSecret", pollSecret,
                "expiresAt", exp, "ttlSeconds", QR_LIFETIME.toSeconds());
    }

    /** The browser waiting on the QR code. Returns WAITING, EXPIRED, or LINKED with the new token (once). */
    public Map<String, Object> poll(String id, String pollSecret) {
        Pending p = id == null ? null : pending.get(id);
        if (p == null || pollSecret == null || !same(p.pollHash, Hashing.sha256(pollSecret))) return Map.of("status", "EXPIRED");
        if (p.state == State.APPROVED) {
            if (!pending.remove(id, p)) return Map.of("status", "EXPIRED");
            String token = Hashing.randomToken();
            AuthSession s = new AuthSession();
            s.setUserId(p.userId);
            s.setTokenHash(Hashing.sha256(token));
            s.setKind(p.desktop ? AuthSession.Kind.DESKTOP : AuthSession.Kind.WEB);
            s.setDeviceName(p.browser);
            s.setUserAgent(p.userAgent);
            s.setClientIp(p.ip);
            s.setLinkedBySessionId(p.approverSessionId);
            s.setRecentAuthAt(null); // a linked device can never pass the "recent sign-in" checks
            // Browsers: 7 days, however active. The desktop app: until logged out, or 30 days unused.
            s.setExpiresAt(p.desktop ? null : Instant.now().plus(WEB_SESSION_LIFETIME));
            sessions.save(s);
            Map<String, Object> out = new java.util.LinkedHashMap<>();
            out.put("status", "LINKED");
            out.put("token", token);
            out.put("sessionId", s.getId());
            if (s.getExpiresAt() != null) out.put("expiresAt", s.getExpiresAt());
            return out;
        }
        if (p.expiresAt.isBefore(Instant.now())) {
            pending.remove(id, p);
            return Map.of("status", "EXPIRED");
        }
        return Map.of("status", "WAITING");
    }

    /** The phone scanned a code: show who is asking before approving. */
    public Map<String, Object> inspect(String qr) {
        Pending p = find(qr);
        return Map.of("browser", p.browser, "ip", p.ip == null ? "" : p.ip, "expiresAt", p.expiresAt);
    }

    public Map<String, Object> approve(AuthSession phone, String qr) {
        Pending p = find(qr);
        Instant now = Instant.now();
        if (p.desktop) {
            if (sessions.countByUserIdAndKindAndRevokedAtIsNull(phone.getUserId(), AuthSession.Kind.DESKTOP) >= MAX_DESKTOPS) {
                throw ApiException.conflict("TOO_MANY_DEVICES", "You can link up to " + MAX_DESKTOPS + " computers. Log out of one first.");
            }
        } else if (sessions.countByUserIdAndKindAndRevokedAtIsNullAndExpiresAtAfter(phone.getUserId(), AuthSession.Kind.WEB, now) >= MAX_WEB_DEVICES) {
            throw ApiException.conflict("TOO_MANY_DEVICES", "You can link up to " + MAX_WEB_DEVICES + " browsers. Log out of one first.");
        }
        synchronized (p) {
            if (p.state != State.WAITING) throw ApiException.conflict("USED", "This code was already used. Refresh the page for a new one.");
            p.userId = phone.getUserId();
            p.approverSessionId = phone.getId();
            p.state = State.APPROVED;
        }
        activity.notify(phone.getUserId(), "ACCOUNT", "DEVICE_LINKED", "New device linked",
                p.browser + (p.ip == null ? "" : " · " + p.ip) + ". Not you? Open Linked devices and log it out.",
                null, null, "SESSION", null, false);
        return Map.of("browser", p.browser, "linked", true);
    }

    private Pending find(String qr) {
        if (qr == null || !qr.startsWith(QR_PREFIX)) throw ApiException.bad("NOT_JHAMGAT", "That isn't a Jhamgat link code. Open Jhamgat on your computer and scan the code it shows.");
        String rest = qr.substring(QR_PREFIX.length());
        int dot = rest.indexOf('.');
        Pending p = dot <= 0 ? null : pending.get(rest.substring(0, dot));
        if (p == null || !same(p.qrHash, Hashing.sha256(rest.substring(dot + 1))) || p.expiresAt.isBefore(Instant.now())) {
            throw ApiException.bad("EXPIRED", "This code has expired. Get a new code on your computer and scan it.");
        }
        return p;
    }

    private static boolean same(String a, String b) {
        return MessageDigest.isEqual(a.getBytes(StandardCharsets.UTF_8), b.getBytes(StandardCharsets.UTF_8));
    }

    @Scheduled(fixedDelay = 60_000)
    public void sweep() {
        Instant cutoff = Instant.now().minusSeconds(30); // approved codes get 30 s more for the browser's next poll
        pending.entrySet().removeIf(e -> e.getValue().expiresAt.isBefore(cutoff));
    }

    /** "Jhamgat Desktop on Windows": the desktop app sends its own User-Agent (Electron's, with the OS in it). */
    static String desktopName(String ua) {
        String os = ua == null ? "" : ua.contains("Windows") ? "Windows" : ua.contains("Mac OS X") || ua.contains("Macintosh") ? "macOS"
                : ua.contains("Linux") ? "Linux" : "";
        return os.isEmpty() ? "Jhamgat Desktop" : "Jhamgat Desktop on " + os;
    }

    /** "Chrome on Windows" from a User-Agent; good enough to recognise your own computer. */
    static String browserName(String ua) {
        if (ua == null) return "Web browser";
        String b = ua.contains("Edg/") ? "Edge" : ua.contains("OPR/") ? "Opera" : ua.contains("Firefox/") ? "Firefox"
                : ua.contains("Chrome/") ? "Chrome" : ua.contains("Safari/") ? "Safari" : "Browser";
        String os = ua.contains("Windows") ? "Windows" : ua.contains("Mac OS X") && !ua.contains("Mobile") ? "macOS"
                : ua.contains("Android") ? "Android" : ua.contains("iPhone") || ua.contains("iPad") ? "iOS"
                : ua.contains("CrOS") ? "ChromeOS" : ua.contains("Linux") ? "Linux" : "";
        return os.isEmpty() ? b : b + " on " + os;
    }
}

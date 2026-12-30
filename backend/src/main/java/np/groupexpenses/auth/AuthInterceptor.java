package np.groupexpenses.auth;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Hashing;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;

import java.time.Duration;
import java.time.Instant;

@Component
@RequiredArgsConstructor
public class AuthInterceptor implements HandlerInterceptor {
    private final AuthSessionRepository sessions;
    private final np.groupexpenses.user.Presence presence;
    private final org.springframework.beans.factory.ObjectProvider<np.groupexpenses.chat.ChatSignals> signals;
    private final WebProxy proxy;

    /**
     * What a linked browser may NOT do: the things that decide who controls the account. Linking more devices,
     * managing signed-in devices, changing the phone number and deleting the account need the phone itself
     * (like WhatsApp). Calls need the phone too (ringing, microphone service). Everything else works on the web.
     */
    static boolean blockedFor(AuthSession s, String method, String path) {
        return blockedForWeb(method, path);
    }

    static boolean blockedForWeb(String method, String path) {
        if (path.startsWith("/api/link/")) return !path.equals("/api/link/start") && !path.equals("/api/link/poll")
                && !path.equals("/api/link/desktop/start") && !path.equals("/api/link/desktop/poll");
        if (path.startsWith("/api/auth/sessions")) return true;
        // Calls (voice, video, screen sharing) work in Jhamgat Web and Jhamgat Desktop too.
        if (path.startsWith("/api/me/phone") || path.startsWith("/api/me/push-tokens") || path.startsWith("/api/me/deletion-impact")) return true;
        if (path.equals("/api/me") && "DELETE".equals(method)) return true;
        return false;
    }

    @Value("${app.session.idle-days:30}")
    private int idleDays;

    @Override
    public boolean preHandle(HttpServletRequest req, HttpServletResponse res, Object handler) {
        if ("OPTIONS".equals(req.getMethod())) return true;
        String header = req.getHeader("Authorization");
        if (header == null || !header.startsWith("Bearer ")) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, "UNAUTHENTICATED", "Please sign in to continue.");
        }
        AuthSession s = sessions.findByTokenHash(Hashing.sha256(header.substring(7))).orElse(null);
        if (s == null || s.getRevokedAt() != null) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, "SESSION_EXPIRED",
                    "You were signed out. Sign in again and we'll bring you back here.");
        }
        Instant now = Instant.now();
        if (s.isWeb()) {
            // A browser token only works through the Jhamgat Web server, never straight against the public API.
            // (The desktop app talks to the API itself; its token stays in the app, encrypted by the OS.)
            if (!s.isDesktop() && !proxy.trusted(req)) {
                throw new ApiException(HttpStatus.UNAUTHORIZED, "SESSION_EXPIRED", "Please sign in to continue.");
            }
            boolean expired = s.isDesktop()
                    ? s.getExpiresAt() != null && !s.getExpiresAt().isAfter(now)
                    : s.getExpiresAt() == null || !s.getExpiresAt().isAfter(now);
            if (expired) {
                s.setRevokedAt(now);
                sessions.save(s);
                throw new ApiException(HttpStatus.UNAUTHORIZED, "SESSION_EXPIRED", s.isDesktop()
                        ? "This computer was logged out. Sign in again to keep using Jhamgat."
                        : "This browser was logged out after 7 days. Scan the code with your phone to use Jhamgat Web again.");
            }
            // Judge by the route Spring actually matched, not the raw URL (which can be %-encoded or padded).
            Object pattern = req.getAttribute(org.springframework.web.servlet.HandlerMapping.BEST_MATCHING_PATTERN_ATTRIBUTE);
            String path = pattern instanceof String p ? p
                    : new org.springframework.web.util.UrlPathHelper().getPathWithinApplication(req);
            if (blockedFor(s, req.getMethod(), path)) {
                throw new ApiException(HttpStatus.FORBIDDEN, "PHONE_ONLY", "You can do this in the Jhamgat app on your phone.");
            }
        }
        if (s.getLastSeenAt().plus(Duration.ofDays(idleDays)).isBefore(now)) {
            s.setRevokedAt(now);
            sessions.save(s);
            throw new ApiException(HttpStatus.UNAUTHORIZED, "SESSION_EXPIRED",
                    "Your session expired. Sign in again and we'll bring you back here.");
        }
        if (s.getLastSeenAt().plusSeconds(60).isBefore(now)) {
            s.setLastSeenAt(now);
            sessions.save(s);
        }
        // Coming online wakes the chats they are in: others see "online" and their messages turn "delivered".
        if (presence.touch(s.getUserId())) signals.getObject().cameOnline(s.getUserId());
        AuthContext.set(s);
        return true;
    }

    @Override
    public void afterCompletion(HttpServletRequest req, HttpServletResponse res, Object handler, Exception ex) {
        AuthContext.clear();
    }
}

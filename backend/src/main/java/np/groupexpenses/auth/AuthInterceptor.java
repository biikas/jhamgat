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
     * What a linked browser may NOT do. Anything that changes who controls the account, moves it, exports it,
     * or links more devices needs the phone. My Money stays on the phone (it has its own lock there).
     */
    static boolean blockedForWeb(String method, String path) {
        if (path.startsWith("/api/link/")) return !path.equals("/api/link/start") && !path.equals("/api/link/poll");
        if (path.startsWith("/api/auth/")) return !path.equals("/api/auth/logout") && !path.equals("/api/auth/me-session");
        if (path.startsWith("/api/me/money") || path.startsWith("/api/me/phone") || path.startsWith("/api/me/push-tokens")
                || path.startsWith("/api/me/receiving-profiles") || path.startsWith("/api/me/export")
                || path.startsWith("/api/me/deletion-impact") || path.startsWith("/api/calls")) return true;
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
            if (!proxy.trusted(req)) {
                throw new ApiException(HttpStatus.UNAUTHORIZED, "SESSION_EXPIRED", "Please sign in to continue.");
            }
            if (s.getExpiresAt() == null || !s.getExpiresAt().isAfter(now)) {
                s.setRevokedAt(now);
                sessions.save(s);
                throw new ApiException(HttpStatus.UNAUTHORIZED, "SESSION_EXPIRED",
                        "This browser was logged out after 7 days. Scan the code with your phone to use Jhamgat Web again.");
            }
            // Judge by the route Spring actually matched, not the raw URL (which can be %-encoded or padded).
            Object pattern = req.getAttribute(org.springframework.web.servlet.HandlerMapping.BEST_MATCHING_PATTERN_ATTRIBUTE);
            String path = pattern instanceof String p ? p
                    : new org.springframework.web.util.UrlPathHelper().getPathWithinApplication(req);
            if (blockedForWeb(req.getMethod(), path)) {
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

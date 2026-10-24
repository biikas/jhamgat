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

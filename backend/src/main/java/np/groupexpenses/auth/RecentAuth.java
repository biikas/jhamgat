package np.groupexpenses.auth;

import np.groupexpenses.common.ApiException;
import org.springframework.http.HttpStatus;

import java.time.Duration;
import java.time.Instant;

public final class RecentAuth {
    public static final Duration WINDOW = Duration.ofMinutes(10);

    private RecentAuth() {}

    public static void require() {
        AuthSession s = AuthContext.session();
        if (s.getRecentAuthAt() == null || s.getRecentAuthAt().plus(WINDOW).isBefore(Instant.now())) {
            throw new ApiException(HttpStatus.FORBIDDEN, "REAUTH_REQUIRED",
                    "For your security, confirm it's you with a code sent to your phone.");
        }
    }
}

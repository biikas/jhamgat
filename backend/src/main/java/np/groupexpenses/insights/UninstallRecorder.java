package np.groupexpenses.insights;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.insights.InsightsEntities.Uninstall;
import np.groupexpenses.insights.InsightsEntities.UninstallRepository;
import np.groupexpenses.push.PushToken;
import np.groupexpenses.push.PushTokenRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/** Remembers phones whose app was uninstalled before their push token is removed, for the admin Insights page. */
@Slf4j
@Service
@RequiredArgsConstructor
public class UninstallRecorder {
    private final PushTokenRepository tokens;
    private final UninstallRepository uninstalls;

    /** Google answered UNREGISTERED for this token: record it, then drop the token as before. */
    @Transactional
    public void gone(PushToken t) {
        try {
            if (t.getUserId() != null) {
                Uninstall u = new Uninstall();
                u.setUserId(t.getUserId());
                u.setPlatform(t.getPlatform());
                u.setTokenCreatedAt(t.getCreatedAt());
                u.setTokenLastSeenAt(t.getLastSeenAt());
                uninstalls.save(u);
            }
        } catch (RuntimeException e) {
            log.warn("Could not record uninstall for user {}: {}", t.getUserId(), e.toString());
        }
        tokens.deleteByToken(t.getToken());
    }

    /** The person registered a phone again. */
    @Transactional
    public void back(Long userId) {
        try {
            uninstalls.markBack(userId, Instant.now());
        } catch (RuntimeException e) {
            log.warn("Could not mark user {} back: {}", userId, e.toString());
        }
    }
}

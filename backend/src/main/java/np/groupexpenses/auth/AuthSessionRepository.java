package np.groupexpenses.auth;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface AuthSessionRepository extends JpaRepository<AuthSession, Long> {
    Optional<AuthSession> findByTokenHash(String tokenHash);
    List<AuthSession> findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(Long userId);
    List<AuthSession> findByLinkedBySessionIdAndRevokedAtIsNull(Long linkedBySessionId);
    long countByUserIdAndKindAndRevokedAtIsNull(Long userId, AuthSession.Kind kind);
    long countByUserIdAndKindAndRevokedAtIsNullAndExpiresAtAfter(Long userId, AuthSession.Kind kind, java.time.Instant now);
}

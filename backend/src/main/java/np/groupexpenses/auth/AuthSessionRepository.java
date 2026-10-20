package np.groupexpenses.auth;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface AuthSessionRepository extends JpaRepository<AuthSession, Long> {
    Optional<AuthSession> findByTokenHash(String tokenHash);
    List<AuthSession> findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(Long userId);
}

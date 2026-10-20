package np.groupexpenses.auth;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** One signed-in device. The bearer token itself is never stored, only its SHA-256. */
@Entity
@Table(indexes = @Index(columnList = "tokenHash", unique = true))
@Getter @Setter @NoArgsConstructor
public class AuthSession {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long userId;
    private String tokenHash;
    private String deviceName;
    private Instant createdAt = Instant.now();
    private Instant lastSeenAt = Instant.now();
    /** Last time the user proved possession of their phone on this device; gates receiving-detail changes. */
    private Instant recentAuthAt = Instant.now();
    private Instant revokedAt;
}

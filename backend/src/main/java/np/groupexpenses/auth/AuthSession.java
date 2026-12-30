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
    /**
     * APP = the phone; WEB = a browser linked by scanning a QR code with the phone (only accepted through the Jhamgat
     * Web server); DESKTOP = the Jhamgat desktop app (Windows/macOS), linked by QR or signed in with a code by SMS.
     */
    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 16)
    private Kind kind = Kind.APP;
    /** Hard sign-out time (linked browsers: 7 days after linking, however active they are). */
    private Instant expiresAt;
    /** The phone session that approved this browser; signing out on that phone signs this out too. */
    private Long linkedBySessionId;
    @Column(length = 64)
    private String clientIp;
    private String userAgent;

    public enum Kind { APP, WEB, DESKTOP }

    /** Any device that isn't the phone app (a browser or the desktop app): phone-only actions are refused. */
    public boolean isWeb() { return kind == Kind.WEB || kind == Kind.DESKTOP; }

    public boolean isDesktop() { return kind == Kind.DESKTOP; }
}

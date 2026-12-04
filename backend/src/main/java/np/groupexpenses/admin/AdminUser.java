package np.groupexpenses.admin;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** A staff account for the admin panel. Completely separate from app users (who sign in by phone). */
@Entity
@Table(name = "admin_user")
@Getter @Setter @NoArgsConstructor
public class AdminUser {
    /** Everything, including managing admin accounts. */
    public static final String SUPER_ADMIN = "SUPER_ADMIN";
    /** Statistics, records, reports and tickets; can suspend users. Cannot manage admin accounts. */
    public static final String SUPPORT = "SUPPORT";
    /** The SMS page only: send single and bulk SMS (to pasted lists) and see the admin-sent delivery log. Nothing else. */
    public static final String SMS_SENDER = "SMS_SENDER";

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @Column(length = 50, nullable = false, unique = true)
    private String username;
    @Column(length = 100, nullable = false)
    private String displayName;
    /** BCrypt. */
    @Column(length = 100, nullable = false)
    private String passwordHash;
    @Column(length = 20, nullable = false)
    private String role = SUPPORT;
    private boolean active = true;
    /** Set for new accounts and after a reset: the first page after sign-in is "choose a new password". */
    private boolean mustChangePassword = true;
    private int failedAttempts;
    private Instant lockedUntil;
    private Instant lastLoginAt;
    @Column(nullable = false)
    private Instant createdAt = Instant.now();
    private Long createdBy;

    public boolean isSuperAdmin() { return SUPER_ADMIN.equals(role); }

    public boolean isSmsSender() { return SMS_SENDER.equals(role); }

    /** Where this admin lands after signing in. */
    public String home() { return isSmsSender() ? "/admin/sms" : "/admin"; }

    public boolean isLocked() { return lockedUntil != null && lockedUntil.isAfter(Instant.now()); }
}

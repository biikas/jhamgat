package np.groupexpenses.user;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Table(name = "app_user", uniqueConstraints = @UniqueConstraint(columnNames = "phone"))
@Getter @Setter @NoArgsConstructor
public class User {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    /** E.164, e.g. +9779800000001. Null once the account is deleted. */
    private String phone;
    private String displayName;
    private Instant termsAcceptedAt;
    private Instant createdAt = Instant.now();
    private Instant deletedAt;
    /** Profile photo (stored_file with purpose AVATAR). Null = show initials. */
    private Long avatarFileId;
    /** Set by an admin. A suspended account can't sign in and all its sessions are revoked. */
    private Instant suspendedAt;
    @Column(length = 500)
    private String suspendedReason;
    /** Shows a verified tick next to the name. */
    private boolean verified;
    /** The Jhamgat team's own account: posts to everyone from the admin panel; nobody signs in to it. */
    private boolean official;

    /** The app version last reported by this person's phone ("0.1.18"), its build number, and when. */
    @Column(length = 30)
    private String appVersion;
    private Integer appBuild;
    private Instant appSeenAt;

    // Notification preferences (product defaults, user-editable)
    private boolean notifyPlans = true;
    private boolean notifyMessages = true;
    private boolean notifyExpenses = true;
    private boolean notifyPayments = true;
    private boolean notifyReminders = true;
    private boolean maskLockScreen = true;
    /** CHATS (people I share an active group or direct chat with) or NOBODY. */
    @Column(length = 10, nullable = false)
    private String phoneVisibility = "CHATS";
    private int quietStartHour = 21;
    private int quietEndHour = 8;

    public String getName() {
        return deletedAt != null ? "Deleted user" : displayName == null ? "New member" : displayName;
    }

    public String firstName() {
        String n = getName();
        int i = n.indexOf(' ');
        return i > 0 ? n.substring(0, i) : n;
    }
}

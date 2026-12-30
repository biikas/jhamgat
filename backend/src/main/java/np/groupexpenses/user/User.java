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
    /** Profile status: short text and an emoji, shown on the profile until statusUntil (null: until changed). */
    private String statusText;
    private String statusEmoji;
    private Instant statusUntil;

    /** The status if there is one and it hasn't run out; null otherwise. */
    public java.util.Map<String, Object> currentStatus() {
        if ((statusText == null || statusText.isBlank()) && statusEmoji == null) return null;
        if (statusUntil != null && statusUntil.isBefore(Instant.now())) return null;
        java.util.Map<String, Object> m = new java.util.LinkedHashMap<>();
        m.put("text", statusText);
        m.put("emoji", statusEmoji);
        m.put("until", statusUntil);
        return m;
    }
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
    private int quietStartHour = 21;
    private int quietEndHour = 8;

    // Games: the avatar frame and name style people see, the solo trek level, the daily streak and unlocked rewards.
    @Column(length = 32)
    private String avatarFrame;
    @Column(length = 32)
    private String nameStyle;
    private int trekLevel = 1;
    private int streakDays;
    private java.time.LocalDate streakDate;
    @Column(length = 1000)
    private String ownedItems;
    /** Jhamgat Premium: active until this moment (null = never had it). */
    private Instant premiumUntil;
    /** The Premium animated avatar effect this person picked (fire, thunder...); shown only while Premium. */
    @Column(length = 16)
    private String avatarAura;

    public boolean isPremium() { return premiumUntil != null && premiumUntil.isAfter(Instant.now()) && getDeletedAt() == null; }

    /** When this account tapped "Rate Jhamgat" (Google doesn't tell apps who has rated). */
    private Instant ratedAt;

    public java.util.Set<String> owned() {
        java.util.Set<String> out = new java.util.LinkedHashSet<>();
        if (ownedItems != null) for (String x : ownedItems.split(",")) if (!x.isBlank()) out.add(x.trim());
        return out;
    }

    public String getName() {
        return deletedAt != null ? "Deleted user" : displayName == null ? "New member" : displayName;
    }

    public String firstName() {
        String n = getName();
        int i = n.indexOf(' ');
        return i > 0 ? n.substring(0, i) : n;
    }
}

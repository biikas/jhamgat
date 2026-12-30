package np.groupexpenses.group;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Table(uniqueConstraints = @UniqueConstraint(columnNames = {"groupId", "userId"}))
@Getter @Setter @NoArgsConstructor
public class Membership {
    public enum Role { OWNER, ADMIN, MEMBER }
    public enum Status { ACTIVE, PENDING, DENIED, LEFT, REMOVED }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long groupId;
    private Long userId;
    @Enumerated(EnumType.STRING)
    private Role role = Role.MEMBER;
    @Enumerated(EnumType.STRING)
    private Status status = Status.ACTIVE;
    private Long invitedBy;
    private Instant requestedAt = Instant.now();
    /** Records created before this instant are not visible unless the member is a party to them. */
    private Instant joinedAt;
    private Instant leftAt;
    private boolean muted;
    /** Muted until this time (8 hours, 1 week); null with muted = always. */
    private Instant mutedUntil;
    /** Archived just for this person (their chat list); not the owner's group-wide archive. */
    private Instant archivedByMeAt;

    public boolean isMutedNow() { return muted && (mutedUntil == null || mutedUntil.isAfter(Instant.now())); }

    public boolean isActive() { return status == Status.ACTIVE; }
    public boolean canManage() { return isActive() && (role == Role.OWNER || role == Role.ADMIN); }
}

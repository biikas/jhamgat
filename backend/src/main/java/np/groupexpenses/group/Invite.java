package np.groupexpenses.group;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Table(uniqueConstraints = @UniqueConstraint(columnNames = "code"))
@Getter @Setter @NoArgsConstructor
public class Invite {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long groupId;
    /** Optional: land the joiner on this outing after joining. */
    private Long outingId;
    /** Short human code, e.g. FRI-4829. Also the token in the invite link. */
    private String code;
    private Long createdBy;
    private Instant createdAt = Instant.now();
    private Instant expiresAt;
    private Instant revokedAt;
}

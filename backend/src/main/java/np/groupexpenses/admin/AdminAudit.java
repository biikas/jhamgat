package np.groupexpenses.admin;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** Append-only record of every admin sign-in, change and sensitive view. Never edited or deleted from the panel. */
@Entity
@Table(name = "admin_audit")
@Getter @Setter @NoArgsConstructor
public class AdminAudit {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long adminId;
    @Column(length = 50, nullable = false)
    private String adminUsername;
    @Column(length = 40, nullable = false)
    private String action;
    @Column(length = 30)
    private String targetType;
    private Long targetId;
    @Column(length = 1000)
    private String detail;
    @Column(length = 64)
    private String ip;
    @Column(nullable = false)
    private Instant createdAt = Instant.now();
}

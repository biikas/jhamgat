package np.groupexpenses.expense;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** A proposed change to a bill after money has moved. Applies only once every affected person accepts. */
@Entity
@Getter @Setter @NoArgsConstructor
public class Adjustment {
    public enum Status { PENDING, APPLIED, REJECTED, CANCELLED }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long expenseId;
    private int baseVersionNo;
    private Long proposerId;
    private long oldTotalMinor;
    private long newTotalMinor;
    @Column(length = 500)
    private String reason;
    private Long questionId;
    private String splitModeProposed;
    @Enumerated(EnumType.STRING)
    private Status status = Status.PENDING;
    private Instant createdAt = Instant.now();
    private Instant resolvedAt;
    @Version
    private long lockVersion;
}

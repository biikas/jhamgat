package np.groupexpenses.expense;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Getter @Setter @NoArgsConstructor
public class SplitQuestion {
    public enum Status { OPEN, RESOLVED }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long expenseId;
    /** The exact bill version being questioned. */
    private int versionNo;
    private Long askerId;
    /** What the asker believes their share should be. */
    private Long suggestedAmountMinor;
    @Column(length = 500)
    private String reason;
    @Enumerated(EnumType.STRING)
    private Status status = Status.OPEN;
    @Column(length = 500)
    private String response;
    private Long responderId;
    private Instant respondedAt;
    /** EXPLAINED, ADJUSTED, WITHDRAWN */
    private String outcome;
    private Instant createdAt = Instant.now();
    private Instant resolvedAt;
}

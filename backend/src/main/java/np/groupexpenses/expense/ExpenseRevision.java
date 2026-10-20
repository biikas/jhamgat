package np.groupexpenses.expense;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** Immutable snapshot of a bill version. History is never rewritten. */
@Entity
@Getter @Setter @NoArgsConstructor
public class ExpenseRevision {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long expenseId;
    private int versionNo;
    /** CREATED, APPROVED, EDITED, ADJUSTED, VOIDED, DECLINED */
    private String kind;
    private String title;
    private long totalMinor;
    private String splitMode;
    /** "userId:amount,userId:amount" in split order. */
    @Column(length = 2000)
    private String sharesCsv;
    @Column(length = 500)
    private String reason;
    private Long actorId;
    private Instant createdAt = Instant.now();
}

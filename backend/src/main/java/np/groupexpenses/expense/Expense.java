package np.groupexpenses.expense;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;
import java.time.LocalDate;

@Entity
@Table(uniqueConstraints = @UniqueConstraint(columnNames = {"authorId", "clientRequestId"}),
        indexes = {@Index(columnList = "groupId"), @Index(columnList = "outingId")})
@Getter @Setter @NoArgsConstructor
public class Expense {
    /** Drafts live on the device until published, so the server never holds a "draft" expense. */
    public enum Status { AWAITING_PAYER_APPROVAL, PAYER_DECLINED, POSTED, ADJUSTED, VOIDED }
    public enum ReviewFlag { NONE, NEEDS_REVIEW, RESOLVED }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long groupId;
    /** Null = "General expenses" of the group. */
    private Long outingId;
    private String title;
    private String category = "FOOD";
    private String merchant;
    @Column(length = 1000)
    private String note;
    private LocalDate expenseDate;
    private long totalMinor;
    private Long payerId;
    private Long authorId;
    @Enumerated(EnumType.STRING)
    private Status status = Status.POSTED;
    /** EQUAL or EXACT */
    private String splitMode = "EQUAL";
    private int versionNo = 1;
    @Enumerated(EnumType.STRING)
    private ReviewFlag reviewFlag = ReviewFlag.NONE;
    private String clientRequestId;
    private Long receiptFileId;
    @Column(length = 500)
    private String statusReason;
    private Instant createdAt = Instant.now();
    private Instant postedAt;
    @Version
    private long lockVersion;

    public boolean isLive() {
        return status == Status.POSTED || status == Status.ADJUSTED;
    }
}

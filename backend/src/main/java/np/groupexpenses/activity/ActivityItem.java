package np.groupexpenses.activity;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/**
 * One entry in a person's Activity feed. "Unread" and "action required" are independent:
 * reading an item never resolves it.
 */
@Entity
@Table(indexes = @Index(columnList = "userId,createdAt"))
@Getter @Setter @NoArgsConstructor
public class ActivityItem {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long userId;
    /** PAYMENTS, PLANS, MESSAGES, EXPENSES, GROUP */
    private String category;
    private String type;
    private String title;
    private String body;
    private Long groupId;
    private Long actorId;
    /** EXPENSE, CLAIM, OUTING, GROUP, QUESTION, ADJUSTMENT */
    private String refType;
    private Long refId;
    /** How many events this item collapses (used for chat messages). */
    private int eventCount = 1;
    private boolean unread = true;
    private boolean actionRequired;
    private Instant resolvedAt;
    private Instant createdAt = Instant.now();
}

package np.groupexpenses.payment;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Getter @Setter @NoArgsConstructor
public class Reminder {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long expenseId;
    /** Outing (or 0 for general expenses): the rate limit is per person per outing. */
    private Long outingKey;
    private Long fromUserId;
    private Long toUserId;
    private Instant sentAt = Instant.now();
}

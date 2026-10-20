package np.groupexpenses.payment;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** Append-only audit trail for a claim: who did what, when. */
@Entity
@Getter @Setter @NoArgsConstructor
public class ClaimEvent {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long claimId;
    private Long actorId;
    /** REPORTED, RECORDED, CONFIRMED, NOT_RECEIVED, AMOUNT_DIFFERS, RECHECK_REQUESTED, CORRECTION_ACCEPTED, WITHDRAWN, REVERSED, FLAGGED */
    private String type;
    @Column(length = 500)
    private String note;
    private Long amountMinor;
    private Instant createdAt = Instant.now();

    public ClaimEvent(Long claimId, Long actorId, String type, String note, Long amountMinor) {
        this.claimId = claimId;
        this.actorId = actorId;
        this.type = type;
        this.note = note;
        this.amountMinor = amountMinor;
    }
}

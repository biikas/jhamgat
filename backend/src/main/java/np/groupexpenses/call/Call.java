package np.groupexpenses.call;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** A one-to-one voice call in a direct chat. Media flows phone to phone (or through TURN); this only sets it up. */
@Entity
@Table(name = "call_log")
@Getter @Setter @NoArgsConstructor
public class Call {
    /** RINGING → ACCEPTED → ENDED, or RINGING → DECLINED / CANCELLED / MISSED. */
    public static final String RINGING = "RINGING", ACCEPTED = "ACCEPTED", ENDED = "ENDED",
            DECLINED = "DECLINED", CANCELLED = "CANCELLED", MISSED = "MISSED";

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long groupId;
    private Long callerId;
    private Long calleeId;
    private String status = RINGING;
    @Column(columnDefinition = "text")
    private String offerSdp;
    @Column(columnDefinition = "text")
    private String answerSdp;
    private Instant createdAt = Instant.now();
    private Instant answeredAt;
    private Instant endedAt;
    /** Each person can clear the call from their own call log; the other person still sees it. */
    private boolean callerHidden;
    private boolean calleeHidden;

    public boolean isLive() { return RINGING.equals(status) || ACCEPTED.equals(status); }
    public boolean involves(Long userId) { return userId.equals(callerId) || userId.equals(calleeId); }
    public Long other(Long userId) { return userId.equals(callerId) ? calleeId : callerId; }
}

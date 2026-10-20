package np.groupexpenses.payment;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;
import java.util.EnumSet;
import java.util.Set;

/**
 * A record that money moved outside the app. A sender's report is never proof: only the recipient's
 * confirmation (or the recipient recording it themselves) makes it count toward settlement.
 */
@Entity
@Table(uniqueConstraints = @UniqueConstraint(columnNames = {"createdBy", "clientRequestId"}),
        indexes = {@Index(columnList = "expenseId"), @Index(columnList = "recipientId,status"), @Index(columnList = "senderId")})
@Getter @Setter @NoArgsConstructor
public class PaymentClaim {
    /** PAYMENT = participant → bill payer. REFUND = bill payer → participant (returning an overpayment). */
    public enum Kind { PAYMENT, REFUND }

    public enum Status {
        AWAITING_CONFIRMATION, CONFIRMED, NOT_RECEIVED, AMOUNT_DIFFERS, WITHDRAWN, REVERSED,
        /** Amount-differs claim superseded by the corrected, confirmed record. Evidence kept. */
        CORRECTED
    }

    public enum Origin { SENDER_REPORTED, RECIPIENT_RECORDED, RECIPIENT_CORRECTED }

    /** States that still reserve money against duplicate payment. */
    public static final Set<Status> RESERVING = EnumSet.of(Status.AWAITING_CONFIRMATION, Status.NOT_RECEIVED, Status.AMOUNT_DIFFERS);

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long expenseId;
    private Long groupId;
    @Enumerated(EnumType.STRING)
    private Kind kind = Kind.PAYMENT;
    private Long senderId;
    private Long recipientId;
    private Long createdBy;
    private long amountMinor;
    /** QR, BANK_TRANSFER, WALLET, CASH, OTHER */
    private String method;
    private String reference;
    private Instant sentAt;
    private Instant createdAt = Instant.now();
    @Enumerated(EnumType.STRING)
    private Status status = Status.AWAITING_CONFIRMATION;
    @Enumerated(EnumType.STRING)
    private Origin origin = Origin.SENDER_REPORTED;
    private Long destinationProfileId;
    /** What the sender saw when paying: "provider · name · account". Kept even if the profile later changes. */
    @Column(length = 500)
    private String destinationSnapshot;
    private boolean usedPreviousDestination;
    private boolean excessAcknowledged;
    private Long proofFileId;
    private Long proposedAmountMinor;
    @Column(length = 500)
    private String responseNote;
    private Instant confirmedAt;
    private Long correctedFromId;
    private Instant flaggedAt;
    @Column(length = 500)
    private String flagNote;
    private String clientRequestId;
    @Version
    private long lockVersion;
}

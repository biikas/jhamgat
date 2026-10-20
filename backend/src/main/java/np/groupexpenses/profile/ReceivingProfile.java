package np.groupexpenses.profile;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/**
 * "How friends pay you". Immutable once saved: an edit creates a new row and retires the old one,
 * so every claim keeps the exact destination the sender saw.
 */
@Entity
@Getter @Setter @NoArgsConstructor
public class ReceivingProfile {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long userId;
    /** Free-text provider label chosen by the owner, e.g. "eSewa", "Khalti", "NIC Asia". */
    private String providerLabel;
    private String recipientName;
    private String accountIdentifier;
    @Column(length = 2000)
    private String qrPayload;
    private Long qrFileId;
    /** DECODED, UNSUPPORTED, UNREADABLE, NONE */
    private String decodeStatus = "NONE";
    /** Name read from the QR, if any; compared with recipientName to flag discrepancies. */
    private String decodedName;
    private boolean isDefault;
    private Instant createdAt = Instant.now();
    private Instant retiredAt;
    private Long replacedById;

    public String snapshot() {
        StringBuilder sb = new StringBuilder(providerLabel).append(" · ").append(recipientName);
        if (accountIdentifier != null && !accountIdentifier.isBlank()) sb.append(" · ").append(accountIdentifier);
        return sb.toString();
    }
}

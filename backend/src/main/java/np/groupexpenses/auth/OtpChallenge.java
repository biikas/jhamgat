package np.groupexpenses.auth;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Getter @Setter @NoArgsConstructor
public class OtpChallenge {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private String phone;
    private String codeHash;
    private Instant createdAt = Instant.now();
    private Instant expiresAt;
    private int attempts;
    private boolean consumed;
    /** LOGIN or PHONE_CHANGE or REAUTH */
    private String purpose;
    private Long userId;
}

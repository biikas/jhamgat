package np.groupexpenses.sms;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** Every text message the app would send. Until an SMS provider is connected, this table is the outbox. */
@Entity
@Table(name = "sms_log", indexes = @Index(name = "idx_sms_log_phone_created", columnList = "phone,createdAt"))
@Getter @Setter @NoArgsConstructor
public class SmsLog {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @Column(length = 20, nullable = false)
    private String phone;
    @Column(length = 500, nullable = false)
    private String message;
    /** LOGIN, REAUTH, PHONE_CHANGE */
    @Column(length = 20, nullable = false)
    private String purpose;
    /** LOG_ONLY now; SPARROW once integrated. */
    @Column(length = 30, nullable = false)
    private String provider;
    /** LOGGED (not sent), SENT, FAILED */
    @Column(length = 20, nullable = false)
    private String status;
    @Column(length = 100)
    private String providerReference;
    @Column(length = 500)
    private String error;
    @Column(nullable = false)
    private Instant createdAt = Instant.now();
    private Instant sentAt;
}

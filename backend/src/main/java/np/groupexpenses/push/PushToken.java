package np.groupexpenses.push;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** One device that can receive push notifications for a person (an FCM registration token). */
@Entity
@Table(indexes = @Index(columnList = "userId"), uniqueConstraints = @UniqueConstraint(columnNames = "token"))
@Getter @Setter @NoArgsConstructor
public class PushToken {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long userId;
    @Column(length = 512, nullable = false)
    private String token;
    /** ANDROID or IOS */
    @Column(length = 10)
    private String platform;

    /** The notification sound chosen on this device (see PushService.TONES); null = Jhamgat classic. */
    @Column(length = 20)
    private String tone;
    private Instant createdAt = Instant.now();
    private Instant lastSeenAt = Instant.now();
}

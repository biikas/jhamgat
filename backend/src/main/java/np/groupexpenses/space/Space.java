package np.groupexpenses.space;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

/** A community with text channels and voice rooms (Jhamgat Desktop "Spaces"). */
@Entity
@Table(name = "chat_space")
@Getter @Setter @NoArgsConstructor
public class Space {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private String name;
    private String emoji;
    private String color;
    private String description;
    private Long ownerId;
    private String inviteCode;
    private Instant createdAt = Instant.now();
}

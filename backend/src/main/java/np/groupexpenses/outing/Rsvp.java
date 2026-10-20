package np.groupexpenses.outing;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Table(uniqueConstraints = @UniqueConstraint(columnNames = {"outingId", "userId"}))
@Getter @Setter @NoArgsConstructor
public class Rsvp {
    public enum Response { INVITED, GOING, MAYBE, NOT_GOING }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long outingId;
    private Long userId;
    @Enumerated(EnumType.STRING)
    private Response response = Response.INVITED;
    private Instant updatedAt = Instant.now();
}

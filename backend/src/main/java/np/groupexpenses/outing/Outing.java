package np.groupexpenses.outing;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.Instant;

@Entity
@Getter @Setter @NoArgsConstructor
public class Outing {
    /** Lifecycle: PLANNED → ACTIVE → SETTLING → ARCHIVED; CANCELLED from PLANNED/ACTIVE. */
    public enum Status { PLANNED, ACTIVE, SETTLING, ARCHIVED, CANCELLED }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long groupId;
    private String title;
    /** MOVIE, DINNER, TRIP, SPORTS, PARTY, OTHER */
    private String activityType = "OTHER";
    private Instant startAt;
    private Instant endAt;
    private String location;
    private String mapLink;
    /** A plan, never a debt. Paisa per person. */
    private Long budgetPerPersonMinor;
    @Column(length = 2000)
    private String notes;
    @Column(length = 1000)
    private String pinnedNote;
    private Long pinnedBy;
    private Long organiserId;
    @Enumerated(EnumType.STRING)
    private Status status = Status.PLANNED;
    @Column(length = 500)
    private String statusReason;
    private Long repeatedFromId;
    private Instant createdAt = Instant.now();
    private Instant updatedAt = Instant.now();
}

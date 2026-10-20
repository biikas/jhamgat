package np.groupexpenses.expense;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

@Entity
@Getter @Setter @NoArgsConstructor
public class AdjustmentShare {
    public enum Ack { NOT_REQUIRED, PENDING, ACCEPTED, REJECTED }

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long adjustmentId;
    private Long userId;
    private long oldAmountMinor;
    private long newAmountMinor;
    private int position;
    @Enumerated(EnumType.STRING)
    private Ack ack = Ack.NOT_REQUIRED;
    @Column(length = 500)
    private String note;
}

package np.groupexpenses.expense;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

@Entity
@Table(uniqueConstraints = @UniqueConstraint(columnNames = {"expenseId", "userId"}))
@Getter @Setter @NoArgsConstructor
public class ExpenseShare {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long expenseId;
    private Long userId;
    private long amountMinor;
    private int position;

    public ExpenseShare(Long expenseId, Long userId, long amountMinor, int position) {
        this.expenseId = expenseId;
        this.userId = userId;
        this.amountMinor = amountMinor;
        this.position = position;
    }
}

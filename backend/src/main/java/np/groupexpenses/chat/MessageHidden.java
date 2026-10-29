package np.groupexpenses.chat;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.Collection;
import java.util.List;

/** "Delete for me": one person no longer sees this message; everyone else still does. */
@Entity(name = "MessageHidden")
@Table(name = "message_hidden", uniqueConstraints = @UniqueConstraint(name = "uk_message_hidden_message_id_user_id", columnNames = {"messageId", "userId"}))
@Getter @Setter @NoArgsConstructor
public class MessageHidden {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long messageId;
    private Long userId;
    @Column(nullable = false)
    private Instant createdAt = Instant.now();

    public interface Repo extends JpaRepository<MessageHidden, Long> {
        boolean existsByMessageIdAndUserId(Long messageId, Long userId);
        List<MessageHidden> findByUserIdAndMessageIdIn(Long userId, Collection<Long> messageIds);
    }
}

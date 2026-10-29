package np.groupexpenses.chat;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

/**
 * How far one member has read a group's chat: every message with an id up to {@code lastReadId} counts as seen
 * by them. One row per member per group, so "seen by" works without a row per message.
 */
@Entity(name = "ChatRead")
@Table(name = "chat_read", uniqueConstraints = @UniqueConstraint(name = "uk_chat_read_group_id_user_id", columnNames = {"groupId", "userId"}))
@Getter @Setter @NoArgsConstructor
public class ChatRead {
    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long groupId;
    private Long userId;
    private long lastReadId;

    /** "Delete chat": messages up to this id are gone for this member only (one-to-one chats). */
    private long clearedUpTo;
    @Column(nullable = false)
    private Instant updatedAt = Instant.now();

    public interface Repo extends JpaRepository<ChatRead, Long> {
        List<ChatRead> findByGroupId(Long groupId);
        Optional<ChatRead> findByGroupIdAndUserId(Long groupId, Long userId);
    }
}

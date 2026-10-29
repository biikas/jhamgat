package np.groupexpenses.chat;

import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface MessageRepository extends JpaRepository<Message, Long> {
    /** Unread for a member: newer than their read marker, from someone else, sent after they joined. */
    long countByGroupIdAndIdGreaterThanAndSenderIdNotAndCreatedAtAfterAndDeletedAtIsNull(Long groupId, Long afterId, Long senderId, java.time.Instant joinedAt);

    List<Message> findTop100ByGroupIdAndCreatedAtAfterOrderByIdDesc(Long groupId, Instant after);
    List<Message> findTop100ByOutingIdAndCreatedAtAfterOrderByIdDesc(Long outingId, Instant after);
    Optional<Message> findFirstByGroupIdOrderByIdDesc(Long groupId);
    List<Message> findTop20ByGroupIdAndIdGreaterThanOrderByIdDesc(Long groupId, Long afterId);
    Optional<Message> findBySenderIdAndClientId(Long senderId, String clientId);
    List<Message> findByImageFileId(Long fileId);
    long countByOutingIdAndDeletedAtIsNull(Long outingId);
}

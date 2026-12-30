package np.groupexpenses.chat;

import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface MessageRepository extends JpaRepository<Message, Long> {
    /** Unread for a member: newer than their read marker, from someone else, sent after they joined. */
    /**
     * Unseen messages per chat for one person, in one query: after their read point (or "Delete chat" point), since
     * they joined, from someone else, not deleted. Rows are [groupId, count]; chats with none are left out.
     */
    @org.springframework.data.jpa.repository.Query("""
            select m.groupId, count(m) from Message m
              join Membership mem on mem.groupId = m.groupId and mem.userId = ?1
              left join ChatRead r on r.groupId = m.groupId and r.userId = ?1
            where m.senderId <> ?1 and m.deletedAt is null
              and (mem.joinedAt is null or m.createdAt > mem.joinedAt)
              and m.id > coalesce(r.lastReadId, 0) and m.id > coalesce(r.clearedUpTo, 0)
            group by m.groupId""")
    List<Object[]> unreadByGroup(Long userId);

    List<Message> findTop100ByGroupIdAndIdGreaterThanAndCreatedAtAfterOrderByIdDesc(Long groupId, Long afterId, java.time.Instant joinedAt);

    long countByGroupIdAndIdGreaterThanAndSenderIdNotAndCreatedAtAfterAndDeletedAtIsNull(Long groupId, Long afterId, Long senderId, java.time.Instant joinedAt);

    List<Message> findTop100ByGroupIdAndCreatedAtAfterOrderByIdDesc(Long groupId, Instant after);
    /** Scrolling up: the 50 messages before one the chat already shows. */
    List<Message> findTop50ByGroupIdAndIdLessThanAndCreatedAtAfterOrderByIdDesc(Long groupId, Long beforeId, Instant after);
    List<Message> findTop100ByOutingIdAndCreatedAtAfterOrderByIdDesc(Long outingId, Instant after);
    Optional<Message> findFirstByGroupIdOrderByIdDesc(Long groupId);
    List<Message> findTop20ByGroupIdAndIdGreaterThanOrderByIdDesc(Long groupId, Long afterId);
    Optional<Message> findBySenderIdAndClientId(Long senderId, String clientId);
    List<Message> findByImageFileId(Long fileId);

    /** Search in one chat: words in messages since the person joined, newest first. */
    @org.springframework.data.jpa.repository.Query("select m from Message m where m.groupId = :gid and m.createdAt > :after and m.deletedAt is null"
            + " and m.body is not null and lower(m.body) like lower(concat('%', :q, '%')) escape '!' order by m.id desc")
    List<Message> search(@org.springframework.data.repository.query.Param("gid") Long groupId,
                         @org.springframework.data.repository.query.Param("after") Instant after,
                         @org.springframework.data.repository.query.Param("q") String q,
                         org.springframework.data.domain.Pageable page);
    long countByOutingIdAndDeletedAtIsNull(Long outingId);
}

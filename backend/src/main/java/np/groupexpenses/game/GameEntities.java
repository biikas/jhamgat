package np.groupexpenses.game;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.time.Instant;
import java.util.Collection;
import java.util.List;

/** Games played in a chat, and the points ledger. */
public final class GameEntities {
    private GameEntities() {}

    /**
     * One game in a chat. The apps hold the rules: the server keeps the shared state (JSON), who sits where, and a
     * version so two phones never overwrite each other's move. Friends-only play, so the server doesn't referee moves.
     */
    @Entity(name = "Game")
    @Table(name = "game", indexes = @Index(columnList = "groupId,id"))
    @Getter @Setter @NoArgsConstructor
    public static class Game {
        public enum Status { OPEN, ACTIVE, DONE, CANCELLED }

        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        /** The chat it was started in; null for a quick match with a stranger (only its players can see it). */
        private Long groupId;
        /** A quick match: strangers, so no chat, only preset phrases and reactions. */
        @Column(nullable = false)
        private boolean publicMatch;
        /** CHESS, LUDO, CALLBREAK or MARRIAGE. */
        @Column(length = 16, nullable = false)
        private String kind;
        @Enumerated(EnumType.STRING)
        @Column(length = 16, nullable = false)
        private Status status = Status.OPEN;
        @Column(nullable = false)
        private Long createdBy;
        @Column(columnDefinition = "text")
        private String config;
        /** JSON list: {"userId":5} for a person, {"open":true} for a free seat, {"bot":"medium"} for the computer. */
        @Column(columnDefinition = "text")
        private String seats;
        @Column(columnDefinition = "mediumtext")
        private String state;
        private long version;
        /** Seat numbers that won, comma-separated. */
        @Column(length = 100)
        private String winners;
        private Long messageId;
        private Instant createdAt = Instant.now();
        private Instant updatedAt = Instant.now();
        private Instant finishedAt;
    }

    public interface GameRepository extends JpaRepository<Game, Long> {
        List<Game> findTop20ByGroupIdOrderByIdDesc(Long groupId);
    }

    /** Points earned (positive) or spent (negative). Leaderboards count only what was earned. */
    @Entity(name = "PointsEntry")
    @Table(name = "points_entry", indexes = {@Index(columnList = "userId,createdAt"), @Index(columnList = "createdAt")})
    @Getter @Setter @NoArgsConstructor
    public static class PointsEntry {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(nullable = false)
        private Long userId;
        private int points;
        @Column(length = 40, nullable = false)
        private String reason;
        @Column(length = 80)
        private String ref;
        private Instant createdAt = Instant.now();
    }

    public interface PointsRepository extends JpaRepository<PointsEntry, Long> {
        @Query("select coalesce(sum(p.points), 0) from PointsEntry p where p.userId = ?1")
        long balance(Long userId);

        @Query("select coalesce(sum(p.points), 0) from PointsEntry p where p.userId = ?1 and p.points > 0 and p.reason <> 'GIFT' and p.createdAt >= ?2")
        long earnedSince(Long userId, Instant since);

        @Query("select p.userId, sum(p.points) from PointsEntry p where p.points > 0 and p.reason <> 'GIFT' and p.createdAt >= ?1 group by p.userId order by sum(p.points) desc")
        List<Object[]> earnedByUser(Instant since);

        @Query("select p.userId, sum(p.points) from PointsEntry p where p.points > 0 and p.reason <> 'GIFT' and p.createdAt >= ?1 and p.createdAt < ?2 and p.userId in ?3 group by p.userId")
        List<Object[]> earnedByUsersBetween(Instant from, Instant to, Collection<Long> users);

        @Query("select p.userId, sum(p.points) from PointsEntry p where p.points > 0 and p.reason <> 'GIFT' and p.createdAt >= ?1 and p.userId in ?2 group by p.userId")
        List<Object[]> earnedByUsers(Instant since, Collection<Long> users);

        long countByUserIdAndReasonAndCreatedAtAfter(Long userId, String reason, Instant after);

        boolean existsByUserIdAndReasonAndRef(Long userId, String reason, String ref);

        List<PointsEntry> findTop30ByUserIdOrderByIdDesc(Long userId);
    }
}

package np.groupexpenses.explore;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

/** Explore's own tables. */
public final class ExploreEntities {
    private ExploreEntities() {}

    /** A place someone saved. Only Google's place ID is kept; details are fetched fresh when opened. */
    @Entity(name = "ExploreSavedPlace")
    @Table(name = "explore_saved_place", uniqueConstraints = @UniqueConstraint(columnNames = {"userId", "placeId"}))
    @Getter @Setter @NoArgsConstructor
    public static class SavedPlace {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(nullable = false)
        private Long userId;
        @Column(length = 300, nullable = false)
        private String placeId;
        /** The name when saved, so the list shows something before details load. */
        @Column(length = 200, nullable = false)
        private String label;
        @Column(length = 100)
        private String kind;
        private Instant createdAt = Instant.now();
    }

    /** One question asked to Explore. */
    @Entity(name = "ExploreQuery")
    @Table(name = "explore_query", indexes = {@Index(columnList = "userId,createdAt"), @Index(columnList = "createdAt")})
    @Getter @Setter @NoArgsConstructor
    public static class ExploreQuery {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(nullable = false)
        private Long userId;
        @Column(length = 1000, nullable = false)
        private String question;
        @Column(columnDefinition = "text")
        private String reply;
        /** Comma-separated Google place IDs shown. */
        @Column(columnDefinition = "text")
        private String placeIds;
        /** OK, FAILED */
        @Column(length = 20, nullable = false)
        private String status;
        private Long inputTokens;
        private Long outputTokens;
        private Integer searches;
        private Long millis;
        private Instant createdAt = Instant.now();
    }

    public interface SavedPlaceRepository extends JpaRepository<SavedPlace, Long> {
        List<SavedPlace> findByUserIdOrderByIdDesc(Long userId);
        Optional<SavedPlace> findByUserIdAndPlaceId(Long userId, String placeId);
        boolean existsByUserIdAndPlaceId(Long userId, String placeId);
    }

    public interface ExploreQueryRepository extends JpaRepository<ExploreQuery, Long> {
        long countByUserIdAndCreatedAtAfter(Long userId, Instant after);
        List<ExploreQuery> findTop30ByUserIdOrderByIdDesc(Long userId);
        List<ExploreQuery> findTop100ByOrderByIdDesc();
        long countByCreatedAtAfter(Instant after);
        @Query("select coalesce(sum(q.inputTokens),0) from ExploreQuery q where q.createdAt > ?1")
        long inputTokensSince(Instant after);
        @Query("select coalesce(sum(q.outputTokens),0) from ExploreQuery q where q.createdAt > ?1")
        long outputTokensSince(Instant after);
        @Query("select count(distinct q.userId) from ExploreQuery q where q.createdAt > ?1")
        long usersSince(Instant after);
    }
}

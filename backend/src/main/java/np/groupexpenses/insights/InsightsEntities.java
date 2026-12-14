package np.groupexpenses.insights;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

import java.time.Instant;

/** Tables behind the admin Insights page. */
public final class InsightsEntities {
    private InsightsEntities() {}

    /** Time someone spent on one screen. {@code closedApp} = the app went to the background from this screen. */
    @Entity(name = "AppScreenVisit")
    @Table(name = "app_screen_visit", indexes = {@Index(columnList = "startedAt"), @Index(columnList = "userId,startedAt")})
    @Getter @Setter @NoArgsConstructor
    public static class ScreenVisit {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(nullable = false)
        private Long userId;
        /** One app open (from opening or returning to the app until it goes to the background). */
        @Column(length = 40, nullable = false)
        private String visitKey;
        /** Route pattern, e.g. /groups/:id. */
        @Column(length = 80, nullable = false)
        private String screen;
        @Column(nullable = false)
        private Instant startedAt;
        private long millis;
        private boolean closedApp;
        private Integer appBuild;
    }

    public interface ScreenVisitRepository extends JpaRepository<ScreenVisit, Long> {}

    /** Google said this phone's push token is no longer registered: the app was uninstalled (or its data cleared). */
    @Entity(name = "AppUninstall")
    @Table(name = "app_uninstall", indexes = {@Index(columnList = "userId"), @Index(columnList = "detectedAt")})
    @Getter @Setter @NoArgsConstructor
    public static class Uninstall {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(nullable = false)
        private Long userId;
        @Column(length = 10)
        private String platform;
        @Column(nullable = false)
        private Instant detectedAt = Instant.now();
        private Instant tokenCreatedAt;
        private Instant tokenLastSeenAt;
        /** When this person registered a phone again (reinstalled or signed in elsewhere). */
        private Instant backAt;
    }

    public interface UninstallRepository extends JpaRepository<Uninstall, Long> {
        @Modifying
        @Query("update AppUninstall u set u.backAt = :at where u.userId = :userId and u.backAt is null and u.detectedAt < :at")
        int markBack(Long userId, Instant at);
    }
}

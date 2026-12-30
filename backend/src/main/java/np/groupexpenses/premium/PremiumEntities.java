package np.groupexpenses.premium;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;

import java.io.Serializable;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

/** Tables behind Jhamgat Premium (Flyway V35). */
public final class PremiumEntities {
    private PremiumEntities() {}

    /** One grant, extension or revoke. */
    @Entity(name = "PremiumSubscription")
    @Table(name = "premium_subscription")
    @Getter @Setter @NoArgsConstructor
    public static class Subscription {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long userId;
        private String plan;
        private int days;
        private Integer price;
        private Instant startsAt;
        private Instant endsAt;
        /** ACTIVE, REVOKED */
        private String status;
        private Long grantedBy;
        private String note;
        private Instant createdAt = Instant.now();
    }

    /** A person picked a plan and went to WhatsApp to pay. PENDING until an admin approves or rejects it. */
    @Entity(name = "PremiumRequest")
    @Table(name = "premium_request")
    @Getter @Setter @NoArgsConstructor
    public static class Request {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long userId;
        private String plan;
        private int price;
        /** PENDING, APPROVED, REJECTED */
        private String status;
        private Instant createdAt = Instant.now();
        private Instant decidedAt;
        private Long decidedBy;
        private String note;
    }

    @Getter @Setter @NoArgsConstructor
    public static class DailyKey implements Serializable {
        private Long userId;
        private LocalDate day;

        public DailyKey(Long userId, LocalDate day) { this.userId = userId; this.day = day; }

        @Override public boolean equals(Object o) {
            return o instanceof DailyKey k && k.userId.equals(userId) && k.day.equals(day);
        }
        @Override public int hashCode() { return userId.hashCode() * 31 + day.hashCode(); }
    }

    /** Today's counters for one person. */
    @Entity(name = "PremiumDaily")
    @Table(name = "premium_daily")
    @IdClass(DailyKey.class)
    @Getter @Setter @NoArgsConstructor
    public static class Daily {
        @Id private Long userId;
        @Id @Column(name = "usage_day") private LocalDate day;
        private int effects;
        private int nudges;
        private int sales;
    }

    public interface SubscriptionRepo extends JpaRepository<Subscription, Long> {
        List<Subscription> findByUserIdOrderByIdDesc(Long userId);
        List<Subscription> findTop100ByOrderByIdDesc();
    }

    public interface RequestRepo extends JpaRepository<Request, Long> {
        Optional<Request> findFirstByUserIdAndStatusOrderByIdDesc(Long userId, String status);
        List<Request> findByStatusOrderByIdAsc(String status);
        List<Request> findTop50ByStatusNotOrderByIdDesc(String status);
        long countByStatus(String status);
        boolean existsByUserIdAndStatus(Long userId, String status);
    }

    public interface DailyRepo extends JpaRepository<Daily, DailyKey> {}
}

package np.groupexpenses.support;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public final class SupportEntities {
    private SupportEntities() {}

    @Entity(name = "ContentReport")
    @Table(name = "content_report")
    @Getter @Setter @NoArgsConstructor
    public static class ContentReport {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long reporterId;
        /** MESSAGE, USER, QR, EXPENSE */
        private String targetType;
        private Long targetId;
        private String reason;
        @Column(length = 1000)
        private String details;
        /** OPEN, REVIEWING, ACTION_TAKEN, DISMISSED */
        private String status = "OPEN";
        private Instant createdAt = Instant.now();
        private Instant resolvedAt;
        /** admin_user.id */
        private Long resolvedBy;
        @Column(length = 1000)
        private String resolutionNote;
    }

    @Entity(name = "Block")
    @Table(name = "user_block", uniqueConstraints = @UniqueConstraint(columnNames = {"blockerId", "blockedId"}))
    @Getter @Setter @NoArgsConstructor
    public static class Block {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long blockerId;
        private Long blockedId;
        private Instant createdAt = Instant.now();
    }

    @Entity(name = "SupportTicket")
    @Table(name = "support_ticket")
    @Getter @Setter @NoArgsConstructor
    public static class SupportTicket {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private String reference;
        private Long userId;
        /** PAYMENT, ACCOUNT_RECOVERY, QR, UPLOAD, OTHER */
        private String category;
        private String subject;
        @Column(length = 2000)
        private String body;
        private Long expenseId;
        private Long claimId;
        private boolean consentToViewRecords;
        private String contactPhone;
        /** RECEIVED, IN_PROGRESS, WAITING_ON_USER, RESOLVED, CLOSED */
        private String status = "RECEIVED";
        private Instant createdAt = Instant.now();
        /** Shown to the user in the app. */
        @Column(length = 2000)
        private String adminReply;
        private Instant repliedAt;
        /** Staff only; never returned by the app API. */
        @Column(length = 2000)
        @com.fasterxml.jackson.annotation.JsonIgnore
        private String internalNote;
        /** admin_user.id */
        @com.fasterxml.jackson.annotation.JsonIgnore
        private Long handledBy;
        private Instant updatedAt;
    }

    public interface ReportRepository extends JpaRepository<ContentReport, Long> {}

    public interface BlockRepository extends JpaRepository<Block, Long> {
        List<Block> findByBlockerId(Long blockerId);
        Optional<Block> findByBlockerIdAndBlockedId(Long blockerId, Long blockedId);
    }

    public interface TicketRepository extends JpaRepository<SupportTicket, Long> {
        List<SupportTicket> findByUserIdOrderByIdDesc(Long userId);
    }
}

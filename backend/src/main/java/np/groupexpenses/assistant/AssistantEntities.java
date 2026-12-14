package np.groupexpenses.assistant;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

/** The assistant's storage: conversation turns, remembered facts and reminders, each private to one person. */
public final class AssistantEntities {
    private AssistantEntities() {}

    @Entity
    @Table(name = "assistant_turn")
    @Getter
    @Setter
    public static class Turn {
        @Id
        @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(nullable = false)
        private Long userId;
        /** "user" or "assistant". */
        @Column(length = 16, nullable = false)
        private String role;
        @Column(length = 4000, nullable = false)
        private String body;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
    }

    @Entity
    @Table(name = "assistant_memory")
    @Getter
    @Setter
    public static class Memory {
        @Id
        @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(nullable = false)
        private Long userId;
        @Column(length = 300, nullable = false)
        private String fact;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
    }

    @Entity
    @Table(name = "assistant_reminder")
    @Getter
    @Setter
    public static class Reminder {
        public enum Status { PENDING, SENT, CANCELLED }

        @Id
        @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        @Column(nullable = false)
        private Long userId;
        @Column(length = 300, nullable = false)
        private String text;
        @Column(nullable = false)
        private Instant dueAt;
        @Enumerated(EnumType.STRING)
        @Column(length = 16, nullable = false)
        private Status status = Status.PENDING;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
        private Instant sentAt;
    }

    public interface TurnRepository extends JpaRepository<Turn, Long> {
        List<Turn> findTop40ByUserIdOrderByIdDesc(Long userId);

        long countByUserIdAndRoleAndCreatedAtAfter(Long userId, String role, Instant after);

        void deleteByUserId(Long userId);
    }

    public interface MemoryRepository extends JpaRepository<Memory, Long> {
        List<Memory> findByUserIdOrderByIdAsc(Long userId);

        long countByUserId(Long userId);

        Optional<Memory> findByIdAndUserId(Long id, Long userId);
    }

    public interface ReminderRepository extends JpaRepository<Reminder, Long> {
        List<Reminder> findByUserIdAndStatusOrderByDueAtAsc(Long userId, Reminder.Status status);

        long countByUserIdAndStatus(Long userId, Reminder.Status status);

        Optional<Reminder> findByIdAndUserId(Long id, Long userId);

        List<Reminder> findTop100ByStatusAndDueAtLessThanEqualOrderByDueAtAsc(Reminder.Status status, Instant now);
    }
}

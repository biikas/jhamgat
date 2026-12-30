package np.groupexpenses.poll;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.Collection;
import java.util.List;

public final class PollEntities {
    private PollEntities() {}

    @Entity @Table(name = "chat_poll") @Getter @Setter
    public static class Poll {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long groupId;
        private Long messageId;
        private Long createdBy;
        private String question;
        private boolean multiple;
        private boolean anonymous;
        /** Members may add their own options. */
        private boolean allowAdd;
        private Instant closesAt;
        private Instant closedAt;
        private Instant createdAt = Instant.now();

        public boolean isClosedNow() {
            return closedAt != null || (closesAt != null && !closesAt.isAfter(Instant.now()));
        }
    }

    @Entity @Table(name = "chat_poll_option") @Getter @Setter
    public static class Option {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long pollId;
        private int position;
        private String text;
        private Long addedBy;
    }

    @Entity @Table(name = "chat_poll_vote") @Getter @Setter
    public static class Vote {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long pollId;
        private Long optionId;
        private Long userId;
        private Instant createdAt = Instant.now();
    }

    public interface PollRepo extends JpaRepository<Poll, Long> {}

    public interface OptionRepo extends JpaRepository<Option, Long> {
        List<Option> findByPollIdOrderByPositionAsc(Long pollId);
        List<Option> findByPollIdInOrderByPositionAsc(Collection<Long> pollIds);
    }

    public interface VoteRepo extends JpaRepository<Vote, Long> {
        List<Vote> findByPollId(Long pollId);
        List<Vote> findByPollIdIn(Collection<Long> pollIds);
        List<Vote> findByPollIdAndUserId(Long pollId, Long userId);
    }
}

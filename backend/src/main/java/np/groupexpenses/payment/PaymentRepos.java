package np.groupexpenses.payment;

import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

public final class PaymentRepos {
    private PaymentRepos() {}

    public interface ClaimRepository extends JpaRepository<PaymentClaim, Long> {
        List<PaymentClaim> findByExpenseIdOrderByIdAsc(Long expenseId);
        List<PaymentClaim> findByExpenseIdIn(Collection<Long> expenseIds);
        Optional<PaymentClaim> findByCreatedByAndClientRequestId(Long createdBy, String clientRequestId);
        List<PaymentClaim> findByProofFileId(Long fileId);
        boolean existsBySenderIdAndRecipientId(Long senderId, Long recipientId);
        List<PaymentClaim> findByRecipientIdAndStatus(Long recipientId, PaymentClaim.Status status);
        List<PaymentClaim> findByDestinationProfileIdAndStatusIn(Long profileId, Collection<PaymentClaim.Status> statuses);
    }

    public interface ClaimEventRepository extends JpaRepository<ClaimEvent, Long> {
        List<ClaimEvent> findByClaimIdInOrderByIdAsc(Collection<Long> claimIds);
    }

    public interface ReminderRepository extends JpaRepository<Reminder, Long> {
        List<Reminder> findByOutingKeyAndToUserIdAndSentAtAfter(Long outingKey, Long toUserId, Instant after);
    }
}

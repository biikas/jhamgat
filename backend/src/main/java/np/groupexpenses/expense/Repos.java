package np.groupexpenses.expense;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

public final class Repos {
    private Repos() {}

    public interface ExpenseRepository extends JpaRepository<Expense, Long> {
        long countByAuthorIdAndCreatedAtAfter(Long authorId, java.time.Instant after);
        List<Expense> findByGroupIdOrderByExpenseDateDescIdDesc(Long groupId);
        List<Expense> findByOutingIdOrderByExpenseDateAscIdAsc(Long outingId);
        List<Expense> findByGroupIdIn(Collection<Long> groupIds);
        List<Expense> findByReceiptFileId(Long fileId);
        Optional<Expense> findByAuthorIdAndClientRequestId(Long authorId, String clientRequestId);
        List<Expense> findByGroupIdAndPayerIdAndTotalMinorAndCreatedAtAfter(Long groupId, Long payerId, long total, Instant after);

        @Lock(LockModeType.PESSIMISTIC_WRITE)
        @Query("select e from Expense e where e.id = :id")
        Optional<Expense> lockById(@Param("id") Long id);
    }

    public interface ShareRepository extends JpaRepository<ExpenseShare, Long> {
        List<ExpenseShare> findByExpenseIdOrderByPosition(Long expenseId);
        List<ExpenseShare> findByExpenseIdIn(Collection<Long> expenseIds);
        List<ExpenseShare> findByUserId(Long userId);
        void deleteByExpenseId(Long expenseId);
    }

    public interface RevisionRepository extends JpaRepository<ExpenseRevision, Long> {
        List<ExpenseRevision> findByExpenseIdOrderByIdAsc(Long expenseId);
    }

    public interface QuestionRepository extends JpaRepository<SplitQuestion, Long> {
        List<SplitQuestion> findByExpenseIdOrderByIdAsc(Long expenseId);
        List<SplitQuestion> findByExpenseIdAndStatus(Long expenseId, SplitQuestion.Status status);
    }

    public interface AdjustmentRepository extends JpaRepository<Adjustment, Long> {
        List<Adjustment> findByExpenseIdOrderByIdAsc(Long expenseId);
        List<Adjustment> findByExpenseIdAndStatus(Long expenseId, Adjustment.Status status);

        @Query("select a.expenseId from Adjustment a where a.id = :id")
        Optional<Long> expenseIdOf(@Param("id") Long id);
    }

    public interface AdjustmentShareRepository extends JpaRepository<AdjustmentShare, Long> {
        List<AdjustmentShare> findByAdjustmentIdOrderByPosition(Long adjustmentId);
    }
}

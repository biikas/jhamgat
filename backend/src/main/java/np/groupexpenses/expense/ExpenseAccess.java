package np.groupexpenses.expense;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.payment.PaymentRepos.ClaimRepository;
import np.groupexpenses.expense.Repos.ExpenseRepository;
import np.groupexpenses.expense.Repos.ShareRepository;
import org.springframework.stereotype.Component;

/**
 * Who can see a bill: anyone who is a party to it (payer, author, participant, claim party), even after
 * leaving the group; otherwise active members who joined before the bill was created. New members do
 * not inherit old records.
 */
@Component
@RequiredArgsConstructor
public class ExpenseAccess {
    private final ExpenseRepository expenses;
    private final ShareRepository shares;
    private final ClaimRepository claims;
    private final GroupAccess groups;

    public Expense get(Long id) {
        return expenses.findById(id).orElseThrow(() -> ApiException.notFound("Expense"));
    }

    public boolean isParty(Expense e, Long userId) {
        if (userId.equals(e.getPayerId()) || userId.equals(e.getAuthorId())) return true;
        if (shares.findByExpenseIdOrderByPosition(e.getId()).stream().anyMatch(s -> s.getUserId().equals(userId))) return true;
        for (PaymentClaim c : claims.findByExpenseIdOrderByIdAsc(e.getId())) {
            if (userId.equals(c.getSenderId()) || userId.equals(c.getRecipientId())) return true;
        }
        return false;
    }

    public boolean canView(Expense e, Long userId) {
        if (isParty(e, userId)) return true;
        Membership m = groups.membership(e.getGroupId(), userId).orElse(null);
        return m != null && m.isActive() && m.getJoinedAt() != null && !m.getJoinedAt().isAfter(e.getCreatedAt());
    }

    public Expense requireView(Long id, Long userId) {
        Expense e = get(id);
        if (!canView(e, userId)) throw ApiException.notFound("Expense");
        return e;
    }
}

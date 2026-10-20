package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Component;

import java.util.*;
import java.util.stream.Collectors;

import static np.groupexpenses.personal.PersonalEntities.*;

/** How journal rows read in lists: label, direction, account names and what they count as. */
@Component
@RequiredArgsConstructor
public class TransactionViews {
    private final EntryRepository entries;
    private final SourceLinkRepository links;

    public Map<Long, List<Entry>> entriesFor(Long owner, Collection<Txn> txs) {
        if (txs.isEmpty()) return Map.of();
        return entries.forTransactions(owner, txs.stream().map(Txn::getId).toList()).stream()
                .collect(Collectors.groupingBy(Entry::getTransactionId));
    }

    /** Signed effect of a transaction on one account (or on all accounts when {@code accountId} is null). */
    public long effectOn(Txn t, Long accountId, Map<Long, List<Entry>> legs) {
        return legs.getOrDefault(t.getId(), List.of()).stream()
                .filter(e -> accountId == null || e.getAccountId().equals(accountId))
                .mapToLong(Entry::getAmountMinor).sum();
    }

    public Map<String, Object> row(Txn t, Map<Long, Account> accounts, Long focusAccount, Map<Long, List<Entry>> legs) {
        return row(t, accounts, focusAccount, legs, null);
    }

    public Map<String, Object> row(Txn t, Map<Long, Account> accounts, Long focusAccount, Map<Long, List<Entry>> legs, SourceLink link) {
        if (link == null && !OPENING.equals(t.getKind())) link = links.findByTransactionId(t.getId()).orElse(null);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", t.getId());
        m.put("kind", t.getKind());
        m.put("label", label(t, link));
        m.put("reportingClass", t.getReportingClass());
        m.put("countsAs", countsAs(t));
        m.put("amount", t.getAmountMinor());
        long effect = effectOn(t, focusAccount, legs);
        m.put("effect", TRANSFER.equals(t.getKind()) && focusAccount == null ? 0 : effect);
        m.put("direction", TRANSFER.equals(t.getKind()) && focusAccount == null ? "MOVE" : effect > 0 ? "IN" : effect < 0 ? "OUT" : "NONE");
        m.put("accountId", t.getAccountId());
        m.put("accountName", name(accounts, t.getAccountId()));
        m.put("toAccountId", t.getToAccountId());
        m.put("toAccountName", name(accounts, t.getToAccountId()));
        m.put("occurredAt", t.getOccurredAt());
        m.put("categoryId", t.getCategoryId());
        m.put("payee", t.getPayeeLabel());
        m.put("note", t.getNote());
        m.put("reversed", t.getReversedById() != null);
        m.put("replacesId", t.getReplacesId());
        m.put("linked", link != null);
        if (link != null) m.put("source", Map.of("sourceType", link.getSourceType(), "sourceId", link.getSourceId(), "role", link.getRole()));
        m.put("lockVersion", t.getLockVersion());
        return m;
    }

    static String name(Map<Long, Account> accounts, Long id) {
        if (id == null) return null;
        Account a = accounts.get(id);
        return a == null ? null : a.getName();
    }

    static String label(Txn t, SourceLink link) {
        if (link != null) {
            return switch (link.getRole()) {
                case ROLE_PAYER_FUNDING -> "Paid a group bill";
                case ROLE_SENDER_OUTFLOW -> GROUP_REFUND.equals(t.getKind()) ? "Sent a group refund" : "Paid back a friend";
                default -> GROUP_REFUND.equals(t.getKind()) ? "Group refund received" : "Friend paid you back";
            };
        }
        return switch (t.getKind()) {
            case OPENING -> "Opening balance";
            case INCOME -> "Income";
            case EXPENSE -> "Expense";
            case TRANSFER -> "Transfer";
            case GROUP_FUNDING -> "Paid a group bill";
            case GROUP_REPAYMENT -> "Group repayment";
            case GROUP_REFUND -> "Group refund";
            case BORROW -> "Borrowed";
            case LEND -> "Lent";
            case DEBT_REPAYMENT -> "Loan repayment";
            case EXPENSE_REFUND -> "Refund";
            case BALANCE_ADJUSTMENT -> "Balance correction";
            case REVERSAL -> "Reversal";
            default -> t.getKind();
        };
    }

    /** Plain words for the reporting effect, shown next to every amount. */
    static String countsAs(Txn t) {
        return switch (t.getReportingClass()) {
            case SPENDING -> "Your spending";
            case INCOME_CLASS -> "Income";
            case SPENDING_REFUND -> "Reduces your spending";
            default -> t.getOriginalReportingClass() != null ? "Cash only; matched to a group record" : switch (t.getKind()) {
                case OPENING -> "Starting point, not income";
                case TRANSFER -> "Moved between your accounts";
                case BORROW, LEND, DEBT_REPAYMENT -> "Loan principal, not income or spending";
                case GROUP_FUNDING -> "Cash only; your share counts as spending";
                case GROUP_REPAYMENT, GROUP_REFUND -> "Cash only, not income or spending";
                case BALANCE_ADJUSTMENT -> "Correction, not income or spending";
                default -> "Cash only";
            };
        };
    }
}

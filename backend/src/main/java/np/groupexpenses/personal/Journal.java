package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/**
 * The only place that writes account entries. Locks the affected accounts in ascending id order,
 * enforces the opening-balance boundary, bumps each account's journal version and marks balance
 * checks stale when a change lands inside history they already covered. Callers own the transaction.
 */
@Component
@RequiredArgsConstructor
public class Journal {
    private final AccountRepository accounts;
    private final TxnRepository txns;
    private final EntryRepository entries;
    private final ReconciliationRepository reconciliations;
    private final AuditRepository audits;

    /** One leg of a posting: a signed amount on one owned account. */
    public record Leg(Long accountId, long amount) {}

    public Txn post(Txn t, List<Leg> legs) {
        return post(t, legs, false);
    }

    /**
     * Saves the transaction and its entries atomically. {@code historical} postings (reversals and
     * opening corrections) may touch archived accounts and times at or before the opening boundary.
     */
    public Txn post(Txn t, List<Leg> legs, boolean historical) {
        Map<Long, Account> locked = lock(t.getOwnerId(), legs.stream().map(Leg::accountId).toList());
        boolean opening = OPENING.equals(t.getKind());
        for (Leg l : legs) {
            Account a = locked.get(l.accountId());
            if (!historical && a.getArchivedAt() != null) {
                throw ApiException.conflict("ACCOUNT_ARCHIVED", a.getName() + " is archived. Unarchive it to add new money movements.");
            }
            if (!historical && !opening && !t.getOccurredAt().isAfter(a.getOpeningAt())) {
                throw ApiException.conflict("BASELINE_BOUNDARY",
                        "This happened before you started tracking " + a.getName() + ", so it's already part of its opening balance. "
                                + "Record it as included in the opening balance, or pick a later time.",
                        Map.of("accountId", a.getId(), "openingAt", a.getOpeningAt().toString()));
            }
        }
        long sum = 0;
        for (Leg l : legs) sum = Math.addExact(sum, l.amount());
        if (TRANSFER.equals(t.getKind()) && sum != 0) throw new IllegalStateException("Transfer legs must sum to zero");
        Txn saved = txns.save(t);
        Instant now = Instant.now();
        for (Leg l : legs) {
            entries.save(new Entry(t.getOwnerId(), saved.getId(), l.accountId(), l.amount(), saved.getOccurredAt()));
            Account a = locked.get(l.accountId());
            a.setJournalVersion(a.getJournalVersion() + 1);
            accounts.save(a);
            // A change at or before a checked cutoff means that check no longer describes the history.
            reconciliations.markStale(t.getOwnerId(), a.getId(), saved.getOccurredAt(), now);
        }
        return saved;
    }

    /** Locks accounts in ascending id order (consistent ordering avoids deadlocks between transfers). */
    public Map<Long, Account> lock(Long owner, Collection<Long> ids) {
        Set<Long> unique = new TreeSet<>(ids);
        List<Account> found = accounts.lockOwned(unique, owner);
        if (found.size() != unique.size()) throw ApiException.notFound("Account");
        Map<Long, Account> m = new HashMap<>();
        found.forEach(a -> m.put(a.getId(), a));
        return m;
    }

    /**
     * Appends a reversal that cancels {@code original} at its original time, so balances as of any past
     * cutoff stay explainable. The original is kept and marked; reversing twice returns the first reversal.
     */
    public Txn reverse(Txn original, String reason) {
        if (original.getReversedById() != null) return txns.findById(original.getReversedById()).orElseThrow();
        Txn r = new Txn();
        r.setOwnerId(original.getOwnerId());
        r.setKind(REVERSAL);
        r.setReportingClass(CASH_ONLY);
        r.setAmountMinor(original.getAmountMinor());
        r.setAccountId(original.getAccountId());
        r.setToAccountId(original.getToAccountId());
        r.setOccurredAt(original.getOccurredAt());
        r.setReversesId(original.getId());
        r.setNote(MoneyAccess.text(reason, 500));
        List<Leg> legs = entries.findByTransactionIdOrderByIdAsc(original.getId()).stream()
                .map(e -> new Leg(e.getAccountId(), -e.getAmountMinor())).toList();
        r = post(r, legs, true);
        original.setReversedById(r.getId());
        txns.save(original);
        audit(original.getOwnerId(), original.getId(), "REVERSED", reason == null ? "Reversed" : "Reversed: " + reason.trim());
        return r;
    }

    public long balance(Long owner, Long accountId) {
        return entries.balance(owner, accountId);
    }

    public Map<Long, Long> balances(Long owner) {
        Map<Long, Long> m = new HashMap<>();
        for (Object[] row : entries.balances(owner)) m.put((Long) row[0], ((Number) row[1]).longValue());
        return m;
    }

    public void audit(Long owner, Long txId, String action, String detail) {
        audits.save(new Audit(owner, txId, action, MoneyAccess.text(detail, 500)));
    }

    /** "NPR 4,000 left Nabil Bank" style effect lines for one transaction. */
    public List<String> effects(Txn t, Map<Long, Account> accountsById) {
        List<String> out = new ArrayList<>();
        for (Entry e : entries.findByTransactionIdOrderByIdAsc(t.getId())) {
            Account a = accountsById.get(e.getAccountId());
            String name = a == null ? "an account" : a.getName();
            if (e.getAmountMinor() >= 0) out.add(Money.format(e.getAmountMinor()) + " into " + name);
            else out.add(Money.format(-e.getAmountMinor()) + " out of " + name);
        }
        return out;
    }
}

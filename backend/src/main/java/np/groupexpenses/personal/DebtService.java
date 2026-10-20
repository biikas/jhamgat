package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.time.LocalDate;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/**
 * Private loans, principal only: money you borrowed or lent outside group bills. Outstanding is the
 * sum of principal events, never a stored balance. No interest engine, no message to the other person.
 */
@Service
@RequiredArgsConstructor
public class DebtService {
    private final MoneyAccess access;
    private final RequestGuard guard;
    private final Journal journal;
    private final DebtRepository debts;
    private final DebtEventRepository events;
    private final TxnRepository txns;
    private final AccountRepository accounts;

    /** NEW = the money moves now (needs an account); EXISTING = a loan from before you started tracking (no cash). */
    public record DebtInput(String clientRequestId, String direction, String counterpartyLabel, String note, LocalDate dueDate,
                            Long amountMinor, String mode, Long accountId, Instant occurredAt) {}

    public record MoveInput(String clientRequestId, Long amountMinor, Long accountId, boolean untrackedAccount, Instant occurredAt, String note) {}

    public record AdjustInput(String clientRequestId, String change, Long amountMinor, String reason) {}

    public record DebtPatch(Long lockVersion, String counterpartyLabel, String note, LocalDate dueDate, Boolean clearDueDate) {}

    public List<Map<String, Object>> list(Long owner) {
        access.requireEnabled(owner);
        Map<Long, Long> outstanding = outstandingByDebt(owner);
        return debts.findByOwnerIdOrderByIdDesc(owner).stream()
                .map(d -> summary(d, outstanding.getOrDefault(d.getId(), 0L)))
                .sorted(Comparator.comparing((Map<String, Object> m) -> (Long) m.get("outstanding") == 0))
                .toList();
    }

    Map<Long, Long> outstandingByDebt(Long owner) {
        Map<Long, Long> m = new HashMap<>();
        for (Object[] r : events.outstandingByDebt(owner)) m.put((Long) r[0], ((Number) r[1]).longValue());
        return m;
    }

    Map<String, Object> summary(Debt d, long outstanding) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", d.getId());
        m.put("direction", d.getDirection());
        m.put("counterpartyLabel", d.getCounterpartyLabel());
        m.put("note", d.getNote());
        m.put("dueDate", d.getDueDate());
        m.put("outstanding", outstanding);
        m.put("settled", outstanding == 0);
        m.put("overdue", outstanding > 0 && d.getDueDate() != null && d.getDueDate().isBefore(LocalDate.now(MoneyAccess.safeZone(null))));
        m.put("lockVersion", d.getLockVersion());
        return m;
    }

    public Map<String, Object> create(Long owner, DebtInput in) {
        access.requireWritable();
        var o = guard.run(owner, "DEBT_CREATE", in.clientRequestId(), in, () -> {
            access.requireEnabled(owner);
            String dir = in.direction() == null ? "" : in.direction().toUpperCase();
            if (!Debt.BORROWED.equals(dir) && !Debt.LENT.equals(dir)) throw ApiException.bad("DIRECTION_INVALID", "Choose borrowed or lent.");
            String label = MoneyAccess.text(in.counterpartyLabel(), 80);
            if (label == null) throw ApiException.bad("LABEL_REQUIRED", "Add a name only you will see, like \"Sita\" or \"Uncle\".");
            long amount = MoneyAccess.amount(in.amountMinor());
            boolean existing = "EXISTING".equalsIgnoreCase(in.mode());
            Debt d = new Debt();
            d.setOwnerId(owner);
            d.setDirection(dir);
            d.setCounterpartyLabel(label);
            d.setNote(MoneyAccess.text(in.note(), 500));
            d.setDueDate(in.dueDate());
            d = debts.saveAndFlush(d);
            DebtEvent ev = new DebtEvent();
            ev.setOwnerId(owner);
            ev.setDebtId(d.getId());
            ev.setPrincipalDeltaMinor(amount);
            ev.setOccurredAt(MoneyAccess.when(in.occurredAt()));
            if (existing) {
                // Already part of account baselines: principal only, no new cash.
                ev.setKind(DebtEvent.OPENING);
                ev.setReason("Existing loan when you started tracking");
            } else {
                ev.setKind(DebtEvent.ADVANCE);
                ev.setTransactionId(cash(owner, d, Debt.BORROWED.equals(dir) ? BORROW : LEND, amount, in.accountId(), ev.getOccurredAt(), null).getId());
            }
            events.save(ev);
            return d.getId();
        });
        Map<String, Object> v = detail(owner, o.ref());
        v.put("replayed", o.replayed());
        return v;
    }

    /** A repayment of principal: you paying back what you borrowed, or receiving back what you lent. */
    public Map<String, Object> repay(Long owner, Long id, MoveInput in) {
        access.requireWritable();
        var o = guard.run(owner, "DEBT_REPAY", in.clientRequestId(), Map.of("id", id, "in", in), () -> {
            access.requireEnabled(owner);
            Debt d = debts.lockOwned(id, owner).orElseThrow(() -> ApiException.notFound("Loan"));
            long amount = MoneyAccess.amount(in.amountMinor());
            long outstanding = events.outstanding(d.getId());
            if (amount > outstanding) {
                throw ApiException.conflict("REPAYMENT_TOO_LARGE", "Only " + Money.format(outstanding) + " is left on this loan. "
                        + "Record extra money as a separate income or expense.");
            }
            DebtEvent ev = new DebtEvent();
            ev.setOwnerId(owner);
            ev.setDebtId(d.getId());
            ev.setKind(DebtEvent.REPAYMENT);
            ev.setPrincipalDeltaMinor(-amount);
            ev.setOccurredAt(MoneyAccess.when(in.occurredAt()));
            ev.setReason(MoneyAccess.text(in.note(), 500));
            if (in.accountId() != null) {
                ev.setTransactionId(cash(owner, d, DEBT_REPAYMENT, amount, in.accountId(), ev.getOccurredAt(), in.note()).getId());
            } else if (!in.untrackedAccount()) {
                throw ApiException.bad("ACCOUNT_REQUIRED", "Choose the account, or say it was an account you don't track.");
            }
            events.save(ev);
            return d.getId();
        });
        Map<String, Object> v = detail(owner, o.ref());
        v.put("replayed", o.replayed());
        return v;
    }

    /** More money borrowed from, or lent to, the same person. */
    public Map<String, Object> advance(Long owner, Long id, MoveInput in) {
        access.requireWritable();
        var o = guard.run(owner, "DEBT_ADVANCE", in.clientRequestId(), Map.of("id", id, "in", in), () -> {
            access.requireEnabled(owner);
            Debt d = debts.lockOwned(id, owner).orElseThrow(() -> ApiException.notFound("Loan"));
            long amount = MoneyAccess.amount(in.amountMinor());
            DebtEvent ev = new DebtEvent();
            ev.setOwnerId(owner);
            ev.setDebtId(d.getId());
            ev.setKind(DebtEvent.ADVANCE);
            ev.setPrincipalDeltaMinor(amount);
            ev.setOccurredAt(MoneyAccess.when(in.occurredAt()));
            ev.setReason(MoneyAccess.text(in.note(), 500));
            if (in.accountId() != null) {
                ev.setTransactionId(cash(owner, d, Debt.BORROWED.equals(d.getDirection()) ? BORROW : LEND, amount, in.accountId(), ev.getOccurredAt(), in.note()).getId());
            } else if (!in.untrackedAccount()) {
                throw ApiException.bad("ACCOUNT_REQUIRED", "Choose the account, or say it was an account you don't track.");
            }
            events.save(ev);
            return d.getId();
        });
        Map<String, Object> v = detail(owner, o.ref());
        v.put("replayed", o.replayed());
        return v;
    }

    /** Explicit principal change with a reason (forgiven, interest agreed, a mistake). Never inferred. */
    public Map<String, Object> adjust(Long owner, Long id, AdjustInput in) {
        access.requireWritable();
        var o = guard.run(owner, "DEBT_ADJUST", in.clientRequestId(), Map.of("id", id, "in", in), () -> {
            access.requireEnabled(owner);
            Debt d = debts.lockOwned(id, owner).orElseThrow(() -> ApiException.notFound("Loan"));
            long amount = MoneyAccess.amount(in.amountMinor());
            String reason = MoneyAccess.text(in.reason(), 500);
            if (reason == null) throw ApiException.bad("REASON_REQUIRED", "Say why, like \"forgiven\" or \"agreed interest\".");
            boolean reduce = !"INCREASE".equalsIgnoreCase(in.change());
            if (reduce && amount > events.outstanding(d.getId())) {
                throw ApiException.conflict("DEBT_NEGATIVE", "That's more than what's left on this loan.");
            }
            DebtEvent ev = new DebtEvent();
            ev.setOwnerId(owner);
            ev.setDebtId(d.getId());
            ev.setKind(DebtEvent.ADJUSTMENT);
            ev.setPrincipalDeltaMinor(reduce ? -amount : amount);
            ev.setOccurredAt(Instant.now());
            ev.setReason(reason);
            events.save(ev);
            return d.getId();
        });
        Map<String, Object> v = detail(owner, o.ref());
        v.put("replayed", o.replayed());
        return v;
    }

    public Map<String, Object> patch(Long owner, Long id, DebtPatch in) {
        access.requireWritable();
        guard.inTransaction(() -> {
            access.requireEnabled(owner);
            Debt d = debts.lockOwned(id, owner).orElseThrow(() -> ApiException.notFound("Loan"));
            if (in.lockVersion() == null || in.lockVersion() != d.getLockVersion()) throw MoneyAccess.stale("This loan");
            if (in.counterpartyLabel() != null) {
                String l = MoneyAccess.text(in.counterpartyLabel(), 80);
                if (l == null) throw ApiException.bad("LABEL_REQUIRED", "The loan needs a name.");
                d.setCounterpartyLabel(l);
            }
            if (in.note() != null) d.setNote(MoneyAccess.text(in.note(), 500));
            if (Boolean.TRUE.equals(in.clearDueDate())) d.setDueDate(null);
            else if (in.dueDate() != null) d.setDueDate(in.dueDate());
            return debts.save(d);
        });
        return detail(owner, id);
    }

    public Map<String, Object> detail(Long owner, Long id) {
        access.requireEnabled(owner);
        Debt d = debts.findByIdAndOwnerId(id, owner).orElseThrow(() -> ApiException.notFound("Loan"));
        List<DebtEvent> evs = events.findByDebtIdOrderByOccurredAtAscIdAsc(d.getId());
        long outstanding = evs.stream().mapToLong(DebtEvent::getPrincipalDeltaMinor).sum();
        Map<String, Object> m = summary(d, outstanding);
        Map<Long, Account> byId = new HashMap<>();
        accounts.findByOwnerIdOrderByIdAsc(owner).forEach(a -> byId.put(a.getId(), a));
        Set<Long> reversedEvents = new HashSet<>();
        evs.stream().filter(e -> e.getReversesId() != null).forEach(e -> reversedEvents.add(e.getReversesId()));
        m.put("events", evs.stream().map(e -> {
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("id", e.getId());
            x.put("kind", e.getKind());
            x.put("principalDelta", e.getPrincipalDeltaMinor());
            x.put("occurredAt", e.getOccurredAt());
            x.put("reason", e.getReason());
            x.put("reversed", reversedEvents.contains(e.getId()));
            x.put("transactionId", e.getTransactionId());
            if (e.getTransactionId() != null) {
                txns.findById(e.getTransactionId()).ifPresent(t -> x.put("accountName", TransactionViews.name(byId, t.getAccountId())));
            }
            return x;
        }).toList());
        m.put("totalAdvanced", evs.stream().filter(e -> e.getPrincipalDeltaMinor() > 0 && e.getReversesId() == null)
                .mapToLong(DebtEvent::getPrincipalDeltaMinor).sum());
        return m;
    }

    /** The cash side of a loan event, tagged with the loan so reversing it also reverses the principal. */
    private Txn cash(Long owner, Debt d, String kind, long amount, Long accountId, Instant at, String note) {
        Account a = access.account(owner, accountId);
        boolean inflow = switch (kind) {
            case BORROW -> true;
            case LEND -> false;
            default -> Debt.LENT.equals(d.getDirection()); // repayment arrives when you lent, leaves when you borrowed
        };
        Txn t = new Txn();
        t.setOwnerId(owner);
        t.setKind(kind);
        t.setReportingClass(CASH_ONLY);
        t.setAmountMinor(amount);
        t.setAccountId(a.getId());
        t.setOccurredAt(at);
        t.setPayeeLabel(d.getCounterpartyLabel());
        t.setNote(MoneyAccess.text(note, 500));
        t.setDebtId(d.getId());
        t = journal.post(t, List.of(new Journal.Leg(a.getId(), inflow ? amount : -amount)));
        journal.audit(owner, t.getId(), "CREATED", (Debt.BORROWED.equals(d.getDirection()) ? "Loan from " : "Loan to ") + d.getCounterpartyLabel());
        return t;
    }
}

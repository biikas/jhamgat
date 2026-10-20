package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/**
 * Everyday records: expenses, income, transfers between own accounts and refunds of an expense.
 * Posted records never change; a correction reverses the old effect and appends the replacement.
 */
@Service
@RequiredArgsConstructor
public class TransactionService {
    private static final int PAGE = 40;

    private final MoneyAccess access;
    private final RequestGuard guard;
    private final Journal journal;
    private final TxnRepository txns;
    private final EntryRepository entries;
    private final SourceLinkRepository links;
    private final DebtRepository debts;
    private final DebtEventRepository debtEvents;
    private final AuditRepository audits;
    private final AccountService accounts;
    private final TransactionViews views;
    private final SharedSources sources;

    public record TxnInput(String clientRequestId, String kind, Long accountId, Long toAccountId, Long amountMinor, String currency,
                           String categoryId, String payee, String note, Instant occurredAt, Long refundOfId) {}

    /** The new version of a record. {@code openingBalanceMinor} (signed) is only for opening balances. */
    public record Replacement(Long accountId, Long toAccountId, Long amountMinor, Long openingBalanceMinor, String categoryId,
                              String payee, String note, Instant occurredAt) {}

    public record CorrectInput(String clientRequestId, Long expectedVersion, String reason, Replacement replacement) {}

    public record ReverseInput(String clientRequestId, Long expectedVersion, String reason) {}

    // ------------------------------------------------------------------ create

    public Map<String, Object> create(Long owner, TxnInput in) {
        access.requireWritable();
        var o = guard.run(owner, "TXN_CREATE", in.clientRequestId(), in, () -> {
            access.requireEnabled(owner);
            MoneyAccess.currency(in.currency());
            String kind = in.kind() == null ? "" : in.kind().toUpperCase();
            Txn t = new Txn();
            t.setOwnerId(owner);
            t.setKind(kind);
            t.setClientRequestId(in.clientRequestId());
            t.setAmountMinor(MoneyAccess.amount(in.amountMinor()));
            t.setOccurredAt(MoneyAccess.when(in.occurredAt()));
            t.setPayeeLabel(MoneyAccess.text(in.payee(), 120));
            t.setNote(MoneyAccess.text(in.note(), 500));
            t.setAccountId(access.account(owner, in.accountId()).getId());
            List<Journal.Leg> legs = switch (kind) {
                case EXPENSE -> {
                    t.setReportingClass(SPENDING);
                    t.setCategoryId(category(in.categoryId(), SPENDING_CATEGORIES, "OTHER"));
                    yield List.of(new Journal.Leg(t.getAccountId(), -t.getAmountMinor()));
                }
                case INCOME -> {
                    t.setReportingClass(INCOME_CLASS);
                    t.setCategoryId(category(in.categoryId(), INCOME_CATEGORIES, "OTHER_INCOME"));
                    yield List.of(new Journal.Leg(t.getAccountId(), t.getAmountMinor()));
                }
                case TRANSFER -> {
                    t.setReportingClass(CASH_ONLY);
                    Long to = access.account(owner, in.toAccountId()).getId();
                    if (to.equals(t.getAccountId())) throw ApiException.bad("SAME_ACCOUNT", "Choose two different accounts.");
                    t.setToAccountId(to);
                    yield List.of(new Journal.Leg(t.getAccountId(), -t.getAmountMinor()), new Journal.Leg(to, t.getAmountMinor()));
                }
                case EXPENSE_REFUND -> {
                    Txn original = refundable(owner, in.refundOfId(), t.getAmountMinor(), null);
                    t.setReportingClass(SPENDING_REFUND);
                    t.setRefundOfId(original.getId());
                    t.setCategoryId(original.getCategoryId());
                    if (t.getPayeeLabel() == null) t.setPayeeLabel(original.getPayeeLabel());
                    yield List.of(new Journal.Leg(t.getAccountId(), t.getAmountMinor()));
                }
                default -> throw ApiException.bad("KIND_INVALID", "Choose expense, income, transfer or refund.");
            };
            t = journal.post(t, legs);
            journal.audit(owner, t.getId(), "CREATED", null);
            return t.getId();
        });
        Map<String, Object> v = detail(owner, o.ref());
        v.put("replayed", o.replayed());
        return v;
    }

    /** The expense a refund belongs to, and that the refund (plus earlier ones) doesn't exceed it. */
    private Txn refundable(Long owner, Long refundOfId, long amount, Long ignoreRefundId) {
        if (refundOfId == null) throw ApiException.bad("REFUND_OF_REQUIRED", "Choose the expense that was refunded.");
        Txn original = access.txn(owner, refundOfId);
        if (!EXPENSE.equals(original.getKind()) || !SPENDING.equals(original.getReportingClass()) || !original.isActive()) {
            throw ApiException.conflict("NOT_REFUNDABLE", "Only an active personal expense can be refunded.");
        }
        long already = txns.findByRefundOfIdAndOwnerId(original.getId(), owner).stream()
                .filter(r -> r.isActive() && !r.getId().equals(ignoreRefundId)).mapToLong(Txn::getAmountMinor).sum();
        if (Math.addExact(already, amount) > original.getAmountMinor()) {
            throw ApiException.conflict("REFUND_TOO_LARGE", "Refunds can't add up to more than the " + Money.format(original.getAmountMinor())
                    + " expense. " + Money.format(original.getAmountMinor() - already) + " can still be refunded.");
        }
        return original;
    }

    private static String category(String id, List<String> allowed, String fallback) {
        if (id == null || id.isBlank()) return fallback;
        String c = id.toUpperCase();
        if (!allowed.contains(c)) throw ApiException.bad("CATEGORY_INVALID", "Choose one of the listed categories.");
        return c;
    }

    // ------------------------------------------------------------------ correct and reverse

    public Map<String, Object> correct(Long owner, Long id, CorrectInput in) {
        access.requireWritable();
        var o = guard.run(owner, "TXN_CORRECT", in.clientRequestId(), Map.of("id", id, "in", in), () -> {
            access.requireEnabled(owner);
            Txn old = access.txn(owner, id);
            checkVersion(old, in.expectedVersion());
            String reason = MoneyAccess.text(in.reason(), 500);
            if (reason == null) throw ApiException.bad("REASON_REQUIRED", "Say what was wrong, like \"wrong amount\".");
            if (!old.isActive()) throw ApiException.conflict("STATE", "This record was already reversed or replaced.");
            Replacement r = in.replacement();
            if (r == null) throw ApiException.bad("VALIDATION", "Missing the corrected details.");
            String kind = old.getKind();
            if (List.of(BORROW, LEND, DEBT_REPAYMENT).contains(kind)) {
                throw ApiException.conflict("USE_DEBT", "Loan records are changed from the loan: reverse this one and record it again there.");
            }
            if (BALANCE_ADJUSTMENT.equals(kind) || REVERSAL.equals(kind)) {
                throw ApiException.conflict("NOT_CORRECTABLE", "Balance corrections can be reversed, then check the account again.");
            }
            Txn n = new Txn();
            n.setOwnerId(owner);
            n.setKind(kind);
            n.setReportingClass(old.getReportingClass());
            n.setOriginalReportingClass(old.getOriginalReportingClass());
            n.setReplacesId(old.getId());
            n.setRefundOfId(old.getRefundOfId());
            n.setPayeeLabel(r.payee() == null ? old.getPayeeLabel() : MoneyAccess.text(r.payee(), 120));
            n.setNote(r.note() == null ? old.getNote() : MoneyAccess.text(r.note(), 500));
            n.setCategoryId(old.getCategoryId());
            List<Journal.Leg> legs;
            boolean historical = false;
            if (OPENING.equals(kind)) {
                // Same account and boundary; only the starting amount changes.
                long opening = MoneyAccess.signedAmount(r.openingBalanceMinor());
                n.setAccountId(old.getAccountId());
                n.setAmountMinor(Math.abs(opening));
                n.setOccurredAt(old.getOccurredAt());
                legs = List.of(new Journal.Leg(old.getAccountId(), opening));
                historical = true;
            } else {
                n.setAccountId(access.account(owner, r.accountId() == null ? old.getAccountId() : r.accountId()).getId());
                n.setAmountMinor(MoneyAccess.amount(r.amountMinor() == null ? old.getAmountMinor() : r.amountMinor()));
                n.setOccurredAt(MoneyAccess.when(r.occurredAt() == null ? old.getOccurredAt() : r.occurredAt()));
                if (EXPENSE.equals(kind) && SPENDING.equals(old.getReportingClass())) {
                    n.setCategoryId(category(r.categoryId() == null ? old.getCategoryId() : r.categoryId(), SPENDING_CATEGORIES, "OTHER"));
                } else if (INCOME.equals(kind) && INCOME_CLASS.equals(old.getReportingClass())) {
                    n.setCategoryId(category(r.categoryId() == null ? old.getCategoryId() : r.categoryId(), INCOME_CATEGORIES, "OTHER_INCOME"));
                }
                if (EXPENSE_REFUND.equals(kind)) refundable(owner, old.getRefundOfId(), n.getAmountMinor(), old.getId());
                if (EXPENSE.equals(kind) && hasActiveRefunds(owner, old.getId())) {
                    throw ApiException.conflict("HAS_REFUNDS", "This expense has a refund recorded. Reverse the refund first, then correct the expense.");
                }
                legs = switch (kind) {
                    case TRANSFER -> {
                        Long to = access.account(owner, r.toAccountId() == null ? old.getToAccountId() : r.toAccountId()).getId();
                        if (to.equals(n.getAccountId())) throw ApiException.bad("SAME_ACCOUNT", "Choose two different accounts.");
                        n.setToAccountId(to);
                        yield List.of(new Journal.Leg(n.getAccountId(), -n.getAmountMinor()), new Journal.Leg(to, n.getAmountMinor()));
                    }
                    default -> List.of(new Journal.Leg(n.getAccountId(), sign(old) * n.getAmountMinor()));
                };
            }
            journal.reverse(old, "Corrected: " + reason);
            n = journal.post(n, legs, historical);
            journal.audit(owner, n.getId(), "CREATED", "Replaces an earlier record: " + reason);
            // A link to a shared record follows the corrected version.
            Optional<SourceLink> link = links.findByTransactionId(old.getId());
            if (link.isPresent()) {
                SourceLink l = link.get();
                l.setTransactionId(n.getId());
                l.setAccountId(n.getAccountId());
                links.save(l);
            }
            return n.getId();
        });
        Map<String, Object> v = detail(owner, o.ref());
        v.put("replayed", o.replayed());
        return v;
    }

    public Map<String, Object> reverse(Long owner, Long id, ReverseInput in) {
        access.requireWritable();
        var o = guard.run(owner, "TXN_REVERSE", in.clientRequestId(), Map.of("id", id, "in", in), () -> {
            access.requireEnabled(owner);
            Txn t = access.txn(owner, id);
            checkVersion(t, in.expectedVersion());
            String reason = MoneyAccess.text(in.reason(), 500);
            if (reason == null) throw ApiException.bad("REASON_REQUIRED", "Say why, like \"recorded twice\".");
            if (OPENING.equals(t.getKind())) throw ApiException.conflict("NOT_REVERSIBLE", "Correct the opening balance instead of removing it.");
            if (!t.isActive()) throw ApiException.conflict("STATE", "This record was already reversed.");
            if (hasActiveRefunds(owner, t.getId())) {
                throw ApiException.conflict("HAS_REFUNDS", "This expense has a refund recorded. Reverse the refund first.");
            }
            if (t.getDebtId() != null) reverseDebtEvent(owner, t, reason);
            links.findByTransactionId(t.getId()).ifPresent(l -> {
                links.delete(l);
                journal.audit(owner, t.getId(), "UNLINKED", "No longer connected to the group record");
            });
            journal.reverse(t, reason);
            return t.getId();
        });
        Map<String, Object> v = detail(owner, o.ref());
        v.put("replayed", o.replayed());
        return v;
    }

    private void reverseDebtEvent(Long owner, Txn t, String reason) {
        Debt d = debts.lockOwned(t.getDebtId(), owner).orElseThrow(() -> ApiException.notFound("Loan"));
        DebtEvent ev = debtEvents.findByTransactionId(t.getId()).orElse(null);
        if (ev == null) return;
        long after = Math.subtractExact(debtEvents.outstanding(d.getId()), ev.getPrincipalDeltaMinor());
        if (after < 0) {
            throw ApiException.conflict("DEBT_NEGATIVE", "Reverse the repayments recorded after this first, so the loan never shows less than zero.");
        }
        DebtEvent r = new DebtEvent();
        r.setOwnerId(owner);
        r.setDebtId(d.getId());
        r.setKind(DebtEvent.REVERSAL);
        r.setPrincipalDeltaMinor(-ev.getPrincipalDeltaMinor());
        r.setTransactionId(null);
        r.setOccurredAt(ev.getOccurredAt());
        r.setReason(reason);
        r.setReversesId(ev.getId());
        debtEvents.save(r);
    }

    private boolean hasActiveRefunds(Long owner, Long expenseTxId) {
        return txns.findByRefundOfIdAndOwnerId(expenseTxId, owner).stream().anyMatch(Txn::isActive);
    }

    /** Sign of a single-account record's entry. */
    private int sign(Txn t) {
        return entries.findByTransactionIdOrderByIdAsc(t.getId()).stream().mapToLong(Entry::getAmountMinor).sum() < 0 ? -1 : 1;
    }

    private static void checkVersion(Txn t, Long expected) {
        if (expected == null || expected != t.getLockVersion()) throw MoneyAccess.stale("This record");
    }

    // ------------------------------------------------------------------ read

    public Map<String, Object> list(Long owner, Long accountId, Instant before, Long beforeId) {
        access.requireEnabled(owner);
        if (accountId != null) access.account(owner, accountId);
        Instant b = before == null ? Instant.parse("9999-12-31T00:00:00Z") : before;
        long bid = beforeId == null ? Long.MAX_VALUE : beforeId;
        List<Txn> rows = accountId == null ? txns.page(owner, b, bid, PageRequest.of(0, PAGE))
                : txns.pageForAccount(owner, accountId, b, bid, PageRequest.of(0, PAGE));
        Map<Long, Account> byId = accounts.byId(owner);
        Map<Long, List<Entry>> legs = views.entriesFor(owner, rows);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("transactions", rows.stream().map(t -> views.row(t, byId, accountId, legs)).toList());
        m.put("nextCursor", rows.size() < PAGE ? null
                : Map.of("before", rows.get(rows.size() - 1).getOccurredAt(), "beforeId", rows.get(rows.size() - 1).getId()));
        return m;
    }

    public Map<String, Object> detail(Long owner, Long id) {
        access.requireEnabled(owner);
        Txn t = access.txn(owner, id);
        Map<Long, Account> byId = accounts.byId(owner);
        Map<Long, List<Entry>> legs = views.entriesFor(owner, List.of(t));
        SourceLink link = links.findByTransactionId(t.getId()).orElse(null);
        Map<String, Object> m = views.row(t, byId, null, legs, link);
        m.put("entries", legs.getOrDefault(t.getId(), List.of()).stream().map(e -> Map.of(
                "accountId", e.getAccountId(), "accountName", String.valueOf(TransactionViews.name(byId, e.getAccountId())),
                "amount", e.getAmountMinor())).toList());
        m.put("effects", journal.effects(t, byId));
        m.put("spendingEffect", spendingEffect(t));
        m.put("history", audits.findByOwnerIdAndTransactionIdOrderByIdAsc(owner, t.getId()).stream()
                .map(a -> Map.of("action", a.getAction(), "detail", a.getDetail() == null ? "" : a.getDetail(), "at", a.getCreatedAt())).toList());
        if (t.getReversedById() != null) {
            Txn r = txns.findById(t.getReversedById()).orElseThrow();
            m.put("reversal", Map.of("id", r.getId(), "reason", r.getNote() == null ? "" : r.getNote(), "at", r.getCreatedAt()));
            txns.findFirstByReplacesIdAndOwnerId(t.getId(), owner).ifPresent(x -> m.put("replacedById", x.getId()));
        }
        if (t.getRefundOfId() != null) {
            txns.findById(t.getRefundOfId()).ifPresent(x -> m.put("refundOf", Map.of("id", x.getId(), "amount", x.getAmountMinor(),
                    "payee", x.getPayeeLabel() == null ? "" : x.getPayeeLabel(), "occurredAt", x.getOccurredAt())));
        }
        if (EXPENSE.equals(t.getKind())) {
            List<Txn> refunds = txns.findByRefundOfIdAndOwnerId(t.getId(), owner).stream().filter(Txn::isActive).toList();
            m.put("refunds", refunds.stream().map(x -> Map.of("id", x.getId(), "amount", x.getAmountMinor(), "occurredAt", x.getOccurredAt())).toList());
            m.put("refundable", SPENDING.equals(t.getReportingClass()) && t.isActive()
                    ? t.getAmountMinor() - refunds.stream().mapToLong(Txn::getAmountMinor).sum() : 0);
        }
        if (t.getDebtId() != null) {
            debts.findByIdAndOwnerId(t.getDebtId(), owner).ifPresent(d -> m.put("debt", Map.of("id", d.getId(),
                    "label", d.getCounterpartyLabel(), "direction", d.getDirection())));
        }
        if (link != null) {
            m.put("link", linkView(owner, link, t));
        }
        List<String> actions = new ArrayList<>();
        if (t.isActive() && access.writesEnabled()) {
            boolean debtTx = List.of(BORROW, LEND, DEBT_REPAYMENT).contains(t.getKind());
            if (!debtTx && !BALANCE_ADJUSTMENT.equals(t.getKind())) actions.add("CORRECT");
            if (!OPENING.equals(t.getKind())) actions.add("REVERSE");
            if (EXPENSE.equals(t.getKind()) && SPENDING.equals(t.getReportingClass())) actions.add("REFUND");
        }
        m.put("actions", actions);
        return m;
    }

    /** The shared record behind a linked transaction, shown only while the owner can still see it. */
    Map<String, Object> linkView(Long owner, SourceLink link, Txn t) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", link.getId());
        m.put("resolution", link.getResolution());
        m.put("role", link.getRole());
        var s = sources.find(owner, link.getSourceType(), link.getSourceId(), link.getRole());
        if (s == null) {
            m.put("available", false);
            m.put("message", "The group record is no longer available to you. This entry stays as you recorded it.");
            return m;
        }
        m.put("available", true);
        m.put("source", s.toMap());
        String c = sources.contradiction(s, link, t == null ? null : t.getAmountMinor());
        if (c != null && !c.equals(link.getAckSignature())) m.put("review", c);
        return m;
    }

    private static String spendingEffect(Txn t) {
        if (!t.isActive()) return "No effect now: this record was reversed.";
        return switch (t.getReportingClass()) {
            case SPENDING -> "Counts " + Money.format(t.getAmountMinor()) + " as your spending.";
            case SPENDING_REFUND -> "Reduces your spending by " + Money.format(t.getAmountMinor()) + ".";
            case INCOME_CLASS -> "Counts " + Money.format(t.getAmountMinor()) + " as income.";
            default -> GROUP_FUNDING.equals(t.getKind()) || SPENDING.equals(t.getOriginalReportingClass())
                    ? "Not counted as spending: your own share of the bill is counted instead."
                    : "Not counted as spending or income.";
        };
    }
}

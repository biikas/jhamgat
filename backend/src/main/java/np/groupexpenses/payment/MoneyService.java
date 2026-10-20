package np.groupexpenses.payment;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Money;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.expense.ExpenseAccess;
import np.groupexpenses.expense.ExpenseShare;
import np.groupexpenses.expense.Repos.ExpenseRepository;
import np.groupexpenses.expense.Repos.ShareRepository;
import np.groupexpenses.payment.PaymentRepos.ClaimRepository;
import np.groupexpenses.user.UserLookup;
import org.springframework.stereotype.Service;

import java.util.*;
import java.util.stream.Collectors;

/**
 * Aggregates per-bill positions for display. Never nets what you owe against what you're owed,
 * and never nets across bills: repayment is always per bill.
 */
@Service
@RequiredArgsConstructor
public class MoneyService {
    private final ExpenseRepository expenses;
    private final ShareRepository shares;
    private final ClaimRepository claims;
    private final ExpenseAccess expenseAccess;
    private final UserLookup users;

    public record Snapshot(List<Expense> expenses, Map<Long, List<ExpenseShare>> shares, Map<Long, List<PaymentClaim>> claims) {
        public List<ExpenseShare> sharesOf(Expense e) { return shares.getOrDefault(e.getId(), List.of()); }
        public List<PaymentClaim> claimsOf(Expense e) { return claims.getOrDefault(e.getId(), List.of()); }
    }

    public Snapshot load(Collection<Long> groupIds) {
        if (groupIds.isEmpty()) return new Snapshot(List.of(), Map.of(), Map.of());
        List<Expense> ex = expenses.findByGroupIdIn(groupIds);
        List<Long> ids = ex.stream().map(Expense::getId).toList();
        Map<Long, List<ExpenseShare>> sh = ids.isEmpty() ? Map.of()
                : shares.findByExpenseIdIn(ids).stream().sorted(Comparator.comparingInt(ExpenseShare::getPosition))
                .collect(Collectors.groupingBy(ExpenseShare::getExpenseId));
        Map<Long, List<PaymentClaim>> cl = ids.isEmpty() ? Map.of()
                : claims.findByExpenseIdIn(ids).stream().collect(Collectors.groupingBy(PaymentClaim::getExpenseId));
        return new Snapshot(ex, sh, cl);
    }

    /** Owe / owed totals for one person over a set of groups, broken down by counterparty. */
    public Map<String, Object> totals(Long userId, Snapshot s) {
        long owe = 0, owePending = 0, owed = 0, owedPending = 0;
        Map<Long, Long> oweTo = new LinkedHashMap<>();
        Map<Long, Long> owedBy = new LinkedHashMap<>();
        int oweBills = 0;
        for (Expense e : s.expenses()) {
            if (!e.isLive() && e.getStatus() != Expense.Status.VOIDED) continue;
            List<ExpenseShare> sh = s.sharesOf(e);
            List<PaymentClaim> cl = s.claimsOf(e);
            if (userId.equals(e.getPayerId())) {
                for (Long u : Ledger.participantsAndClaimants(sh, cl)) {
                    if (u.equals(userId)) continue;
                    Ledger.Position p = Ledger.position(e, sh, cl, u);
                    if (p.outstanding() > 0) {
                        owed += p.outstanding();
                        owedPending += Math.min(p.pending(), p.outstanding());
                        owedBy.merge(u, p.outstanding(), Long::sum);
                    }
                }
            } else {
                Ledger.Position p = Ledger.position(e, sh, cl, userId);
                if (p.outstanding() > 0) {
                    owe += p.outstanding();
                    owePending += Math.min(p.pending(), p.outstanding());
                    oweTo.merge(e.getPayerId(), p.outstanding(), Long::sum);
                    oweBills++;
                }
            }
        }
        var people = users.summaries(new HashSet<>() {{ addAll(oweTo.keySet()); addAll(owedBy.keySet()); }});
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("owe", owe);
        m.put("owePending", owePending);
        m.put("oweBills", oweBills);
        m.put("oweTo", oweTo.entrySet().stream().map(x -> Map.of("user", people.get(x.getKey()), "amount", x.getValue())).toList());
        m.put("owed", owed);
        m.put("owedPending", owedPending);
        m.put("owedBy", owedBy.entrySet().stream().map(x -> Map.of("user", people.get(x.getKey()), "amount", x.getValue())).toList());
        return m;
    }

    /** Group Money tab: spending, personal cost and repayments are distinct numbers. */
    public Map<String, Object> groupMoney(Long userId, Long groupId) {
        Snapshot s = load(List.of(groupId));
        Map<String, Object> m = new LinkedHashMap<>(totals(userId, s));
        long spending = 0, personalCost = 0, confirmedToMe = 0, confirmedByMe = 0;
        List<Map<String, Object>> rows = new ArrayList<>();
        for (Expense e : s.expenses()) {
            if (!expenseAccess.canView(e, userId)) continue;
            List<ExpenseShare> sh = s.sharesOf(e);
            List<PaymentClaim> cl = s.claimsOf(e);
            if (e.isLive()) {
                spending += e.getTotalMinor();
                personalCost += sh.stream().filter(x -> x.getUserId().equals(userId)).mapToLong(ExpenseShare::getAmountMinor).sum();
            }
            Map<String, Object> r = new LinkedHashMap<>();
            r.put("id", e.getId());
            r.put("title", e.getTitle());
            r.put("total", e.getTotalMinor());
            r.put("outingId", e.getOutingId());
            r.put("expenseDate", e.getExpenseDate());
            r.put("status", e.getStatus());
            r.put("reviewFlag", e.getReviewFlag());
            r.put("payer", users.summary(e.getPayerId()));
            r.put("participantIds", sh.stream().map(ExpenseShare::getUserId).toList());
            if (userId.equals(e.getPayerId())) {
                Ledger.PayerSummary ps = Ledger.payerSummary(e, sh, cl);
                confirmedToMe += ps.confirmed();
                r.put("myRole", "PAYER");
                r.put("payerSummary", ps.toMap());
                r.put("state", ps.outstanding() == 0 ? "SETTLED" : ps.confirmed() > 0 ? "PARTIALLY_SETTLED" : "UNPAID");
                List<String> remaining = new ArrayList<>();
                for (Long u : Ledger.participantsAndClaimants(sh, cl)) {
                    if (u.equals(userId)) continue;
                    Ledger.Position p = Ledger.position(e, sh, cl, u);
                    if (p.outstanding() > 0) remaining.add(users.get(u).firstName() + " " + Money.format(p.outstanding()));
                }
                r.put("summaryLine", remaining.isEmpty() ? "Paid by you · everyone has paid" : "Paid by you · not paid yet: " + String.join(", ", remaining));
            } else if (sh.stream().anyMatch(x -> x.getUserId().equals(userId)) || cl.stream().anyMatch(c -> userId.equals(c.getSenderId()))) {
                Ledger.Position p = Ledger.position(e, sh, cl, userId);
                confirmedByMe += p.confirmed();
                r.put("myRole", "PARTICIPANT");
                r.put("me", p.toMap());
                r.put("state", p.state());
                r.put("summaryLine", "Paid by " + users.get(e.getPayerId()).firstName() + " · your share " + Money.format(p.share()));
            } else {
                r.put("myRole", "VIEWER");
                r.put("state", "NOT_INCLUDED");
                r.put("summaryLine", "Paid by " + users.get(e.getPayerId()).firstName() + " · you weren't included");
            }
            rows.add(r);
        }
        rows.sort(Comparator.comparing((Map<String, Object> r) -> r.get("expenseDate").toString()).reversed());
        m.put("groupSpending", spending);
        m.put("personalCost", personalCost);
        m.put("repaymentsConfirmedToMe", confirmedToMe);
        m.put("repaymentsConfirmedByMe", confirmedByMe);
        m.put("expenses", rows);
        return m;
    }
}

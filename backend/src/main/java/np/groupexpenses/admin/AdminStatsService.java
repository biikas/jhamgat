package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.expense.ExpenseShare;
import np.groupexpenses.payment.Ledger;
import np.groupexpenses.payment.PaymentClaim;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.*;
import java.util.*;
import java.util.stream.Collectors;

/** Numbers for the dashboard. Money figures use the same ledger rules as the app. */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class AdminStatsService {
    static final List<Expense.Status> LIVE = List.of(Expense.Status.POSTED, Expense.Status.ADJUSTED);
    static final int CHART_DAYS = 14;

    private final AdminQueries q;
    private final AdminFormat fmt;

    public record Day(LocalDate date, long signups, long bills, long billValue, long paymentsConfirmed, long paymentValue) {}

    public record Category(String name, long bills, long value) {}

    public record Settlement(long billsCounted, long recoverable, long confirmed, long pending, long outstanding, long refundsDue) {}

    public Map<String, Object> dashboard() {
        Instant now = Instant.now();
        Instant startOfToday = LocalDate.now(fmt.zone()).atStartOfDay(fmt.zone()).toInstant();
        Instant d7 = now.minus(Duration.ofDays(7));
        Instant d30 = now.minus(Duration.ofDays(30));

        Map<String, Object> m = new LinkedHashMap<>();
        // People
        m.put("usersTotal", q.count("select count(u) from User u where u.deletedAt is null"));
        m.put("usersToday", q.count("select count(u) from User u where u.createdAt >= :t", Map.of("t", startOfToday)));
        m.put("users7d", q.count("select count(u) from User u where u.createdAt >= :t", Map.of("t", d7)));
        m.put("users30d", q.count("select count(u) from User u where u.createdAt >= :t", Map.of("t", d30)));
        m.put("activeToday", q.count("select count(distinct s.userId) from AuthSession s where s.lastSeenAt >= :t", Map.of("t", startOfToday)));
        m.put("active7d", q.count("select count(distinct s.userId) from AuthSession s where s.lastSeenAt >= :t", Map.of("t", d7)));
        m.put("usersSuspended", q.count("select count(u) from User u where u.suspendedAt is not null"));
        m.put("usersIncomplete", q.count("select count(u) from User u where u.deletedAt is null and (u.displayName is null or u.termsAcceptedAt is null)"));
        // Groups and plans
        m.put("groupsTotal", q.count("select count(g) from Group g where g.archivedAt is null"));
        m.put("groups7d", q.count("select count(g) from Group g where g.createdAt >= :t", Map.of("t", d7)));
        m.put("outingsTotal", q.count("select count(o) from Outing o"));
        m.put("outingsUpcoming", q.count("select count(o) from Outing o where o.status in :s",
                Map.of("s", List.of(np.groupexpenses.outing.Outing.Status.PLANNED, np.groupexpenses.outing.Outing.Status.ACTIVE))));
        // Bills
        m.put("billsLive", q.count("select count(e) from Expense e where e.status in :s", Map.of("s", LIVE)));
        m.put("billsValue", q.count("select coalesce(sum(e.totalMinor), 0) from Expense e where e.status in :s", Map.of("s", LIVE)));
        m.put("billsToday", q.count("select count(e) from Expense e where e.createdAt >= :t", Map.of("t", startOfToday)));
        m.put("billsTodayValue", q.count("select coalesce(sum(e.totalMinor), 0) from Expense e where e.createdAt >= :t and e.status in :s",
                Map.of("t", startOfToday, "s", LIVE)));
        m.put("bills7d", q.count("select count(e) from Expense e where e.createdAt >= :t", Map.of("t", d7)));
        m.put("bills7dValue", q.count("select coalesce(sum(e.totalMinor), 0) from Expense e where e.createdAt >= :t and e.status in :s",
                Map.of("t", d7, "s", LIVE)));
        m.put("billsAwaitingPayer", q.count("select count(e) from Expense e where e.status = :s", Map.of("s", Expense.Status.AWAITING_PAYER_APPROVAL)));
        m.put("billsDeclined", q.count("select count(e) from Expense e where e.status = :s", Map.of("s", Expense.Status.PAYER_DECLINED)));
        m.put("billsVoided", q.count("select count(e) from Expense e where e.status = :s", Map.of("s", Expense.Status.VOIDED)));
        m.put("billsNeedsReview", q.count("select count(e) from Expense e where e.reviewFlag = :f", Map.of("f", Expense.ReviewFlag.NEEDS_REVIEW)));
        m.put("billsAverage", (long) m.get("billsLive") == 0 ? 0L : (long) m.get("billsValue") / (long) m.get("billsLive"));
        // Payments (reported outside the app, confirmed by the recipient)
        m.put("paymentsConfirmed", q.count("select count(c) from PaymentClaim c where c.kind = :k and c.status = :s",
                Map.of("k", PaymentClaim.Kind.PAYMENT, "s", PaymentClaim.Status.CONFIRMED)));
        m.put("paymentsConfirmedValue", q.count("select coalesce(sum(c.amountMinor), 0) from PaymentClaim c where c.kind = :k and c.status = :s",
                Map.of("k", PaymentClaim.Kind.PAYMENT, "s", PaymentClaim.Status.CONFIRMED)));
        m.put("paymentsAwaiting", q.count("select count(c) from PaymentClaim c where c.status = :s", Map.of("s", PaymentClaim.Status.AWAITING_CONFIRMATION)));
        m.put("paymentsAwaitingValue", q.count("select coalesce(sum(c.amountMinor), 0) from PaymentClaim c where c.status = :s",
                Map.of("s", PaymentClaim.Status.AWAITING_CONFIRMATION)));
        m.put("paymentsDisputed", q.count("select count(c) from PaymentClaim c where c.status in :s",
                Map.of("s", List.of(PaymentClaim.Status.NOT_RECEIVED, PaymentClaim.Status.AMOUNT_DIFFERS))));
        m.put("paymentsFlagged", q.count("select count(c) from PaymentClaim c where c.flaggedAt is not null"));
        m.put("payments7dValue", q.count("select coalesce(sum(c.amountMinor), 0) from PaymentClaim c where c.kind = :k and c.status = :s and c.confirmedAt >= :t",
                Map.of("k", PaymentClaim.Kind.PAYMENT, "s", PaymentClaim.Status.CONFIRMED, "t", d7)));
        // Problems that need someone
        m.put("reportsOpen", q.count("select count(r) from ContentReport r where r.status in :s", Map.of("s", AdminReportsController.OPEN)));
        m.put("ticketsOpen", q.count("select count(t) from SupportTicket t where t.status in :s", Map.of("s", AdminTicketsController.OPEN)));
        m.put("ticketsPayment", q.count("select count(t) from SupportTicket t where t.status in :s and t.category = 'PAYMENT'", Map.of("s", AdminTicketsController.OPEN)));
        m.put("ticketsRecovery", q.count("select count(t) from SupportTicket t where t.status in :s and t.category = 'ACCOUNT_RECOVERY'", Map.of("s", AdminTicketsController.OPEN)));
        m.put("questionsOpen", q.count("select count(x) from SplitQuestion x where x.status = :s", Map.of("s", np.groupexpenses.expense.SplitQuestion.Status.OPEN)));
        m.put("adjustmentsPending", q.count("select count(a) from Adjustment a where a.status = :s", Map.of("s", np.groupexpenses.expense.Adjustment.Status.PENDING)));
        // Messages and SMS
        m.put("messages7d", q.count("select count(x) from Message x where x.createdAt >= :t and x.kind <> :k",
                Map.of("t", d7, "k", np.groupexpenses.chat.Message.Kind.SYSTEM)));
        m.put("posts7d", q.count("select count(p) from Post p where p.createdAt >= :t", Map.of("t", d7)));
        m.put("postComments7d", q.count("select count(c) from PostComment c where c.createdAt >= :t", Map.of("t", d7)));
        m.put("smsToday", q.count("select count(s) from SmsLog s where s.createdAt >= :t", Map.of("t", startOfToday)));
        m.put("sms7d", q.count("select count(s) from SmsLog s where s.createdAt >= :t", Map.of("t", d7)));
        m.put("smsFailed", q.count("select count(s) from SmsLog s where s.status = 'FAILED'"));

        m.put("settlement", settlement());
        List<Day> days = days(startOfToday);
        m.put("days", days);
        m.put("maxSignups", Math.max(1, days.stream().mapToLong(Day::signups).max().orElse(0)));
        m.put("maxBills", Math.max(1, days.stream().mapToLong(Day::bills).max().orElse(0)));
        m.put("maxPayments", Math.max(1, days.stream().mapToLong(Day::paymentValue).max().orElse(0)));
        m.put("categories", categories());
        return m;
    }

    /** Settlement position across every live bill, computed bill by bill with the app's own ledger. */
    public Settlement settlement() {
        List<Long> ids = q.list("select e.id from Expense e where e.status in :s order by e.id", Long.class, Map.of("s", LIVE));
        long recoverable = 0, confirmed = 0, pending = 0, outstanding = 0, refunds = 0;
        for (int i = 0; i < ids.size(); i += 500) {
            List<Long> chunk = ids.subList(i, Math.min(ids.size(), i + 500));
            Map<String, Object> p = Map.of("ids", chunk);
            List<Expense> bills = q.list("select e from Expense e where e.id in :ids", Expense.class, p);
            Map<Long, List<ExpenseShare>> shares = q.list("select s from ExpenseShare s where s.expenseId in :ids", ExpenseShare.class, p)
                    .stream().collect(Collectors.groupingBy(ExpenseShare::getExpenseId));
            Map<Long, List<PaymentClaim>> claims = q.list("select c from PaymentClaim c where c.expenseId in :ids", PaymentClaim.class, p)
                    .stream().collect(Collectors.groupingBy(PaymentClaim::getExpenseId));
            for (Expense e : bills) {
                Ledger.PayerSummary s = Ledger.payerSummary(e, shares.getOrDefault(e.getId(), List.of()), claims.getOrDefault(e.getId(), List.of()));
                recoverable += s.recoverable();
                confirmed += s.confirmed();
                pending += s.pending();
                outstanding += s.outstanding();
                refunds += s.refundsDue();
            }
        }
        return new Settlement(ids.size(), recoverable, confirmed, pending, outstanding, refunds);
    }

    private List<Day> days(Instant startOfToday) {
        ZoneId zone = fmt.zone();
        LocalDate today = LocalDate.ofInstant(startOfToday, zone);
        LocalDate first = today.minusDays(CHART_DAYS - 1);
        Instant from = first.atStartOfDay(zone).toInstant();
        Map<String, Object> p = Map.of("t", from);
        Map<LocalDate, long[]> buckets = new TreeMap<>();
        for (int i = 0; i < CHART_DAYS; i++) buckets.put(first.plusDays(i), new long[5]);

        for (Instant t : q.list("select u.createdAt from User u where u.createdAt >= :t", Instant.class, p)) {
            add(buckets, t, zone, 0, 1);
        }
        for (Object[] r : q.rows("select e.createdAt, e.totalMinor, e.status from Expense e where e.createdAt >= :t", p)) {
            add(buckets, (Instant) r[0], zone, 1, 1);
            if (LIVE.contains((Expense.Status) r[2])) add(buckets, (Instant) r[0], zone, 2, (Long) r[1]);
        }
        for (Object[] r : q.rows("select c.confirmedAt, c.amountMinor from PaymentClaim c where c.confirmedAt >= :t and c.status = :s and c.kind = :k",
                Map.of("t", from, "s", PaymentClaim.Status.CONFIRMED, "k", PaymentClaim.Kind.PAYMENT))) {
            add(buckets, (Instant) r[0], zone, 3, 1);
            add(buckets, (Instant) r[0], zone, 4, (Long) r[1]);
        }
        List<Day> out = new ArrayList<>();
        buckets.forEach((d, v) -> out.add(new Day(d, v[0], v[1], v[2], v[3], v[4])));
        return out;
    }

    private static void add(Map<LocalDate, long[]> buckets, Instant t, ZoneId zone, int index, long amount) {
        if (t == null) return;
        long[] b = buckets.get(LocalDate.ofInstant(t, zone));
        if (b != null) b[index] += amount;
    }

    private List<Category> categories() {
        return q.rows("select e.category, count(e), coalesce(sum(e.totalMinor), 0) from Expense e where e.status in :s group by e.category order by count(e) desc",
                        Map.of("s", LIVE)).stream()
                .map(r -> new Category(r[0] == null ? "OTHER" : (String) r[0], ((Number) r[1]).longValue(), ((Number) r[2]).longValue()))
                .toList();
    }
}

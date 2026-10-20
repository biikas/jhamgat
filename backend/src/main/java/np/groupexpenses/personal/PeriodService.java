package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;

import java.time.*;
import java.time.format.DateTimeParseException;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/**
 * Money-diary views: a month day by day (also drives the calendar), a year month by month, spending and
 * income by category, monthly budgets, search and a CSV export. "Expense" always means your own spending:
 * personal expenses less their refunds, plus your approved shares of group bills on the bill's date.
 * Paying a whole bill for friends, repayments, transfers and loans appear in the day's list but never
 * inflate income or expense.
 */
@Service
@RequiredArgsConstructor
public class PeriodService {
    private final MoneyAccess access;
    private final RequestGuard guard;
    private final TxnRepository txns;
    private final BudgetRepository budgets;
    private final SharedSources sources;
    private final TransactionViews views;
    private final AccountService accountService;

    // ------------------------------------------------------------------ month, day by day

    /**
     * A period is either an AD month ("2026-10") or an explicit [from, to) date range, which the app uses
     * for Nepali (Bikram Sambat) months such as Kartik 2083.
     */
    public record Range(LocalDate from, LocalDate to, String label) {}

    Range range(String monthText, LocalDate from, LocalDate to, ZoneId zone) {
        if (from != null && to != null) {
            if (!to.isAfter(from) || from.plusDays(400).isBefore(to)) throw ApiException.bad("RANGE_INVALID", "Choose a valid period.");
            return new Range(from, to, from + "/" + to);
        }
        YearMonth ym = month(monthText, zone);
        return new Range(ym.atDay(1), ym.plusMonths(1).atDay(1), ym.toString());
    }

    public Map<String, Object> month(Long owner, String monthText) { return month(owner, monthText, null, null); }

    public Map<String, Object> month(Long owner, String monthText, LocalDate from, LocalDate to) {
        Profile p = access.requireEnabled(owner);
        ZoneId zone = MoneyAccess.safeZone(p.getTimezone());
        Range r = range(monthText, from, to, zone);
        Collected c = collect(owner, p, zone, r.from(), r.to(), true);
        List<Map<String, Object>> days = new ArrayList<>();
        for (Map.Entry<LocalDate, Day> d : c.days.descendingMap().entrySet()) {
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("date", d.getKey());
            x.put("income", d.getValue().income);
            x.put("expense", d.getValue().expense);
            x.put("rows", d.getValue().rows);
            days.add(x);
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("month", r.label());
        m.put("from", r.from());
        m.put("to", r.to());
        m.put("income", c.income);
        m.put("expense", c.expense);
        m.put("total", c.income - c.expense);
        m.put("days", days);
        return m;
    }

    /** Income and spending per day over a range (for Nepali-month bars in the yearly view). */
    public Map<String, Object> dailyTotals(Long owner, LocalDate from, LocalDate to) {
        Profile p = access.requireEnabled(owner);
        ZoneId zone = MoneyAccess.safeZone(p.getTimezone());
        Range r = range(null, from, to, zone);
        Collected c = collect(owner, p, zone, r.from(), r.to(), false);
        List<Map<String, Object>> days = new ArrayList<>();
        c.days.forEach((d, v) -> { if (v.income != 0 || v.expense != 0) days.add(Map.of("date", d, "income", v.income, "expense", v.expense)); });
        return Map.of("from", r.from(), "to", r.to(), "income", c.income, "expense", c.expense, "days", days);
    }

    /** Twelve months (up to now) with income, expense and their difference. */
    public Map<String, Object> year(Long owner, Integer yearNo) {
        Profile p = access.requireEnabled(owner);
        ZoneId zone = MoneyAccess.safeZone(p.getTimezone());
        int y = yearNo == null ? LocalDate.now(zone).getYear() : yearNo;
        Collected c = collect(owner, p, zone, LocalDate.of(y, 1, 1), LocalDate.of(y + 1, 1, 1), false);
        List<Map<String, Object>> months = new ArrayList<>();
        YearMonth now = YearMonth.now(zone);
        for (int mo = 12; mo >= 1; mo--) {
            YearMonth ym = YearMonth.of(y, mo);
            if (ym.isAfter(now)) continue;
            long inc = 0, exp = 0;
            for (Map.Entry<LocalDate, Day> d : c.days.entrySet()) {
                if (YearMonth.from(d.getKey()).equals(ym)) {
                    inc += d.getValue().income;
                    exp += d.getValue().expense;
                }
            }
            months.add(Map.of("month", ym.toString(), "income", inc, "expense", exp, "total", inc - exp));
        }
        return Map.of("year", y, "income", c.income, "expense", c.expense, "total", c.income - c.expense, "months", months);
    }

    // ------------------------------------------------------------------ stats

    /** Spending (or income) by category for a month, with shares and how it compares with last month. */
    public Map<String, Object> stats(Long owner, String monthText, String type) { return stats(owner, monthText, type, null, null, null); }

    /** {@code prevFrom}: start of the previous period to compare with (it ends where this one starts). */
    public Map<String, Object> stats(Long owner, String monthText, String type, LocalDate from, LocalDate to, LocalDate prevFrom) {
        Profile p = access.requireEnabled(owner);
        ZoneId zone = MoneyAccess.safeZone(p.getTimezone());
        Range r = range(monthText, from, to, zone);
        boolean income = "INCOME".equalsIgnoreCase(type);
        Collected c = collect(owner, p, zone, r.from(), r.to(), false);
        // Compare with the period just before: the one the app names, else one of the same length.
        LocalDate pf = prevFrom != null && prevFrom.isBefore(r.from()) ? prevFrom
                : from != null ? r.from().minusDays(java.time.temporal.ChronoUnit.DAYS.between(r.from(), r.to()))
                : r.from().minusMonths(1);
        Collected prev = collect(owner, p, zone, pf, r.from(), false);
        Map<String, long[]> byCat = income ? c.incomeByCat : c.expenseByCat;
        long total = income ? c.income : c.expense;
        List<Map<String, Object>> rows = new ArrayList<>();
        byCat.forEach((cat, v) -> {
            if (v[0] == 0) return;
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("categoryId", cat);
            x.put("amount", v[0]);
            x.put("count", v[1]);
            x.put("groupShare", v[2]);
            x.put("percent", total <= 0 ? 0 : Math.round(v[0] * 1000.0 / total) / 10.0);
            rows.add(x);
        });
        rows.sort(Comparator.comparing((Map<String, Object> row) -> (Long) row.get("amount")).reversed());
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("month", r.label());
        m.put("type", income ? "INCOME" : "EXPENSE");
        m.put("total", total);
        m.put("previousTotal", income ? prev.income : prev.expense);
        m.put("categories", rows);
        return m;
    }

    // ------------------------------------------------------------------ budgets

    public record BudgetInput(String categoryId, Long amountMinor) {}

    public Map<String, Object> budgets(Long owner, String monthText) { return budgets(owner, monthText, null, null); }

    /** Monthly budgets apply to whichever month is shown: an AD month or a Nepali month range. */
    public Map<String, Object> budgets(Long owner, String monthText, LocalDate from, LocalDate to) {
        Profile p = access.requireEnabled(owner);
        ZoneId zone = MoneyAccess.safeZone(p.getTimezone());
        Range r = range(monthText, from, to, zone);
        Collected c = collect(owner, p, zone, r.from(), r.to(), false);
        Map<String, Long> set = new LinkedHashMap<>();
        budgets.findByOwnerIdOrderByIdAsc(owner).forEach(b -> set.put(b.getCategoryId(), b.getAmountMinor()));
        List<Map<String, Object>> rows = new ArrayList<>();
        for (String cat : SPENDING_CATEGORIES) {
            Long b = set.get(cat);
            long spent = c.expenseByCat.getOrDefault(cat, new long[3])[0];
            if (b == null && spent == 0) continue;
            rows.add(budgetRow(cat, b, spent));
        }
        rows.sort(Comparator.comparing((Map<String, Object> row) -> row.get("budget") == null).thenComparing(row -> -((Number) row.get("spent")).longValue()));
        long categorySum = set.entrySet().stream().filter(e -> !BUDGET_TOTAL.equals(e.getKey())).mapToLong(Map.Entry::getValue).sum();
        Long total = set.getOrDefault(BUDGET_TOTAL, categorySum == 0 ? null : categorySum);
        LocalDate today = LocalDate.now(zone);
        long days = java.time.temporal.ChronoUnit.DAYS.between(r.from(), r.to());
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("month", r.label());
        m.put("total", budgetRow(BUDGET_TOTAL, total, c.expense));
        m.put("totalIsSet", set.containsKey(BUDGET_TOTAL));
        m.put("categories", rows);
        m.put("daysInMonth", days);
        // Where "today" sits in the period, to show whether spending is ahead of pace.
        m.put("monthProgress", today.isBefore(r.from()) ? 0.0 : !today.isBefore(r.to()) ? 1.0
                : Math.round((java.time.temporal.ChronoUnit.DAYS.between(r.from(), today) + 1) * 1000.0 / days) / 1000.0);
        return m;
    }

    private static Map<String, Object> budgetRow(String cat, Long budget, long spent) {
        Map<String, Object> x = new LinkedHashMap<>();
        x.put("categoryId", cat);
        x.put("budget", budget);
        x.put("spent", spent);
        x.put("remaining", budget == null ? null : budget - spent);
        x.put("percent", budget == null || budget == 0 ? null : Math.round(spent * 1000.0 / budget) / 10.0);
        x.put("over", budget != null && spent > budget);
        return x;
    }

    /** Sets (or with 0 clears) a monthly budget for one category or TOTAL. */
    public Map<String, Object> setBudget(Long owner, BudgetInput in) {
        access.requireWritable();
        guard.inTransaction(() -> {
            access.requireEnabled(owner);
            String cat = in.categoryId() == null ? "" : in.categoryId().toUpperCase();
            if (!BUDGET_TOTAL.equals(cat) && !SPENDING_CATEGORIES.contains(cat)) throw ApiException.bad("CATEGORY_INVALID", "Choose a spending category.");
            long amount = in.amountMinor() == null ? 0 : in.amountMinor();
            if (amount < 0 || amount > MoneyAccess.MAX_AMOUNT) throw ApiException.bad("AMOUNT_INVALID", "Enter a budget of zero or more.");
            Optional<Budget> b = budgets.findByOwnerIdAndCategoryId(owner, cat);
            if (amount == 0) {
                b.ifPresent(budgets::delete);
                return null;
            }
            Budget x = b.orElseGet(Budget::new);
            x.setOwnerId(owner);
            x.setCategoryId(cat);
            x.setAmountMinor(amount);
            x.setUpdatedAt(Instant.now());
            return budgets.save(x);
        });
        return budgets(owner, null);
    }

    // ------------------------------------------------------------------ search and export

    public Map<String, Object> search(Long owner, String q, String categoryId, Long accountId) {
        access.requireEnabled(owner);
        String pattern = q == null || q.isBlank() ? "" : "%" + q.trim().toLowerCase().replace("%", "").replace("_", "") + "%";
        List<Txn> rows = txns.search(owner, pattern, categoryId == null ? "" : categoryId.toUpperCase(), accountId == null ? 0L : accountId,
                PageRequest.of(0, 100));
        Map<Long, Account> byId = accountService.byId(owner);
        Map<Long, List<Entry>> legs = views.entriesFor(owner, rows);
        return Map.of("transactions", rows.stream().map(t -> views.row(t, byId, accountId, legs)).toList());
    }

    /** Every record as CSV (opens in Excel or Google Sheets). Reversed records are included and marked. */
    public String csv(Long owner) {
        access.requireEnabled(owner);
        ZoneId zone = access.zone(owner);
        Map<Long, Account> byId = accountService.byId(owner);
        List<Txn> all = txns.findByOwnerIdOrderByIdAsc(owner).stream().filter(t -> !REVERSAL.equals(t.getKind()))
                .sorted(Comparator.comparing(Txn::getOccurredAt)).toList();
        Map<Long, List<Entry>> legs = views.entriesFor(owner, all);
        StringBuilder b = new StringBuilder("Date,Time,Type,Category,Account,To account,Amount (NPR),Effect (NPR),Payee,Note,Counts as,Status\n");
        for (Txn t : all) {
            ZonedDateTime z = t.getOccurredAt().atZone(zone);
            long effect = TRANSFER.equals(t.getKind()) ? 0 : views.effectOn(t, null, legs);
            b.append(z.toLocalDate()).append(',').append(z.toLocalTime().withNano(0)).append(',')
                    .append(cell(TransactionViews.label(t, null))).append(',').append(cell(t.getCategoryId())).append(',')
                    .append(cell(TransactionViews.name(byId, t.getAccountId()))).append(',').append(cell(TransactionViews.name(byId, t.getToAccountId()))).append(',')
                    .append(rupees(t.getAmountMinor())).append(',').append(rupees(effect)).append(',')
                    .append(cell(t.getPayeeLabel())).append(',').append(cell(t.getNote())).append(',')
                    .append(cell(TransactionViews.countsAs(t))).append(',').append(t.getReversedById() == null ? "Active" : "Reversed").append('\n');
        }
        return b.toString();
    }

    private static String rupees(long paisa) {
        return (paisa < 0 ? "-" : "") + Math.abs(paisa) / 100 + "." + String.format("%02d", Math.abs(paisa) % 100);
    }

    /** CSV-safe cell; also defuses spreadsheet formulas in free text. */
    private static String cell(String s) {
        if (s == null) return "";
        String v = s.replace("\"", "\"\"");
        if (!v.isEmpty() && "=+-@".indexOf(v.charAt(0)) >= 0) v = "'" + v;
        return "\"" + v + "\"";
    }

    // ------------------------------------------------------------------ shared collection

    private static final class Day {
        long income, expense;
        final List<Map<String, Object>> rows = new ArrayList<>();
    }

    private static final class Collected {
        final TreeMap<LocalDate, Day> days = new TreeMap<>();
        final Map<String, long[]> expenseByCat = new LinkedHashMap<>(); // amount, count, group-share part
        final Map<String, long[]> incomeByCat = new LinkedHashMap<>();
        long income, expense;
    }

    /** One pass over [from, to): personal records (active only) plus approved group shares from the reporting start. */
    private Collected collect(Long owner, Profile p, ZoneId zone, LocalDate from, LocalDate to, boolean withRows) {
        Collected c = new Collected();
        List<Txn> list = txns.inRange(owner, from.atStartOfDay(zone).toInstant(), to.atStartOfDay(zone).toInstant()).stream()
                .filter(t -> !REVERSAL.equals(t.getKind()))
                .sorted(Comparator.comparing(Txn::getOccurredAt).thenComparing(Txn::getId).reversed()).toList();
        Map<Long, Account> byId = withRows ? accountService.byId(owner) : Map.of();
        Map<Long, List<Entry>> legs = withRows ? views.entriesFor(owner, list) : Map.of();
        for (Txn t : list) {
            Day d = c.days.computeIfAbsent(t.getOccurredAt().atZone(zone).toLocalDate(), k -> new Day());
            if (t.isActive()) {
                String cat = t.getCategoryId() == null ? "OTHER" : t.getCategoryId();
                switch (t.getReportingClass()) {
                    case SPENDING -> {
                        d.expense += t.getAmountMinor();
                        c.expense += t.getAmountMinor();
                        add(c.expenseByCat, cat, t.getAmountMinor(), 1, 0);
                    }
                    case SPENDING_REFUND -> {
                        d.expense -= t.getAmountMinor();
                        c.expense -= t.getAmountMinor();
                        add(c.expenseByCat, cat, -t.getAmountMinor(), 0, 0);
                    }
                    case INCOME_CLASS -> {
                        d.income += t.getAmountMinor();
                        c.income += t.getAmountMinor();
                        add(c.incomeByCat, cat, t.getAmountMinor(), 1, 0);
                    }
                    default -> { }
                }
            }
            if (withRows) d.rows.add(views.row(t, byId, null, legs));
        }
        LocalDate shareFrom = from.isBefore(p.getReportingStartDate()) ? p.getReportingStartDate() : from;
        if (shareFrom.isBefore(to)) {
            for (SharedSources.ShareRow r : sources.shares(owner, shareFrom, to)) {
                LocalDate date = r.expense().getExpenseDate();
                Day d = c.days.computeIfAbsent(date, k -> new Day());
                String cat = fromBillCategory(r.expense().getCategory());
                d.expense += r.share();
                c.expense += r.share();
                add(c.expenseByCat, cat, r.share(), 1, r.share());
                if (withRows) {
                    Map<String, Object> x = new LinkedHashMap<>();
                    x.put("kind", "GROUP_SHARE");
                    x.put("label", "Your share of a group bill");
                    x.put("payee", r.expense().getTitle());
                    x.put("categoryId", cat);
                    x.put("amount", r.share());
                    x.put("effect", -r.share());
                    x.put("direction", "SHARE");
                    x.put("accountName", r.groupName());
                    x.put("expenseId", r.expense().getId());
                    x.put("billTotal", r.expense().getTotalMinor());
                    x.put("youPaid", owner.equals(r.expense().getPayerId()));
                    x.put("countsAs", "Your spending (not a cash movement)");
                    d.rows.add(x);
                }
            }
        }
        return c;
    }

    private static void add(Map<String, long[]> m, String cat, long amount, long count, long share) {
        long[] v = m.computeIfAbsent(cat, k -> new long[3]);
        v[0] += amount;
        v[1] += count;
        v[2] += share;
    }

    private static YearMonth month(String text, ZoneId zone) {
        try {
            return text == null || text.isBlank() ? YearMonth.now(zone) : YearMonth.parse(text);
        } catch (DateTimeParseException e) {
            throw ApiException.bad("MONTH_INVALID", "Use a month like 2026-10.");
        }
    }
}

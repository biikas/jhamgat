package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.expense.ExpenseShare;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.payment.Ledger;
import np.groupexpenses.payment.MoneyService;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.user.UserLookup;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;

import java.time.*;
import java.time.format.DateTimeParseException;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/**
 * The My Money home: recorded funds, what you owe and will get back (shared, refunds and private loans
 * kept apart, never netted), own spending this month, and what needs attention. Also the monthly report,
 * the private data export and "delete my My Money records".
 */
@Service
@RequiredArgsConstructor
public class OverviewService {
    private final MoneyAccess access;
    private final RequestGuard guard;
    private final AccountService accountService;
    private final DebtService debtService;
    private final TaskSync taskSync;
    private final SharedSources sources;
    private final TransactionViews views;
    private final MoneyService sharedMoney;
    private final MembershipRepository memberships;
    private final GroupAccess groups;
    private final UserLookup users;
    private final TxnRepository txns;
    private final EntryRepository entries;
    private final AccountRepository accounts;
    private final ReconciliationRepository reconciliations;
    private final SourceLinkRepository links;
    private final TaskRepository tasks;
    private final DebtRepository debts;
    private final DebtEventRepository debtEvents;
    private final AuditRepository audits;
    private final RequestRepository requests;
    private final ProfileRepository profiles;
    private final BudgetRepository budgetRepo;
    @org.springframework.context.annotation.Lazy @org.springframework.beans.factory.annotation.Autowired
    private PeriodService period;

    // ------------------------------------------------------------------ overview

    public Map<String, Object> overview(Long owner) { return overview(owner, null, null); }

    public Map<String, Object> overview(Long owner, java.time.LocalDate from, java.time.LocalDate to) {
        Profile p = access.requireEnabled(owner);
        taskSync.sync(owner);
        Instant asOf = Instant.now();
        List<Map<String, Object>> accs = accountService.list(owner);
        long total = 0, spendable = 0;
        Instant oldestCheck = null;
        int needsCheck = 0, active = 0;
        for (Map<String, Object> a : accs) {
            long b = (Long) a.get("balance");
            total = Math.addExact(total, b);
            boolean archived = (Boolean) a.get("archived");
            if (!archived && (Boolean) a.get("spendable")) spendable = Math.addExact(spendable, b);
            if (archived) continue;
            active++;
            if ((Boolean) a.get("needsCheck")) needsCheck++;
            Instant c = (Instant) a.get("lastCheckedAt");
            if (c != null && (oldestCheck == null || c.isBefore(oldestCheck))) oldestCheck = c;
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("asOf", asOf);
        m.put("profile", AccountService.profileView(p));
        m.put("writesEnabled", access.writesEnabled());
        Map<String, Object> funds = new LinkedHashMap<>();
        funds.put("hasAccounts", !accs.isEmpty());
        funds.put("total", accs.isEmpty() ? null : total); // never a made-up zero
        funds.put("spendable", accs.isEmpty() ? null : spendable);
        funds.put("accountCount", active);
        funds.put("oldestCheckAt", oldestCheck);
        funds.put("accountsNeedingCheck", needsCheck);
        funds.put("accounts", accs);
        m.put("funds", funds);

        Obligations ob = obligations(owner);
        m.put("youOwe", ob.oweTotals());
        m.put("youGetBack", ob.getBackTotals());

        YearMonth month = YearMonth.now(MoneyAccess.safeZone(p.getTimezone()));
        if (from != null && to != null) {
            // The app's current Nepali month: same figures, BS boundaries.
            Map<String, Object> pm = period.month(owner, null, from, to);
            Map<String, Object> st = period.stats(owner, null, "EXPENSE", from, to, null);
            long shares = ((List<?>) st.get("categories")).stream().mapToLong(x -> ((Number) ((Map<?, ?>) x).get("groupShare")).longValue()).sum();
            long own = ((Number) pm.get("expense")).longValue();
            m.put("month", Map.of("month", from + "/" + to, "ownSpending", own, "personalSpending", own - shares, "groupShares", shares,
                    "income", pm.get("income")));
        } else {
            Map<String, Object> report = spending(owner, month.toString());
            m.put("month", Map.of("month", month.toString(), "ownSpending", report.get("ownSpending"),
                    "personalSpending", report.get("personalSpending"), "groupShares", report.get("groupShareTotal"), "income", report.get("income")));
        }

        Map<String, Object> b = from != null && to != null ? period.budgets(owner, null, from, to) : period.budgets(owner, month.toString());
        m.put("budget", ((Map<?, ?>) b.get("total")).get("budget") == null ? null : Map.of("total", b.get("total"), "monthProgress", b.get("monthProgress")));

        List<Txn> recent = txns.page(owner, Instant.parse("9999-12-31T00:00:00Z"), Long.MAX_VALUE, PageRequest.of(0, 5));
        Map<Long, Account> byId = accountService.byId(owner);
        Map<Long, List<Entry>> legs = views.entriesFor(owner, recent);
        m.put("recent", recent.stream().map(t -> views.row(t, byId, null, legs)).toList());

        List<Map<String, Object>> attention = new ArrayList<>(taskSync.open(owner));
        for (Map<String, Object> a : accs) {
            if ((Boolean) a.get("archived")) continue;
            if ((Boolean) a.get("negative") && a.get("lastCheckedAt") == null) {
                // Never given a real balance (e.g. the automatic "Cash in hand" that starts at 0): spending only makes it
                // look negative. Ask once for the real amount instead of raising an alarm.
                attention.add(Map.of("type", "CHECK_ACCOUNT", "accountId", a.get("id"),
                        "title", "How much is in " + a.get("name") + "?",
                        "body", "Enter it once so the balance is real. Your spending is tracked either way."));
            } else if ((Boolean) a.get("negative")) {
                attention.add(Map.of("type", "NEGATIVE_BALANCE", "accountId", a.get("id"),
                        "title", a.get("name") + " is below zero",
                        "body", "Recorded balance is negative. Check for a missing income or a payment recorded twice."));
            } else if ((Boolean) a.get("needsCheck")) {
                attention.add(Map.of("type", "CHECK_ACCOUNT", "accountId", a.get("id"),
                        "title", "Check " + a.get("name"),
                        "body", (Boolean) a.get("lastCheckStale") ? "An older record changed since your last check."
                                : a.get("lastCheckedAt") == null ? "Compare it with your bank or wallet once to make sure it's right."
                                : "It's been over a week since you compared it with your bank or wallet."));
            }
        }
        m.put("attention", attention);
        return m;
    }

    // ------------------------------------------------------------------ owe / get back

    record Obligations(Map<String, Object> oweTotals, Map<String, Object> getBackTotals,
                       Map<String, Object> owe, Map<String, Object> getBack) {}

    public Map<String, Object> obligationsView(Long owner) {
        access.requireEnabled(owner);
        Obligations o = obligations(owner);
        return Map.of("youOwe", o.owe(), "youGetBack", o.getBack(), "oweTotals", o.oweTotals(), "getBackTotals", o.getBackTotals());
    }

    /** Shared obligations straight from the shared ledger, refunds before reservation, and private loans. */
    Obligations obligations(Long owner) {
        List<Long> allGroups = memberships.findByUserId(owner).stream()
                .filter(x -> x.getStatus() != Membership.Status.DENIED && x.getStatus() != Membership.Status.PENDING)
                .map(Membership::getGroupId).toList();
        MoneyService.Snapshot snap = sharedMoney.load(allGroups);
        Map<String, Object> shared = sharedMoney.totals(owner, snap);
        List<Map<String, Object>> oweShared = new ArrayList<>(), oweRefunds = new ArrayList<>();
        List<Map<String, Object>> backShared = new ArrayList<>(), backRefunds = new ArrayList<>();
        long refundsFromMe = 0, refundsFromMePending = 0, refundsToMe = 0, refundsToMePending = 0;
        for (Expense e : snap.expenses()) {
            if (!e.isLive() && e.getStatus() != Expense.Status.VOIDED) continue;
            List<ExpenseShare> sh = snap.sharesOf(e);
            List<PaymentClaim> cl = snap.claimsOf(e);
            String group = groups.group(e.getGroupId()).getName();
            if (owner.equals(e.getPayerId())) {
                for (Long u : Ledger.participantsAndClaimants(sh, cl)) {
                    if (u.equals(owner)) continue;
                    Ledger.Position pos = Ledger.position(e, sh, cl, u);
                    String who = users.get(u).firstName();
                    if (pos.outstanding() > 0) backShared.add(row(e, group, who, pos.outstanding(), Math.min(pos.pending(), pos.outstanding())));
                    if (pos.overpaid() > 0) {
                        long pend = Math.min(pos.refundPending(), pos.overpaid());
                        refundsFromMe += pos.overpaid();
                        refundsFromMePending += pend;
                        oweRefunds.add(row(e, group, who, pos.overpaid(), pend));
                    }
                }
            } else {
                Ledger.Position pos = Ledger.position(e, sh, cl, owner);
                String who = users.get(e.getPayerId()).firstName();
                if (pos.outstanding() > 0) oweShared.add(row(e, group, who, pos.outstanding(), Math.min(pos.pending(), pos.outstanding())));
                if (pos.overpaid() > 0) {
                    long pend = Math.min(pos.refundPending(), pos.overpaid());
                    refundsToMe += pos.overpaid();
                    refundsToMePending += pend;
                    backRefunds.add(row(e, group, who, pos.overpaid(), pend));
                }
            }
        }
        List<Map<String, Object>> loans = debtService.list(owner);
        List<Map<String, Object>> borrowed = loans.stream().filter(d -> Debt.BORROWED.equals(d.get("direction")) && (Long) d.get("outstanding") > 0).toList();
        List<Map<String, Object>> lent = loans.stream().filter(d -> Debt.LENT.equals(d.get("direction")) && (Long) d.get("outstanding") > 0).toList();
        long borrowedTotal = borrowed.stream().mapToLong(d -> (Long) d.get("outstanding")).sum();
        long lentTotal = lent.stream().mapToLong(d -> (Long) d.get("outstanding")).sum();

        long owe = ((Number) shared.get("owe")).longValue(), owePending = ((Number) shared.get("owePending")).longValue();
        long owed = ((Number) shared.get("owed")).longValue(), owedPending = ((Number) shared.get("owedPending")).longValue();
        Map<String, Object> oweTotals = new LinkedHashMap<>();
        oweTotals.put("total", owe + refundsFromMe + borrowedTotal);
        oweTotals.put("shared", owe);
        oweTotals.put("sharedPending", owePending);
        oweTotals.put("refunds", refundsFromMe);
        oweTotals.put("refundsPending", refundsFromMePending);
        oweTotals.put("loans", borrowedTotal);
        oweTotals.put("pending", owePending + refundsFromMePending);
        Map<String, Object> backTotals = new LinkedHashMap<>();
        backTotals.put("total", owed + refundsToMe + lentTotal);
        backTotals.put("shared", owed);
        backTotals.put("sharedPending", owedPending);
        backTotals.put("refunds", refundsToMe);
        backTotals.put("refundsPending", refundsToMePending);
        backTotals.put("loans", lentTotal);
        backTotals.put("pending", owedPending + refundsToMePending);
        return new Obligations(oweTotals, backTotals,
                Map.of("shared", oweShared, "refunds", oweRefunds, "loans", borrowed),
                Map.of("shared", backShared, "refunds", backRefunds, "loans", lent));
    }

    private static Map<String, Object> row(Expense e, String group, String person, long amount, long pending) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("expenseId", e.getId());
        m.put("title", e.getTitle());
        m.put("group", group);
        m.put("person", person);
        m.put("amount", amount);
        m.put("pending", pending);
        m.put("expenseDate", e.getExpenseDate());
        return m;
    }

    // ------------------------------------------------------------------ monthly report

    /**
     * Own spending for a month = personal expenses − their refunds + approved group shares. Paying a whole
     * bill for friends, repayments, transfers and loans are cash flow only and listed separately.
     */
    public Map<String, Object> spending(Long owner, String monthText) {
        Profile p = access.requireEnabled(owner);
        ZoneId zone = MoneyAccess.safeZone(p.getTimezone());
        YearMonth month;
        try {
            month = monthText == null || monthText.isBlank() ? YearMonth.now(zone) : YearMonth.parse(monthText);
        } catch (DateTimeParseException e) {
            throw ApiException.bad("MONTH_INVALID", "Use a month like 2026-10.");
        }
        LocalDate start = month.atDay(1).isBefore(p.getReportingStartDate()) ? p.getReportingStartDate() : month.atDay(1);
        LocalDate end = month.plusMonths(1).atDay(1);
        Map<String, Long> categories = new LinkedHashMap<>();
        SPENDING_CATEGORIES.forEach(c -> categories.put(c, 0L));
        long personal = 0, income = 0, cashIn = 0, cashOut = 0;
        List<Map<String, Object>> categoryRows = new ArrayList<>();
        if (start.isBefore(end)) {
            List<Txn> inMonth = txns.inRange(owner, start.atStartOfDay(zone).toInstant(), end.atStartOfDay(zone).toInstant());
            Map<Long, List<Entry>> legs = views.entriesFor(owner, inMonth);
            for (Txn t : inMonth) {
                if (!t.isActive()) continue; // reversed records and their reversals don't count
                switch (t.getReportingClass()) {
                    case SPENDING -> {
                        categories.merge(cat(t), t.getAmountMinor(), Long::sum);
                        personal += t.getAmountMinor();
                    }
                    case SPENDING_REFUND -> {
                        categories.merge(cat(t), -t.getAmountMinor(), Long::sum);
                        personal -= t.getAmountMinor();
                    }
                    case INCOME_CLASS -> income += t.getAmountMinor();
                    default -> { }
                }
                if (TRANSFER.equals(t.getKind()) || OPENING.equals(t.getKind()) || BALANCE_ADJUSTMENT.equals(t.getKind())) continue;
                long eff = views.effectOn(t, null, legs);
                if (eff > 0) cashIn += eff;
                else cashOut -= eff;
            }
        }
        categories.forEach((k, v) -> { if (v != 0) categoryRows.add(Map.of("categoryId", k, "amount", v)); });
        categoryRows.sort(Comparator.comparing((Map<String, Object> r) -> (Long) r.get("amount")).reversed());
        List<Map<String, Object>> shareRows = new ArrayList<>();
        long shareTotal = 0;
        if (start.isBefore(end)) {
            for (SharedSources.ShareRow r : sources.shares(owner, start, end)) {
                shareTotal += r.share();
                Map<String, Object> x = new LinkedHashMap<>();
                x.put("expenseId", r.expense().getId());
                x.put("title", r.expense().getTitle());
                x.put("group", r.groupName());
                x.put("date", r.expense().getExpenseDate());
                x.put("share", r.share());
                x.put("billTotal", r.expense().getTotalMinor());
                x.put("youPaid", owner.equals(r.expense().getPayerId()));
                x.put("updatedAfterAdjustment", r.updated());
                shareRows.add(x);
            }
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("month", month.toString());
        m.put("from", start);
        m.put("reportingStartDate", p.getReportingStartDate());
        m.put("ownSpending", personal + shareTotal);
        m.put("personalSpending", personal);
        m.put("groupShareTotal", shareTotal);
        m.put("categories", categoryRows);
        m.put("groupShares", shareRows);
        m.put("income", income);
        m.put("cashIn", cashIn);
        m.put("cashOut", cashOut);
        return m;
    }

    private static String cat(Txn t) {
        return t.getCategoryId() == null || !SPENDING_CATEGORIES.contains(t.getCategoryId()) ? "OTHER" : t.getCategoryId();
    }

    // ------------------------------------------------------------------ export and delete

    /** Everything My Money holds about this person: accounts, signed entries, links, checks, loans and history. */
    public Map<String, Object> export(Long owner) {
        Optional<Profile> p = access.profile(owner);
        if (p.isEmpty()) return Map.of("enabled", false);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("enabled", true);
        m.put("profile", AccountService.profileView(p.get()));
        m.put("accounts", accounts.findByOwnerIdOrderByIdAsc(owner).stream().map(a -> Map.of("id", a.getId(), "name", a.getName(),
                "type", a.getType(), "institution", String.valueOf(a.getInstitution()), "openingAt", a.getOpeningAt(),
                "spendable", a.isSpendable(), "archived", a.getArchivedAt() != null)).toList());
        m.put("transactions", txns.findByOwnerIdOrderByIdAsc(owner).stream().map(t -> {
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("id", t.getId());
            x.put("kind", t.getKind());
            x.put("reportingClass", t.getReportingClass());
            x.put("amount", t.getAmountMinor());
            x.put("accountId", t.getAccountId());
            x.put("toAccountId", t.getToAccountId());
            x.put("occurredAt", t.getOccurredAt());
            x.put("category", t.getCategoryId());
            x.put("payee", t.getPayeeLabel());
            x.put("note", t.getNote());
            x.put("reversesId", t.getReversesId());
            x.put("replacesId", t.getReplacesId());
            x.put("refundOfId", t.getRefundOfId());
            return x;
        }).toList());
        m.put("entries", entries.findByOwnerIdOrderByIdAsc(owner).stream().map(e -> Map.of("transactionId", e.getTransactionId(),
                "accountId", e.getAccountId(), "amount", e.getAmountMinor(), "occurredAt", e.getOccurredAt())).toList());
        m.put("groupLinks", links.findByOwnerId(owner).stream().map(l -> Map.of("sourceType", l.getSourceType(), "sourceId", l.getSourceId(),
                "role", l.getRole(), "resolution", l.getResolution(), "transactionId", String.valueOf(l.getTransactionId()))).toList());
        m.put("balanceChecks", reconciliations.findByOwnerIdOrderByIdAsc(owner).stream().map(accountService::checkView).toList());
        m.put("budgets", budgetRepo.findByOwnerIdOrderByIdAsc(owner).stream().map(x -> Map.of("categoryId", x.getCategoryId(), "amount", x.getAmountMinor())).toList());
        m.put("loans", debts.findByOwnerIdOrderByIdDesc(owner).stream().map(d -> debtService.detail(owner, d.getId())).toList());
        return m;
    }

    /** Removes every My Money record for this person. Shared bills and payments are not touched. */
    public void wipe(Long owner) {
        guard.inTransaction(() -> {
            entries.deleteOwned(owner);
            txns.deleteOwned(owner);
            reconciliations.deleteOwned(owner);
            links.deleteOwned(owner);
            tasks.deleteOwned(owner);
            debtEvents.deleteOwned(owner);
            debts.deleteOwned(owner);
            audits.deleteOwned(owner);
            budgetRepo.deleteOwned(owner);
            requests.deleteOwned(owner);
            accounts.deleteOwned(owner);
            profiles.findById(owner).ifPresent(profiles::delete);
            return null;
        });
    }
}

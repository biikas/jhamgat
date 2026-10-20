package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;

import java.time.*;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/** Turning My Money on, accounts with their opening balance, archiving, and balance checks. */
@Service
@RequiredArgsConstructor
public class AccountService {
    /** A balance check older than this is shown as "check again". A pilot default, not a rule. */
    static final Duration CHECK_FRESHNESS = Duration.ofDays(7);
    private static final int PAGE = 30;

    private final MoneyAccess access;
    private final RequestGuard guard;
    private final Journal journal;
    private final ProfileRepository profiles;
    private final AccountRepository accounts;
    private final TxnRepository txns;
    private final EntryRepository entries;
    private final ReconciliationRepository reconciliations;
    private final TransactionViews views;
    private final TaskRepository tasks;

    public record EnableInput(LocalDate reportingStartDate, String timezone) {}

    public record SettingsInput(Boolean hideAmounts, Long defaultAccountId, String timezone, Long lockVersion) {}

    public record AccountInput(String clientRequestId, String name, String type, String institution, Long openingBalanceMinor,
                               Instant openingAt, Boolean spendable, String currency) {}

    public record AccountPatch(Long lockVersion, String name, String institution, Boolean spendable, Boolean archived) {}

    public record PreviewInput(Instant cutoffAt, Long observedMinor) {}

    public record ReconcileInput(String clientRequestId, Instant cutoffAt, Long observedMinor, Long journalVersion, String reason) {}

    // ------------------------------------------------------------------ profile

    public Map<String, Object> status(Long owner) {
        Map<String, Object> m = new LinkedHashMap<>();
        Optional<Profile> p = access.profile(owner);
        m.put("enabled", p.isPresent());
        m.put("writesEnabled", access.writesEnabled());
        p.ifPresent(prof -> {
            m.put("profile", profileView(prof));
            // Cheap summary for the Dashboard card and account pickers (no task re-derivation here).
            Map<Long, Long> balances = journal.balances(owner);
            List<Account> all = accounts.findByOwnerIdOrderByIdAsc(owner);
            m.put("total", all.isEmpty() ? null : all.stream().mapToLong(a -> balances.getOrDefault(a.getId(), 0L)).sum());
            m.put("accounts", all.stream().filter(a -> a.getArchivedAt() == null).map(a -> {
                Map<String, Object> x = new LinkedHashMap<>();
                x.put("id", a.getId());
                x.put("name", a.getName());
                x.put("type", a.getType());
                x.put("institution", a.getInstitution());
                x.put("balance", balances.getOrDefault(a.getId(), 0L));
                return x;
            }).toList());
            m.put("openTasks", tasks.findByOwnerIdAndStatusOrderByIdAsc(owner, Task.OPEN).size());
        });
        return m;
    }

    /** Idempotent: enabling twice keeps the first start date. Creates no accounts. */
    public Map<String, Object> enable(Long owner, EnableInput in) {
        access.requireWritable();
        guard.inTransaction(() -> {
            if (profiles.existsById(owner)) return null;
            Profile p = new Profile();
            p.setOwnerId(owner);
            p.setEnabledAt(Instant.now());
            ZoneId zone = MoneyAccess.safeZone(in == null ? null : in.timezone());
            p.setTimezone(zone.getId());
            LocalDate today = LocalDate.now(zone);
            LocalDate start = in == null || in.reportingStartDate() == null ? today : in.reportingStartDate();
            if (start.isAfter(today)) throw ApiException.bad("DATE_IN_FUTURE", "The start date can't be in the future.");
            if (start.isBefore(today.minusYears(1))) throw ApiException.bad("DATE_INVALID", "Pick a start date within the last year.");
            p.setReportingStartDate(start);
            return profiles.saveAndFlush(p);
        });
        return status(owner);
    }

    public Map<String, Object> settings(Long owner, SettingsInput in) {
        access.requireWritable();
        guard.inTransaction(() -> {
            Profile p = access.requireEnabled(owner);
            if (in.lockVersion() != null && !in.lockVersion().equals(p.getLockVersion())) throw MoneyAccess.stale("Your settings");
            if (in.hideAmounts() != null) p.setHideAmounts(in.hideAmounts());
            if (in.timezone() != null) p.setTimezone(MoneyAccess.safeZone(in.timezone()).getId());
            if (in.defaultAccountId() != null) {
                Account a = access.account(owner, in.defaultAccountId());
                if (a.getArchivedAt() != null) throw ApiException.conflict("ACCOUNT_ARCHIVED", "Pick an account that isn't archived.");
                p.setDefaultAccountId(a.getId());
            }
            return profiles.save(p);
        });
        return status(owner);
    }

    static Map<String, Object> profileView(Profile p) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("enabledAt", p.getEnabledAt());
        m.put("reportingStartDate", p.getReportingStartDate());
        m.put("timezone", p.getTimezone());
        m.put("defaultAccountId", p.getDefaultAccountId());
        m.put("hideAmounts", p.isHideAmounts());
        m.put("lockVersion", p.getLockVersion());
        return m;
    }

    // ------------------------------------------------------------------ accounts

    /** Creates the account and its opening entry in one transaction. Zero and negative openings are allowed. */
    public Map<String, Object> create(Long owner, AccountInput in) {
        access.requireWritable();
        var o = guard.run(owner, "ACCOUNT_CREATE", in.clientRequestId(), in, () -> {
            Profile p = access.requireEnabled(owner);
            String name = MoneyAccess.text(in.name(), 60);
            if (name == null) throw ApiException.bad("NAME_REQUIRED", "Give the account a name, like \"Nabil Bank\" or \"Cash in wallet\".");
            String type = in.type() == null ? "" : in.type().toUpperCase();
            if (!ACCOUNT_TYPES.contains(type)) throw ApiException.bad("TYPE_INVALID", "Choose cash, bank or wallet.");
            MoneyAccess.currency(in.currency());
            if (accounts.findByOwnerIdOrderByIdAsc(owner).size() >= 30) {
                throw ApiException.conflict("TOO_MANY_ACCOUNTS", "You can track up to 30 accounts. Archive ones you no longer use.");
            }
            long opening = in.openingBalanceMinor() == null ? 0 : MoneyAccess.signedAmount(in.openingBalanceMinor());
            Instant openingAt = MoneyAccess.when(in.openingAt());
            Account a = new Account();
            a.setOwnerId(owner);
            a.setName(name);
            a.setType(type);
            a.setInstitution(MoneyAccess.text(in.institution(), 40));
            a.setOpeningAt(openingAt);
            a.setSpendable(in.spendable() == null || in.spendable());
            a = accounts.saveAndFlush(a);
            Txn t = new Txn();
            t.setOwnerId(owner);
            t.setKind(OPENING);
            t.setAmountMinor(Math.abs(opening));
            t.setAccountId(a.getId());
            t.setOccurredAt(openingAt);
            t.setNote("Opening balance");
            t = journal.post(t, List.of(new Journal.Leg(a.getId(), opening)));
            journal.audit(owner, t.getId(), "CREATED", "Opening balance " + Money.format(opening) + " as of " + openingAt);
            if (p.getDefaultAccountId() == null) {
                p.setDefaultAccountId(a.getId());
                profiles.save(p);
            }
            return a.getId();
        });
        Map<String, Object> v = detail(owner, o.ref(), null, null);
        v.put("replayed", o.replayed());
        return v;
    }

    public List<Map<String, Object>> list(Long owner) {
        access.requireEnabled(owner);
        Map<Long, Long> balances = journal.balances(owner);
        Map<Long, Reconciliation> lastChecks = lastChecks(owner);
        return accounts.findByOwnerIdOrderByIdAsc(owner).stream()
                .sorted(Comparator.comparing((Account a) -> a.getArchivedAt() != null).thenComparing(Account::getId))
                .map(a -> summary(a, balances.getOrDefault(a.getId(), 0L), lastChecks.get(a.getId())))
                .toList();
    }

    Map<Long, Reconciliation> lastChecks(Long owner) {
        Map<Long, Reconciliation> m = new HashMap<>();
        for (Reconciliation r : reconciliations.findByOwnerIdOrderByIdAsc(owner)) m.put(r.getAccountId(), r);
        return m;
    }

    Map<String, Object> summary(Account a, long balance, Reconciliation lastCheck) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", a.getId());
        m.put("name", a.getName());
        m.put("type", a.getType());
        m.put("institution", a.getInstitution());
        m.put("currency", a.getCurrency());
        m.put("balance", balance);
        m.put("negative", balance < 0);
        m.put("spendable", a.isSpendable());
        m.put("archived", a.getArchivedAt() != null);
        m.put("openingAt", a.getOpeningAt());
        m.put("journalVersion", a.getJournalVersion());
        m.put("lockVersion", a.getLockVersion());
        Instant checked = lastCheck == null ? null : lastCheck.getCheckedAt();
        m.put("lastCheckedAt", checked);
        m.put("lastCheckStale", lastCheck != null && lastCheck.getStaleAt() != null);
        m.put("needsCheck", a.getArchivedAt() == null && (checked == null ? a.getOpeningAt().isBefore(Instant.now().minus(CHECK_FRESHNESS))
                : checked.isBefore(Instant.now().minus(CHECK_FRESHNESS)) || lastCheck.getStaleAt() != null));
        return m;
    }

    /** Account with its newest-first history and the balance after each row. */
    public Map<String, Object> detail(Long owner, Long id, Instant before, Long beforeId) {
        access.requireEnabled(owner);
        Account a = access.account(owner, id);
        long balance = journal.balance(owner, a.getId());
        List<Reconciliation> checks = reconciliations.findByOwnerIdAndAccountIdOrderByCheckedAtDesc(owner, a.getId());
        Map<String, Object> m = summary(a, balance, checks.isEmpty() ? null : checks.get(0));
        List<Txn> rows = txns.pageForAccount(owner, a.getId(), before == null ? Instant.parse("9999-12-31T00:00:00Z") : before,
                beforeId == null ? Long.MAX_VALUE : beforeId, PageRequest.of(0, PAGE));
        List<Map<String, Object>> history = new ArrayList<>();
        Long running = rows.isEmpty() ? null : entries.balanceThrough(owner, a.getId(), rows.get(0).getOccurredAt(), rows.get(0).getId());
        Map<Long, Account> byId = byId(owner);
        Map<Long, List<Entry>> legs = views.entriesFor(owner, rows);
        for (Txn t : rows) {
            Map<String, Object> row = views.row(t, byId, a.getId(), legs);
            // Reversed originals and their reversal net to zero, so the running balance skips both.
            if (t.isActive()) row.put("balanceAfter", running);
            history.add(row);
            if (running != null && t.isActive()) running -= views.effectOn(t, a.getId(), legs);
        }
        m.put("transactions", history);
        m.put("nextCursor", rows.size() < PAGE ? null : Map.of("before", rows.get(rows.size() - 1).getOccurredAt(), "beforeId", rows.get(rows.size() - 1).getId()));
        m.put("checks", checks.stream().limit(10).map(this::checkView).toList());
        return m;
    }

    public Map<String, Object> patch(Long owner, Long id, AccountPatch in) {
        access.requireWritable();
        guard.inTransaction(() -> {
            access.requireEnabled(owner);
            Account a = journal.lock(owner, List.of(id)).get(id);
            if (in.lockVersion() == null || in.lockVersion() != a.getLockVersion()) throw MoneyAccess.stale("This account");
            if (in.name() != null) {
                String n = MoneyAccess.text(in.name(), 60);
                if (n == null) throw ApiException.bad("NAME_REQUIRED", "The account needs a name.");
                a.setName(n);
            }
            if (in.institution() != null) a.setInstitution(MoneyAccess.text(in.institution(), 40));
            if (in.spendable() != null) a.setSpendable(in.spendable());
            if (in.archived() != null) {
                if (in.archived() && a.getArchivedAt() == null) {
                    a.setArchivedAt(Instant.now());
                    a.setSpendable(false); // previewed in the app: archived money stays in total funds, not in spendable
                    profiles.findById(owner).filter(p -> a.getId().equals(p.getDefaultAccountId())).ifPresent(p -> {
                        p.setDefaultAccountId(null);
                        profiles.save(p);
                    });
                } else if (!in.archived()) {
                    a.setArchivedAt(null);
                }
            }
            return accounts.save(a);
        });
        return detail(owner, id, null, null);
    }

    // ------------------------------------------------------------------ balance checks

    /** Recorded balance at the cutoff, the difference, and possible causes. Changes nothing. */
    public Map<String, Object> preview(Long owner, Long id, PreviewInput in) {
        access.requireEnabled(owner);
        Account a = access.account(owner, id);
        Instant cutoff = cutoff(a, in.cutoffAt());
        long observed = MoneyAccess.signedAmount(in.observedMinor());
        long recorded = entries.balanceAt(owner, a.getId(), cutoff);
        long diff = Math.subtractExact(observed, recorded);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("accountId", a.getId());
        m.put("cutoffAt", cutoff);
        m.put("recorded", recorded);
        m.put("observed", observed);
        m.put("difference", diff);
        m.put("journalVersion", a.getJournalVersion());
        // Same-size movements are the usual suspects: a duplicate, or one recorded on the wrong account.
        List<Map<String, Object>> suspects = new ArrayList<>();
        if (diff != 0) {
            Map<Long, Account> byId = byId(owner);
            List<Txn> recent = txns.pageForAccount(owner, a.getId(), cutoff.plusMillis(1), Long.MAX_VALUE, PageRequest.of(0, 60));
            Map<Long, List<Entry>> legs = views.entriesFor(owner, recent);
            for (Txn t : recent) {
                if (t.isActive() && Math.abs(views.effectOn(t, a.getId(), legs)) == Math.abs(diff)) suspects.add(views.row(t, byId, a.getId(), legs));
                if (suspects.size() >= 5) break;
            }
        }
        m.put("possibleCauses", suspects);
        m.put("message", diff == 0 ? "Your records match." : diff > 0
                ? Money.format(diff) + " more is in the account than recorded. Is income or a repayment missing?"
                : Money.format(-diff) + " less is in the account than recorded. Is a payment or fee missing?");
        return m;
    }

    /** Confirms a preview. With a difference, appends a labelled balance adjustment; the check row keeps both numbers. */
    public Map<String, Object> reconcile(Long owner, Long id, ReconcileInput in) {
        access.requireWritable();
        var o = guard.run(owner, "RECONCILE", in.clientRequestId(), Map.of("accountId", id, "in", in), () -> {
            access.requireEnabled(owner);
            Account a = journal.lock(owner, List.of(id)).get(id);
            if (in.journalVersion() == null || in.journalVersion() != a.getJournalVersion()) {
                throw ApiException.conflict("STALE", "Something changed in this account since you started the check. Review the new figures.");
            }
            Instant cutoff = cutoff(a, in.cutoffAt());
            long observed = MoneyAccess.signedAmount(in.observedMinor());
            long recorded = entries.balanceAt(owner, a.getId(), cutoff);
            long diff = Math.subtractExact(observed, recorded);
            String reason = MoneyAccess.text(in.reason(), 500);
            Long adjustmentId = null;
            if (diff != 0) {
                if (reason == null) throw ApiException.bad("REASON_REQUIRED", "Say what the difference is, like \"bank fee\" or \"don't know\".");
                Txn t = new Txn();
                t.setOwnerId(owner);
                t.setKind(BALANCE_ADJUSTMENT);
                t.setAmountMinor(Math.abs(diff));
                t.setAccountId(a.getId());
                t.setOccurredAt(cutoff);
                t.setNote(reason);
                t = journal.post(t, List.of(new Journal.Leg(a.getId(), diff)), true);
                journal.audit(owner, t.getId(), "CREATED", "Balance check adjustment: recorded " + Money.format(recorded)
                        + ", actual " + Money.format(observed));
                adjustmentId = t.getId();
            }
            Reconciliation r = new Reconciliation();
            r.setOwnerId(owner);
            r.setAccountId(a.getId());
            r.setCutoffAt(cutoff);
            r.setRecordedMinor(recorded);
            r.setObservedMinor(observed);
            r.setDifferenceMinor(diff);
            r.setJournalVersion(a.getJournalVersion());
            r.setAdjustmentTransactionId(adjustmentId);
            r.setReason(reason);
            return reconciliations.save(r).getId();
        });
        Map<String, Object> v = detail(owner, id, null, null);
        v.put("replayed", o.replayed());
        v.put("checkId", o.ref());
        return v;
    }

    private Instant cutoff(Account a, Instant at) {
        Instant c = MoneyAccess.when(at);
        if (c.isBefore(a.getOpeningAt())) throw ApiException.conflict("BASELINE_BOUNDARY", "Pick a time after you started tracking " + a.getName() + ".");
        return c;
    }

    Map<String, Object> checkView(Reconciliation r) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", r.getId());
        m.put("cutoffAt", r.getCutoffAt());
        m.put("recorded", r.getRecordedMinor());
        m.put("observed", r.getObservedMinor());
        m.put("difference", r.getDifferenceMinor());
        m.put("reason", r.getReason());
        m.put("checkedAt", r.getCheckedAt());
        m.put("stale", r.getStaleAt() != null);
        m.put("adjustmentTransactionId", r.getAdjustmentTransactionId());
        return m;
    }

    Map<Long, Account> byId(Long owner) {
        Map<Long, Account> m = new HashMap<>();
        accounts.findByOwnerIdOrderByIdAsc(owner).forEach(a -> m.put(a.getId(), a));
        return m;
    }
}

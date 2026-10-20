package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/**
 * Connects one side of a shared bill or payment to the owner's own cash, exactly once: record a new
 * movement, match one already entered, say it's already in an opening balance, or say the account isn't
 * tracked. Nothing is ever guessed; the other person's side is never visible or changeable.
 *
 * <p>Deliberately free of {@code @Transactional}: it runs inside the caller's transaction (a request
 * guard, or a shared payment command that chose an account), so a refusal here never rolls back the
 * shared action that called it.
 */
@Service
@RequiredArgsConstructor
public class SourceLinker {
    private final MoneyAccess access;
    private final RequestGuard guard;
    private final Journal journal;
    private final SharedSources sources;
    private final SourceLinkRepository links;
    private final TxnRepository txns;
    private final EntryRepository entries;
    private final AccountRepository accounts;

    public record LinkInput(String clientRequestId, String sourceType, Long sourceId, String role, String resolution,
                            Long accountId, Long transactionId, Long transactionVersion, Instant occurredAt, String note) {}

    public record UnlinkInput(String clientRequestId, String reason) {}

    // ------------------------------------------------------------------ API

    public Map<String, Object> link(Long owner, LinkInput in) {
        access.requireWritable();
        var o = guard.run(owner, "SOURCE_LINK", in.clientRequestId(), in, () -> {
            access.requireEnabled(owner);
            SharedSources.Source s = sources.require(owner, in.sourceType(), sources.logicalId(in.sourceType(), in.sourceId()), in.role());
            return doLink(owner, s, in.resolution(), in.accountId(), in.transactionId(), in.transactionVersion(), in.occurredAt(), in.note());
        });
        Map<String, Object> v = context(owner, in.sourceType(), in.sourceId(), in.role());
        v.put("replayed", o.replayed());
        return v;
    }

    public Map<String, Object> unlink(Long owner, Long linkId, UnlinkInput in) {
        access.requireWritable();
        var o = guard.run(owner, "SOURCE_UNLINK", in.clientRequestId(), Map.of("linkId", linkId, "in", in), () -> {
            access.requireEnabled(owner);
            SourceLink l = links.findByIdAndOwnerId(linkId, owner).orElseThrow(() -> ApiException.notFound("Link"));
            String reason = MoneyAccess.text(in.reason(), 300);
            if (l.getTransactionId() != null) {
                Txn t = access.txn(owner, l.getTransactionId());
                if (RECORDED_NEW.equals(l.getResolution())) {
                    links.delete(l);
                    links.flush();
                    journal.reverse(t, "Removed from the group record" + (reason == null ? "" : ": " + reason));
                } else {
                    // Matched: the transaction goes back to counting as it did before.
                    if (t.getOriginalReportingClass() != null) {
                        t.setReportingClass(t.getOriginalReportingClass());
                        t.setOriginalReportingClass(null);
                        txns.save(t);
                    }
                    links.delete(l);
                    journal.audit(owner, t.getId(), "UNLINKED", "No longer matched to the group record; counts as it did before");
                }
            } else {
                links.delete(l);
            }
            return l.getId();
        });
        return Map.of("unlinked", true, "replayed", o.replayed());
    }

    /** Everything the "place this money" screen needs: the shared record, any link, matches and accounts. */
    public Map<String, Object> context(Long owner, String type, Long id, String role) {
        Profile p = access.requireEnabled(owner);
        Long logical = sources.logicalId(type, id);
        SharedSources.Source s = sources.require(owner, type, logical, role);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("source", s.toMap());
        SourceLink l = links.findByOwnerIdAndSourceTypeAndSourceIdAndRole(owner, type, logical, role).orElse(null);
        if (l != null) {
            Map<String, Object> lv = new LinkedHashMap<>();
            lv.put("id", l.getId());
            lv.put("resolution", l.getResolution());
            lv.put("transactionId", l.getTransactionId());
            lv.put("accountId", l.getAccountId());
            lv.put("accountName", l.getAccountId() == null ? null : accounts.findById(l.getAccountId()).map(Account::getName).orElse(null));
            Long cash = l.getTransactionId() == null ? null : txns.findById(l.getTransactionId()).map(Txn::getAmountMinor).orElse(null);
            String c = sources.contradiction(s, l, cash);
            lv.put("review", c != null && !c.equals(l.getAckSignature()) ? c : null);
            m.put("link", lv);
        }
        m.put("needsCash", s.needsCash());
        m.put("before", s.occurredAt().isBefore(access.startOf(p)));
        List<Map<String, Object>> matches = new ArrayList<>();
        if (l == null && s.needsCash()) {
            List<String> kinds = s.sign() < 0 ? List.of(EXPENSE) : List.of(INCOME);
            Map<Long, Account> byId = new HashMap<>();
            accounts.findByOwnerIdOrderByIdAsc(owner).forEach(a -> byId.put(a.getId(), a));
            for (Txn t : txns.matchCandidates(owner, kinds, s.amount())) {
                if (!compatibleClass(t)) continue;
                matches.add(Map.of("id", t.getId(), "amount", t.getAmountMinor(), "occurredAt", t.getOccurredAt(),
                        "accountName", String.valueOf(TransactionViews.name(byId, t.getAccountId())),
                        "payee", t.getPayeeLabel() == null ? "" : t.getPayeeLabel(), "lockVersion", t.getLockVersion(),
                        "label", TransactionViews.label(t, null)));
                if (matches.size() >= 5) break;
            }
        }
        m.put("matches", matches);
        m.put("defaultAccountId", p.getDefaultAccountId());
        return m;
    }

    // ------------------------------------------------------------------ shared-flow hook

    /**
     * Called by a shared bill or payment command, in its transaction, when the person chose an account.
     * Never throws: if the movement can't be recorded, the shared action still succeeds and the movement
     * waits in My Money as a task. Returns null when no account was chosen.
     */
    public Map<String, Object> recordFromShared(Long owner, String type, Long id, String role, Long accountId) {
        if (accountId == null) return null;
        Map<String, Object> m = new LinkedHashMap<>();
        if (access.profile(owner).isEmpty()) {
            m.put("status", "NOT_ENABLED");
            return m;
        }
        if (!access.writesEnabled()) {
            m.put("status", "NOT_RECORDED");
            m.put("message", "My Money is paused, so this wasn't recorded there. It's waiting for you.");
            return m;
        }
        try {
            SharedSources.Source s = sources.require(owner, type, sources.logicalId(type, id), role);
            if (links.findByOwnerIdAndSourceTypeAndSourceIdAndRole(owner, s.type(), s.id(), s.role()).isPresent()) {
                m.put("status", "ALREADY_RECORDED");
                return m;
            }
            Account a = access.account(owner, accountId);
            if (!s.occurredAt().isAfter(a.getOpeningAt())) {
                // The person chose this account, and by their own opening balance ("everything up to this time
                // is included") this money is already in it. Recording it again would count it twice.
                doLink(owner, s, INCLUDED_IN_OPENING, a.getId(), null, null, null, null);
                m.put("status", "INCLUDED_IN_OPENING");
                m.put("message", "My Money: this was before you started tracking " + a.getName() + ", so it's already in its opening balance.");
                return m;
            }
            SourceLink l = links.findById(doLink(owner, s, RECORDED_NEW, a.getId(), null, null, null, null)).orElseThrow();
            m.put("status", "RECORDED");
            m.put("transactionId", l.getTransactionId());
            m.put("message", "My Money: " + Money.format(s.amount()) + (s.sign() < 0 ? " left " : " reached ") + a.getName() + ".");
        } catch (ApiException e) {
            m.put("status", "NOT_RECORDED");
            m.put("code", e.getCode());
            m.put("message", "My Money: not recorded. " + e.getMessage());
        }
        return m;
    }

    // ------------------------------------------------------------------ core

    Long doLink(Long owner, SharedSources.Source s, String resolution, Long accountId, Long transactionId, Long txVersion,
                Instant occurredAt, String note) {
        String res = resolution == null ? "" : resolution.toUpperCase();
        if (!RESOLUTIONS.contains(res)) throw ApiException.bad("RESOLUTION_INVALID", "Choose how to record this.");
        Optional<SourceLink> existing = links.findByOwnerIdAndSourceTypeAndSourceIdAndRole(owner, s.type(), s.id(), s.role());
        if (existing.isPresent()) {
            throw ApiException.conflict("SOURCE_ALREADY_LINKED", "You've already recorded this in My Money. Open it to change it.",
                    Map.of("linkId", existing.get().getId()));
        }
        SourceLink l = new SourceLink();
        l.setOwnerId(owner);
        l.setSourceType(s.type());
        l.setSourceId(s.id());
        l.setRole(s.role());
        l.setResolution(res);
        l.setSourceAmountMinor(s.amount());
        l.setNote(MoneyAccess.text(note, 500));
        switch (res) {
            case RECORDED_NEW -> {
                if (!s.needsCash()) throw ApiException.conflict("NOTHING_TO_RECORD", nothingToRecord(s));
                Account a = access.account(owner, accountId);
                Txn t = new Txn();
                t.setOwnerId(owner);
                t.setKind(s.kind());
                t.setReportingClass(CASH_ONLY);
                t.setAmountMinor(s.amount());
                t.setAccountId(a.getId());
                t.setOccurredAt(MoneyAccess.when(occurredAt == null ? s.occurredAt() : occurredAt));
                // A bill you paid reads as the bill; a payment reads as the person.
                t.setPayeeLabel(MoneyAccess.text(ROLE_PAYER_FUNDING.equals(s.role()) ? s.title() : s.counterpart(), 120));
                t.setNote(MoneyAccess.text(s.detail(), 500));
                t = journal.post(t, List.of(new Journal.Leg(a.getId(), s.sign() * s.amount())));
                journal.audit(owner, t.getId(), "CREATED", "Recorded from a group record: " + s.detail());
                l.setTransactionId(t.getId());
                l.setAccountId(a.getId());
            }
            case MATCHED_EXISTING -> {
                if (!s.needsCash()) throw ApiException.conflict("NOTHING_TO_RECORD", nothingToRecord(s));
                if (transactionId == null) throw ApiException.bad("TRANSACTION_REQUIRED", "Choose the record to match.");
                Txn t = access.txn(owner, transactionId);
                if (txVersion != null && txVersion != t.getLockVersion()) throw MoneyAccess.stale("That record");
                if (links.findByTransactionId(t.getId()).isPresent()) {
                    throw ApiException.conflict("SOURCE_ALREADY_LINKED", "That record is already matched to another group record.");
                }
                long effect = entries.findByTransactionIdOrderByIdAsc(t.getId()).stream().mapToLong(Entry::getAmountMinor).sum();
                boolean kindOk = s.sign() < 0 ? EXPENSE.equals(t.getKind()) : INCOME.equals(t.getKind());
                if (!t.isActive() || t.getToAccountId() != null || !kindOk || !compatibleClass(t) || Long.signum(effect) != s.sign()) {
                    throw ApiException.conflict("MATCH_MISMATCH", s.sign() < 0
                            ? "Only an expense you entered yourself can be matched to money you paid out."
                            : "Only income you entered yourself can be matched to money you received.");
                }
                if (t.getAmountMinor() != s.amount()) {
                    throw ApiException.conflict("MATCH_MISMATCH", "Amounts must match exactly: the group record is " + Money.format(s.amount())
                            + ", that record is " + Money.format(t.getAmountMinor()) + ".");
                }
                t.setOriginalReportingClass(t.getReportingClass());
                t.setReportingClass(CASH_ONLY);
                txns.save(t);
                journal.audit(owner, t.getId(), "RECLASSIFIED", reclassifyNote(s));
                l.setTransactionId(t.getId());
                l.setAccountId(t.getAccountId());
            }
            case INCLUDED_IN_OPENING -> {
                if (accountId != null) l.setAccountId(access.account(owner, accountId).getId());
            }
            default -> { /* ACCOUNT_NOT_TRACKED: resolved with no cash effect, by the owner's choice */ }
        }
        return links.saveAndFlush(l).getId();
    }

    private static boolean compatibleClass(Txn t) {
        return SPENDING.equals(t.getReportingClass()) || INCOME_CLASS.equals(t.getReportingClass());
    }

    private static String reclassifyNote(SharedSources.Source s) {
        return switch (s.role()) {
            case ROLE_PAYER_FUNDING -> "Matched to the group bill \"" + s.title() + "\". It no longer counts as spending; your own share of the bill does.";
            case ROLE_SENDER_OUTFLOW -> "Matched to your payment to " + s.counterpart() + ". Paying back a share isn't new spending.";
            default -> "Matched to money from " + s.counterpart() + ". A repayment isn't income.";
        };
    }

    private static String nothingToRecord(SharedSources.Source s) {
        return ROLE_RECIPIENT_INFLOW.equals(s.role())
                ? "Confirm you received this payment first; then choose where it arrived."
                : "This payment was cancelled, so no money left your account.";
    }
}

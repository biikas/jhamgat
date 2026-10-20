package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/**
 * Keeps the durable task list in step with the shared records. Tasks are derived deterministically from
 * the shared ledger and the owner's links, then stored: a task opens when a cash movement needs placing
 * or a linked record contradicts the shared state, and closes only when the owner acts (links it,
 * corrects it, or acknowledges that exact contradiction) or the movement no longer exists. Re-running is
 * always safe, so no in-memory event or best-effort push is needed for financial consistency.
 */
@Component
@RequiredArgsConstructor
public class TaskSync {
    private final MoneyAccess access;
    private final RequestGuard guard;
    private final SharedSources sources;
    private final SourceLinkRepository links;
    private final TaskRepository tasks;
    private final TxnRepository txns;
    private final AccountRepository accounts;
    private final Journal journal;

    private record Want(String type, String sourceType, Long sourceId, String role, String signature) {
        String key() { return type + "|" + sourceType + "|" + sourceId + "|" + role; }
    }

    public void sync(Long owner) {
        Profile p = access.profile(owner).orElse(null);
        if (p == null) return;
        try {
            guard.inTransaction(() -> {
                apply(owner, desired(owner, p));
                return null;
            });
        } catch (DataIntegrityViolationException concurrent) {
            // Another sync for this person inserted the same open task first; its result is equivalent.
        }
    }

    private Map<String, Want> desired(Long owner, Profile p) {
        Map<String, SourceLink> byKey = new HashMap<>();
        for (SourceLink l : links.findByOwnerId(owner)) byKey.put(l.getSourceType() + "|" + l.getSourceId() + "|" + l.getRole(), l);
        Map<String, Want> want = new LinkedHashMap<>();
        Set<String> seen = new HashSet<>();
        for (SharedSources.Source s : sources.since(owner, access.startOf(p))) {
            String k = s.type() + "|" + s.id() + "|" + s.role();
            seen.add(k);
            SourceLink l = byKey.get(k);
            if (l == null) {
                if (s.needsCash()) put(want, new Want(Task.LINK, s.type(), s.id(), s.role(), null));
            } else {
                review(want, s, l);
            }
        }
        // Linked records from before the start date can still change later.
        for (SourceLink l : byKey.values()) {
            String k = l.getSourceType() + "|" + l.getSourceId() + "|" + l.getRole();
            if (seen.contains(k)) continue;
            SharedSources.Source s = sources.find(owner, l.getSourceType(), l.getSourceId(), l.getRole());
            if (s != null) review(want, s, l);
        }
        return want;
    }

    private void review(Map<String, Want> want, SharedSources.Source s, SourceLink l) {
        Long cash = l.getTransactionId() == null ? null : txns.findById(l.getTransactionId()).map(Txn::getAmountMinor).orElse(null);
        String c = sources.contradiction(s, l, cash);
        if (c != null && !c.equals(l.getAckSignature())) put(want, new Want(Task.REVIEW, s.type(), s.id(), s.role(), c));
    }

    private static void put(Map<String, Want> m, Want w) {
        m.put(w.key(), w);
    }

    private void apply(Long owner, Map<String, Want> want) {
        Map<String, Want> remaining = new LinkedHashMap<>(want);
        Instant now = Instant.now();
        for (Task t : tasks.findByOwnerIdAndStatusOrderByIdAsc(owner, Task.OPEN)) {
            String k = t.getType() + "|" + t.getSourceType() + "|" + t.getSourceId() + "|" + t.getRole();
            Want w = remaining.remove(k);
            if (w != null) {
                if (!Objects.equals(w.signature(), t.getSignature())) {
                    t.setSignature(w.signature());
                    tasks.save(t);
                }
                continue;
            }
            boolean linked = links.findByOwnerIdAndSourceTypeAndSourceIdAndRole(owner, t.getSourceType(), t.getSourceId(), t.getRole()).isPresent();
            close(t, linked ? (Task.LINK.equals(t.getType()) ? "LINKED" : "FIXED") : "NO_LONGER_NEEDED", now);
        }
        for (Want w : remaining.values()) {
            Task t = new Task();
            t.setOwnerId(owner);
            t.setType(w.type());
            t.setSourceType(w.sourceType());
            t.setSourceId(w.sourceId());
            t.setRole(w.role());
            t.setSignature(w.signature());
            t.setOpenKey(owner + "|" + w.key());
            tasks.save(t);
        }
        tasks.flush();
    }

    private void close(Task t, String resolution, Instant now) {
        t.setStatus(Task.RESOLVED);
        t.setResolution(resolution);
        t.setResolvedAt(now);
        t.setOpenKey(null);
        tasks.save(t);
    }

    // ------------------------------------------------------------------ views and owner actions

    public List<Map<String, Object>> open(Long owner) {
        List<Map<String, Object>> out = new ArrayList<>();
        for (Task t : tasks.findByOwnerIdAndStatusOrderByIdAsc(owner, Task.OPEN)) {
            SharedSources.Source s = sources.find(owner, t.getSourceType(), t.getSourceId(), t.getRole());
            if (s == null) continue;
            out.add(view(owner, t, s));
        }
        return out;
    }

    Map<String, Object> view(Long owner, Task t, SharedSources.Source s) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", t.getId());
        m.put("type", t.getType());
        m.put("signature", t.getSignature());
        m.put("source", s.toMap());
        m.put("createdAt", t.getCreatedAt());
        String amt = Money.format(s.amount());
        if (Task.LINK.equals(t.getType())) {
            switch (s.role()) {
                case ROLE_PAYER_FUNDING -> {
                    m.put("title", "Which account paid for " + s.title() + "?");
                    m.put("body", amt + " left your account. Your own share" + (s.ownShare() == null ? "" : ", " + Money.format(s.ownShare()))
                            + ", counts as spending.");
                }
                case ROLE_SENDER_OUTFLOW -> {
                    m.put("title", "Which account did you pay " + s.counterpart() + " from?");
                    m.put("body", "You recorded sending " + amt + " for " + s.title() + "."
                            + ("CONFIRMED".equals(s.sharedStatus()) ? "" : " " + s.counterpart() + " hasn't confirmed receipt yet."));
                }
                default -> {
                    m.put("title", "Where did " + s.counterpart() + "'s " + amt + " arrive?");
                    m.put("body", "You confirmed receiving it. Choose the account to update My Money.");
                }
            }
            m.put("actions", List.of("PLACE"));
            return m;
        }
        SourceLink l = links.findByOwnerIdAndSourceTypeAndSourceIdAndRole(owner, s.type(), s.id(), s.role()).orElse(null);
        Txn tx = l == null || l.getTransactionId() == null ? null : txns.findById(l.getTransactionId()).orElse(null);
        String recorded = tx == null ? "" : Money.format(tx.getAmountMinor());
        String account = tx == null ? "your account" : accounts.findById(tx.getAccountId()).map(Account::getName).orElse("your account");
        String sig = t.getSignature() == null ? "" : t.getSignature();
        List<String> actions = new ArrayList<>(List.of("OPEN_RECORD", "KEEP"));
        if (sig.startsWith("NOT_RECEIVED")) {
            m.put("title", s.counterpart() + " hasn't received your " + recorded);
            m.put("body", "You recorded it leaving " + account + ". Check your banking app: it may have gone to the wrong place. Nothing was changed.");
        } else if (sig.startsWith("WITHDRAWN")) {
            m.put("title", "You cancelled the " + recorded + " payment to " + s.counterpart());
            m.put("body", "My Money still shows it leaving " + account + ". If it was never sent, remove that record. If it came back, record it as income.");
            actions.add(0, "UNDO_RECORD");
        } else if (sig.startsWith("REVERSED")) {
            m.put("title", (ROLE_SENDER_OUTFLOW.equals(s.role()) ? s.counterpart() + " undid confirming your " : "You undid confirming ") + recorded);
            m.put("body", "The cash record in " + account + " is unchanged. Remove it only if the money didn't actually move.");
            actions.add(0, "UNDO_RECORD");
        } else if (sig.startsWith("AMOUNT_DIFFERS")) {
            m.put("title", s.counterpart() + " says " + Money.format(Long.parseLong(sig.substring(sig.indexOf(':') + 1))) + " arrived, not " + recorded);
            m.put("body", "Your record stays at " + recorded + " until you check how much actually left " + account + ".");
        } else if (sig.startsWith("VOIDED")) {
            m.put("title", s.title() + " was cancelled, but you paid " + recorded);
            m.put("body", "If the shop refunded you, record that as income. If not, you can count it as your own expense.");
            actions.add(0, "COUNT_AS_EXPENSE");
        } else {
            m.put("title", "The group record is now " + Money.format(s.amount()) + "; you recorded " + recorded);
            m.put("body", "Correct your record if the cash amount was different, or keep it if " + recorded + " is what actually moved.");
            actions.add(0, "CORRECT_AMOUNT");
        }
        m.put("transactionId", tx == null ? null : tx.getId());
        m.put("actions", actions);
        return m;
    }

    public record AckInput(String note, boolean countAsExpense) {}

    /** Keeps the record as it is for this exact contradiction (or turns a cancelled bill's payment into your own expense). */
    public void acknowledge(Long owner, Long taskId, AckInput in) {
        access.requireWritable();
        guard.inTransaction(() -> {
            access.requireEnabled(owner);
            Task t = tasks.findByIdAndOwnerId(taskId, owner).orElseThrow(() -> ApiException.notFound("Task"));
            if (!Task.OPEN.equals(t.getStatus())) return null;
            if (!Task.REVIEW.equals(t.getType())) throw ApiException.conflict("STATE", "Choose an account or an option for this one.");
            SourceLink l = links.findByOwnerIdAndSourceTypeAndSourceIdAndRole(owner, t.getSourceType(), t.getSourceId(), t.getRole())
                    .orElseThrow(() -> ApiException.notFound("Link"));
            if (in != null && in.countAsExpense() && "VOIDED".equals(t.getSignature()) && l.getTransactionId() != null) {
                Txn tx = access.txn(owner, l.getTransactionId());
                tx.setOriginalReportingClass(tx.getReportingClass());
                tx.setReportingClass(SPENDING);
                tx.setCategoryId("OTHER");
                txns.save(tx);
                journal.audit(owner, tx.getId(), "RECLASSIFIED", "The group bill was cancelled; counted as your own expense");
            }
            l.setAckSignature(t.getSignature());
            if (in != null && in.note() != null) l.setNote(MoneyAccess.text(in.note(), 500));
            links.save(l);
            close(t, "ACKNOWLEDGED", Instant.now());
            return null;
        });
    }
}

package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.user.UserLookup;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Component;

import java.time.*;
import java.util.*;

import static np.groupexpenses.personal.PersonalEntities.*;

/**
 * Read-only view of the shared records (bills and payment reports) that moved one person's real cash.
 * The shared ledger stays the authority on who owes whom; this only answers "what left or reached my
 * account, when, and is that still consistent with the shared record".
 */
@Component
@RequiredArgsConstructor
public class SharedSources {
    private static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");

    private final Reads reads;
    private final UserLookup users;
    private final GroupAccess groups;

    /** JPQL over the shared entities; kept here so My Money never writes to shared tables. */
    public interface Reads extends Repository<Expense, Long> {
        @Query("select e from Expense e where e.id = :id")
        Optional<Expense> expense(@Param("id") Long id);

        @Query("select e from Expense e where e.payerId = :owner and e.createdAt >= :since")
        List<Expense> paidBy(@Param("owner") Long owner, @Param("since") Instant since);

        @Query("select c from PaymentClaim c where c.id = :id")
        Optional<PaymentClaim> claim(@Param("id") Long id);

        @Query("select c from PaymentClaim c where c.correctedFromId = :id")
        List<PaymentClaim> successors(@Param("id") Long id);

        @Query("select c from PaymentClaim c where (c.senderId = :owner or c.recipientId = :owner) and c.createdAt >= :since and c.correctedFromId is null")
        List<PaymentClaim> familyRootsFor(@Param("owner") Long owner, @Param("since") Instant since);

        @Query("select s.amountMinor from ExpenseShare s where s.expenseId = :expense and s.userId = :user")
        List<Long> shareOf(@Param("expense") Long expense, @Param("user") Long user);

        /** This person's approved shares of live bills dated in [from, to): their own group spending. */
        @Query("select e, s.amountMinor from ExpenseShare s, Expense e where s.expenseId = e.id and s.userId = :owner "
                + "and e.status in (np.groupexpenses.expense.Expense.Status.POSTED, np.groupexpenses.expense.Expense.Status.ADJUSTED) "
                + "and e.expenseDate >= :from and e.expenseDate < :to order by e.expenseDate desc, e.id desc")
        List<Object[]> sharesDated(@Param("owner") Long owner, @Param("from") LocalDate from, @Param("to") LocalDate to);
    }

    /** One approved group share in a period. {@code updated} = the split changed after it was first posted. */
    public record ShareRow(Expense expense, long share, String groupName, boolean updated) {}

    public List<ShareRow> shares(Long owner, LocalDate from, LocalDate to) {
        return reads.sharesDated(owner, from, to).stream().map(r -> {
            Expense e = (Expense) r[0];
            return new ShareRow(e, ((Number) r[1]).longValue(), groups.group(e.getGroupId()).getName(), e.getVersionNo() > 1);
        }).filter(x -> x.share() > 0).toList();
    }

    /**
     * One side of a shared money record. {@code sign} is the cash direction for this person
     * (-1 money left them, +1 money reached them). {@code needsCash} says whether a link is expected.
     */
    public record Source(String type, Long id, String role, String kind, int sign, long amount, String title, String detail,
                         String counterpart, Instant occurredAt, Instant since, String sharedStatus, boolean needsCash,
                         Long expenseId, Long claimId, Long ownShare) {
        public Map<String, Object> toMap() {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("sourceType", type);
            m.put("sourceId", id);
            m.put("role", role);
            m.put("kind", kind);
            m.put("direction", sign < 0 ? "OUT" : "IN");
            m.put("amount", amount);
            m.put("title", title);
            m.put("detail", detail);
            m.put("counterpart", counterpart);
            m.put("occurredAt", occurredAt);
            m.put("sharedStatus", sharedStatus);
            m.put("expenseId", expenseId);
            m.put("claimId", claimId);
            if (ownShare != null) m.put("ownShare", ownShare);
            return m;
        }
    }

    // ------------------------------------------------------------------ lookups

    /** A source this person is a cash party to, or NOT_FOUND (never reveals other people's records). */
    public Source require(Long owner, String type, Long id, String role) {
        Source s = find(owner, type, id, role);
        if (s == null) throw ApiException.notFound("That bill or payment");
        return s;
    }

    public Source find(Long owner, String type, Long id, String role) {
        if (id == null || type == null || role == null) return null;
        if (SRC_EXPENSE.equals(type) && ROLE_PAYER_FUNDING.equals(role)) {
            return reads.expense(id).filter(e -> owner.equals(e.getPayerId())).map(e -> funding(owner, e)).orElse(null);
        }
        if (SRC_CLAIM.equals(type)) {
            PaymentClaim root = root(id);
            if (root == null) return null;
            if (ROLE_SENDER_OUTFLOW.equals(role) && owner.equals(root.getSenderId())) return claimSide(owner, root, true);
            if (ROLE_RECIPIENT_INFLOW.equals(role) && owner.equals(root.getRecipientId())) return claimSide(owner, root, false);
        }
        return null;
    }

    /** Every source since {@code since} where this person's cash moved (or may have). */
    public List<Source> since(Long owner, Instant since) {
        List<Source> out = new ArrayList<>();
        for (Expense e : reads.paidBy(owner, since)) out.add(funding(owner, e));
        for (PaymentClaim root : reads.familyRootsFor(owner, since)) {
            if (owner.equals(root.getSenderId())) out.add(claimSide(owner, root, true));
            if (owner.equals(root.getRecipientId())) out.add(claimSide(owner, root, false));
        }
        return out;
    }

    /** Payments are linked by family, so the corrected record and the one it replaced are one movement. */
    public Long logicalId(String type, Long id) {
        if (!SRC_CLAIM.equals(type) || id == null) return id;
        PaymentClaim root = root(id);
        return root == null ? id : root.getId();
    }

    /** The first record of a payment family (an amount-differs claim and the corrected record that replaced it). */
    public PaymentClaim root(Long claimId) {
        PaymentClaim c = reads.claim(claimId).orElse(null);
        for (int i = 0; c != null && c.getCorrectedFromId() != null && i < 8; i++) c = reads.claim(c.getCorrectedFromId()).orElse(c);
        return c;
    }

    /**
     * What the owner should review, given how they linked it, or null when consistent. The signature is
     * stable for one contradiction, so acknowledging it once keeps it closed until something else changes.
     */
    public String contradiction(Source s, SourceLink link, Long cashAmount) {
        boolean cashRecorded = RECORDED_NEW.equals(link.getResolution()) || MATCHED_EXISTING.equals(link.getResolution());
        if (!cashRecorded) return null;
        String status = s.sharedStatus();
        if (ROLE_PAYER_FUNDING.equals(s.role())) {
            if ("VOIDED".equals(status)) return "VOIDED";
        } else if (ROLE_SENDER_OUTFLOW.equals(s.role())) {
            if ("NOT_RECEIVED".equals(status) || "WITHDRAWN".equals(status) || "REVERSED".equals(status)) return status;
            if (status.startsWith("AMOUNT_DIFFERS")) return status;
        } else if ("REVERSED".equals(status)) {
            return "REVERSED";
        }
        // The cash recorded should match what the shared record now says moved.
        if (cashAmount != null && s.amount() != cashAmount) return "AMOUNT:" + s.amount();
        return null;
    }

    // ------------------------------------------------------------------ builders

    private Source funding(Long owner, Expense e) {
        String group = groups.group(e.getGroupId()).getName();
        Instant when = e.getExpenseDate() == null || e.getExpenseDate().equals(LocalDate.ofInstant(e.getCreatedAt(), NEPAL))
                ? e.getCreatedAt()
                : e.getExpenseDate().atTime(12, 0).atZone(NEPAL).toInstant();
        long own = reads.shareOf(e.getId(), owner).stream().mapToLong(Long::longValue).sum();
        String status = e.getStatus() == Expense.Status.VOIDED ? "VOIDED" : e.isLive() ? "POSTED" : e.getStatus().name();
        return new Source(SRC_EXPENSE, e.getId(), ROLE_PAYER_FUNDING, GROUP_FUNDING, -1, e.getTotalMinor(),
                e.getTitle(), "You paid the bill · " + group, group, when, e.getCreatedAt(), status, e.isLive(),
                e.getId(), null, own);
    }

    private Source claimSide(Long owner, PaymentClaim root, boolean sender) {
        PaymentClaim effective = reads.successors(root.getId()).stream().max(Comparator.comparing(PaymentClaim::getId)).orElse(root);
        Expense e = reads.expense(root.getExpenseId()).orElseThrow();
        boolean refund = root.getKind() == PaymentClaim.Kind.REFUND;
        String other = users.get(sender ? root.getRecipientId() : root.getSenderId()).firstName();
        String status = effective.getStatus().name();
        if (effective.getStatus() == PaymentClaim.Status.AMOUNT_DIFFERS && effective.getProposedAmountMinor() != null) {
            status = "AMOUNT_DIFFERS:" + effective.getProposedAmountMinor();
        }
        boolean needs = sender
                ? effective.getStatus() != PaymentClaim.Status.WITHDRAWN
                : effective.getStatus() == PaymentClaim.Status.CONFIRMED;
        String detail = sender
                ? (refund ? "Refund you sent to " : "Payment you sent to ") + other + " · " + e.getTitle()
                : (refund ? "Refund from " : "Repayment from ") + other + " · " + e.getTitle();
        Instant when = root.getSentAt() == null ? root.getCreatedAt() : root.getSentAt();
        return new Source(SRC_CLAIM, root.getId(), sender ? ROLE_SENDER_OUTFLOW : ROLE_RECIPIENT_INFLOW,
                refund ? GROUP_REFUND : GROUP_REPAYMENT, sender ? -1 : 1, effective.getAmountMinor(),
                e.getTitle(), detail, other, when, root.getCreatedAt(), status, needs, e.getId(), effective.getId(), null);
    }
}

package np.groupexpenses.payment;

import np.groupexpenses.expense.Expense;
import np.groupexpenses.expense.ExpenseShare;

import java.util.*;

/**
 * Pure derivation of balances from shares and claims. No stored balances anywhere: every figure on
 * every screen comes from here, so they always reconcile.
 */
public final class Ledger {
    private Ledger() {}

    /** One participant's position on one bill. */
    public record Position(long share, long confirmed, long pending, long outstanding, long available,
                           long overpaid, long refundPending, String state) {
        public Map<String, Object> toMap() {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("share", share);
            m.put("confirmed", confirmed);
            m.put("pending", pending);
            m.put("outstanding", outstanding);
            m.put("available", available);
            m.put("overpaid", overpaid);
            m.put("refundPending", refundPending);
            m.put("state", state);
            return m;
        }
    }

    /** The bill payer's view of one bill. */
    public record PayerSummary(long total, long ownCost, long recoverable, long confirmed, long outstanding,
                               long pending, long refundsDue) {
        public Map<String, Object> toMap() {
            return Map.of("total", total, "ownCost", ownCost, "recoverable", recoverable, "confirmed", confirmed,
                    "outstanding", outstanding, "pending", pending, "refundsDue", refundsDue);
        }
    }

    public static Position position(Expense e, List<ExpenseShare> shares, List<PaymentClaim> claims, Long userId) {
        long share = shares.stream().filter(s -> s.getUserId().equals(userId)).mapToLong(ExpenseShare::getAmountMinor).sum();
        if (userId.equals(e.getPayerId())) return new Position(share, 0, 0, 0, 0, 0, 0, "OWN_COST");
        // Obligations exist only once the named payer has accepted the bill.
        if (!e.isLive() && e.getStatus() != Expense.Status.VOIDED) return new Position(share, 0, 0, 0, 0, 0, 0, "NOT_POSTED");
        long paid = 0, refunded = 0, pending = 0, refundPending = 0;
        for (PaymentClaim c : claims) {
            if (c.getKind() == PaymentClaim.Kind.PAYMENT && c.getSenderId().equals(userId)) {
                if (c.getStatus() == PaymentClaim.Status.CONFIRMED) paid += c.getAmountMinor();
                else if (PaymentClaim.RESERVING.contains(c.getStatus())) pending += c.getAmountMinor();
            } else if (c.getKind() == PaymentClaim.Kind.REFUND && c.getRecipientId().equals(userId)) {
                if (c.getStatus() == PaymentClaim.Status.CONFIRMED) refunded += c.getAmountMinor();
                else if (PaymentClaim.RESERVING.contains(c.getStatus())) refundPending += c.getAmountMinor();
            }
        }
        // A voided bill owes nothing; any confirmed money becomes refundable.
        if (e.getStatus() == Expense.Status.VOIDED) share = 0;
        long net = paid - refunded;
        long outstanding = Math.max(0, share - net);
        long overpaid = Math.max(0, net - share);
        long available = Math.max(0, outstanding - pending);
        String state;
        if (share == 0 && net == 0 && pending == 0) state = "NOT_INCLUDED";
        else if (outstanding == 0) state = "SETTLED";
        else if (net > 0) state = "PARTIALLY_SETTLED";
        else state = "UNPAID";
        // Pending is shown as a subset of outstanding (an acknowledged overpayment report can be larger).
        return new Position(share, net, Math.min(pending, outstanding), outstanding, available, overpaid, refundPending, state);
    }

    public static PayerSummary payerSummary(Expense e, List<ExpenseShare> shares, List<PaymentClaim> claims) {
        long ownCost = shares.stream().filter(s -> s.getUserId().equals(e.getPayerId())).mapToLong(ExpenseShare::getAmountMinor).sum();
        long confirmed = 0, outstanding = 0, pending = 0, refundsDue = 0;
        for (Long u : participantsAndClaimants(shares, claims)) {
            if (u.equals(e.getPayerId())) continue;
            Position p = position(e, shares, claims, u);
            confirmed += p.confirmed();
            outstanding += p.outstanding();
            pending += Math.min(p.pending(), p.outstanding());
            refundsDue += Math.max(0, p.overpaid() - p.refundPending());
        }
        long total = e.getStatus() == Expense.Status.VOIDED ? 0 : e.getTotalMinor();
        return new PayerSummary(total, e.getStatus() == Expense.Status.VOIDED ? 0 : ownCost,
                total - (e.getStatus() == Expense.Status.VOIDED ? 0 : ownCost), confirmed, outstanding, pending, refundsDue);
    }

    public static Set<Long> participantsAndClaimants(List<ExpenseShare> shares, List<PaymentClaim> claims) {
        Set<Long> ids = new LinkedHashSet<>();
        shares.forEach(s -> ids.add(s.getUserId()));
        claims.forEach(c -> ids.add(c.getKind() == PaymentClaim.Kind.PAYMENT ? c.getSenderId() : c.getRecipientId()));
        return ids;
    }
}

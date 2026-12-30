package np.groupexpenses.activity;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.common.Money;
import np.groupexpenses.expense.*;
import np.groupexpenses.expense.Repos.AdjustmentRepository;
import np.groupexpenses.expense.Repos.AdjustmentShareRepository;
import np.groupexpenses.expense.Repos.QuestionRepository;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.outing.*;
import np.groupexpenses.payment.Ledger;
import np.groupexpenses.payment.MoneyService;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.user.UserLookup;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.*;

/**
 * Home and search. "Needs your attention" is derived from the ledger, not from notifications,
 * so it is correct even if a notification was missed or read.
 */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class HomeController {
    private final MembershipRepository memberships;
    private final MoneyService money;
    private final UserLookup users;
    private final OutingRepository outings;
    private final OutingService outingService;
    private final RsvpRepository rsvps;
    private final QuestionRepository questions;
    private final AdjustmentRepository adjustments;
    private final AdjustmentShareRepository adjustmentShares;
    private final ActivityRepository activity;
    private final GroupAccess access;
    private final ExpenseAccess expenseAccess;
    private final HomeDismissals dismissals;

    @GetMapping("/home")
    public Map<String, Object> home(@Auth Long userId) {
        List<Membership> mine = memberships.findByUserId(userId);
        List<Long> activeGroups = mine.stream().filter(Membership::isActive).map(Membership::getGroupId)
                .filter(id -> !access.group(id).isSpaceChannel()).toList();
        List<Long> allGroups = mine.stream().filter(m -> m.getStatus() != Membership.Status.DENIED && m.getStatus() != Membership.Status.PENDING)
                .map(Membership::getGroupId).toList();
        var snap = money.load(allGroups);
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("name", users.get(userId).firstName());
        out.put("hasGroups", !activeGroups.isEmpty());
        out.put("pendingGroups", mine.stream().filter(m -> m.getStatus() == Membership.Status.PENDING)
                .map(m -> Map.of("id", m.getGroupId(), "name", access.group(m.getGroupId()).getName())).toList());
        out.putAll(money.totals(userId, snap));

        Needs needs = needs(userId, snap, activeGroups);
        Set<String> dismissed = new HashSet<>(dismissals.keysOf(userId));
        out.put("attention", needs.attention().stream().filter(m -> !dismissed.contains((String) m.get("key"))).toList());
        out.put("dismissedCount", needs.attention().stream().filter(m -> dismissed.contains((String) m.get("key"))).count());
        out.put("info", needs.info());

        List<Map<String, Object>> plans = new ArrayList<>();
        // Only plans whose date hasn't passed (Nepal time): an event stays all of its day, then leaves the Dashboard.
        // Its bills still reach people through "Needs you".
        Instant startOfToday = java.time.LocalDate.now(java.time.ZoneId.of("Asia/Kathmandu")).atStartOfDay(java.time.ZoneId.of("Asia/Kathmandu")).toInstant();
        for (Long gid : activeGroups) {
            for (Outing o : outings.findByGroupIdOrderByStartAtDesc(gid)) {
                Instant ends = o.getEndAt() != null && o.getEndAt().isAfter(o.getStartAt()) ? o.getEndAt() : o.getStartAt();
                boolean relevant = o.getStatus() != Outing.Status.ARCHIVED && o.getStatus() != Outing.Status.CANCELLED
                        && !ends.isBefore(startOfToday);
                if (relevant) plans.add(outingService.card(userId, o));
            }
        }
        plans.sort(Comparator.comparing(m -> (Instant) m.get("startAt")));
        out.put("plans", plans);
        out.put("unreadActivity", activity.countByUserIdAndUnreadTrue(userId));
        return out;
    }

    record Needs(List<Map<String, Object>> attention, List<Map<String, Object>> info) {}

    /** What needs me (and what I'm waiting on) across these groups, each item tagged with its group and a stable key. */
    private Needs needs(Long userId, MoneyService.Snapshot snap, List<Long> activeGroups) {
        List<Map<String, Object>> attention = new ArrayList<>();
        List<Map<String, Object>> info = new ArrayList<>();
        for (Expense e : snap.expenses()) {
            List<ExpenseShare> sh = snap.sharesOf(e);
            List<PaymentClaim> cl = snap.claimsOf(e);
            String payerFirst = users.get(e.getPayerId()).firstName();
            if (e.getStatus() == Expense.Status.AWAITING_PAYER_APPROVAL && userId.equals(e.getPayerId())) {
                attention.add(item(1, "EXPENSE", e.getId(), e.getAuthorId(), "Accept " + e.getTitle() + " as payer",
                        users.get(e.getAuthorId()).firstName() + " recorded that you paid " + Money.format(e.getTotalMinor())));
            }
            if (!e.isLive() && e.getStatus() != Expense.Status.VOIDED) continue;
            for (PaymentClaim c : cl) {
                String sender = users.get(c.getSenderId()).firstName();
                if (userId.equals(c.getRecipientId()) && c.getStatus() == PaymentClaim.Status.AWAITING_CONFIRMATION) {
                    attention.add(item(0, "CLAIM", c.getId(), c.getSenderId(), "Confirm " + sender + "'s " + (c.getKind() == PaymentClaim.Kind.REFUND ? "refund" : "payment"),
                            "Paid " + Money.format(c.getAmountMinor()) + " for " + e.getTitle() + ", check it"));
                }
                if (userId.equals(c.getSenderId()) && (c.getStatus() == PaymentClaim.Status.NOT_RECEIVED || c.getStatus() == PaymentClaim.Status.AMOUNT_DIFFERS)) {
                    String rec = users.get(c.getRecipientId()).firstName();
                    attention.add(item(0, "CLAIM", c.getId(), c.getRecipientId(),
                            c.getStatus() == PaymentClaim.Status.NOT_RECEIVED ? rec + " hasn't received your " + Money.format(c.getAmountMinor())
                                    : rec + " received a different amount",
                            "Check your banking app before sending again"));
                }
                if (userId.equals(c.getRecipientId()) && c.getFlaggedAt() != null
                        && activity.findByRefTypeAndRefIdAndResolvedAtIsNull("CLAIM", c.getId()).stream().anyMatch(a -> a.getType().equals("CLAIM_FLAGGED"))) {
                    attention.add(item(1, "CLAIM", c.getId(), c.getSenderId(), sender + " flagged a payment record", e.getTitle()));
                }
            }
            if (userId.equals(e.getPayerId())) {
                for (SplitQuestion q : questions.findByExpenseIdAndStatus(e.getId(), SplitQuestion.Status.OPEN)) {
                    attention.add(item(1, "EXPENSE", e.getId(), q.getAskerId(), "Reply to " + users.get(q.getAskerId()).firstName() + "'s question",
                            "About the split on " + e.getTitle()));
                }
                Ledger.PayerSummary ps = Ledger.payerSummary(e, sh, cl);
                if (ps.refundsDue() > 0) {
                    attention.add(item(1, "EXPENSE", e.getId(), null, "Refund " + Money.format(ps.refundsDue()) + " on " + e.getTitle(),
                            "Someone paid more than their share"));
                }
                for (Long u : Ledger.participantsAndClaimants(sh, cl)) {
                    if (u.equals(userId)) continue;
                    Ledger.Position p = Ledger.position(e, sh, cl, u);
                    if (p.outstanding() > 0 && p.pending() < p.outstanding()) {
                        info.add(item(5, "EXPENSE", e.getId(), u, users.get(u).firstName() + " still has to pay " + Money.format(p.outstanding()),
                                (p.confirmed() > 0 ? Money.format(p.confirmed()) + " confirmed · " : "") + e.getTitle() + " · no action needed from you"));
                    }
                }
            } else if (sh.stream().anyMatch(s -> s.getUserId().equals(userId))) {
                Ledger.Position p = Ledger.position(e, sh, cl, userId);
                if (p.available() > 0) {
                    String title = p.confirmed() == 0 && p.pending() == 0 ? "Pay " + payerFirst + " " + Money.format(p.share())
                            : "Pay " + payerFirst + " the " + Money.format(p.available()) + " left";
                    attention.add(item(2, "EXPENSE", e.getId(), e.getPayerId(), title, e.getTitle() + " · paid by " + payerFirst + outingSuffix(e)));
                } else if (p.pending() > 0 && p.outstanding() > 0) {
                    info.add(item(5, "EXPENSE", e.getId(), e.getPayerId(), "Waiting for " + payerFirst + " to confirm",
                            "You paid " + Money.format(Math.min(p.pending(), p.outstanding())) + " for " + e.getTitle()));
                }
            }
        }
        for (Long gid : activeGroups) {
            for (Outing o : outings.findByGroupIdOrderByStartAtDesc(gid)) {
                rsvps.findByOutingIdAndUserId(o.getId(), userId).filter(r -> r.getResponse() == Rsvp.Response.INVITED)
                        .filter(r -> o.getStatus() == Outing.Status.PLANNED && o.getStartAt().isAfter(Instant.now()))
                        .ifPresent(r -> attention.add(item(3, "OUTING", o.getId(), o.getOrganiserId(), "Are you going to " + o.getTitle() + "?",
                                access.group(gid).getName() + " · RSVP")));
            }
            Membership me = access.membership(gid, userId).orElseThrow();
            if (me.canManage()) {
                int pending = memberships.findByGroupIdAndStatus(gid, Membership.Status.PENDING).size();
                if (pending > 0) attention.add(item(3, "GROUP", gid, null, pending + " join request" + (pending > 1 ? "s" : "") + " for " + access.group(gid).getName(), "Approve or decline"));
            }
        }
        // Adjustments waiting for my acknowledgement.
        for (Expense e : snap.expenses()) {
            if (!e.isLive()) continue;
            for (Adjustment a : adjustments.findByExpenseIdAndStatus(e.getId(), Adjustment.Status.PENDING)) {
                boolean mine2 = adjustmentShares.findByAdjustmentIdOrderByPosition(a.getId()).stream()
                        .anyMatch(s -> s.getUserId().equals(userId) && s.getAck() == AdjustmentShare.Ack.PENDING);
                if (mine2) attention.add(item(1, "EXPENSE", e.getId(), a.getProposerId(), "Review a change to " + e.getTitle(),
                        users.get(a.getProposerId()).firstName() + " proposed an adjustment"));
            }
        }
        attention.sort(Comparator.comparing(m -> (Integer) m.get("priority")));
        Map<Long, Long> expenseGroup = new HashMap<>(), claimGroup = new HashMap<>();
        for (Expense e : snap.expenses()) {
            expenseGroup.put(e.getId(), e.getGroupId());
            for (PaymentClaim c : snap.claimsOf(e)) claimGroup.put(c.getId(), e.getGroupId());
        }
        for (List<Map<String, Object>> list : List.of(attention, info)) {
            for (Map<String, Object> m : list) {
                Long ref = (Long) m.get("refId");
                Long gid = switch ((String) m.get("refType")) {
                    case "EXPENSE" -> expenseGroup.get(ref);
                    case "CLAIM" -> claimGroup.get(ref);
                    case "OUTING" -> outings.findById(ref).map(Outing::getGroupId).orElse(null);
                    case "GROUP" -> ref;
                    default -> null;
                };
                m.put("groupId", gid);
                if (gid != null) m.put("groupName", access.group(gid).getName());
                // Same thing to do → same key, so removing it from the Dashboard sticks until it changes.
                m.put("key", m.get("refType") + ":" + ref + ":" + Integer.toHexString(String.valueOf(m.get("title")).hashCode()));
            }
        }
        return new Needs(attention, info);
    }

    /** Everything that needs me in one chat, including items removed from the Dashboard. */
    @GetMapping("/groups/{groupId}/needs-you")
    public Map<String, Object> groupNeeds(@Auth Long userId, @PathVariable Long groupId) {
        access.requireActive(groupId, userId);
        Needs n = needs(userId, money.load(List.of(groupId)), List.of(groupId));
        return Map.of("attention", n.attention(), "info", n.info());
    }

    public record DismissIn(String key) {}

    /** Removes a "Needs you" item from the Dashboard; it stays in its chat. */
    @PostMapping("/home/dismiss")
    public Map<String, Object> dismiss(@Auth Long userId, @RequestBody DismissIn in) {
        if (in.key() == null || in.key().isBlank() || in.key().length() > 120) throw ApiException.bad("KEY", "Nothing to remove.");
        dismissals.add(userId, in.key());
        return Map.of("dismissed", true);
    }

    /** Undo: back on the Dashboard. */
    @PostMapping("/home/undismiss")
    public Map<String, Object> undismiss(@Auth Long userId, @RequestBody DismissIn in) {
        if (in.key() != null) dismissals.remove(userId, in.key());
        return Map.of("dismissed", false);
    }

    @GetMapping("/search")
    public Map<String, Object> search(@Auth Long userId, @RequestParam String q) {
        String needle = q == null ? "" : q.trim().toLowerCase();
        List<Map<String, Object>> groups = new ArrayList<>(), outs = new ArrayList<>(), bills = new ArrayList<>(), people = new ArrayList<>();
        if (needle.length() < 2) return Map.of("groups", groups, "outings", outs, "expenses", bills, "people", people);
        List<Long> gids = memberships.findByUserId(userId).stream().filter(Membership::isActive).map(Membership::getGroupId).toList();
        Set<Long> seenPeople = new HashSet<>();
        for (Long gid : gids) {
            var g = access.group(gid);
            if (g.isSpaceChannel()) continue;
            if (g.getName().toLowerCase().contains(needle)) groups.add(Map.of("id", gid, "name", g.getName(), "archived", g.getArchivedAt() != null));
            for (Outing o : outings.findByGroupIdOrderByStartAtDesc(gid)) {
                if (o.getTitle().toLowerCase().contains(needle) || (o.getLocation() != null && o.getLocation().toLowerCase().contains(needle))) {
                    outs.add(Map.of("id", o.getId(), "title", o.getTitle(), "groupName", g.getName(), "startAt", o.getStartAt(), "status", outingService.effectiveStatus(o)));
                }
            }
            for (Long uid : access.activeMemberIds(gid)) {
                var u = users.summary(uid);
                if (!uid.equals(userId) && u.name().toLowerCase().contains(needle) && seenPeople.add(uid)) people.add(Map.of("user", u, "groupId", gid, "groupName", g.getName()));
            }
        }
        var snap = money.load(gids);
        for (Expense e : snap.expenses()) {
            if (!expenseAccess.canView(e, userId)) continue;
            boolean nameHit = snap.sharesOf(e).stream().anyMatch(s -> users.summary(s.getUserId()).name().toLowerCase().contains(needle))
                    || users.summary(e.getPayerId()).name().toLowerCase().contains(needle);
            if (e.getTitle().toLowerCase().contains(needle) || (e.getMerchant() != null && e.getMerchant().toLowerCase().contains(needle)) || nameHit) {
                bills.add(Map.of("id", e.getId(), "title", e.getTitle(), "total", e.getTotalMinor(), "payer", users.summary(e.getPayerId()),
                        "expenseDate", e.getExpenseDate(), "status", e.getStatus()));
            }
        }
        return Map.of("groups", groups, "outings", outs, "expenses", bills, "people", people);
    }

    private String outingSuffix(Expense e) {
        return e.getOutingId() == null ? "" : outings.findById(e.getOutingId()).map(o -> " · " + o.getTitle()).orElse("");
    }

    private Map<String, Object> item(int priority, String refType, Long refId, Long actorId, String title, String body) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("priority", priority);
        m.put("refType", refType);
        m.put("refId", refId);
        m.put("actor", actorId == null ? null : users.summary(actorId));
        m.put("title", title);
        m.put("body", body);
        return m;
    }
}

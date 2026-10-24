package np.groupexpenses.outing;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.expense.ExpenseAccess;
import np.groupexpenses.expense.ExpenseService;
import np.groupexpenses.expense.ExpenseShare;
import np.groupexpenses.expense.Repos.ExpenseRepository;
import np.groupexpenses.expense.Repos.ShareRepository;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.payment.Ledger;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.payment.PaymentRepos.ClaimRepository;
import np.groupexpenses.user.UserLookup;
import np.groupexpenses.user.UserSummary;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.*;

@Service
@RequiredArgsConstructor
public class OutingService {
    static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");
    static final DateTimeFormatter WHEN = DateTimeFormatter.ofPattern("EEE d MMM, h:mm a").withZone(NEPAL);

    private final OutingRepository outings;
    private final RsvpRepository rsvps;
    private final GroupAccess access;
    private final ChatService chat;
    private final MessageRepository messages;
    private final ActivityService activity;
    private final UserLookup users;
    private final ExpenseRepository expenses;
    private final ShareRepository shares;
    private final ClaimRepository claims;
    private final ExpenseService expenseService;
    private final ExpenseAccess expenseAccess;

    public record OutingInput(String title, String activityType, Instant startAt, Instant endAt, String location, String mapLink,
                              Long budgetPerPersonMinor, String notes, List<Long> inviteeIds, String changeNote) {}

    public record RepeatInput(String title, Instant startAt, Instant endAt, String location, boolean sameParticipants) {}

    // ------------------------------------------------------------------ create / edit

    @Transactional
    public Map<String, Object> create(Long userId, Long groupId, OutingInput in) {
        access.requireActive(groupId, userId);
        Group g = access.group(groupId);
        if (g.getArchivedAt() != null) throw ApiException.conflict("GROUP_ARCHIVED", "This group is archived.");
        Outing o = new Outing();
        o.setGroupId(groupId);
        o.setOrganiserId(userId);
        apply(o, in);
        o = outings.save(o);
        List<Long> invitees = in.inviteeIds() == null || in.inviteeIds().isEmpty() ? access.activeMemberIds(groupId) : in.inviteeIds();
        Set<Long> all = new LinkedHashSet<>(invitees);
        all.add(userId);
        for (Long u : all) {
            if (!access.isActive(groupId, u)) continue;
            Rsvp r = new Rsvp();
            r.setOutingId(o.getId());
            r.setUserId(u);
            r.setResponse(u.equals(userId) ? Rsvp.Response.GOING : Rsvp.Response.INVITED);
            rsvps.save(r);
            if (!u.equals(userId)) {
                activity.notify(u, "PLANS", "RSVP", "Are you going to " + o.getTitle() + "?",
                        WHEN.format(o.getStartAt()) + (o.getLocation() == null ? "" : " · " + o.getLocation()) + " · planned by " + users.get(userId).firstName(),
                        groupId, userId, "OUTING", o.getId(), true);
            }
        }
        chat.postCard(groupId, null, userId, Message.Kind.PLAN, o.getId(), o.getTitle());
        return detail(userId, o.getId());
    }

    @Transactional
    public Map<String, Object> update(Long userId, Long outingId, OutingInput in) {
        Outing o = requireOuting(outingId, userId);
        requireOrganiserOrManager(o, userId);
        if (o.getStatus() == Outing.Status.ARCHIVED || o.getStatus() == Outing.Status.CANCELLED) {
            throw ApiException.conflict("STATE", "Reopen this outing before editing it.");
        }
        Instant oldStart = o.getStartAt();
        String oldLoc = o.getLocation();
        apply(o, in);
        o.setUpdatedAt(Instant.now());
        outings.save(o);
        List<String> changes = new ArrayList<>();
        if (!Objects.equals(oldStart, o.getStartAt())) changes.add("time is now " + WHEN.format(o.getStartAt()));
        if (!Objects.equals(oldLoc, o.getLocation())) changes.add("place is now " + (o.getLocation() == null ? "TBD" : o.getLocation()));
        if (!changes.isEmpty() || (in.changeNote() != null && !in.changeNote().isBlank())) {
            String text = users.get(userId).firstName() + " updated " + o.getTitle() + (changes.isEmpty() ? "" : ": " + String.join(", ", changes))
                    + (in.changeNote() == null || in.changeNote().isBlank() ? "" : ". \"" + in.changeNote().trim() + "\"");
            chat.system(o.getGroupId(), o.getId(), text, userId);
            for (Rsvp r : rsvps.findByOutingId(o.getId())) {
                if (r.getUserId().equals(userId) || r.getResponse() == Rsvp.Response.NOT_GOING) continue;
                activity.notify(r.getUserId(), "PLANS", "PLAN_CHANGED", o.getTitle() + " was updated", text, o.getGroupId(), userId, "OUTING", o.getId(), false);
            }
        }
        return detail(userId, o.getId());
    }

    private void apply(Outing o, OutingInput in) {
        if (in.title() == null || in.title().isBlank()) throw ApiException.bad("TITLE_REQUIRED", "Give the plan a name.");
        if (in.title().trim().length() > 80) throw ApiException.bad("TITLE_TOO_LONG", "Keep the name under 80 characters.");
        if (in.startAt() == null) throw ApiException.bad("DATE_REQUIRED", "Choose a date and time.");
        if (in.endAt() != null && in.endAt().isBefore(in.startAt())) throw ApiException.bad("DATE_RANGE", "The end can't be before the start.");
        if (in.budgetPerPersonMinor() != null && in.budgetPerPersonMinor() < 0) throw ApiException.bad("BUDGET_INVALID", "Budget can't be negative.");
        o.setTitle(in.title().trim());
        o.setActivityType(in.activityType() == null ? "OTHER" : in.activityType());
        o.setStartAt(in.startAt());
        o.setEndAt(in.endAt());
        o.setLocation(blankToNull(in.location()));
        o.setMapLink(blankToNull(in.mapLink()));
        o.setBudgetPerPersonMinor(in.budgetPerPersonMinor());
        o.setNotes(blankToNull(in.notes()));
    }

    @Transactional
    public Map<String, Object> rsvp(Long userId, Long outingId, String response) {
        Outing o = requireOuting(outingId, userId);
        if (o.getStatus() == Outing.Status.CANCELLED || o.getStatus() == Outing.Status.ARCHIVED) {
            throw ApiException.conflict("STATE", "This plan is " + o.getStatus().name().toLowerCase() + ".");
        }
        Rsvp.Response resp = Rsvp.Response.valueOf(response);
        if (resp == Rsvp.Response.INVITED) throw ApiException.bad("RSVP_INVALID", "Choose Going, Maybe or Not going.");
        Rsvp r = rsvps.findByOutingIdAndUserId(outingId, userId).orElseGet(() -> {
            Rsvp n = new Rsvp();
            n.setOutingId(outingId);
            n.setUserId(userId);
            return n;
        });
        r.setResponse(resp);
        r.setUpdatedAt(Instant.now());
        rsvps.save(r);
        activity.resolveFor(userId, "OUTING", outingId, "RSVP");
        if (!userId.equals(o.getOrganiserId())) {
            String label = switch (resp) { case GOING -> "is going to"; case MAYBE -> "might go to"; default -> "can't make"; };
            activity.notify(o.getOrganiserId(), "PLANS", "RSVP_CHANGED", users.get(userId).firstName() + " " + label + " " + o.getTitle(),
                    null, o.getGroupId(), userId, "OUTING", o.getId(), false);
        }
        return detail(userId, outingId);
    }

    @Transactional
    public Map<String, Object> cancel(Long userId, Long outingId, String reason) {
        Outing o = requireOuting(outingId, userId);
        requireOrganiserOrManager(o, userId);
        if (o.getStatus() == Outing.Status.CANCELLED) return detail(userId, outingId);
        o.setStatus(Outing.Status.CANCELLED);
        o.setStatusReason(blankToNull(reason));
        outings.save(o);
        activity.resolve("OUTING", o.getId(), "RSVP");
        boolean hasCosts = expenses.findByOutingIdOrderByExpenseDateAscIdAsc(o.getId()).stream().anyMatch(Expense::isLive);
        String text = users.get(userId).firstName() + " cancelled " + o.getTitle() + (reason == null || reason.isBlank() ? "" : ": \"" + reason.trim() + "\"")
                + (hasCosts ? ". Bills already added can still be paid." : "");
        chat.system(o.getGroupId(), o.getId(), text, userId);
        for (Rsvp r : rsvps.findByOutingId(o.getId())) {
            if (!r.getUserId().equals(userId)) {
                activity.notify(r.getUserId(), "PLANS", "PLAN_CANCELLED", o.getTitle() + " was cancelled", text, o.getGroupId(), userId, "OUTING", o.getId(), false);
            }
        }
        return detail(userId, outingId);
    }

    @Transactional
    public Map<String, Object> archive(Long userId, Long outingId, boolean acknowledgeOutstanding) {
        Outing o = requireOuting(outingId, userId);
        requireOrganiserOrManager(o, userId);
        long outstanding = outstandingTotal(o);
        if (outstanding > 0 && !acknowledgeOutstanding) {
            throw ApiException.conflict("OUTSTANDING_EXISTS",
                    Money.format(outstanding) + " is still unpaid on this outing. Archiving keeps those bills open: people can still pay "
                            + "and confirm, and they stay on Home.", Map.of("outstanding", outstanding));
        }
        o.setStatus(Outing.Status.ARCHIVED);
        o.setStatusReason(outstanding > 0 ? "Archived with " + Money.format(outstanding) + " unpaid" : "Archived, all paid");
        outings.save(o);
        chat.system(o.getGroupId(), o.getId(), users.get(userId).firstName() + " archived " + o.getTitle() + ". Bills and history stay available.", userId);
        return detail(userId, outingId);
    }

    @Transactional
    public Map<String, Object> reopen(Long userId, Long outingId) {
        Outing o = requireOuting(outingId, userId);
        requireOrganiserOrManager(o, userId);
        boolean hasBills = expenses.findByOutingIdOrderByExpenseDateAscIdAsc(o.getId()).stream().anyMatch(Expense::isLive);
        o.setStatus(hasBills ? Outing.Status.SETTLING : Outing.Status.PLANNED);
        o.setStatusReason(null);
        outings.save(o);
        return detail(userId, outingId);
    }

    @Transactional
    public Map<String, Object> pin(Long userId, Long outingId, String note) {
        Outing o = requireOuting(outingId, userId);
        requireOrganiserOrManager(o, userId);
        o.setPinnedNote(blankToNull(note));
        o.setPinnedBy(userId);
        outings.save(o);
        if (o.getPinnedNote() != null) chat.system(o.getGroupId(), o.getId(), users.get(userId).firstName() + " pinned: " + o.getPinnedNote(), userId);
        return detail(userId, outingId);
    }

    /** Creates a fresh plan. Nothing financial is copied: no bills, payments or receipts. */
    @Transactional
    public Map<String, Object> repeat(Long userId, Long outingId, RepeatInput in) {
        Outing src = requireOuting(outingId, userId);
        List<Long> invitees = in.sameParticipants()
                ? rsvps.findByOutingId(src.getId()).stream().filter(r -> r.getResponse() == Rsvp.Response.GOING)
                    .map(Rsvp::getUserId).filter(u -> access.isActive(src.getGroupId(), u)).toList()
                : null;
        OutingInput oi = new OutingInput(in.title() == null ? src.getTitle() : in.title(), src.getActivityType(), in.startAt(), in.endAt(),
                in.location() == null ? src.getLocation() : in.location(), src.getMapLink(), src.getBudgetPerPersonMinor(), null, invitees, null);
        Map<String, Object> created = create(userId, src.getGroupId(), oi);
        Outing o = outings.findById((Long) created.get("id")).orElseThrow();
        o.setRepeatedFromId(src.getId());
        outings.save(o);
        created.put("repeatedFrom", Map.of("id", src.getId(), "title", src.getTitle()));
        return created;
    }

    // ------------------------------------------------------------------ views

    public List<Map<String, Object>> list(Long userId, Long groupId) {
        access.requireActive(groupId, userId);
        return outings.findByGroupIdOrderByStartAtDesc(groupId).stream().map(o -> card(userId, o)).toList();
    }

    public Map<String, Object> card(Long userId, Outing o) {
        List<Rsvp> rs = rsvps.findByOutingId(o.getId());
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", o.getId());
        m.put("groupId", o.getGroupId());
        m.put("groupName", access.group(o.getGroupId()).getName());
        m.put("title", o.getTitle());
        m.put("activityType", o.getActivityType());
        m.put("startAt", o.getStartAt());
        m.put("endAt", o.getEndAt());
        m.put("location", o.getLocation());
        m.put("status", effectiveStatus(o));
        m.put("organiser", users.summary(o.getOrganiserId()));
        m.put("goingCount", rs.stream().filter(r -> r.getResponse() == Rsvp.Response.GOING).count());
        m.put("maybeCount", rs.stream().filter(r -> r.getResponse() == Rsvp.Response.MAYBE).count());
        m.put("myRsvp", rs.stream().filter(r -> r.getUserId().equals(userId)).map(r -> r.getResponse().name()).findFirst().orElse(null));
        m.put("budgetPerPerson", o.getBudgetPerPersonMinor());
        // Only bills this person may see count toward what they're shown.
        List<Expense> ex = expenses.findByOutingIdOrderByExpenseDateAscIdAsc(o.getId()).stream()
                .filter(Expense::isLive).filter(e -> expenseAccess.canView(e, userId)).toList();
        m.put("expenseCount", ex.size());
        m.put("expenseTotal", ex.stream().mapToLong(Expense::getTotalMinor).sum());
        m.put("outstanding", ex.stream().mapToLong(e -> Ledger.payerSummary(e, shares.findByExpenseIdOrderByPosition(e.getId()),
                claims.findByExpenseIdOrderByIdAsc(e.getId())).outstanding()).sum());
        return m;
    }

    public String effectiveStatus(Outing o) {
        if (o.getStatus() == Outing.Status.PLANNED && o.getStartAt() != null && o.getStartAt().isBefore(Instant.now())) return "ACTIVE";
        return o.getStatus().name();
    }

    public Map<String, Object> detail(Long userId, Long outingId) {
        Outing o = requireOuting(outingId, userId);
        Map<String, Object> m = new LinkedHashMap<>(card(userId, o));
        m.put("mapLink", o.getMapLink());
        m.put("notes", o.getNotes());
        m.put("pinnedNote", o.getPinnedNote());
        m.put("pinnedBy", o.getPinnedBy() == null ? null : users.summary(o.getPinnedBy()));
        m.put("statusReason", o.getStatusReason());
        m.put("repeatedFromId", o.getRepeatedFromId());
        List<Map<String, Object>> people = new ArrayList<>();
        for (Rsvp r : rsvps.findByOutingId(o.getId())) {
            people.add(Map.of("user", users.summary(r.getUserId()), "response", r.getResponse().name(),
                    "isOrganiser", r.getUserId().equals(o.getOrganiserId())));
        }
        people.sort(Comparator.comparing(p -> ((String) p.get("response"))));
        m.put("people", people);
        m.put("discussionCount", messages.countByOutingIdAndDeletedAtIsNull(o.getId()));
        Instant joined = access.membership(o.getGroupId(), userId).map(Membership::getJoinedAt).orElse(Instant.now());
        messages.findTop100ByOutingIdAndCreatedAtAfterOrderByIdDesc(o.getId(), joined).stream().findFirst()
                .ifPresent(msg -> m.put("latestUpdate", Map.of("text", msg.getKind() == Message.Kind.TEXT || msg.getKind() == Message.Kind.SYSTEM
                        ? (msg.getSenderId() == null ? "" : users.get(msg.getSenderId()).firstName() + ": ") + (msg.getDeletedAt() != null ? "Message deleted" : msg.getBody())
                        : msg.getBody(), "at", msg.getCreatedAt())));
        List<Map<String, Object>> exCards = new ArrayList<>();
        for (Expense e : expenses.findByOutingIdOrderByExpenseDateAscIdAsc(o.getId())) {
            if (expenseAccess.canView(e, userId)) exCards.add(expenseService.card(userId, e));
        }
        m.put("expenses", exCards);
        Membership me = access.membership(o.getGroupId(), userId).orElseThrow();
        boolean canManage = me.isActive() && (me.canManage() || userId.equals(o.getOrganiserId()));
        m.put("canManage", canManage);
        m.put("isOrganiser", userId.equals(o.getOrganiserId()));
        m.put("summary", summary(userId, o));
        return m;
    }

    /** O06: total spent, my personal cost, repayments. Pending is shown as a subset of outstanding. */
    public Map<String, Object> summary(Long userId, Outing o) {
        long totalSpent = 0, myCost = 0, repaidToMe = 0, iRepaid = 0, owedToMe = 0, iOwe = 0, pendingToMe = 0, myPending = 0;
        Map<Long, long[]> perPerson = new LinkedHashMap<>(); // userId → [confirmed, outstanding, pending]
        Map<Long, List<Long>> payments = new LinkedHashMap<>();
        long visibleOutstanding = 0;
        for (Expense e : expenses.findByOutingIdOrderByExpenseDateAscIdAsc(o.getId())) {
            if (!e.isLive() || !expenseAccess.canView(e, userId)) continue;
            List<ExpenseShare> sh = shares.findByExpenseIdOrderByPosition(e.getId());
            List<PaymentClaim> cl = claims.findByExpenseIdOrderByIdAsc(e.getId());
            totalSpent += e.getTotalMinor();
            visibleOutstanding += Ledger.payerSummary(e, sh, cl).outstanding();
            myCost += sh.stream().filter(s -> s.getUserId().equals(userId)).mapToLong(ExpenseShare::getAmountMinor).sum();
            if (userId.equals(e.getPayerId())) {
                for (Long u : Ledger.participantsAndClaimants(sh, cl)) {
                    if (u.equals(userId)) continue;
                    Ledger.Position p = Ledger.position(e, sh, cl, u);
                    repaidToMe += p.confirmed();
                    owedToMe += p.outstanding();
                    pendingToMe += Math.min(p.pending(), p.outstanding());
                    long[] a = perPerson.computeIfAbsent(u, k -> new long[3]);
                    a[0] += p.confirmed(); a[1] += p.outstanding(); a[2] += Math.min(p.pending(), p.outstanding());
                    for (PaymentClaim c : cl) {
                        if (c.getStatus() == PaymentClaim.Status.CONFIRMED && c.getKind() == PaymentClaim.Kind.PAYMENT && c.getSenderId().equals(u)) {
                            payments.computeIfAbsent(u, k -> new ArrayList<>()).add(c.getAmountMinor());
                        }
                    }
                }
            } else if (sh.stream().anyMatch(s -> s.getUserId().equals(userId))) {
                Ledger.Position p = Ledger.position(e, sh, cl, userId);
                iRepaid += p.confirmed();
                iOwe += p.outstanding();
                myPending += Math.min(p.pending(), p.outstanding());
            }
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("totalSpent", totalSpent);
        m.put("myPersonalCost", myCost);
        m.put("repaidToMe", repaidToMe);
        m.put("owedToMe", owedToMe);
        m.put("pendingToMe", pendingToMe);
        m.put("iRepaid", iRepaid);
        m.put("iOwe", iOwe);
        m.put("myPending", myPending);
        m.put("allSettled", totalSpent > 0 && visibleOutstanding == 0);
        List<Map<String, Object>> rows = new ArrayList<>();
        perPerson.forEach((u, a) -> {
            List<Long> parts = payments.getOrDefault(u, List.of());
            rows.add(Map.of("user", users.summary(u), "confirmed", a[0], "outstanding", a[1], "pending", a[2],
                    "breakdown", parts.size() > 1 ? String.join(" + ", parts.stream().map(Money::format).toList()) : ""));
        });
        m.put("people", rows);
        return m;
    }

    public long outstandingTotal(Outing o) {
        long total = 0;
        for (Expense e : expenses.findByOutingIdOrderByExpenseDateAscIdAsc(o.getId())) {
            if (!e.isLive()) continue;
            total += Ledger.payerSummary(e, shares.findByExpenseIdOrderByPosition(e.getId()), claims.findByExpenseIdOrderByIdAsc(e.getId())).outstanding();
        }
        return total;
    }

    /**
     * Plain-text export of an outing for sharing via the system share sheet. Excludes payment proofs,
     * references and banking details; names and amounts can be switched off.
     */
    public String export(Long userId, Long outingId, boolean includeNames, boolean includeRepayments) {
        Outing o = requireOuting(outingId, userId);
        StringBuilder sb = new StringBuilder();
        sb.append(o.getTitle()).append('\n');
        sb.append(access.group(o.getGroupId()).getName()).append(" · ").append(WHEN.format(o.getStartAt()));
        if (o.getLocation() != null) sb.append(" · ").append(o.getLocation());
        sb.append("\n\n");
        long total = 0;
        Map<Long, String> alias = new HashMap<>();
        for (Expense e : expenses.findByOutingIdOrderByExpenseDateAscIdAsc(o.getId())) {
            if (!e.isLive() || !expenseAccess.canView(e, userId)) continue;
            total += e.getTotalMinor();
            sb.append("• ").append(e.getTitle()).append(" — ").append(Money.format(e.getTotalMinor()))
                    .append(", paid by ").append(name(e.getPayerId(), includeNames, alias)).append('\n');
            for (ExpenseShare s : shares.findByExpenseIdOrderByPosition(e.getId())) {
                sb.append("    ").append(name(s.getUserId(), includeNames, alias)).append(": ").append(Money.format(s.getAmountMinor()));
                if (includeRepayments && !s.getUserId().equals(e.getPayerId())
                        && (userId.equals(e.getPayerId()) || userId.equals(s.getUserId()))) {
                    Ledger.Position p = Ledger.position(e, shares.findByExpenseIdOrderByPosition(e.getId()), claims.findByExpenseIdOrderByIdAsc(e.getId()), s.getUserId());
                    sb.append(p.outstanding() == 0 ? " (paid)" : " (" + Money.format(p.outstanding()) + " left to pay)");
                }
                sb.append('\n');
            }
        }
        sb.append("\nTotal spent: ").append(Money.format(total)).append('\n');
        sb.append("Exported from Jhamgat. Payment proofs and bank details are not included.\n");
        return sb.toString();
    }

    private String name(Long id, boolean include, Map<Long, String> alias) {
        if (include) return users.get(id).getName();
        return alias.computeIfAbsent(id, k -> "Person " + (char) ('A' + alias.size()));
    }

    // ------------------------------------------------------------------ helpers

    Outing requireOuting(Long outingId, Long userId) {
        Outing o = outings.findById(outingId).orElseThrow(() -> ApiException.notFound("Outing"));
        Membership m = access.membership(o.getGroupId(), userId).orElseThrow(() -> ApiException.notFound("Outing"));
        if (!m.isActive()) throw ApiException.notFound("Outing");
        return o;
    }

    private void requireOrganiserOrManager(Outing o, Long userId) {
        Membership m = access.requireActive(o.getGroupId(), userId);
        if (!userId.equals(o.getOrganiserId()) && !m.canManage()) {
            throw ApiException.forbidden("Only the organiser or a group admin can change this plan.");
        }
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }

    public List<UserSummary> attendees(Long outingId) {
        return rsvps.findByOutingId(outingId).stream().filter(r -> r.getResponse() == Rsvp.Response.GOING).map(r -> users.summary(r.getUserId())).toList();
    }
}

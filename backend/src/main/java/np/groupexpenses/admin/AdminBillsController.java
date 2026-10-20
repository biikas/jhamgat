package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.expense.*;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.group.Group;
import np.groupexpenses.outing.Outing;
import np.groupexpenses.payment.ClaimEvent;
import np.groupexpenses.payment.Ledger;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.support.SupportEntities.SupportTicket;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;

import java.util.*;

/**
 * Bills and payments. Read-only by design: the panel can't create, edit or void a bill, and can't
 * confirm, reverse or change a payment. Only the people involved can, in the app.
 */
@Controller
@RequestMapping("/admin")
@RequiredArgsConstructor
public class AdminBillsController {
    private final AdminQueries q;
    private final AdminLookups lookups;
    private final AdminAuditService audit;
    private final FileService files;

    @GetMapping("/bills")
    public String bills(@RequestParam(required = false) String q, @RequestParam(required = false) String status,
                        @RequestParam(required = false) String category, @RequestParam(required = false) Long groupId,
                        @RequestParam(required = false) Long userId, @RequestParam(defaultValue = "0") int page, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter();
        Long id = AdminQueries.asLong(q);
        if (id != null) f.and("e.id = :id", "id", id);
        else f.and("(lower(e.title) like :q or lower(e.merchant) like :q)", "q", AdminQueries.like(q));
        if ("NEEDS_REVIEW".equals(status)) f.and("e.reviewFlag = :rf", "rf", Expense.ReviewFlag.NEEDS_REVIEW);
        else if (status != null && !status.isBlank()) f.and("e.status = :st", "st", Expense.Status.valueOf(status));
        f.and("e.category = :cat", "cat", category);
        f.and("e.groupId = :g", "g", groupId);
        f.and("(e.payerId = :u or e.id in (select s.expenseId from ExpenseShare s where s.userId = :u))", "u", userId);

        Paged<Expense> p = this.q.page(Expense.class, "e", "from Expense e" + f.where(), "e.id desc", f.params(), page);
        List<Long> ids = p.items().stream().map(Expense::getId).toList();
        model.addAttribute("page", p);
        model.addAttribute("shareCount", this.q.longMap("select s.expenseId, count(s) from ExpenseShare s where s.expenseId in :ids group by s.expenseId", ids));
        model.addAttribute("users", lookups.users(AdminLookups.ids(p.items(), Expense::getPayerId)));
        model.addAttribute("groups", lookups.groups(AdminLookups.ids(p.items(), Expense::getGroupId)));
        model.addAttribute("categories", this.q.list("select distinct e.category from Expense e where e.category is not null order by e.category", String.class, Map.of()));
        model.addAttribute("statuses", Expense.Status.values());
        model.addAttribute("filteredValue", this.q.count("select coalesce(sum(e.totalMinor), 0) from Expense e" + f.where(), f.params()));
        model.addAttribute("q", q);
        model.addAttribute("status", status);
        model.addAttribute("category", category);
        model.addAttribute("groupId", groupId);
        model.addAttribute("userId", userId);
        return "admin/bills";
    }

    @GetMapping("/bills/{id}")
    public String bill(@PathVariable Long id, Model model) {
        Expense e = Optional.ofNullable(q.find(Expense.class, id)).orElseThrow(() -> new AdminNotFound("Bill #" + id));
        Map<String, Object> byBill = Map.of("e", id);
        List<ExpenseShare> shares = q.list("select s from ExpenseShare s where s.expenseId = :e order by s.position", ExpenseShare.class, byBill);
        List<PaymentClaim> claims = q.list("select c from PaymentClaim c where c.expenseId = :e order by c.id", PaymentClaim.class, byBill);
        List<ClaimEvent> events = claims.isEmpty() ? List.of()
                : q.list("select x from ClaimEvent x where x.claimId in :ids order by x.id", ClaimEvent.class,
                Map.of("ids", claims.stream().map(PaymentClaim::getId).toList()));
        List<ExpenseRevision> revisions = q.list("select r from ExpenseRevision r where r.expenseId = :e order by r.id", ExpenseRevision.class, byBill);
        List<SplitQuestion> questions = q.list("select x from SplitQuestion x where x.expenseId = :e order by x.id", SplitQuestion.class, byBill);
        List<Adjustment> adjustments = q.list("select a from Adjustment a where a.expenseId = :e order by a.id", Adjustment.class, byBill);
        List<SupportTicket> tickets = q.list("select t from SupportTicket t where t.expenseId = :e or t.claimId in (select c.id from PaymentClaim c where c.expenseId = :e) order by t.id desc",
                SupportTicket.class, byBill);

        Map<Long, Ledger.Position> positions = new LinkedHashMap<>();
        for (Long u : Ledger.participantsAndClaimants(shares, claims)) {
            if (!u.equals(e.getPayerId())) positions.put(u, Ledger.position(e, shares, claims, u));
        }
        Set<Long> userIds = new HashSet<>(Ledger.participantsAndClaimants(shares, claims));
        userIds.add(e.getPayerId());
        userIds.add(e.getAuthorId());
        userIds.addAll(AdminLookups.ids(revisions, ExpenseRevision::getActorId));
        userIds.addAll(AdminLookups.ids(questions, SplitQuestion::getAskerId, SplitQuestion::getResponderId));
        userIds.addAll(AdminLookups.ids(adjustments, Adjustment::getProposerId));
        userIds.addAll(AdminLookups.ids(events, ClaimEvent::getActorId));

        model.addAttribute("bill", e);
        model.addAttribute("group", q.find(Group.class, e.getGroupId()));
        model.addAttribute("plan", q.find(Outing.class, e.getOutingId()));
        model.addAttribute("shares", shares);
        model.addAttribute("positions", positions);
        model.addAttribute("summary", Ledger.payerSummary(e, shares, claims));
        model.addAttribute("claims", claims);
        model.addAttribute("events", events);
        model.addAttribute("revisions", revisions);
        model.addAttribute("questions", questions);
        model.addAttribute("adjustments", adjustments);
        model.addAttribute("tickets", tickets);
        model.addAttribute("consent", tickets.stream().anyMatch(SupportTicket::isConsentToViewRecords));
        model.addAttribute("users", lookups.users(userIds));
        return "admin/bill";
    }

    @GetMapping("/payments")
    public String payments(@RequestParam(required = false) String status, @RequestParam(required = false) String kind,
                           @RequestParam(required = false) String flagged, @RequestParam(required = false) Long userId,
                           @RequestParam(defaultValue = "0") int page, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter();
        if (status != null && !status.isBlank()) f.and("c.status = :st", "st", PaymentClaim.Status.valueOf(status));
        if (kind != null && !kind.isBlank()) f.and("c.kind = :k", "k", PaymentClaim.Kind.valueOf(kind));
        if ("yes".equals(flagged)) f.and("c.flaggedAt is not null");
        f.and("(c.senderId = :u or c.recipientId = :u)", "u", userId);
        Paged<PaymentClaim> p = q.page(PaymentClaim.class, "c", "from PaymentClaim c" + f.where(), "c.id desc", f.params(), page);
        Set<Long> expenseIds = AdminLookups.ids(p.items(), PaymentClaim::getExpenseId);
        Map<Long, Expense> bills = new HashMap<>();
        if (!expenseIds.isEmpty()) {
            q.list("select e from Expense e where e.id in :ids", Expense.class, Map.of("ids", expenseIds)).forEach(e -> bills.put(e.getId(), e));
        }
        model.addAttribute("page", p);
        model.addAttribute("bills", bills);
        model.addAttribute("users", lookups.users(AdminLookups.ids(p.items(), PaymentClaim::getSenderId, PaymentClaim::getRecipientId)));
        model.addAttribute("statuses", PaymentClaim.Status.values());
        model.addAttribute("filteredValue", q.count("select coalesce(sum(c.amountMinor), 0) from PaymentClaim c" + f.where(), f.params()));
        model.addAttribute("status", status);
        model.addAttribute("kind", kind);
        model.addAttribute("flagged", flagged);
        model.addAttribute("userId", userId);
        return "admin/payments";
    }

    /**
     * Receipts and payment proofs are private. Super admins can open them; support staff only when the user
     * gave consent in a support ticket about that bill. Every opening is written to the audit log.
     */
    @GetMapping("/bills/{billId}/files/{fileId}")
    public ResponseEntity<byte[]> file(@PathVariable Long billId, @PathVariable Long fileId,
                                       @AuthenticationPrincipal AdminPrincipal me) {
        Expense e = Optional.ofNullable(q.find(Expense.class, billId)).orElseThrow(() -> new AdminNotFound("Bill #" + billId));
        boolean belongs = fileId.equals(e.getReceiptFileId()) || q.count(
                "select count(c) from PaymentClaim c where c.expenseId = :e and c.proofFileId = :f", Map.of("e", billId, "f", fileId)) > 0;
        if (!belongs) throw new AdminNotFound("File #" + fileId);
        boolean consent = q.count("select count(t) from SupportTicket t where t.consentToViewRecords = true and (t.expenseId = :e or t.claimId in (select c.id from PaymentClaim c where c.expenseId = :e))",
                Map.of("e", billId)) > 0;
        if (!me.isSuperAdmin() && !consent) {
            throw new org.springframework.security.access.AccessDeniedException("No consent to view this file");
        }
        StoredFile f = files.get(fileId);
        audit.log("FILE_VIEWED", "BILL", billId, f.getPurpose() + " file #" + fileId + (consent ? " (user consent)" : " (super admin)"));
        return ResponseEntity.ok()
                .contentType(MediaType.parseMediaType(f.getContentType()))
                .cacheControl(CacheControl.noStore())
                .header("Content-Disposition", "inline")
                .header("X-Content-Type-Options", "nosniff")
                .body(files.read(f));
    }
}

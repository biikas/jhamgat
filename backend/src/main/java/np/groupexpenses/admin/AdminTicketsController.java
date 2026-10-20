package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminAuditRepository;
import np.groupexpenses.admin.AdminRepos.AdminUserRepository;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.support.SupportEntities.SupportTicket;
import np.groupexpenses.support.SupportEntities.TicketRepository;
import np.groupexpenses.user.User;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.Instant;
import java.util.*;

/** Help requests from the app (payments, QR, uploads, other) and account-recovery requests. */
@Controller
@RequestMapping("/admin/tickets")
@RequiredArgsConstructor
public class AdminTicketsController {
    static final List<String> OPEN = List.of("RECEIVED", "IN_PROGRESS", "WAITING_ON_USER");
    static final List<String> STATUSES = List.of("RECEIVED", "IN_PROGRESS", "WAITING_ON_USER", "RESOLVED", "CLOSED");
    static final List<String> CATEGORIES = List.of("PAYMENT", "ACCOUNT_RECOVERY", "QR", "UPLOAD", "OTHER");

    private final AdminQueries q;
    private final AdminLookups lookups;
    private final TicketRepository tickets;
    private final AdminUserRepository admins;
    private final AdminAuditService audit;
    private final AdminAuditRepository auditLog;

    @GetMapping
    public String list(@RequestParam(required = false, defaultValue = "open") String status, @RequestParam(required = false) String category,
                       @RequestParam(required = false) String q, @RequestParam(defaultValue = "0") int page, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter();
        if ("open".equals(status)) f.and("t.status in :st", "st", OPEN);
        else if (STATUSES.contains(status)) f.and("t.status = :st", "st", status);
        f.and("t.category = :c", "c", category);
        f.and("(lower(t.reference) like :q or lower(t.subject) like :q or lower(t.body) like :q or t.contactPhone like :q)", "q", AdminQueries.like(q));
        Paged<SupportTicket> p = this.q.page(SupportTicket.class, "t", "from SupportTicket t" + f.where(), "t.id desc", f.params(), page);
        model.addAttribute("page", p);
        model.addAttribute("users", lookups.users(AdminLookups.ids(p.items(), SupportTicket::getUserId)));
        model.addAttribute("statuses", STATUSES);
        model.addAttribute("categories", CATEGORIES);
        model.addAttribute("status", status);
        model.addAttribute("category", category);
        model.addAttribute("q", q);
        return "admin/tickets";
    }

    @GetMapping("/{id}")
    public String detail(@PathVariable Long id, Model model) {
        SupportTicket t = tickets.findById(id).orElseThrow(() -> new AdminNotFound("Ticket #" + id));
        PaymentClaim claim = q.find(PaymentClaim.class, t.getClaimId());
        Long billId = t.getExpenseId() != null ? t.getExpenseId() : claim == null ? null : claim.getExpenseId();
        Set<Long> userIds = new HashSet<>();
        if (t.getUserId() != null) userIds.add(t.getUserId());
        if (claim != null) { userIds.add(claim.getSenderId()); userIds.add(claim.getRecipientId()); }
        model.addAttribute("ticket", t);
        model.addAttribute("account", q.find(User.class, t.getUserId()));
        model.addAttribute("claim", claim);
        model.addAttribute("bill", q.find(Expense.class, billId));
        model.addAttribute("handler", t.getHandledBy() == null ? null : admins.findById(t.getHandledBy()).orElse(null));
        model.addAttribute("matches", t.getContactPhone() == null ? List.of()
                : q.list("select u from User u where u.phone = :p", User.class, Map.of("p", t.getContactPhone())));
        model.addAttribute("users", lookups.users(userIds));
        model.addAttribute("statuses", STATUSES);
        model.addAttribute("history", auditLog.findTop20ByTargetTypeAndTargetIdOrderByIdDesc("TICKET", id));
        return "admin/ticket";
    }

    @PostMapping("/{id}")
    @Transactional
    public String update(@PathVariable Long id, @RequestParam String status, @RequestParam(required = false) String reply,
                         @RequestParam(required = false) String internalNote, @AuthenticationPrincipal AdminPrincipal me,
                         RedirectAttributes flash) {
        SupportTicket t = tickets.findById(id).orElseThrow(() -> new AdminNotFound("Ticket #" + id));
        if (!STATUSES.contains(status)) throw new IllegalArgumentException("Unknown status");
        List<String> changes = new ArrayList<>();
        if (!status.equals(t.getStatus())) changes.add(t.getStatus() + " → " + status);
        t.setStatus(status);
        if (reply != null && !reply.isBlank() && !reply.trim().equals(t.getAdminReply())) {
            t.setAdminReply(trim(reply, 2000));
            t.setRepliedAt(Instant.now());
            changes.add("reply sent");
        }
        String note = internalNote == null ? null : trim(internalNote, 2000);
        if (!Objects.equals(note == null || note.isBlank() ? null : note, t.getInternalNote())) {
            t.setInternalNote(note == null || note.isBlank() ? null : note);
            changes.add("internal note");
        }
        t.setHandledBy(me.id());
        t.setUpdatedAt(Instant.now());
        tickets.save(t);
        if (!changes.isEmpty()) audit.log("TICKET_UPDATED", "TICKET", id, String.join(", ", changes));
        flash.addFlashAttribute("ok", changes.isEmpty() ? "Nothing changed." : "Ticket updated" + (changes.contains("reply sent") ? "; the reply is visible to the user in the app." : "."));
        return "redirect:/admin/tickets/" + id;
    }

    private static String trim(String s, int n) {
        String t = s.trim();
        return t.length() <= n ? t : t.substring(0, n);
    }
}

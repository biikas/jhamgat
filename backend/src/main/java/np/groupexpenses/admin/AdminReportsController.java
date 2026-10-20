package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminAuditRepository;
import np.groupexpenses.chat.Message;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.profile.ReceivingProfile;
import np.groupexpenses.support.SupportEntities.ContentReport;
import np.groupexpenses.support.SupportEntities.ReportRepository;
import np.groupexpenses.user.User;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.Instant;
import java.util.*;

/** Things people reported in the app: messages, users, payment QR codes and bills. */
@Controller
@RequestMapping("/admin/reports")
@RequiredArgsConstructor
public class AdminReportsController {
    /** Still needs someone. */
    static final List<String> OPEN = List.of("OPEN", "REVIEWING");
    static final List<String> STATUSES = List.of("OPEN", "REVIEWING", "ACTION_TAKEN", "DISMISSED");

    private final AdminQueries q;
    private final AdminLookups lookups;
    private final ReportRepository reports;
    private final MessageRepository messages;
    private final AdminAuditService audit;
    private final AdminAuditRepository auditLog;

    @GetMapping
    public String list(@RequestParam(required = false, defaultValue = "open") String status, @RequestParam(required = false) String type,
                       @RequestParam(defaultValue = "0") int page, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter();
        if ("open".equals(status)) f.and("r.status in :st", "st", OPEN);
        else if (STATUSES.contains(status)) f.and("r.status = :st", "st", status);
        f.and("r.targetType = :t", "t", type);
        Paged<ContentReport> p = q.page(ContentReport.class, "r", "from ContentReport r" + f.where(), "r.id desc", f.params(), page);
        model.addAttribute("page", p);
        model.addAttribute("users", lookups.users(AdminLookups.ids(p.items(), ContentReport::getReporterId,
                r -> "USER".equals(r.getTargetType()) ? r.getTargetId() : null)));
        model.addAttribute("statuses", STATUSES);
        model.addAttribute("status", status);
        model.addAttribute("type", type);
        return "admin/reports";
    }

    @GetMapping("/{id}")
    public String detail(@PathVariable Long id, Model model) {
        ContentReport r = reports.findById(id).orElseThrow(() -> new AdminNotFound("Report #" + id));
        Set<Long> userIds = new HashSet<>();
        userIds.add(r.getReporterId());
        // The reported thing, so the reviewer sees exactly what was reported (and only that).
        Long accountId = null;
        switch (r.getTargetType()) {
            case "MESSAGE" -> {
                Message m = q.find(Message.class, r.getTargetId());
                model.addAttribute("message", m);
                if (m != null) accountId = m.getSenderId();
            }
            case "USER" -> accountId = r.getTargetId();
            case "QR" -> {
                ReceivingProfile rp = q.find(ReceivingProfile.class, r.getTargetId());
                model.addAttribute("profile", rp);
                if (rp != null) accountId = rp.getUserId();
            }
            case "EXPENSE" -> {
                Expense e = q.find(Expense.class, r.getTargetId());
                model.addAttribute("bill", e);
                if (e != null) accountId = e.getAuthorId();
            }
            case "POST" -> {
                np.groupexpenses.community.CommunityEntities.Post post = q.find(np.groupexpenses.community.CommunityEntities.Post.class, r.getTargetId());
                model.addAttribute("post", post);
                if (post != null) accountId = post.getAuthorId();
            }
            case "COMMENT" -> {
                np.groupexpenses.community.CommunityEntities.PostComment c = q.find(np.groupexpenses.community.CommunityEntities.PostComment.class, r.getTargetId());
                model.addAttribute("postComment", c);
                if (c != null) accountId = c.getAuthorId();
            }
            default -> { }
        }
        if (accountId != null) userIds.add(accountId);
        model.addAttribute("report", r);
        model.addAttribute("accountId", accountId);
        model.addAttribute("account", accountId == null ? null : q.find(User.class, accountId));
        model.addAttribute("otherReports", accountId == null ? 0 : q.count(
                "select count(x) from ContentReport x where x.id <> :id and ((x.targetType = 'USER' and x.targetId = :u) or (x.targetType = 'MESSAGE' and x.targetId in (select m.id from Message m where m.senderId = :u)))",
                Map.of("id", id, "u", accountId)));
        model.addAttribute("users", lookups.users(userIds));
        model.addAttribute("statuses", STATUSES);
        model.addAttribute("history", auditLog.findTop20ByTargetTypeAndTargetIdOrderByIdDesc("REPORT", id));
        return "admin/report";
    }

    @PostMapping("/{id}")
    @Transactional
    public String update(@PathVariable Long id, @RequestParam String status, @RequestParam(required = false) String note,
                         @AuthenticationPrincipal AdminPrincipal me, RedirectAttributes flash) {
        ContentReport r = reports.findById(id).orElseThrow(() -> new AdminNotFound("Report #" + id));
        if (!STATUSES.contains(status)) throw new IllegalArgumentException("Unknown status");
        boolean closing = !OPEN.contains(status);
        if (closing && (note == null || note.isBlank())) {
            flash.addFlashAttribute("error", "Write a short note on what you decided before closing the report.");
            return "redirect:/admin/reports/" + id;
        }
        String old = r.getStatus();
        r.setStatus(status);
        if (note != null && !note.isBlank()) r.setResolutionNote(note.trim());
        r.setResolvedAt(closing ? Instant.now() : null);
        r.setResolvedBy(closing ? me.id() : null);
        reports.save(r);
        audit.log("REPORT_" + status, "REPORT", id, old + " → " + status + (note == null || note.isBlank() ? "" : ": " + note.trim()));
        flash.addFlashAttribute("ok", "Report updated.");
        return "redirect:/admin/reports/" + id;
    }

    /** Hides a reported chat message for everyone (soft delete, as if the sender deleted it). The record is kept. */
    @PostMapping("/{id}/remove-message")
    @Transactional
    public String removeMessage(@PathVariable Long id, RedirectAttributes flash) {
        ContentReport r = reports.findById(id).orElseThrow(() -> new AdminNotFound("Report #" + id));
        if (!"MESSAGE".equals(r.getTargetType())) throw new IllegalArgumentException("Not a message report");
        Message m = messages.findById(r.getTargetId()).orElseThrow(() -> new AdminNotFound("Message #" + r.getTargetId()));
        if (m.getDeletedAt() == null) {
            m.setDeletedAt(Instant.now());
            messages.save(m);
            audit.log("MESSAGE_REMOVED", "MESSAGE", m.getId(), "From report #" + id);
            audit.log("MESSAGE_REMOVED", "REPORT", id, "Message #" + m.getId() + " hidden from the chat");
        }
        flash.addFlashAttribute("ok", "Message removed from the chat. Close the report with a note when you're done.");
        return "redirect:/admin/reports/" + id;
    }
}

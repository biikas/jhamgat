package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.business.BusinessInquiry;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.Instant;
import java.util.Map;

/** Advertising requests from the app's "Own a business" form. */
@Controller
@RequestMapping("/admin/business")
@RequiredArgsConstructor
public class AdminBusinessController {
    private final AdminQueries q;
    private final AdminLookups lookups;
    private final BusinessInquiry.Repo repo;
    private final AdminAuditService audit;

    @GetMapping
    public String list(@RequestParam(required = false, defaultValue = "open") String status, @RequestParam(required = false) String q,
                       @RequestParam(defaultValue = "0") int page, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter();
        if ("open".equals(status)) f.and("b.status in :st", "st", java.util.List.of("NEW", "CONTACTED", "IN_DISCUSSION"));
        else if (BusinessInquiry.STATUSES.contains(status)) f.and("b.status = :st", "st", status);
        f.and("(lower(b.businessName) like :q or lower(b.contactName) like :q or b.contactPhone like :q or lower(b.location) like :q)", "q", AdminQueries.like(q));
        Paged<BusinessInquiry> p = this.q.page(BusinessInquiry.class, "b", "from BusinessInquiry b" + f.where(), "b.id desc", f.params(), page);
        model.addAttribute("page", p);
        model.addAttribute("users", lookups.users(AdminLookups.ids(p.items(), BusinessInquiry::getUserId)));
        model.addAttribute("statuses", BusinessInquiry.STATUSES);
        model.addAttribute("status", status);
        model.addAttribute("q", q);
        model.addAttribute("newCount", repo.countByStatus("NEW"));
        return "admin/business";
    }

    @GetMapping("/{id}")
    public String detail(@PathVariable Long id, Model model) {
        BusinessInquiry b = repo.findById(id).orElseThrow(() -> new AdminNotFound("Request #" + id));
        model.addAttribute("b", b);
        model.addAttribute("users", lookups.users(b.getUserId() == null ? java.util.Set.of() : java.util.Set.of(b.getUserId())));
        model.addAttribute("statuses", BusinessInquiry.STATUSES);
        return "admin/business-detail";
    }

    @PostMapping("/{id}")
    @Transactional
    public String update(@PathVariable Long id, @RequestParam String status, @RequestParam(required = false) String internalNote, RedirectAttributes ra) {
        BusinessInquiry b = repo.findById(id).orElseThrow(() -> new AdminNotFound("Request #" + id));
        if (!BusinessInquiry.STATUSES.contains(status)) status = b.getStatus();
        String before = b.getStatus();
        b.setStatus(status);
        b.setInternalNote(internalNote == null || internalNote.isBlank() ? null : internalNote.trim());
        b.setUpdatedAt(Instant.now());
        audit.log("BUSINESS_UPDATE", "BUSINESS", id, before + " → " + status);
        ra.addFlashAttribute("ok", "Saved.");
        return "redirect:/admin/business/" + id;
    }
}

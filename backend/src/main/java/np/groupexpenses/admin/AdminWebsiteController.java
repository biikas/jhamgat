package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.site.SiteContent;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.*;

/** jhamgat.com: every section's words, edited here and live on the site within a minute. Super admins only. */
@Controller
@RequestMapping("/admin/website")
@RequiredArgsConstructor
public class AdminWebsiteController {
    private final SiteContent site;
    private final AdminAuditService audit;

    @GetMapping
    public String page(@RequestParam(required = false) String open, Model model) {
        List<Map<String, Object>> blocks = new ArrayList<>();
        for (SiteContent.Block b : SiteContent.BLOCKS) {
            Map<String, Object> values = site.get(b.key());
            List<Map<String, Object>> fields = new ArrayList<>();
            for (SiteContent.Field f : b.fields()) {
                Map<String, Object> x = new LinkedHashMap<>();
                x.put("name", f.name());
                x.put("label", f.label());
                x.put("type", f.type().name());
                x.put("help", f.help());
                Object v = values.get(f.name());
                x.put("value", f.type() == SiteContent.Type.LIST ? SiteContent.listText(v, f.parts())
                        : f.type() == SiteContent.Type.BOOL ? Boolean.TRUE.equals(v) : v == null ? "" : String.valueOf(v));
                fields.add(x);
            }
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("key", b.key());
            m.put("label", b.label());
            m.put("help", b.help());
            m.put("fields", fields);
            site.row(b.key()).ifPresent(r -> {
                m.put("updatedAt", r.getUpdatedAt());
                m.put("updatedBy", r.getUpdatedBy());
            });
            blocks.add(m);
        }
        model.addAttribute("blocks", blocks);
        model.addAttribute("open", open);
        return "admin/website";
    }

    @PostMapping("/{key}")
    public String save(@PathVariable String key, @RequestParam Map<String, String> form, Authentication auth, RedirectAttributes flash) {
        boolean superAdmin = auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_" + AdminUser.SUPER_ADMIN));
        if (!superAdmin) {
            flash.addFlashAttribute("error", "Only super admins can change the website.");
            return "redirect:/admin/website";
        }
        SiteContent.Block b = SiteContent.block(key).orElseThrow(() -> new AdminNotFound("Website section " + key));
        site.save(key, form, auth.getName());
        audit.log("WEBSITE_EDITED", "SITE", null, b.label());
        flash.addFlashAttribute("ok", "Saved \"" + b.label() + "\". It's live on jhamgat.com within a minute.");
        return "redirect:/admin/website?open=" + key + "#" + key;
    }
}

package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.sms.SmsLog;
import np.groupexpenses.sms.SparrowSmsSender;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.*;

/**
 * SMS centre: send one text or a bulk campaign through Sparrow SMS, see credits, campaigns and the delivery log.
 * Single messages are open to every admin; bulk sends (pasted lists or all users) are for super admins only.
 * Every send is written to the audit log and every number to sms_log.
 */
@Controller
@RequestMapping("/admin/sms")
@RequiredArgsConstructor
public class AdminSmsController {
    static final String SENT_ONE = "SMS_SINGLE", SENT_BULK = "SMS_BULK";
    static final int MAX_CHARS = 612, MAX_RECIPIENTS = 10_000;
    private static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");

    private final AdminQueries q;
    private final SparrowSmsSender sparrow;
    private final AdminAuditService audit;

    @GetMapping
    public String compose(@RequestParam(required = false) String to, Model model) {
        var startOfDay = LocalDate.now(NEPAL).atStartOfDay(NEPAL).toInstant();
        model.addAttribute("live", sparrow.isLive());
        model.addAttribute("credit", sparrow.credit());
        model.addAttribute("sentToday", q.count("select count(s) from SmsLog s where s.status = 'SENT' and s.createdAt >= :d", Map.of("d", startOfDay)));
        model.addAttribute("failedToday", q.count("select count(s) from SmsLog s where s.status = 'FAILED' and s.createdAt >= :d", Map.of("d", startOfDay)));
        model.addAttribute("usersWithPhone", allUserPhones().size());
        model.addAttribute("campaigns", q.list("select a from AdminAudit a where a.action in :a order by a.id desc", AdminAudit.class,
                Map.of("a", List.of(SENT_ONE, SENT_BULK)), 25));
        model.addAttribute("to", to);
        model.addAttribute("maxChars", MAX_CHARS);
        model.addAttribute("maxRecipients", MAX_RECIPIENTS);
        model.addAttribute("tab", "compose");
        return "admin/sms";
    }

    @GetMapping("/log")
    public String log(@RequestParam(required = false) String q, @RequestParam(required = false) String status,
                      @RequestParam(defaultValue = "0") int page, Authentication auth, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter()
                // SMS senders see only texts sent from this panel, never users' sign-in codes and numbers.
                .and("s.purpose like :own", "own", hasRole(auth, AdminUser.SMS_SENDER) ? "ADMIN%" : null)
                .and("s.phone like :q", "q", q == null || q.isBlank() ? null : "%" + q.trim().replaceAll("\\D", "") + "%")
                .and("s.status = :st", "st", status);
        model.addAttribute("page", this.q.page(SmsLog.class, "s", "from SmsLog s" + f.where(), "s.id desc", f.params(), page));
        model.addAttribute("q", q);
        model.addAttribute("status", status);
        model.addAttribute("live", sparrow.isLive());
        model.addAttribute("tab", "log");
        return "admin/sms-log";
    }

    @PostMapping
    public String send(@RequestParam String mode, @RequestParam(required = false) String to,
                       @RequestParam(required = false) String numbers, @RequestParam(required = false) String audience,
                       @RequestParam String message, Authentication auth, RedirectAttributes flash) {
        String text = message == null ? "" : message.strip();
        if (text.isEmpty()) return fail(flash, "Write a message first.");
        if (text.length() > MAX_CHARS) return fail(flash, "Keep the message under " + MAX_CHARS + " characters.");
        if (!sparrow.isLive()) return fail(flash, "Sparrow SMS isn't configured on this server (SPARROW_TOKEN), so nothing can be sent.");

        if ("single".equals(mode)) {
            String phone = normalise(to);
            if (phone == null) return fail(flash, "\"" + (to == null ? "" : to.trim()) + "\" isn't a valid Nepali mobile number (98XXXXXXXX).");
            var r = sparrow.sendBatch(List.of(phone), text, "ADMIN_SINGLE");
            audit.log(SENT_ONE, null, null, phone + " · " + (r.sent() > 0 ? "sent" : "failed") + " · " + text);
            if (r.sent() == 0) return fail(flash, "Sparrow didn't accept the message: " + r.firstError());
            flash.addFlashAttribute("ok", "Sent to " + phone + ".");
            return "redirect:/admin/sms";
        }

        boolean superAdmin = hasRole(auth, AdminUser.SUPER_ADMIN), smsSender = hasRole(auth, AdminUser.SMS_SENDER);
        if (!superAdmin && !smsSender) return fail(flash, "Only super admins and SMS senders can send bulk SMS.");
        List<String> phones;
        String label;
        if ("users".equals(audience)) {
            if (!superAdmin) return fail(flash, "Only super admins can text all Jhamgat users. Paste or import a list instead.");
            phones = allUserPhones();
            label = "All Jhamgat users";
        } else {
            Parsed p = parse(numbers);
            if (!p.invalid.isEmpty()) {
                return fail(flash, p.invalid.size() + " number(s) aren't valid Nepali mobiles: "
                        + String.join(", ", p.invalid.subList(0, Math.min(8, p.invalid.size()))) + (p.invalid.size() > 8 ? " …" : "")
                        + ". Fix or remove them and send again.");
            }
            phones = p.valid;
            label = "Pasted list";
        }
        if (phones.isEmpty()) return fail(flash, "Add at least one mobile number.");
        if (phones.size() > MAX_RECIPIENTS) return fail(flash, "Send to at most " + MAX_RECIPIENTS + " numbers at a time.");

        int parts = parts(text);
        Map<String, Object> credit = sparrow.credit();
        if (credit != null && Boolean.TRUE.equals(credit.get("ok")) && credit.get("credits") != null) {
            double left = Double.parseDouble(credit.get("credits").toString());
            if ((double) parts * phones.size() > left) {
                return fail(flash, "This needs about " + parts * phones.size() + " credits but only " + (long) left + " are left. Buy credits in Sparrow first.");
            }
        }
        var r = sparrow.sendBatch(phones, text, "ADMIN_BULK");
        audit.log(SENT_BULK, null, null, label + " · " + phones.size() + " numbers · " + r.sent() + " sent · " + r.failed()
                + " failed · " + (r.credits() > 0 ? (long) r.credits() + " credits · " : "") + text);
        if (r.sent() == 0) return fail(flash, "Nothing was sent. Sparrow said: " + r.firstError());
        flash.addFlashAttribute("ok", "Sent to " + r.sent() + " number" + (r.sent() == 1 ? "" : "s")
                + (r.failed() > 0 ? "; " + r.failed() + " failed (" + r.firstError() + ")" : "") + ".");
        return "redirect:/admin/sms";
    }

    private static boolean hasRole(Authentication auth, String role) {
        return auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_" + role));
    }

    private static String fail(RedirectAttributes flash, String msg) {
        flash.addFlashAttribute("error", msg);
        return "redirect:/admin/sms";
    }

    private List<String> allUserPhones() {
        return q.list("select distinct u.phone from User u where u.phone is not null and " + AdminNotificationsController.AUDIENCE,
                String.class, Map.of()).stream().map(AdminSmsController::normalise).filter(Objects::nonNull).distinct().toList();
    }

    record Parsed(List<String> valid, List<String> invalid) {}

    static Parsed parse(String raw) {
        Set<String> valid = new LinkedHashSet<>();
        List<String> invalid = new ArrayList<>();
        if (raw != null) {
            for (String t : raw.split("[,;\\n\\r\\t]+")) {
                String s = t.trim();
                if (s.isEmpty()) continue;
                String n = normalise(s);
                if (n == null) invalid.add(s.length() > 20 ? s.substring(0, 20) + "…" : s);
                else valid.add(n);
            }
        }
        return new Parsed(new ArrayList<>(valid), invalid);
    }

    /** Any written form of a Nepali mobile number → +9779XXXXXXXXX, or null. */
    static String normalise(String s) {
        if (s == null) return null;
        String d = s.replaceAll("\\D", "");
        if (d.startsWith("977") && d.length() == 13) d = d.substring(3);
        return d.matches("9[678]\\d{8}") ? "+977" + d : null;
    }

    /** SMS parts: 160/153 characters for plain text, 70/67 for Nepali or emoji (Unicode). */
    static int parts(String text) {
        boolean unicode = !text.chars().allMatch(c -> c < 128);
        int len = text.length();
        if (unicode) return len <= 70 ? 1 : (len + 66) / 67;
        return len <= 160 ? 1 : (len + 152) / 153;
    }
}

package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.push.PushService;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.List;
import java.util.Map;

/**
 * Announcements from the Jhamgat team: a phone notification plus an item in the person's Activity feed, to everyone
 * or to one person. Sending to everyone is for super admins only. Every send is kept in the audit log.
 */
@Controller
@RequestMapping("/admin/notifications")
@RequiredArgsConstructor
public class AdminNotificationsController {
    static final String SENT_ALL = "NOTIFY_ALL", SENT_ONE = "NOTIFY_USER";
    static final int MAX_TITLE = 80, MAX_BODY = 250;

    private final AdminQueries q;
    private final UserRepository users;
    private final ActivityService activity;
    private final PushService push;
    private final AdminAuditService audit;

    @GetMapping
    public String page(@RequestParam(required = false) Long userId, Model model) {
        model.addAttribute("audience", q.count("select count(u) from User u where " + AUDIENCE));
        model.addAttribute("withPhone", q.count("select count(distinct t.userId) from PushToken t, User u where t.userId = u.id and " + AUDIENCE));
        model.addAttribute("pushOn", push.isEnabled());
        model.addAttribute("target", userId == null ? null : users.findById(userId).orElse(null));
        model.addAttribute("history", q.list("select a from AdminAudit a where a.action in :a order by a.id desc", AdminAudit.class,
                Map.of("a", List.of(SENT_ALL, SENT_ONE)), 50));
        model.addAttribute("maxTitle", MAX_TITLE);
        model.addAttribute("maxBody", MAX_BODY);
        return "admin/notifications";
    }

    /** Signed-up, active accounts. */
    static final String AUDIENCE = "u.deletedAt is null and u.suspendedAt is null and u.displayName is not null and u.official = false";

    @PostMapping
    @Transactional
    public String send(@RequestParam String audience, @RequestParam(required = false) String user, @RequestParam String title,
                       @RequestParam String body, @RequestParam(required = false) String back, Authentication auth, RedirectAttributes flash) {
        String t = title == null ? "" : title.trim(), b = body == null ? "" : body.trim();
        String backTo = back != null && back.matches("/admin/users/\\d+") ? back : "/admin/notifications";
        if (t.isEmpty() || b.isEmpty()) {
            flash.addFlashAttribute("error", "Write a title and a message.");
            return "redirect:" + backTo;
        }
        if (t.length() > MAX_TITLE || b.length() > MAX_BODY) {
            flash.addFlashAttribute("error", "Keep the title under " + MAX_TITLE + " characters and the message under " + MAX_BODY + ".");
            return "redirect:" + backTo;
        }
        if ("all".equals(audience)) {
            boolean superAdmin = auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_" + AdminUser.SUPER_ADMIN));
            if (!superAdmin) {
                flash.addFlashAttribute("error", "Only super admins can send a notification to everyone.");
                return "redirect:" + backTo;
            }
            List<Long> ids = q.list("select u.id from User u where " + AUDIENCE, Long.class, Map.of());
            for (Long id : ids) announce(id, t, b);
            audit.log(SENT_ALL, null, null, ids.size() + " people · " + t + " — " + b);
            flash.addFlashAttribute("ok", "Sent to " + ids.size() + " people. It's in their Activity feed and on their phones.");
            return "redirect:" + backTo;
        }
        User u = findUser(user);
        if (u == null || u.getDeletedAt() != null) {
            flash.addFlashAttribute("error", "No account found for \"" + (user == null ? "" : user.trim()) + "\". Use their user ID or mobile number.");
            return "redirect:" + backTo;
        }
        announce(u.getId(), t, b);
        audit.log(SENT_ONE, "USER", u.getId(), t + " — " + b);
        flash.addFlashAttribute("ok", "Sent to " + u.getName() + ".");
        return "redirect:" + backTo;
    }

    private void announce(Long userId, String title, String body) {
        activity.notify(userId, "NEWS", "ANNOUNCEMENT", title, body, null, null, null, null, false);
    }

    /** A user ID, or a mobile number with or without +977. */
    private User findUser(String s) {
        if (s == null || s.isBlank()) return null;
        String v = s.trim().replaceAll("[\\s-]", "");
        Long id = AdminQueries.asLong(v);
        if (id != null && v.length() < 7) return users.findById(id).orElse(null);
        String digits = v.replaceAll("\\D", "");
        if (digits.startsWith("977") && digits.length() > 10) digits = digits.substring(3);
        List<User> found = q.list("select u from User u where u.phone like :p order by u.id desc", User.class, Map.of("p", "%" + digits), 1);
        return found.isEmpty() ? null : found.get(0);
    }
}

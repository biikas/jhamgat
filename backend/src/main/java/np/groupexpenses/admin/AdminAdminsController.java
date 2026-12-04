package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminUserRepository;
import np.groupexpenses.common.Hashing;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.List;
import java.util.Optional;

/**
 * Admin accounts (super admins only). New accounts and resets get a one-time password shown once on screen;
 * the person must choose their own at first sign-in. Accounts are deactivated, never deleted, so the audit
 * trail always names who did what.
 */
@Controller
@RequestMapping("/admin/admins")
@RequiredArgsConstructor
public class AdminAdminsController {
    static final List<String> ROLES = List.of(AdminUser.SUPER_ADMIN, AdminUser.SUPPORT, AdminUser.SMS_SENDER);

    private final AdminUserRepository admins;
    private final PasswordEncoder encoder;
    private final AdminAuditService audit;

    /** Null when acceptable. */
    static Optional<String> passwordProblem(String password, String username) {
        if (password == null || password.length() < 10) return Optional.of("Use at least 10 characters.");
        if (password.length() > 72) return Optional.of("Use at most 72 characters.");
        if (!password.matches(".*[A-Za-z].*") || !password.matches(".*\\d.*")) return Optional.of("Use both letters and numbers.");
        if (username != null && password.toLowerCase().contains(username.toLowerCase())) return Optional.of("Don't include your username.");
        return Optional.empty();
    }

    @GetMapping
    public String list(Model model) {
        model.addAttribute("admins", admins.findAllByOrderByIdAsc());
        model.addAttribute("roles", ROLES);
        return "admin/admins";
    }

    @PostMapping
    @Transactional
    public String create(@RequestParam String username, @RequestParam String displayName, @RequestParam String role,
                         @AuthenticationPrincipal AdminPrincipal me, RedirectAttributes flash) {
        String u = username == null ? "" : username.trim().toLowerCase();
        String problem = !u.matches("[a-z0-9._-]{3,50}") ? "Username: 3–50 characters, letters, numbers, dot, dash or underscore."
                : displayName == null || displayName.isBlank() ? "Enter the person's name."
                : !ROLES.contains(role) ? "Choose a role."
                : admins.findByUsernameIgnoreCase(u).isPresent() ? "That username is already taken." : null;
        if (problem != null) {
            flash.addFlashAttribute("error", problem);
            return "redirect:/admin/admins";
        }
        String temp = temporaryPassword();
        AdminUser a = new AdminUser();
        a.setUsername(u);
        a.setDisplayName(displayName.trim());
        a.setRole(role);
        a.setPasswordHash(encoder.encode(temp));
        a.setMustChangePassword(true);
        a.setCreatedBy(me.id());
        admins.save(a);
        audit.log("ADMIN_CREATED", "ADMIN", a.getId(), u + " as " + role);
        flash.addFlashAttribute("credentials", new String[]{u, temp});
        return "redirect:/admin/admins";
    }

    @PostMapping("/{id}/reset-password")
    @Transactional
    public String resetPassword(@PathVariable Long id, RedirectAttributes flash) {
        AdminUser a = admins.findById(id).orElseThrow(() -> new AdminNotFound("Admin #" + id));
        String temp = temporaryPassword();
        a.setPasswordHash(encoder.encode(temp));
        a.setMustChangePassword(true);
        a.setFailedAttempts(0);
        a.setLockedUntil(null);
        admins.save(a);
        audit.log("ADMIN_PASSWORD_RESET", "ADMIN", id, a.getUsername());
        flash.addFlashAttribute("credentials", new String[]{a.getUsername(), temp});
        return "redirect:/admin/admins";
    }

    @PostMapping("/{id}")
    @Transactional
    public String update(@PathVariable Long id, @RequestParam String role, @RequestParam(defaultValue = "false") boolean active,
                         @AuthenticationPrincipal AdminPrincipal me, RedirectAttributes flash) {
        AdminUser a = admins.findById(id).orElseThrow(() -> new AdminNotFound("Admin #" + id));
        if (!ROLES.contains(role)) throw new IllegalArgumentException("Unknown role");
        if (a.getId().equals(me.id()) && (!active || !AdminUser.SUPER_ADMIN.equals(role))) {
            flash.addFlashAttribute("error", "You can't remove your own super admin access. Ask another super admin.");
            return "redirect:/admin/admins";
        }
        boolean wasActiveSuper = a.isActive() && a.isSuperAdmin();
        if (wasActiveSuper && (!active || !AdminUser.SUPER_ADMIN.equals(role))
                && admins.countByRoleAndActiveTrue(AdminUser.SUPER_ADMIN) <= 1) {
            flash.addFlashAttribute("error", "There must always be at least one active super admin.");
            return "redirect:/admin/admins";
        }
        String change = (a.getRole().equals(role) ? "" : a.getRole() + " → " + role + " ")
                + (a.isActive() == active ? "" : active ? "activated" : "deactivated");
        a.setRole(role);
        a.setActive(active);
        if (active) a.setLockedUntil(null);
        admins.save(a);
        if (!change.isBlank()) audit.log("ADMIN_UPDATED", "ADMIN", id, a.getUsername() + ": " + change.trim());
        flash.addFlashAttribute("ok", change.isBlank() ? "Nothing changed." : "Saved. Changes apply on their next page load.");
        return "redirect:/admin/admins";
    }

    private static String temporaryPassword() {
        // Letters and digits from an unambiguous alphabet, guaranteed to pass passwordProblem().
        return Hashing.randomCode(6) + Hashing.randomDigits(2) + Hashing.randomCode(6).toLowerCase();
    }
}

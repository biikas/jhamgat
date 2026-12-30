package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminAuditRepository;
import np.groupexpenses.admin.AdminRepos.AdminUserRepository;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.support.SupportEntities.ContentReport;
import np.groupexpenses.support.SupportEntities.SupportTicket;
import org.flywaydb.core.Flyway;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.env.Environment;
import org.springframework.data.domain.PageRequest;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import javax.sql.DataSource;
import java.io.IOException;
import java.lang.management.ManagementFactory;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.time.Duration;
import java.util.*;
import java.util.stream.Stream;

/** Dashboard, sign-in, own account, audit log and system status. */
@Controller
@RequestMapping("/admin")
@RequiredArgsConstructor
public class AdminController {
    private final AdminStatsService stats;
    private final AdminQueries q;
    private final AdminLookups lookups;
    private final AdminUserRepository admins;
    private final AdminAuditRepository auditLog;
    private final AdminAuditService audit;
    private final PasswordEncoder encoder;
    private final Environment env;
    private final DataSource dataSource;
    private final ObjectProvider<Flyway> flyway;
    private final np.groupexpenses.common.AppSettings settings;

    @Value("${app.upload.dir}")
    private String uploadDir;

    @GetMapping("/login")
    public String login() { return "admin/login"; }

    @GetMapping({"", "/"})
    public String dashboard(Model model) {
        model.addAllAttributes(stats.dashboard());
        List<Expense> recentBills = q.list("select e from Expense e order by e.id desc", Expense.class, Map.of(), 8);
        List<SupportTicket> tickets = q.list("select t from SupportTicket t where t.status in :s order by t.id desc", SupportTicket.class,
                Map.of("s", AdminTicketsController.OPEN), 6);
        List<ContentReport> reports = q.list("select r from ContentReport r where r.status in :s order by r.id desc", ContentReport.class,
                Map.of("s", AdminReportsController.OPEN), 6);
        model.addAttribute("recentBills", recentBills);
        model.addAttribute("openTickets", tickets);
        model.addAttribute("openReports", reports);
        model.addAttribute("users", lookups.users(AdminLookups.ids(recentBills, Expense::getPayerId)));
        model.addAttribute("groups", lookups.groups(AdminLookups.ids(recentBills, Expense::getGroupId)));
        return "admin/dashboard";
    }

    // ---- Own account ----

    @GetMapping("/account/password")
    public String passwordForm(@AuthenticationPrincipal AdminPrincipal me, Model model) {
        model.addAttribute("forced", admins.findById(me.id()).map(AdminUser::isMustChangePassword).orElse(false));
        return "admin/password";
    }

    @PostMapping("/account/password")
    public String changePassword(@AuthenticationPrincipal AdminPrincipal me, @RequestParam String current,
                                 @RequestParam String password, @RequestParam String confirm, RedirectAttributes flash) {
        AdminUser u = admins.findById(me.id()).orElseThrow();
        String problem = !encoder.matches(current, u.getPasswordHash()) ? "Your current password is not correct."
                : AdminAdminsController.passwordProblem(password, u.getUsername())
                .orElse(!password.equals(confirm) ? "The two new passwords don't match."
                        : encoder.matches(password, u.getPasswordHash()) ? "Choose a password you haven't used here before." : null);
        if (problem != null) {
            flash.addFlashAttribute("error", problem);
            return "redirect:/admin/account/password";
        }
        u.setPasswordHash(encoder.encode(password));
        u.setMustChangePassword(false);
        admins.save(u);
        audit.log("PASSWORD_CHANGED", "ADMIN", u.getId(), null);
        flash.addFlashAttribute("ok", "Password changed.");
        return "redirect:" + u.home();
    }

    // ---- Audit log ----

    @GetMapping("/audit")
    public String audit(@RequestParam(required = false) Long adminId, @RequestParam(defaultValue = "0") int page, Model model) {
        var p = adminId == null
                ? auditLog.findAllByOrderByIdDesc(PageRequest.of(Math.max(0, page), AdminQueries.PAGE_SIZE))
                : auditLog.findByAdminIdOrderByIdDesc(adminId, PageRequest.of(Math.max(0, page), AdminQueries.PAGE_SIZE));
        model.addAttribute("page", new Paged<>(p.getContent(), p.getNumber(), p.getSize(), p.getTotalElements()));
        model.addAttribute("adminId", adminId);
        model.addAttribute("admins", admins.findAllByOrderByIdAsc());
        return "admin/audit";
    }

    // ---- System ----

    @GetMapping("/system")
    public String system(Model model) {
        Map<String, Object> s = new LinkedHashMap<>();
        s.put("Profiles", String.join(", ", env.getActiveProfiles().length == 0 ? env.getDefaultProfiles() : env.getActiveProfiles()));
        s.put("Uptime", humanDuration(Duration.ofMillis(ManagementFactory.getRuntimeMXBean().getUptime())));
        s.put("Java", System.getProperty("java.version"));
        Runtime rt = Runtime.getRuntime();
        s.put("Memory used", (rt.totalMemory() - rt.freeMemory()) / (1024 * 1024) + " MB of " + rt.maxMemory() / (1024 * 1024) + " MB");
        try (Connection c = dataSource.getConnection()) {
            var md = c.getMetaData();
            s.put("Database", md.getDatabaseProductName() + " " + md.getDatabaseProductVersion());
            s.put("Database URL", md.getURL().replaceAll("password=[^&;]*", "password=***"));
        } catch (Exception e) {
            s.put("Database", "Unavailable: " + e.getMessage());
        }
        Flyway fw = flyway.getIfAvailable();
        if (fw != null && fw.info().current() != null) {
            s.put("Schema version", fw.info().current().getVersion() + " · " + fw.info().current().getDescription());
        }
        Path uploads = Path.of(uploadDir).toAbsolutePath();
        s.put("Upload folder", uploads.toString());
        s.put("Uploaded files", q.count("select count(f) from StoredFile f") + " files, "
                + new AdminFormat("UTC").bytes(q.count("select coalesce(sum(f.sizeBytes), 0) from StoredFile f")));
        try {
            var store = Files.getFileStore(Files.exists(uploads) ? uploads : Path.of("."));
            s.put("Disk free", new AdminFormat("UTC").bytes(store.getUsableSpace()) + " of " + new AdminFormat("UTC").bytes(store.getTotalSpace()));
        } catch (IOException e) {
            s.put("Disk free", "Unknown");
        }
        s.put("Sign-in code", env.getProperty("app.otp.fixed-code", "").matches("\\d{6}")
                ? "Fixed test code (SMS not connected; messages only logged)" : "Random codes");
        model.addAttribute("system", s);

        Map<String, Long> tables = new LinkedHashMap<>();
        for (String[] t : List.of(new String[]{"Users", "User"}, new String[]{"Groups", "Group"}, new String[]{"Memberships", "Membership"},
                new String[]{"Plans (outings)", "Outing"}, new String[]{"Bills", "Expense"}, new String[]{"Bill shares", "ExpenseShare"},
                new String[]{"Payments", "PaymentClaim"}, new String[]{"Chat messages", "Message"}, new String[]{"Payment details", "ReceivingProfile"},
                new String[]{"Signed-in devices", "AuthSession"}, new String[]{"SMS", "SmsLog"}, new String[]{"Reports", "ContentReport"},
                new String[]{"Support tickets", "SupportTicket"}, new String[]{"Admin audit entries", "AdminAudit"})) {
            tables.put(t[0], q.count("select count(x) from " + t[1] + " x"));
        }
        model.addAttribute("tables", tables);
        model.addAttribute("version", settings.version());
        model.addAttribute("early", Map.of(
                "phones", Objects.toString(settings.get(np.groupexpenses.common.AppSettings.EARLY_PHONES), ""),
                "min", settings.getInt(np.groupexpenses.common.AppSettings.EARLY_MIN_VERSION),
                "latest", settings.getInt(np.groupexpenses.common.AppSettings.EARLY_LATEST_VERSION)));
        model.addAttribute("desktop", settings.desktopVersion());
        model.addAttribute("storiesPhones", Objects.toString(settings.get(np.groupexpenses.common.AppSettings.STORIES_PHONES), ""));
        return "admin/system";
    }

    /**
     * Which app versions may still be used. Below the minimum the app shows a full-screen "Update Jhamgat" and
     * can't be used; below the latest it offers the update once a day. Version codes are the number after "+".
     */
    @PostMapping("/system/app-version")
    public String appVersion(@RequestParam(required = false) String minVersionCode, @RequestParam(required = false) String latestVersionCode,
                             @RequestParam(required = false) String message, org.springframework.security.core.Authentication auth,
                             org.springframework.web.servlet.mvc.support.RedirectAttributes flash) {
        boolean superAdmin = auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_" + AdminUser.SUPER_ADMIN));
        if (!superAdmin) {
            flash.addFlashAttribute("error", "Only super admins can change app versions.");
            return "redirect:/admin/system";
        }
        Long min = AdminQueries.asLong(minVersionCode), latest = AdminQueries.asLong(latestVersionCode);
        if (min == null || latest == null || min < 0 || latest < min || latest > 100000) {
            flash.addFlashAttribute("error", "Enter version codes as whole numbers, with the latest at least the minimum.");
            return "redirect:/admin/system";
        }
        String msg = message == null ? "" : message.trim();
        if (msg.length() > 300) msg = msg.substring(0, 300);
        settings.set(np.groupexpenses.common.AppSettings.MIN_VERSION, String.valueOf(min));
        settings.set(np.groupexpenses.common.AppSettings.LATEST_VERSION, String.valueOf(latest));
        settings.set(np.groupexpenses.common.AppSettings.UPDATE_MESSAGE, msg);
        audit.log("APP_VERSION", null, null, "minimum " + min + " · latest " + latest + (msg.isEmpty() ? "" : " · " + msg));
        flash.addFlashAttribute("ok", "Saved. Apps older than version " + min + " must update; older than " + latest + " are offered the update.");
        return "redirect:/admin/system";
    }

    /** Jhamgat Desktop versions: below the minimum the app must update; below the latest it offers the update. */
    @PostMapping("/system/desktop-version")
    public String desktopVersion(@RequestParam(required = false) String minVersion, @RequestParam(required = false) String latestVersion,
                                 @RequestParam(required = false) String message, org.springframework.security.core.Authentication auth,
                                 org.springframework.web.servlet.mvc.support.RedirectAttributes flash) {
        boolean superAdmin = auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_" + AdminUser.SUPER_ADMIN));
        if (!superAdmin) {
            flash.addFlashAttribute("error", "Only super admins can change app versions.");
            return "redirect:/admin/system";
        }
        String min = minVersion == null ? "" : minVersion.trim(), latest = latestVersion == null ? "" : latestVersion.trim();
        if (!np.groupexpenses.common.AppSettings.desktopVersionOk(min) || !np.groupexpenses.common.AppSettings.desktopVersionOk(latest)
                || np.groupexpenses.common.AppSettings.compareVersions(latest, min) < 0) {
            flash.addFlashAttribute("error", "Enter versions like 0.4.1, with the latest at least the minimum.");
            return "redirect:/admin/system";
        }
        String msg = message == null ? "" : message.trim();
        if (msg.length() > 500) msg = msg.substring(0, 500);
        settings.set(np.groupexpenses.common.AppSettings.DESKTOP_MIN, min);
        settings.set(np.groupexpenses.common.AppSettings.DESKTOP_LATEST, latest);
        settings.set(np.groupexpenses.common.AppSettings.DESKTOP_MESSAGE, msg);
        audit.log("DESKTOP_VERSION", null, null, "minimum " + min + " · latest " + latest + (msg.isEmpty() ? "" : " · " + msg));
        flash.addFlashAttribute("ok", "Saved. Jhamgat Desktop older than " + min + " must update; older than " + latest + " is offered the update.");
        return "redirect:/admin/system";
    }

    /** Early access: people on the internal test track can be made to update to a build only they have. */
    @PostMapping("/system/early-version")
    public String earlyVersion(@RequestParam(required = false) String phones, @RequestParam(required = false) String minVersionCode,
                               @RequestParam(required = false) String latestVersionCode, org.springframework.security.core.Authentication auth,
                               org.springframework.web.servlet.mvc.support.RedirectAttributes flash) {
        boolean superAdmin = auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_" + AdminUser.SUPER_ADMIN));
        if (!superAdmin) {
            flash.addFlashAttribute("error", "Only super admins can change app versions.");
            return "redirect:/admin/system";
        }
        Long min = AdminQueries.asLong(minVersionCode), latest = AdminQueries.asLong(latestVersionCode);
        if (min == null || latest == null || min < 0 || latest < min || latest > 100000) {
            flash.addFlashAttribute("error", "Enter version codes as whole numbers, with the latest at least the minimum.");
            return "redirect:/admin/system";
        }
        String list = phones == null ? "" : String.join(", ", java.util.Arrays.stream(phones.split("[,\\s]+")).filter(p -> !p.isBlank()).toList());
        if (list.length() > 500) {
            flash.addFlashAttribute("error", "That list is too long. Keep early access to a few people.");
            return "redirect:/admin/system";
        }
        settings.set(np.groupexpenses.common.AppSettings.EARLY_PHONES, list);
        settings.set(np.groupexpenses.common.AppSettings.EARLY_MIN_VERSION, String.valueOf(min));
        settings.set(np.groupexpenses.common.AppSettings.EARLY_LATEST_VERSION, String.valueOf(latest));
        audit.log("APP_VERSION_EARLY", null, null, "minimum " + min + " · latest " + latest + " · " + (list.isEmpty() ? "nobody" : list));
        flash.addFlashAttribute("ok", list.isEmpty() ? "Early access cleared." : "Saved. Early-access phones older than version " + min + " must update.");
        return "redirect:/admin/system";
    }

    /** Stories early access: only these phones can post and see stories ("*" = everyone). */
    @PostMapping("/system/stories")
    public String stories(@RequestParam(required = false) String phones, org.springframework.security.core.Authentication auth,
                          org.springframework.web.servlet.mvc.support.RedirectAttributes flash) {
        boolean superAdmin = auth.getAuthorities().stream().anyMatch(a -> a.getAuthority().equals("ROLE_" + AdminUser.SUPER_ADMIN));
        if (!superAdmin) {
            flash.addFlashAttribute("error", "Only super admins can change who has Stories.");
            return "redirect:/admin/system";
        }
        String list = phones == null ? "" : String.join(", ", java.util.Arrays.stream(phones.split("[,\\s]+")).filter(p -> !p.isBlank()).toList());
        if (list.length() > 500) {
            flash.addFlashAttribute("error", "That list is too long. Use * to turn Stories on for everyone.");
            return "redirect:/admin/system";
        }
        settings.set(np.groupexpenses.common.AppSettings.STORIES_PHONES, list);
        audit.log("STORIES_ACCESS", null, null, list.isEmpty() ? "nobody" : list);
        flash.addFlashAttribute("ok", list.isEmpty() ? "Stories turned off for everyone." : "*".equals(list) ? "Stories on for everyone." : "Saved. Stories on for: " + list);
        return "redirect:/admin/system";
    }

    private static String humanDuration(Duration d) {
        long days = d.toDays(), h = d.toHoursPart(), m = d.toMinutesPart();
        return Stream.of(days > 0 ? days + " d" : null, h > 0 ? h + " h" : null, m + " min")
                .filter(Objects::nonNull).reduce((a, b) -> a + " " + b).orElse("0 min");
    }
}

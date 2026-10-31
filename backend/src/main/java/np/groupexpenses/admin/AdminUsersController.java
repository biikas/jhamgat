package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminAuditRepository;
import np.groupexpenses.auth.AuthSession;
import np.groupexpenses.auth.AuthSessionRepository;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.profile.ReceivingProfile;
import np.groupexpenses.sms.SmsLog;
import np.groupexpenses.support.SupportEntities.ContentReport;
import np.groupexpenses.support.SupportEntities.SupportTicket;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import np.groupexpenses.file.StoredFile;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.Instant;
import java.util.*;

/** App users (people who sign in with their phone). */
@Controller
@RequestMapping("/admin/users")
@RequiredArgsConstructor
public class AdminUsersController {
    private final AdminQueries q;
    private final AdminLookups lookups;
    private final UserRepository users;
    private final MembershipRepository memberships;
    private final AuthSessionRepository sessions;
    private final AdminAuditService audit;
    private final AdminAuditRepository auditLog;
    private final np.groupexpenses.file.FileService files;

    @GetMapping
    public String list(@RequestParam(required = false) String q, @RequestParam(required = false) String status,
                       @RequestParam(required = false) String app, @RequestParam(defaultValue = "0") int page, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter();
        Long id = AdminQueries.asLong(q);
        if (id != null && q.trim().length() < 7) f.and("u.id = :id", "id", id);
        else f.and("(lower(u.displayName) like :q or u.phone like :q)", "q", AdminQueries.like(q));
        if ("suspended".equals(status)) f.and("u.suspendedAt is not null");
        else if ("deleted".equals(status)) f.and("u.deletedAt is not null");
        else if ("incomplete".equals(status)) f.and("u.deletedAt is null and (u.displayName is null or u.termsAcceptedAt is null)");
        else if ("active".equals(status)) f.and("u.deletedAt is null and u.suspendedAt is null");
        // App version: a build number, or "none" for phones that never reported one (0.1.17 or older).
        if ("none".equals(app)) f.and("u.appBuild is null and u.official = false");
        else if (AdminQueries.asLong(app) != null) f.and("u.appBuild = :build", "build", AdminQueries.asLong(app).intValue());

        Paged<User> p = this.q.page(User.class, "u", "from User u" + f.where(), "u.id desc", f.params(), page);
        List<Long> ids = p.items().stream().map(User::getId).toList();
        model.addAttribute("page", p);
        model.addAttribute("lastSeen", lastSeen(ids));
        model.addAttribute("groupCount", this.q.longMap(
                "select m.userId, count(m) from Membership m where m.userId in :ids and m.status = 'ACTIVE' group by m.userId", ids));
        model.addAttribute("billCount", this.q.longMap(
                "select s.userId, count(s) from ExpenseShare s where s.userId in :ids group by s.userId", ids));
        model.addAttribute("q", q);
        model.addAttribute("status", status);
        model.addAttribute("app", app);
        model.addAttribute("versions", versions());
        return "admin/users";
    }

    @GetMapping("/{id}")
    public String detail(@PathVariable Long id, Model model) {
        User u = users.findById(id).orElseThrow(() -> new AdminNotFound("User #" + id));
        Map<String, Object> byUser = Map.of("u", id);
        List<Membership> ms = memberships.findByUserId(id);
        List<Expense> paid = q.list("select e from Expense e where e.payerId = :u order by e.id desc", Expense.class, byUser, 20);
        List<Expense> shared = q.list("select e from Expense e where e.id in (select s.expenseId from ExpenseShare s where s.userId = :u) and e.payerId <> :u order by e.id desc",
                Expense.class, byUser, 20);
        List<PaymentClaim> claims = q.list("select c from PaymentClaim c where c.senderId = :u or c.recipientId = :u order by c.id desc",
                PaymentClaim.class, byUser, 30);
        List<AuthSession> devices = q.list("select s from AuthSession s where s.userId = :u order by s.lastSeenAt desc", AuthSession.class, byUser, 10);
        List<ReceivingProfile> profiles = q.list("select r from ReceivingProfile r where r.userId = :u order by r.id desc", ReceivingProfile.class, byUser);
        List<SupportTicket> tickets = q.list("select t from SupportTicket t where t.userId = :u order by t.id desc", SupportTicket.class, byUser);
        List<ContentReport> against = q.list("select r from ContentReport r where r.targetType = 'USER' and r.targetId = :u order by r.id desc",
                ContentReport.class, byUser);
        List<ContentReport> filed = q.list("select r from ContentReport r where r.reporterId = :u order by r.id desc", ContentReport.class, byUser, 10);
        List<SmsLog> sms = u.getPhone() == null ? List.of()
                : q.list("select s from SmsLog s where s.phone = :p order by s.id desc", SmsLog.class, Map.of("p", u.getPhone()), 10);

        Set<Long> userIds = new HashSet<>();
        userIds.addAll(AdminLookups.ids(claims, PaymentClaim::getSenderId, PaymentClaim::getRecipientId));
        userIds.addAll(AdminLookups.ids(shared, Expense::getPayerId));
        Set<Long> groupIds = new HashSet<>(AdminLookups.ids(ms, Membership::getGroupId));
        groupIds.addAll(AdminLookups.ids(paid, Expense::getGroupId));
        groupIds.addAll(AdminLookups.ids(shared, Expense::getGroupId));

        model.addAttribute("user", u);
        model.addAttribute("memberships", ms);
        model.addAttribute("paid", paid);
        model.addAttribute("shared", shared);
        model.addAttribute("claims", claims);
        model.addAttribute("devices", devices);
        model.addAttribute("activeDevices", devices.stream().filter(s -> s.getRevokedAt() == null).count());
        model.addAttribute("profiles", profiles);
        model.addAttribute("tickets", tickets);
        model.addAttribute("reportsAgainst", against);
        model.addAttribute("reportsFiled", filed);
        model.addAttribute("sms", sms);
        model.addAttribute("users", lookups.users(userIds));
        model.addAttribute("groups", lookups.groups(groupIds));
        model.addAttribute("money", myMoney(id));
        model.addAttribute("history", auditLog.findTop20ByTargetTypeAndTargetIdOrderByIdDesc("USER", id));
        model.addAttribute("totals", Map.of(
                "paidValue", q.count("select coalesce(sum(e.totalMinor), 0) from Expense e where e.payerId = :u and e.status in :s",
                        Map.of("u", id, "s", AdminStatsService.LIVE)),
                "paidCount", q.count("select count(e) from Expense e where e.payerId = :u", byUser),
                "sentConfirmed", q.count("select coalesce(sum(c.amountMinor), 0) from PaymentClaim c where c.senderId = :u and c.status = :s and c.kind = :k",
                        Map.of("u", id, "s", PaymentClaim.Status.CONFIRMED, "k", PaymentClaim.Kind.PAYMENT)),
                "receivedConfirmed", q.count("select coalesce(sum(c.amountMinor), 0) from PaymentClaim c where c.recipientId = :u and c.status = :s and c.kind = :k",
                        Map.of("u", id, "s", PaymentClaim.Status.CONFIRMED, "k", PaymentClaim.Kind.PAYMENT))));
        return "admin/user";
    }

    @PostMapping("/{id}/suspend")
    @Transactional
    public String suspend(@PathVariable Long id, @RequestParam String reason, RedirectAttributes flash) {
        User u = users.findById(id).orElseThrow(() -> new AdminNotFound("User #" + id));
        if (reason == null || reason.isBlank()) {
            flash.addFlashAttribute("error", "Write the reason for suspending this account. It is kept in the audit log.");
            return "redirect:/admin/users/" + id;
        }
        u.setSuspendedAt(Instant.now());
        u.setSuspendedReason(reason.trim());
        users.save(u);
        int n = revokeAll(id);
        audit.log("USER_SUSPENDED", "USER", id, reason.trim() + " (signed out " + n + " device(s))");
        flash.addFlashAttribute("ok", "Account suspended and signed out of " + n + " device(s). They can't sign in until you lift the suspension.");
        return "redirect:/admin/users/" + id;
    }

    @PostMapping("/{id}/unsuspend")
    @Transactional
    public String unsuspend(@PathVariable Long id, RedirectAttributes flash) {
        User u = users.findById(id).orElseThrow(() -> new AdminNotFound("User #" + id));
        u.setSuspendedAt(null);
        u.setSuspendedReason(null);
        users.save(u);
        audit.log("USER_UNSUSPENDED", "USER", id, null);
        flash.addFlashAttribute("ok", "Suspension lifted. They can sign in again.");
        return "redirect:/admin/users/" + id;
    }

    @PostMapping("/{id}/sign-out")
    @Transactional
    public String signOutEverywhere(@PathVariable Long id, RedirectAttributes flash) {
        users.findById(id).orElseThrow(() -> new AdminNotFound("User #" + id));
        int n = revokeAll(id);
        audit.log("USER_SIGNED_OUT", "USER", id, n + " device(s)");
        flash.addFlashAttribute("ok", "Signed out of " + n + " device(s). Their data is unchanged.");
        return "redirect:/admin/users/" + id;
    }

    /** The user's profile photo, for moderation. */
    @GetMapping("/{id}/photo")
    public ResponseEntity<byte[]> photo(@PathVariable Long id) {
        User u = users.findById(id).orElseThrow(() -> new AdminNotFound("User #" + id));
        if (u.getAvatarFileId() == null) throw new AdminNotFound("Photo");
        StoredFile f = files.get(u.getAvatarFileId());
        return ResponseEntity.ok().contentType(MediaType.parseMediaType(f.getContentType()))
                .cacheControl(CacheControl.noStore()).body(files.read(f));
    }

    /** Removes an inappropriate profile photo; the person sees their initials again and can upload a new one. */
    @PostMapping("/{id}/remove-photo")
    @Transactional
    public String removePhoto(@PathVariable Long id, RedirectAttributes flash) {
        User u = users.findById(id).orElseThrow(() -> new AdminNotFound("User #" + id));
        if (u.getAvatarFileId() != null) {
            audit.log("USER_PHOTO_REMOVED", "USER", id, "File #" + u.getAvatarFileId());
            u.setAvatarFileId(null);
            users.save(u);
        }
        flash.addFlashAttribute("ok", "Profile photo removed.");
        return "redirect:/admin/users/" + id;
    }

    /**
     * My Money usage only: whether it's on, how many accounts and records, and when it was last used. The privacy
     * policy promises staff never see the contents, so no amounts, balances, account names, notes or loan names here.
     */
    /** People (not deleted, not the Jhamgat account) per app build, newest build first; null = never reported. */
    private List<Map<String, Object>> versions() {
        List<Map<String, Object>> out = new java.util.ArrayList<>();
        for (Object[] r : q.rows("select u.appBuild, max(u.appVersion), count(u) from User u where u.deletedAt is null and u.official = false "
                + "group by u.appBuild order by u.appBuild desc", Map.of())) {
            Map<String, Object> m = new java.util.LinkedHashMap<>();
            m.put("build", r[0]);
            m.put("version", r[1]);
            m.put("count", r[2]);
            out.add(m);
        }
        return out;
    }

    private Map<String, Object> myMoney(Long id) {
        Map<String, Object> u = Map.of("u", id);
        List<Instant> enabled = q.list("select p.enabledAt from PersonalProfile p where p.ownerId = :u", Instant.class, u);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("on", !enabled.isEmpty() && enabled.get(0) != null);
        m.put("enabledAt", enabled.isEmpty() ? null : enabled.get(0));
        Map<String, Long> types = new LinkedHashMap<>();
        for (Object[] r : q.rows("select a.type, count(a) from PersonalAccount a where a.ownerId = :u and a.archivedAt is null group by a.type", u)) {
            types.put((String) r[0], (Long) r[1]);
        }
        m.put("accounts", types.values().stream().mapToLong(Long::longValue).sum());
        m.put("accountTypes", types);
        m.put("archived", q.count("select count(a) from PersonalAccount a where a.ownerId = :u and a.archivedAt is not null", u));
        m.put("records", q.count("select count(t) from PersonalTransaction t where t.ownerId = :u and t.kind not in ('REVERSAL', 'OPENING')", u));
        List<Instant> last = q.list("select max(t.createdAt) from PersonalTransaction t where t.ownerId = :u", Instant.class, u);
        m.put("lastRecordAt", last.isEmpty() ? null : last.get(0));
        m.put("openTasks", q.count("select count(t) from PersonalTask t where t.ownerId = :u and t.status = 'OPEN'", u));
        m.put("loans", q.count("select count(d) from PersonalDebt d where d.ownerId = :u", u));
        m.put("budgets", q.count("select count(b) from PersonalBudget b where b.ownerId = :u", u));
        m.put("checks", q.count("select count(r) from PersonalReconciliation r where r.ownerId = :u", u));
        return m;
    }

    private int revokeAll(Long userId) {
        List<AuthSession> active = sessions.findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(userId);
        Instant now = Instant.now();
        active.forEach(s -> s.setRevokedAt(now));
        sessions.saveAll(active);
        return active.size();
    }

    private Map<Long, Instant> lastSeen(List<Long> ids) {
        Map<Long, Instant> out = new HashMap<>();
        if (ids.isEmpty()) return out;
        for (Object[] r : q.rows("select s.userId, max(s.lastSeenAt) from AuthSession s where s.userId in :ids group by s.userId", Map.of("ids", ids))) {
            out.put((Long) r[0], (Instant) r[1]);
        }
        return out;
    }
}

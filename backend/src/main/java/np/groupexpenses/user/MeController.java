package np.groupexpenses.user;

import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import lombok.RequiredArgsConstructor;
import np.groupexpenses.auth.AuthSession;
import np.groupexpenses.auth.AuthSessionRepository;
import np.groupexpenses.auth.OtpService;
import np.groupexpenses.auth.RecentAuth;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.payment.MoneyService;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.profile.ReceivingProfile;
import np.groupexpenses.profile.ReceivingProfileRepository;
import org.springframework.context.annotation.Lazy;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.*;

@RestController
@RequestMapping("/api/me")
public class MeController {
    private final UserRepository users;
    private final np.groupexpenses.official.OfficialThreads official;
    private final OtpService otp;
    private final AuthSessionRepository sessions;
    private final MembershipRepository memberships;
    private final ReceivingProfileRepository profiles;
    private final MoneyService money;
    private final GroupAccess access;
    private final np.groupexpenses.payment.PaymentRepos.ClaimRepository claims;
    private final FileService files;
    private final np.groupexpenses.push.PushTokenRepository pushTokens;
    private final np.groupexpenses.personal.OverviewService myMoney;
    private final np.groupexpenses.story.StoryService stories;
    private final org.springframework.beans.factory.ObjectProvider<np.groupexpenses.premium.PremiumService> premium;

    public MeController(UserRepository users, OtpService otp, AuthSessionRepository sessions, MembershipRepository memberships,
                        ReceivingProfileRepository profiles, @Lazy MoneyService money, GroupAccess access,
                        @Lazy np.groupexpenses.payment.PaymentRepos.ClaimRepository claims, FileService files,
                        np.groupexpenses.push.PushTokenRepository pushTokens, @Lazy np.groupexpenses.personal.OverviewService myMoney,
                        @Lazy np.groupexpenses.story.StoryService stories, @Lazy np.groupexpenses.official.OfficialThreads official,
                        org.springframework.beans.factory.ObjectProvider<np.groupexpenses.premium.PremiumService> premium) {
        this.premium = premium;
        this.official = official;
        this.stories = stories;
        this.pushTokens = pushTokens;
        this.myMoney = myMoney;
        this.claims = claims;
        this.files = files;
        this.users = users;
        this.otp = otp;
        this.sessions = sessions;
        this.memberships = memberships;
        this.profiles = profiles;
        this.money = money;
        this.access = access;
    }

    public record Update(String displayName, Boolean acceptTerms) {}
    public record Prefs(Boolean plans, Boolean messages, Boolean expenses, Boolean payments, Boolean reminders,
                        Boolean maskLockScreen, Integer quietStartHour, Integer quietEndHour) {}
    public record Phone(String newPhone, String code) {}
    public record Confirm(String confirm) {}
    public record Avatar(Long fileId) {}
    /** hours: how long it stays (null = until I change it). */
    public record StatusIn(String text, String emoji, Integer hours) {}

    public Map<String, Object> view(User u) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", u.getId());
        m.put("phone", u.getPhone());
        m.put("displayName", u.getDisplayName());
        m.put("status", u.currentStatus());
        m.put("initials", UserSummary.of(u).initials());
        m.put("frame", u.getAvatarFrame());
        m.put("nameStyle", u.getNameStyle());
        m.put("avatarFileId", u.getAvatarFileId());
        m.put("termsAccepted", u.getTermsAcceptedAt() != null);
        m.put("hasReceivingProfile", !profiles.findByUserIdAndRetiredAtIsNullOrderByIdAsc(u.getId()).isEmpty());
        // Features in early access for this person.
        m.put("rated", u.getRatedAt() != null);
        // Premium is retired: its perks are free for everyone. Kept so apps built while it existed stay quiet about it.
        m.put("pro", false);
        m.put("aura", u.getAvatarAura());
        m.put("premiumUntil", null);
        var p = premium.getIfAvailable();
        m.put("premiumVisible", p != null && p.visibleTo(u));
        m.put("features", stories.enabled(u.getId()) ? List.of("STORIES") : List.of());
        m.put("notifications", Map.of("plans", u.isNotifyPlans(), "messages", u.isNotifyMessages(), "expenses", u.isNotifyExpenses(),
                "payments", u.isNotifyPayments(), "reminders", u.isNotifyReminders(), "maskLockScreen", u.isMaskLockScreen(),
                "quietStartHour", u.getQuietStartHour(), "quietEndHour", u.getQuietEndHour()));
        return m;
    }

    @GetMapping
    public Map<String, Object> me(@Auth Long userId) { return view(users.findById(userId).orElseThrow()); }

    @PutMapping
    public Map<String, Object> update(@Auth Long userId, @RequestBody Update in) {
        User u = users.findById(userId).orElseThrow();
        if (in.displayName() != null) {
            String n = in.displayName().trim();
            if (n.length() < 2 || n.length() > 40) throw ApiException.bad("NAME_INVALID", "Use 2 to 40 characters, the name friends know you by.");
            u.setDisplayName(n);
        }
        if (Boolean.TRUE.equals(in.acceptTerms()) && u.getTermsAcceptedAt() == null) u.setTermsAcceptedAt(Instant.now());
        Map<String, Object> out = view(users.save(u));
        // New on Jhamgat: open their chat with the Jhamgat account with a greeting.
        if (u.getDisplayName() != null) official.ensure(userId);
        return out;
    }

    /** "Rate Jhamgat" was tapped: the app stops asking, on every phone this account uses. */
    @PostMapping("/rated")
    public Map<String, Object> rated(@Auth Long userId) {
        User u = users.findById(userId).orElseThrow();
        if (u.getRatedAt() == null) {
            u.setRatedAt(Instant.now());
            users.save(u);
        }
        return Map.of("rated", true);
    }

    /** Sets (or with empty text and emoji, clears) my profile status. */
    @PutMapping("/status")
    public Map<String, Object> status(@Auth Long userId, @RequestBody StatusIn in) {
        User u = users.findById(userId).orElseThrow();
        String text = in.text() == null ? "" : in.text().strip().replaceAll("\\s+", " ");
        String emoji = in.emoji() == null || in.emoji().isBlank() ? null : in.emoji().strip();
        if (text.length() > 140) throw ApiException.bad("STATUS_TOO_LONG", "Keep your status to 140 characters.");
        if (emoji != null && (emoji.length() > 16 || emoji.codePoints().anyMatch(Character::isLetterOrDigit)))
            throw ApiException.bad("STATUS_EMOJI", "Choose one emoji.");
        Integer h = in.hours();
        if (h != null && (h < 1 || h > 24 * 30)) throw ApiException.bad("STATUS_TIME", "Choose how long to keep your status.");
        if (text.isEmpty() && emoji == null) {
            u.setStatusText(null);
            u.setStatusEmoji(null);
            u.setStatusUntil(null);
        } else {
            u.setStatusText(text.isEmpty() ? null : text);
            u.setStatusEmoji(emoji);
            u.setStatusUntil(h == null ? null : Instant.now().plusSeconds(h * 3600L));
        }
        return view(users.save(u));
    }

    /** Sets the profile photo to an image the user uploaded with purpose AVATAR. */
    @PutMapping("/avatar")
    public Map<String, Object> setAvatar(@Auth Long userId, @RequestBody Avatar in) {
        StoredFile f = files.requireOwned(in.fileId(), userId, StoredFile.Purpose.AVATAR);
        if (!f.getContentType().startsWith("image/")) throw ApiException.bad("NOT_AN_IMAGE", "Choose a photo (JPG or PNG).");
        User u = users.findById(userId).orElseThrow();
        u.setAvatarFileId(f.getId());
        return view(users.save(u));
    }

    @DeleteMapping("/avatar")
    public Map<String, Object> removeAvatar(@Auth Long userId) {
        User u = users.findById(userId).orElseThrow();
        u.setAvatarFileId(null);
        return view(users.save(u));
    }

    @PutMapping("/notifications")
    public Map<String, Object> prefs(@Auth Long userId, @RequestBody Prefs p) {
        User u = users.findById(userId).orElseThrow();
        if (p.plans() != null) u.setNotifyPlans(p.plans());
        if (p.messages() != null) u.setNotifyMessages(p.messages());
        if (p.expenses() != null) u.setNotifyExpenses(p.expenses());
        if (p.payments() != null) u.setNotifyPayments(p.payments());
        if (p.reminders() != null) u.setNotifyReminders(p.reminders());
        if (p.maskLockScreen() != null) u.setMaskLockScreen(p.maskLockScreen());
        if (p.quietStartHour() != null) u.setQuietStartHour(Math.floorMod(p.quietStartHour(), 24));
        if (p.quietEndHour() != null) u.setQuietEndHour(Math.floorMod(p.quietEndHour(), 24));
        return view(users.save(u));
    }

    @PostMapping("/phone/request")
    public Map<String, Object> phoneRequest(@Auth Long userId, @RequestBody Phone in) {
        RecentAuth.require();
        String phone = OtpService.normalisePhone(in.newPhone());
        if (users.findByPhone(phone).isPresent()) throw ApiException.conflict("PHONE_IN_USE", "That number already has an account.");
        return otp.send(phone, "PHONE_CHANGE", userId);
    }

    @PostMapping("/phone/verify")
    @Transactional
    public Map<String, Object> phoneVerify(@Auth Long userId, @RequestBody Phone in) {
        RecentAuth.require();
        String phone = OtpService.normalisePhone(in.newPhone());
        var c = otp.verify(phone, "PHONE_CHANGE", in.code());
        if (!userId.equals(c.getUserId())) throw ApiException.forbidden("This code was issued for another account.");
        User u = users.findById(userId).orElseThrow();
        u.setPhone(phone);
        return view(users.save(u));
    }

    /** What deleting the account changes, shown before the person confirms. */
    @GetMapping("/deletion-impact")
    public Map<String, Object> deletionImpact(@Auth Long userId) {
        List<Long> groupIds = memberships.findByUserId(userId).stream().map(Membership::getGroupId).toList();
        Map<String, Object> totals = money.totals(userId, money.load(groupIds));
        long ownedWithOthers = memberships.findByUserId(userId).stream()
                .filter(m -> m.isActive() && m.getRole() == Membership.Role.OWNER && access.activeMemberIds(m.getGroupId()).size() > 1).count();
        Map<String, Object> m = new LinkedHashMap<>(totals);
        m.put("groupsOwnedWithOthers", ownedWithOthers);
        m.put("removed", List.of("Your name and phone number", "Your payment details (QR and account IDs)", "Your sign-in on every device",
                "Your notification settings", "Everything in My Money: accounts, records, loans and balance checks"));
        m.put("retained", List.of("Bills and repayments you were part of stay in your friends' records, shown as \"Deleted user\"",
                "Messages you sent stay as \"Deleted user\" so conversations still make sense",
                "Backups that still include your details are deleted within 14 days"));
        m.put("note", "Deleting your account doesn't cancel what you owe or are owed. Settle up or tell your friends first.");
        return m;
    }

    @DeleteMapping
    @Transactional
    public Map<String, Object> delete(@Auth Long userId, @RequestBody Confirm in) {
        if (!"DELETE".equals(in.confirm())) throw ApiException.bad("CONFIRM_REQUIRED", "Type DELETE to confirm.");
        RecentAuth.require();
        // Debts don't block deletion, but money other people say they sent must be answered first,
        // otherwise those reports would wait forever with nobody able to confirm them.
        long waiting = claims.findByRecipientIdAndStatus(userId, PaymentClaim.Status.AWAITING_CONFIRMATION).size();
        if (waiting > 0) {
            throw ApiException.conflict("CLAIMS_WAITING", waiting + " payment(s) from friends are waiting for you to confirm. "
                    + "Answer them first so your friends' records stay correct.");
        }
        User u = users.findById(userId).orElseThrow();
        for (Membership m : memberships.findByUserId(userId)) {
            if (!m.isActive()) continue;
            if (m.getRole() == Membership.Role.OWNER) {
                // Hand ownership to the longest-standing admin, else member, so the group is never orphaned.
                memberships.findByGroupIdAndStatus(m.getGroupId(), Membership.Status.ACTIVE).stream()
                        .filter(x -> !x.getUserId().equals(userId))
                        .min(Comparator.comparing((Membership x) -> x.getRole() == Membership.Role.ADMIN ? 0 : 1)
                                .thenComparing(x -> x.getJoinedAt() == null ? Instant.MAX : x.getJoinedAt()))
                        .ifPresent(x -> { x.setRole(Membership.Role.OWNER); memberships.save(x); });
            }
            m.setStatus(Membership.Status.LEFT);
            m.setLeftAt(Instant.now());
            memberships.save(m);
        }
        for (ReceivingProfile p : profiles.findByUserIdAndRetiredAtIsNullOrderByIdAsc(userId)) {
            p.setRetiredAt(Instant.now());
            p.setDefault(false);
            profiles.save(p);
        }
        for (AuthSession s : sessions.findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(userId)) {
            s.setRevokedAt(Instant.now());
            sessions.save(s);
        }
        u.setPhone(null);
        u.setDisplayName(null);
        u.setAvatarFileId(null);
        u.setDeletedAt(Instant.now());
        users.save(u);
        pushTokens.deleteByUserId(userId); // no more notifications to any of their phones
        myMoney.wipe(userId); // private accounts, entries, loans and checks are personal data with no shared purpose
        return Map.of("deleted", true);
    }

    /** Personal data export (U06): what we hold about this person, without other people's private data. */
    @GetMapping("/export")
    public Map<String, Object> export(@Auth Long userId) {
        User u = users.findById(userId).orElseThrow();
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("account", view(u));
        m.put("createdAt", u.getCreatedAt());
        m.put("groups", memberships.findByUserId(userId).stream().map(x -> Map.of("group", access.group(x.getGroupId()).getName(),
                "role", x.getRole(), "status", x.getStatus())).toList());
        m.put("receivingProfiles", profiles.findByUserIdAndRetiredAtIsNullOrderByIdAsc(userId).stream().map(ReceivingProfile::snapshot).toList());
        m.put("sessions", sessions.findByUserIdAndRevokedAtIsNullOrderByLastSeenAtDesc(userId).stream()
                .map(s -> Map.of("device", s.getDeviceName(), "lastSeen", s.getLastSeenAt())).toList());
        m.put("myMoney", myMoney.export(userId));
        return m;
    }
}

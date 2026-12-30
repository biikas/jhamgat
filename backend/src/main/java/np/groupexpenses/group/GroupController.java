package np.groupexpenses.group;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.auth.OtpService;
import np.groupexpenses.common.Auth;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import np.groupexpenses.user.UserSummary;
import np.groupexpenses.payment.MoneyService;
import org.springframework.web.bind.annotation.*;

import java.util.*;

@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class GroupController {
    private final GroupService service;
    private final np.groupexpenses.official.OfficialThreads official;
    private final GroupAccess access;
    private final MoneyService money;
    private final UserRepository users;
    private final MembershipRepository memberships;

    public record Flag(boolean value) {}
    public record Mute(boolean value, Integer hours) {}
    public record Role(String role) {}
    public record Target(Long userId) {}
    public record Code(String code) {}

    @GetMapping("/groups")
    public List<Map<String, Object>> list(@Auth Long userId) {
        // Everyone has the Jhamgat chat; it's created (with a welcome) the first time the list loads.
        official.ensure(userId);
        return service.list(userId);
    }

    @PostMapping("/groups")
    public Map<String, Object> create(@Auth Long userId, @RequestBody GroupService.GroupInput in) { return service.create(userId, in); }

    @GetMapping("/groups/{id}")
    public Map<String, Object> detail(@Auth Long userId, @PathVariable Long id) { return service.detail(userId, id); }

    @PutMapping("/groups/{id}")
    public Map<String, Object> update(@Auth Long userId, @PathVariable Long id, @RequestBody GroupService.GroupInput in) {
        return service.update(userId, id, in);
    }

    @PostMapping("/groups/{id}/archive-for-me")
    public void archiveForMe(@Auth Long userId, @PathVariable Long id, @RequestBody Flag f) { service.archiveForMe(userId, id, f.value()); }

    @PostMapping("/groups/{id}/archive")
    public void archive(@Auth Long userId, @PathVariable Long id, @RequestBody Flag f) { service.archive(userId, id, f.value()); }

    @PostMapping("/groups/{id}/mute")
    public void mute(@Auth Long userId, @PathVariable Long id, @RequestBody Mute f) { service.mute(userId, id, f.value(), f.hours()); }

    @GetMapping("/groups/{id}/money")
    public Map<String, Object> money(@Auth Long userId, @PathVariable Long id) {
        Membership m = access.membership(id, userId).orElseThrow(() -> ApiException.notFound("Group"));
        if (!m.isActive() && !service.hasOutstanding(id, userId)) throw ApiException.notFound("Group");
        return money.groupMoney(userId, id);
    }

    @GetMapping("/groups/{id}/outstanding-records")
    public Map<String, Object> outstanding(@Auth Long userId, @PathVariable Long id) { return service.outstandingRecords(userId, id); }

    @PostMapping("/groups/{id}/members/{uid}/role")
    public void role(@Auth Long userId, @PathVariable Long id, @PathVariable Long uid, @RequestBody Role r) { service.setRole(userId, id, uid, r.role()); }

    @PostMapping("/groups/{id}/members/{uid}/remove")
    public Map<String, Object> remove(@Auth Long userId, @PathVariable Long id, @PathVariable Long uid) { return service.remove(userId, id, uid); }

    @PostMapping("/groups/{id}/transfer-ownership")
    public void transfer(@Auth Long userId, @PathVariable Long id, @RequestBody Target t) { service.transferOwnership(userId, id, t.userId()); }

    @PostMapping("/groups/{id}/leave")
    public Map<String, Object> leave(@Auth Long userId, @PathVariable Long id, @RequestBody(required = false) LeaveIn in) {
        if (official.isOfficialThread(access.group(id))) throw np.groupexpenses.common.ApiException.bad("OFFICIAL", "The Jhamgat chat can't be left. You can mute it.");
        return service.leave(userId, id, in == null ? null : in.newOwnerId());
    }

    public record LeaveIn(Long newOwnerId) {}

    @PostMapping("/groups/{id}/requests/{uid}/approve")
    public void approve(@Auth Long userId, @PathVariable Long id, @PathVariable Long uid) { service.decideRequest(userId, id, uid, true); }

    @PostMapping("/groups/{id}/requests/{uid}/deny")
    public void deny(@Auth Long userId, @PathVariable Long id, @PathVariable Long uid) { service.decideRequest(userId, id, uid, false); }

    @GetMapping("/groups/{id}/invite")
    public Map<String, Object> invite(@Auth Long userId, @PathVariable Long id) { return service.currentInvite(userId, id); }

    @PostMapping("/groups/{id}/invite/regenerate")
    public Map<String, Object> regenerate(@Auth Long userId, @PathVariable Long id) { return service.regenerate(userId, id); }

    @PostMapping("/groups/{id}/invite/revoke")
    public Map<String, Object> revoke(@Auth Long userId, @PathVariable Long id) { return service.revoke(userId, id); }

    public record MembersIn(List<Long> userIds) {}
    public record AppearanceIn(String name, String theme) {}

    /** Add people straight in (from contacts or by mobile number), no invite link needed. */
    @PostMapping("/groups/{id}/members")
    public Map<String, Object> addMembers(@Auth Long userId, @PathVariable Long id, @RequestBody MembersIn in) {
        return service.addMembers(userId, id, in.userIds());
    }

    @PostMapping("/groups/{id}/appearance")
    public Map<String, Object> appearance(@Auth Long userId, @PathVariable Long id, @RequestBody AppearanceIn in) {
        return service.appearance(userId, id, in.name(), in.theme());
    }

    public record PeerIn(Long userId) {}
    public record PhonesIn(List<String> phones) {}

    /** Opens the one-to-one chat with someone, creating it the first time. */
    @PostMapping("/chats/direct")
    public Map<String, Object> direct(@Auth Long userId, @RequestBody PeerIn in) { return service.direct(userId, in.userId()); }

    /**
     * Which of these phone numbers (from the person's address book) are on Jhamgat. Numbers are only compared,
     * never stored. Returns the number as sent, so the app can line results up with its contact list.
     */
    @PostMapping("/contacts/match")
    public List<Map<String, Object>> match(@Auth Long userId, @RequestBody PhonesIn in) {
        if (in.phones() == null || in.phones().isEmpty()) return List.of();
        if (in.phones().size() > 3000) throw ApiException.bad("TOO_MANY_CONTACTS", "Too many contacts in one go.");
        Map<String, List<String>> byE164 = new HashMap<>();
        for (String raw : in.phones()) {
            try {
                byE164.computeIfAbsent(OtpService.normalisePhone(raw), k -> new ArrayList<>()).add(raw);
            } catch (ApiException ignored) {
                // Landlines and foreign numbers can't have an account.
            }
        }
        if (byE164.isEmpty()) return List.of();
        List<Map<String, Object>> out = new ArrayList<>();
        for (User u : users.findByPhoneInAndDeletedAtIsNullAndSuspendedAtIsNull(byE164.keySet())) {
            // People who joined but haven't typed their name yet still match: the app shows the contact's name.
            if (u.getId().equals(userId)) continue;
            for (String raw : byE164.get(u.getPhone())) out.add(Map.of("phone", raw, "user", UserSummary.of(u)));
        }
        return out;
    }

    /**
     * People I already share an active chat or group with. Jhamgat Web uses this in place of the phone's address
     * book (a browser can't read contacts). No phone numbers: only what members already see of each other.
     */
    @GetMapping("/contacts/known")
    public List<Map<String, Object>> known(@Auth Long userId) {
        Set<Long> groups = new HashSet<>();
        for (Membership m : memberships.findByUserId(userId)) if (m.isActive()) groups.add(m.getGroupId());
        Set<Long> ids = new LinkedHashSet<>();
        for (Long g : groups) {
            for (Membership m : memberships.findByGroupIdAndStatus(g, Membership.Status.ACTIVE)) {
                if (!m.getUserId().equals(userId)) ids.add(m.getUserId());
            }
        }
        List<Map<String, Object>> out = new ArrayList<>();
        for (User u : users.findAllById(ids)) {
            if (u.getDisplayName() == null || u.getDeletedAt() != null || u.getSuspendedAt() != null) continue;
            out.add(Map.of("user", UserSummary.of(u)));
        }
        return out;
    }

    @GetMapping("/invites/preview")
    public Map<String, Object> preview(@RequestParam String code) { return service.preview(code); }

    @PostMapping("/invites/accept")
    public Map<String, Object> accept(@Auth Long userId, @RequestBody Code c) { return service.accept(userId, c.code()); }

    @PostMapping("/invites/request-fresh")
    public void requestFresh(@Auth Long userId, @RequestBody Code c) { service.requestFresh(userId, c.code()); }
}

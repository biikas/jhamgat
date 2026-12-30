package np.groupexpenses.user;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupRepository;
import np.groupexpenses.group.Membership;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.support.SupportEntities.BlockRepository;
import org.springframework.web.bind.annotation.*;

import java.util.*;

/**
 * Someone else's profile, like WhatsApp's contact info: name, photo, groups in common and whether you blocked them.
 * The phone number is shown only to people who already share a chat or group with them.
 */
@RestController
@RequestMapping("/api/people")
@RequiredArgsConstructor
public class PeopleController {
    private final UserRepository users;
    private final MembershipRepository memberships;
    private final GroupRepository groups;
    private final BlockRepository blocks;

    @GetMapping("/{id}")
    public Map<String, Object> profile(@Auth Long userId, @PathVariable Long id) {
        User u = users.findById(id).filter(x -> x.getDeletedAt() == null)
                .orElseThrow(() -> ApiException.notFound("Person"));
        Set<Long> mine = new HashSet<>();
        for (Membership m : memberships.findByUserId(userId)) if (m.isActive()) mine.add(m.getGroupId());
        Set<Long> shared = new LinkedHashSet<>();
        for (Membership m : memberships.findByUserId(id)) if (m.isActive() && mine.contains(m.getGroupId())) shared.add(m.getGroupId());
        List<Map<String, Object>> common = new ArrayList<>();
        Long directId = null;
        for (Group g : groups.findAllById(shared)) {
            if (g.isDirect()) {
                directId = g.getId();
                continue;
            }
            int n = memberships.findByGroupIdAndStatus(g.getId(), Membership.Status.ACTIVE).size();
            common.add(Map.of("id", g.getId(), "name", g.getName() == null ? "Group" : g.getName(), "members", n));
        }
        boolean blockedByMe = blocks.findByBlockerIdAndBlockedId(userId, id).isPresent();
        boolean blockedMe = blocks.findByBlockerIdAndBlockedId(id, userId).isPresent();
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("user", UserSummary.of(u));
        out.put("me", id.equals(userId));
        out.put("phone", !shared.isEmpty() || id.equals(userId) ? u.getPhone() : null);
        out.put("joinedAt", u.getCreatedAt());
        out.put("commonGroups", common);
        out.put("directChatId", directId);
        out.put("blockedByMe", blockedByMe);
        // If they blocked you, nothing more is shown (and they don't learn that you looked).
        out.put("available", !blockedMe);
        out.put("trekLevel", u.getTrekLevel());
        out.put("status", blockedMe ? null : u.currentStatus());
        return out;
    }
}

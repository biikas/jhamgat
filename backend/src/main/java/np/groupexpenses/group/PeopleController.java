package np.groupexpenses.group;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.support.SupportEntities.BlockRepository;
import np.groupexpenses.user.Presence;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserRepository;
import np.groupexpenses.user.UserSummary;
import org.springframework.web.bind.annotation.*;

import java.util.*;

/**
 * Someone else's profile, like WhatsApp's contact info: name, photo, online status, groups in common, the direct
 * chat with them, and their phone number so it can be saved to the phone's contacts.
 *
 * The number is shown only to people who share an active group or direct chat with them, only when they allow it
 * (phone visibility CHATS, the default), and never when they have blocked the viewer.
 */
@RestController
@RequestMapping("/api/people")
@RequiredArgsConstructor
public class PeopleController {
    private final UserRepository users;
    private final MembershipRepository memberships;
    private final GroupRepository groups;
    private final BlockRepository blocks;
    private final Presence presence;

    @GetMapping("/{id}")
    public Map<String, Object> person(@Auth Long userId, @PathVariable Long id) {
        if (id.equals(userId)) throw ApiException.bad("SELF", "This is you. Open Profile to see your own details.");
        User u = users.findById(id).orElseThrow(() -> ApiException.notFound("Person"));
        if (u.getDeletedAt() != null || u.getDisplayName() == null) throw ApiException.notFound("Person");

        Set<Long> mine = new HashSet<>();
        for (Membership m : memberships.findByUserId(userId)) if (m.isActive()) mine.add(m.getGroupId());
        List<Map<String, Object>> common = new ArrayList<>();
        Long directId = null;
        boolean shareActive = false;
        String key = Math.min(userId, id) + ":" + Math.max(userId, id);
        for (Membership m : memberships.findByUserId(id)) {
            if (!m.isActive() || !mine.contains(m.getGroupId())) continue;
            Group g = groups.findById(m.getGroupId()).orElse(null);
            if (g == null) continue;
            shareActive = true;
            if ("DIRECT".equals(g.getKind())) {
                if (key.equals(g.getDirectKey())) directId = g.getId();
                continue;
            }
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("id", g.getId());
            row.put("name", g.getName());
            row.put("theme", g.getTheme());
            row.put("archived", g.getArchivedAt() != null);
            row.put("memberCount", memberships.findByGroupIdAndStatus(g.getId(), Membership.Status.ACTIVE).size());
            common.add(row);
        }
        if (directId == null) directId = groups.findByDirectKey(key).map(Group::getId).orElse(null);
        common.sort(Comparator.comparing(r -> ((String) r.get("name")).toLowerCase()));

        boolean blockedByMe = blocks.findByBlockerIdAndBlockedId(userId, id).isPresent();
        boolean blockedMe = blocks.findByBlockerIdAndBlockedId(id, userId).isPresent();
        boolean active = u.getSuspendedAt() == null;
        boolean phoneShown = shareActive && active && !blockedMe && !u.isOfficial() && "CHATS".equals(u.getPhoneVisibility());

        Map<String, Object> out = new LinkedHashMap<>();
        out.put("user", UserSummary.of(u));
        out.put("phone", phoneShown ? u.getPhone() : null);
        // Why there's no number, so the app can say so plainly.
        out.put("phoneHidden", phoneShown ? null : !shareActive ? "NOT_CONNECTED" : "PRIVATE");
        if (shareActive && !blockedMe) out.putAll(presence.view(id));
        out.put("groupsInCommon", common);
        out.put("directChatId", directId);
        out.put("canMessage", active && !u.isOfficial() && !blockedMe);
        out.put("blockedByMe", blockedByMe);
        out.put("official", u.isOfficial());
        out.put("joinedAt", u.getCreatedAt());
        return out;
    }
}

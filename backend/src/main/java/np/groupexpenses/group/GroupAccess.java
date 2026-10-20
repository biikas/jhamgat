package np.groupexpenses.group;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Optional;

/** Central membership and role checks. */
@Component
@RequiredArgsConstructor
public class GroupAccess {
    private final MembershipRepository memberships;
    private final GroupRepository groups;

    public Group group(Long groupId) {
        return groups.findById(groupId).orElseThrow(() -> ApiException.notFound("Group"));
    }

    public Optional<Membership> membership(Long groupId, Long userId) {
        return memberships.findByGroupIdAndUserId(groupId, userId);
    }

    public Membership requireActive(Long groupId, Long userId) {
        return membership(groupId, userId).filter(Membership::isActive)
                .orElseThrow(() -> ApiException.notFound("Group"));
    }

    public Membership requireManager(Long groupId, Long userId) {
        Membership m = requireActive(groupId, userId);
        if (!m.canManage()) throw ApiException.forbidden("Only the group owner or an admin can do this.");
        return m;
    }

    public Membership requireOwner(Long groupId, Long userId) {
        Membership m = requireActive(groupId, userId);
        if (m.getRole() != Membership.Role.OWNER) throw ApiException.forbidden("Only the group owner can do this.");
        return m;
    }

    public List<Long> activeMemberIds(Long groupId) {
        return memberships.findByGroupIdAndStatus(groupId, Membership.Status.ACTIVE).stream().map(Membership::getUserId).toList();
    }

    public boolean isActive(Long groupId, Long userId) {
        return membership(groupId, userId).map(Membership::isActive).orElse(false);
    }
}

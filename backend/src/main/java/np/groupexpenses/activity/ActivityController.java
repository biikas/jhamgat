package np.groupexpenses.activity;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.user.UserLookup;
import org.springframework.web.bind.annotation.*;

import java.util.*;

@RestController
@RequestMapping("/api/activity")
@RequiredArgsConstructor
public class ActivityController {
    private final ActivityRepository repo;
    private final UserLookup users;
    private final np.groupexpenses.call.CallRepository calls;
    private final np.groupexpenses.group.GroupService groups;

    @GetMapping
    public Map<String, Object> feed(@Auth Long userId, @RequestParam(defaultValue = "ALL") String filter) {
        List<ActivityItem> all = repo.findTop200ByUserIdOrderByCreatedAtDesc(userId);
        List<ActivityItem> items = all.stream()
                // Chat entries only matter until the chat is read; seen messages don't clutter Activity.
                .filter(a -> !("MESSAGES".equals(a.getCategory()) && !a.isUnread()))
                .filter(a -> switch (filter) {
            case "PAYMENTS" -> a.getCategory().equals("PAYMENTS") || a.getCategory().equals("EXPENSES");
            case "PLANS" -> a.getCategory().equals("PLANS");
            case "MESSAGES" -> a.getCategory().equals("MESSAGES");
            case "COMMUNITY" -> a.getCategory().equals("COMMUNITY");
            default -> true;
        }).toList();
        var actors = users.summaries(items.stream().map(ActivityItem::getActorId).filter(Objects::nonNull).toList());
        List<Map<String, Object>> waiting = new ArrayList<>();
        List<Map<String, Object>> earlier = new ArrayList<>();
        for (ActivityItem a : items) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", a.getId());
            m.put("category", a.getCategory());
            m.put("type", a.getType());
            m.put("title", a.getTitle());
            m.put("body", a.getBody());
            m.put("groupId", a.getGroupId());
            m.put("refType", a.getRefType());
            m.put("refId", a.getRefId());
            m.put("unread", a.isUnread());
            m.put("count", a.getEventCount());
            m.put("actionRequired", a.isActionRequired() && a.getResolvedAt() == null);
            m.put("createdAt", a.getCreatedAt());
            m.put("actor", a.getActorId() == null ? null : actors.get(a.getActorId()));
            (a.isActionRequired() && a.getResolvedAt() == null ? waiting : earlier).add(m);
        }
        return Map.of("waiting", waiting, "earlier", earlier,
                "unreadCount", repo.countByUserIdAndUnreadTrue(userId),
                "waitingCount", repo.countByUserIdAndActionRequiredTrueAndResolvedAtIsNull(userId));
    }

    /**
     * Cheap check the app calls every few seconds while open: when {@code latestId} changes, something new happened
     * and the app refreshes what's on screen. {@code latest} is the newest item, for an in-app banner.
     */
    @GetMapping("/pulse")
    public Map<String, Object> pulse(@Auth Long userId) {
        Map<String, Object> m = new LinkedHashMap<>();
        ActivityItem a = repo.findFirstByUserIdOrderByIdDesc(userId).orElse(null);
        m.put("latestId", a == null ? 0 : a.getId());
        // Grouped chat notifications are updated in place ("3 new messages"), so also report the newest change time.
        m.put("latestAt", repo.findFirstByUserIdOrderByCreatedAtDesc(userId).map(x -> x.getCreatedAt().toString()).orElse(""));
        m.put("unreadCount", repo.countByUserIdAndUnreadTrue(userId));
        m.put("waitingCount", repo.countByUserIdAndActionRequiredTrueAndResolvedAtIsNull(userId));
        m.put("unreadMessages", groups.unreadMessages(userId));
        if (a != null && a.isUnread()) {
            Map<String, Object> l = new LinkedHashMap<>();
            l.put("id", a.getId());
            l.put("title", a.getTitle());
            l.put("body", a.getBody());
            l.put("refType", a.getRefType());
            l.put("refId", a.getRefId());
            l.put("groupId", a.getGroupId());
            l.put("actionRequired", a.isActionRequired() && a.getResolvedAt() == null);
            m.put("latest", l);
        }
        // A call ringing for me: the app's backup when the push didn't arrive (no Google services, flaky network).
        calls.findByCalleeIdAndStatusOrderByIdDesc(userId, np.groupexpenses.call.Call.RINGING).stream()
                .filter(c -> c.getCreatedAt().isAfter(java.time.Instant.now().minusSeconds(45))).findFirst()
                .ifPresent(c -> m.put("ringingCall", Map.of("callId", c.getId(), "groupId", c.getGroupId(),
                        "callerName", users.get(c.getCallerId()).getName())));
        return m;
    }

    @PostMapping("/{id}/read")
    public void read(@Auth Long userId, @PathVariable Long id) {
        ActivityItem a = repo.findById(id).filter(x -> x.getUserId().equals(userId))
                .orElseThrow(() -> ApiException.notFound("Activity item"));
        a.setUnread(false);
        repo.save(a);
    }

    @PostMapping("/read-all")
    public void readAll(@Auth Long userId) {
        repo.findTop200ByUserIdOrderByCreatedAtDesc(userId).stream().filter(ActivityItem::isUnread).forEach(a -> {
            a.setUnread(false);
            repo.save(a);
        });
    }
}

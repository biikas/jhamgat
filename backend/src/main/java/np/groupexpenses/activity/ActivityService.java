package np.groupexpenses.activity;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.push.PushService;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.Collection;
import java.util.Objects;

/**
 * Writes Activity items and hands each new one to {@link PushService} for a phone notification. The in-app feed is
 * the source of truth, so the app stays usable when push is denied, not configured, or fails.
 */
@Service
@RequiredArgsConstructor
public class ActivityService {
    private final ActivityRepository repo;
    private final PushService push;

    public ActivityItem notify(Long userId, String category, String type, String title, String body,
                               Long groupId, Long actorId, String refType, Long refId, boolean actionRequired) {
        ActivityItem a = new ActivityItem();
        a.setUserId(userId);
        a.setCategory(category);
        a.setType(type);
        a.setTitle(title);
        a.setBody(body);
        a.setGroupId(groupId);
        a.setActorId(actorId);
        a.setRefType(refType);
        a.setRefId(refId);
        a.setActionRequired(actionRequired);
        // The actor's own action never shows as unread for them.
        if (Objects.equals(userId, actorId)) a.setUnread(false);
        ActivityItem saved = repo.save(a);
        push.onActivity(saved);
        return saved;
    }

    public void notifyAll(Collection<Long> userIds, Long exceptUserId, String category, String type, String title,
                          String body, Long groupId, Long actorId, String refType, Long refId) {
        for (Long u : userIds) {
            if (!Objects.equals(u, exceptUserId)) notify(u, category, type, title, body, groupId, actorId, refType, refId, false);
        }
    }

    /** Resolves open action items of a given type for a record (e.g. a claim was confirmed). */
    public void resolve(String refType, Long refId, String type) {
        for (ActivityItem a : repo.findByRefTypeAndRefIdAndResolvedAtIsNull(refType, refId)) {
            if (a.isActionRequired() && (type == null || type.equals(a.getType()))) {
                a.setResolvedAt(Instant.now());
                repo.save(a);
            }
        }
    }

    /** Resolves one person's open action items of a given type for a record. */
    public void resolveFor(Long userId, String refType, Long refId, String type) {
        for (ActivityItem a : repo.findByRefTypeAndRefIdAndResolvedAtIsNull(refType, refId)) {
            if (a.isActionRequired() && a.getUserId().equals(userId) && type.equals(a.getType())) {
                a.setResolvedAt(Instant.now());
                repo.save(a);
            }
        }
    }

    public boolean hasOpen(Long userId, String refType, Long refId, String type) {
        return repo.findByRefTypeAndRefIdAndResolvedAtIsNull(refType, refId).stream()
                .anyMatch(a -> a.isActionRequired() && a.getUserId().equals(userId) && type.equals(a.getType()));
    }
}

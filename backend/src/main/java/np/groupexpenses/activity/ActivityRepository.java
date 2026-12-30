package np.groupexpenses.activity;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface ActivityRepository extends JpaRepository<ActivityItem, Long> {
    List<ActivityItem> findTop200ByUserIdOrderByCreatedAtDesc(Long userId);
    List<ActivityItem> findByRefTypeAndRefIdAndResolvedAtIsNull(String refType, Long refId);
    long countByUserIdAndUnreadTrue(Long userId);
    /** The unread "new messages" entries of one chat for one person: a direct lookup, not the whole feed. */
    List<ActivityItem> findByUserIdAndGroupIdAndCategoryAndUnreadTrueOrderByCreatedAtDesc(Long userId, Long groupId, String category);
    java.util.Optional<ActivityItem> findFirstByUserIdOrderByIdDesc(Long userId);
    java.util.Optional<ActivityItem> findFirstByUserIdOrderByCreatedAtDesc(Long userId);
    long countByUserIdAndActionRequiredTrueAndResolvedAtIsNull(Long userId);
}

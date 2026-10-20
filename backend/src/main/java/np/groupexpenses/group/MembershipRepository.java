package np.groupexpenses.group;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface MembershipRepository extends JpaRepository<Membership, Long> {
    Optional<Membership> findByGroupIdAndUserId(Long groupId, Long userId);
    List<Membership> findByUserId(Long userId);
    List<Membership> findByGroupId(Long groupId);
    List<Membership> findByGroupIdAndStatus(Long groupId, Membership.Status status);
}

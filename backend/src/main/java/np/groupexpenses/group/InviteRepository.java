package np.groupexpenses.group;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface InviteRepository extends JpaRepository<Invite, Long> {
    Optional<Invite> findByCode(String code);
    List<Invite> findByGroupIdAndRevokedAtIsNullOrderByCreatedAtDesc(Long groupId);
}

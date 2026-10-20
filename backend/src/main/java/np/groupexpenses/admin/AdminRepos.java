package np.groupexpenses.admin;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public final class AdminRepos {
    private AdminRepos() {}

    public interface AdminUserRepository extends JpaRepository<AdminUser, Long> {
        Optional<AdminUser> findByUsernameIgnoreCase(String username);
        List<AdminUser> findAllByOrderByIdAsc();
        long countByRoleAndActiveTrue(String role);
    }

    public interface AdminAuditRepository extends JpaRepository<AdminAudit, Long> {
        Page<AdminAudit> findAllByOrderByIdDesc(Pageable page);
        Page<AdminAudit> findByAdminIdOrderByIdDesc(Long adminId, Pageable page);
        List<AdminAudit> findTop20ByTargetTypeAndTargetIdOrderByIdDesc(String targetType, Long targetId);
    }
}

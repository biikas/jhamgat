package np.groupexpenses.profile;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface ReceivingProfileRepository extends JpaRepository<ReceivingProfile, Long> {
    boolean existsByQrFileId(Long fileId);
    List<ReceivingProfile> findByUserIdAndRetiredAtIsNullOrderByIdAsc(Long userId);
    Optional<ReceivingProfile> findFirstByUserIdAndRetiredAtIsNullAndIsDefaultTrue(Long userId);
}

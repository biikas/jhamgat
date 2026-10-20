package np.groupexpenses.outing;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface OutingRepository extends JpaRepository<Outing, Long> {
    List<Outing> findByGroupIdOrderByStartAtDesc(Long groupId);
    List<Outing> findByGroupIdIn(List<Long> groupIds);
}

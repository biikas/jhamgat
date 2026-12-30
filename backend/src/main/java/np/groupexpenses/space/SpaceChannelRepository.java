package np.groupexpenses.space;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface SpaceChannelRepository extends JpaRepository<SpaceChannel, Long> {
    List<SpaceChannel> findBySpaceIdOrderByPositionAscIdAsc(Long spaceId);
    Optional<SpaceChannel> findByGroupId(Long groupId);
}

package np.groupexpenses.outing;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface RsvpRepository extends JpaRepository<Rsvp, Long> {
    List<Rsvp> findByOutingId(Long outingId);
    Optional<Rsvp> findByOutingIdAndUserId(Long outingId, Long userId);
}

package np.groupexpenses.call;

import org.springframework.data.jpa.repository.JpaRepository;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Collection;
import java.util.List;

public interface CallRepository extends JpaRepository<Call, Long> {
    List<Call> findByCalleeIdAndStatusOrderByIdDesc(Long calleeId, String status);
    List<Call> findByStatusIn(Collection<String> statuses);
    List<Call> findByCallerIdAndStatusInOrCalleeIdAndStatusIn(Long callerId, Collection<String> s1, Long calleeId, Collection<String> s2);

    /** My call log, newest first, without the calls I cleared. */
    @Query("select c from Call c where (c.callerId = :u and c.callerHidden = false) or (c.calleeId = :u and c.calleeHidden = false) order by c.id desc")
    List<Call> history(@Param("u") Long userId, Pageable page);
}

package np.groupexpenses.auth;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface OtpChallengeRepository extends JpaRepository<OtpChallenge, Long> {
    Optional<OtpChallenge> findFirstByPhoneAndPurposeOrderByCreatedAtDesc(String phone, String purpose);
    List<OtpChallenge> findByPhoneAndCreatedAtAfter(String phone, Instant after);

    /** Atomically uses one attempt; returns 0 when the limit is already reached. */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update OtpChallenge c set c.attempts = c.attempts + 1 where c.id = :id and c.attempts < :max and c.consumed = false")
    int claimAttempt(@Param("id") Long id, @Param("max") int max);

    @Query("select c.attempts from OtpChallenge c where c.id = :id")
    int attemptsOf(@Param("id") Long id);

    /** Atomically marks the code used; returns 0 if it was already consumed. */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update OtpChallenge c set c.consumed = true where c.id = :id and c.consumed = false")
    int consume(@Param("id") Long id);
}

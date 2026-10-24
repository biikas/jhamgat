package np.groupexpenses.activity;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.RequiredArgsConstructor;
import lombok.Setter;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;

/** "Needs you" items a person removed from their Dashboard. They still show inside that chat. */
@Component
@RequiredArgsConstructor
public class HomeDismissals {
    private final Repo repo;

    public List<String> keysOf(Long userId) {
        return repo.findByUserId(userId).stream().map(Dismissal::getItemKey).toList();
    }

    @Transactional
    public void add(Long userId, String key) {
        if (repo.existsByUserIdAndItemKey(userId, key)) return;
        Dismissal d = new Dismissal();
        d.setUserId(userId);
        d.setItemKey(key);
        try {
            repo.saveAndFlush(d);
        } catch (DataIntegrityViolationException dup) {
            // Double tap: already removed.
        }
    }

    @Transactional
    public void remove(Long userId, String key) {
        repo.deleteByUserIdAndItemKey(userId, key);
    }

    @Entity(name = "HomeDismissal")
    @Table(name = "home_dismissal", uniqueConstraints = @UniqueConstraint(name = "uk_home_dismissal_user_id_item_key", columnNames = {"userId", "itemKey"}))
    @Getter @Setter @NoArgsConstructor
    public static class Dismissal {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long userId;
        @Column(length = 120, nullable = false)
        private String itemKey;
        @Column(nullable = false)
        private Instant createdAt = Instant.now();
    }

    public interface Repo extends JpaRepository<Dismissal, Long> {
        List<Dismissal> findByUserId(Long userId);

        boolean existsByUserIdAndItemKey(Long userId, String itemKey);

        void deleteByUserIdAndItemKey(Long userId, String itemKey);
    }
}

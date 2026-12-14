package np.groupexpenses.business;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;

import java.time.Instant;
import java.util.List;

/** "Own a business? Advertise with us": a request from the app that the team follows up in the admin portal. */
@Entity
@Table(name = "business_inquiry")
@Getter @Setter @NoArgsConstructor
public class BusinessInquiry {
    public static final List<String> STATUSES = List.of("NEW", "CONTACTED", "IN_DISCUSSION", "WON", "CLOSED");

    @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    private Long userId;
    @Column(length = 120)
    private String businessName;
    /** RESTAURANT, CAFE, TRAVEL, HOTEL, SHOP, EVENTS, FITNESS, OTHER */
    @Column(length = 24)
    private String category;
    @Column(length = 120)
    private String contactName;
    @Column(length = 20)
    private String contactPhone;
    @Column(length = 160)
    private String email;
    @Column(length = 160)
    private String location;
    /** What they want: comma-separated FEATURED_PLACE, EXPLORE_ADS, OFFERS, EVENTS, GAME_SPONSOR */
    @Column(length = 200)
    private String interests;
    /** UNDER_10K, 10K_50K, 50K_PLUS, NOT_SURE (NPR per month) */
    @Column(length = 16)
    private String budget;
    @Column(length = 1500)
    private String message;
    @Column(length = 16)
    private String status = "NEW";
    @Column(length = 1500)
    private String internalNote;
    private Instant createdAt = Instant.now();
    private Instant updatedAt;

    public interface Repo extends JpaRepository<BusinessInquiry, Long> {
        long countByStatus(String status);
        long countByUserIdAndCreatedAtAfter(Long userId, Instant after);
        List<BusinessInquiry> findByUserIdOrderByIdDesc(Long userId);
    }
}

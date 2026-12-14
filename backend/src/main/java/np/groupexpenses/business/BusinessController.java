package np.groupexpenses.business;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.auth.OtpService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.time.Duration;
import java.time.Instant;
import java.util.*;

@RestController
@RequestMapping("/api/business")
@RequiredArgsConstructor
public class BusinessController {
    static final Set<String> CATEGORIES = Set.of("RESTAURANT", "CAFE", "TRAVEL", "HOTEL", "SHOP", "EVENTS", "FITNESS", "OTHER");
    static final Set<String> INTERESTS = Set.of("FEATURED_PLACE", "EXPLORE_ADS", "OFFERS", "EVENTS", "GAME_SPONSOR");
    static final Set<String> BUDGETS = Set.of("UNDER_10K", "10K_50K", "50K_PLUS", "NOT_SURE");

    private final BusinessInquiry.Repo repo;

    public record In(String businessName, String category, String contactName, String contactPhone, String email,
                     String location, List<String> interests, String budget, String message) {}

    private static String clean(String s, int max) {
        if (s == null) return null;
        String t = s.trim();
        return t.isEmpty() ? null : t.length() > max ? t.substring(0, max) : t;
    }

    @PostMapping("/inquiries")
    public Map<String, Object> submit(@Auth Long userId, @RequestBody In in) {
        if (repo.countByUserIdAndCreatedAtAfter(userId, Instant.now().minus(Duration.ofDays(1))) >= 3) {
            throw ApiException.bad("TOO_MANY", "We already have your request. Our team will contact you soon.");
        }
        String name = clean(in.businessName(), 120);
        String contact = clean(in.contactName(), 120);
        if (name == null) throw ApiException.bad("BUSINESS_NAME", "Enter your business name.");
        if (contact == null) throw ApiException.bad("CONTACT_NAME", "Enter who we should talk to.");
        String phone = OtpService.normalisePhone(in.contactPhone());
        String email = clean(in.email(), 160);
        if (email != null && !email.matches("[^@\\s]+@[^@\\s]+\\.[^@\\s]+")) throw ApiException.bad("EMAIL", "That email doesn't look right.");
        String cat = in.category() != null && CATEGORIES.contains(in.category()) ? in.category() : "OTHER";
        List<String> wants = in.interests() == null ? List.of() : in.interests().stream().filter(INTERESTS::contains).distinct().toList();
        BusinessInquiry b = new BusinessInquiry();
        b.setUserId(userId);
        b.setBusinessName(name);
        b.setCategory(cat);
        b.setContactName(contact);
        b.setContactPhone(phone);
        b.setEmail(email);
        b.setLocation(clean(in.location(), 160));
        b.setInterests(wants.isEmpty() ? null : String.join(",", wants));
        b.setBudget(in.budget() != null && BUDGETS.contains(in.budget()) ? in.budget() : "NOT_SURE");
        b.setMessage(clean(in.message(), 1500));
        b = repo.save(b);
        return Map.of("id", b.getId(), "reference", reference(b), "status", b.getStatus());
    }

    @GetMapping("/inquiries")
    public List<Map<String, Object>> mine(@Auth Long userId) {
        return repo.findByUserIdOrderByIdDesc(userId).stream().map(b -> Map.<String, Object>of(
                "id", b.getId(), "reference", reference(b), "businessName", b.getBusinessName(),
                "status", b.getStatus(), "createdAt", b.getCreatedAt())).toList();
    }

    public static String reference(BusinessInquiry b) { return "BIZ-" + (1000 + b.getId()); }
}

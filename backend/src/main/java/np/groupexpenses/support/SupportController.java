package np.groupexpenses.support;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.auth.OtpService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.common.Hashing;
import np.groupexpenses.support.SupportEntities.*;
import np.groupexpenses.user.UserLookup;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Reports, blocks and support tickets. Support can investigate and reply but cannot mark a bank
 * payment received, change anyone's payment details, or delete shared history.
 */
@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class SupportController {
    private static final Set<String> TARGETS = Set.of("MESSAGE", "USER", "QR", "EXPENSE", "POST", "COMMENT");

    private final ReportRepository reports;
    private final BlockRepository blocks;
    private final np.groupexpenses.official.OfficialThreads official;
    private final TicketRepository tickets;
    private final UserLookup users;

    public record ReportIn(String targetType, Long targetId, String reason, String details) {}
    public record TicketIn(String category, String subject, String body, Long expenseId, Long claimId, boolean consentToViewRecords) {}
    public record RecoveryIn(String oldPhone, String contactPhone, String name, String details) {}

    @PostMapping("/reports")
    public Map<String, Object> report(@Auth Long userId, @RequestBody ReportIn in) {
        if (!TARGETS.contains(in.targetType()) || in.targetId() == null) throw ApiException.bad("VALIDATION", "Choose what you're reporting.");
        if (in.reason() == null || in.reason().isBlank()) throw ApiException.bad("REASON_REQUIRED", "Choose a reason.");
        ContentReport r = new ContentReport();
        r.setReporterId(userId);
        r.setTargetType(in.targetType());
        r.setTargetId(in.targetId());
        r.setReason(in.reason());
        r.setDetails(in.details());
        reports.save(r);
        return Map.of("id", r.getId(), "message", "Thanks. Our team will review this. The person isn't told who reported them.");
    }

    @GetMapping("/blocks")
    public List<Map<String, Object>> listBlocks(@Auth Long userId) {
        return blocks.findByBlockerId(userId).stream().map(b -> Map.<String, Object>of("user", users.summary(b.getBlockedId()))).toList();
    }

    @PostMapping("/blocks/{uid}")
    public void block(@Auth Long userId, @PathVariable Long uid) {
        if (uid.equals(userId)) throw ApiException.bad("VALIDATION", "You can't block yourself.");
        if (official.isOfficial(uid)) throw ApiException.bad("OFFICIAL", "The Jhamgat account can't be blocked. Mute its chat instead.");
        if (blocks.findByBlockerIdAndBlockedId(userId, uid).isPresent()) return;
        Block b = new Block();
        b.setBlockerId(userId);
        b.setBlockedId(uid);
        blocks.save(b);
    }

    @DeleteMapping("/blocks/{uid}")
    public void unblock(@Auth Long userId, @PathVariable Long uid) {
        blocks.findByBlockerIdAndBlockedId(userId, uid).ifPresent(blocks::delete);
    }

    @GetMapping("/support/tickets")
    public List<SupportTicket> myTickets(@Auth Long userId) { return tickets.findByUserIdOrderByIdDesc(userId); }

    @PostMapping("/support/tickets")
    public Map<String, Object> ticket(@Auth Long userId, @RequestBody TicketIn in) {
        if (in.body() == null || in.body().isBlank()) throw ApiException.bad("BODY_REQUIRED", "Tell us what happened.");
        SupportTicket t = new SupportTicket();
        t.setUserId(userId);
        t.setCategory(in.category() == null ? "OTHER" : in.category());
        t.setSubject(in.subject() == null ? t.getCategory() : in.subject());
        t.setBody(in.body().trim());
        t.setExpenseId(in.expenseId());
        t.setClaimId(in.claimId());
        t.setConsentToViewRecords(in.consentToViewRecords());
        t.setReference("GE-" + Hashing.randomCode(6));
        tickets.save(t);
        String extra = "PAYMENT".equals(t.getCategory())
                ? " We can't confirm or reverse bank transfers. For a failed or wrong-recipient transfer, contact your bank or wallet provider too."
                : "";
        return Map.of("reference", t.getReference(), "status", t.getStatus(),
                "message", "We've received your request (" + t.getReference() + ")." + extra);
    }

    /**
     * Support-assisted recovery for people who lost their number. Owning a phone number alone never
     * proves ownership of an older account; the verification method is an open implementation dependency.
     */
    @PostMapping("/support/recovery")
    public Map<String, Object> recovery(@RequestBody RecoveryIn in) {
        String contact = OtpService.normalisePhone(in.contactPhone());
        SupportTicket t = new SupportTicket();
        t.setCategory("ACCOUNT_RECOVERY");
        t.setSubject("Recovery for " + (in.oldPhone() == null ? "unknown number" : in.oldPhone()));
        t.setBody((in.name() == null ? "" : "Name: " + in.name() + "\n") + (in.details() == null ? "" : in.details()));
        t.setContactPhone(contact);
        t.setReference("GE-" + Hashing.randomCode(6));
        tickets.save(t);
        return Map.of("reference", t.getReference(),
                "message", "Request received. Our team will contact you on " + contact + ". Keep your reference: " + t.getReference() + ".");
    }
}

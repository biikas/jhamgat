package np.groupexpenses.payment;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class PaymentController {
    private final ClaimService service;

    public record Note(String note, Long lockVersion, Long moneyAccountId) {}
    public record Differs(Long actualAmountMinor, String note, Long lockVersion) {}

    @GetMapping("/expenses/{id}/pay-context")
    public Map<String, Object> payContext(@Auth Long userId, @PathVariable Long id) { return service.payContext(userId, id); }

    @PostMapping("/expenses/{id}/request-payment-details")
    public Map<String, Object> requestDetails(@Auth Long userId, @PathVariable Long id) { return service.requestPaymentDetails(userId, id); }

    @PostMapping("/expenses/{id}/claims")
    public Map<String, Object> report(@Auth Long userId, @PathVariable Long id, @RequestBody ClaimService.ReportInput in) {
        return service.report(userId, id, in);
    }

    @PostMapping("/expenses/{id}/recorded-payments")
    public Map<String, Object> record(@Auth Long userId, @PathVariable Long id, @RequestBody ClaimService.RecordInput in) {
        return service.record(userId, id, in);
    }

    @PostMapping("/expenses/{id}/refunds")
    public Map<String, Object> refund(@Auth Long userId, @PathVariable Long id, @RequestBody ClaimService.RefundInput in) {
        return service.recordRefund(userId, id, in);
    }

    @GetMapping("/claims/inbox")
    public List<Map<String, Object>> inbox(@Auth Long userId) { return service.inbox(userId); }

    @GetMapping("/claims/{id}")
    public Map<String, Object> view(@Auth Long userId, @PathVariable Long id) { return service.view(userId, id); }

    @PostMapping("/claims/{id}/confirm")
    public Map<String, Object> confirm(@Auth Long userId, @PathVariable Long id, @RequestBody(required = false) Note n) {
        return service.confirm(userId, id, n == null ? null : n.lockVersion(), n == null ? null : n.moneyAccountId());
    }

    @PostMapping("/claims/{id}/not-received")
    public Map<String, Object> notReceived(@Auth Long userId, @PathVariable Long id, @RequestBody Note n) {
        return service.notReceived(userId, id, n.note(), n.lockVersion());
    }

    @PostMapping("/claims/{id}/amount-differs")
    public Map<String, Object> differs(@Auth Long userId, @PathVariable Long id, @RequestBody Differs d) {
        return service.amountDiffers(userId, id, d.actualAmountMinor(), d.note(), d.lockVersion());
    }

    @PostMapping("/claims/{id}/accept-correction")
    public Map<String, Object> acceptCorrection(@Auth Long userId, @PathVariable Long id) { return service.acceptCorrection(userId, id); }

    @PostMapping("/claims/{id}/recheck")
    public Map<String, Object> recheck(@Auth Long userId, @PathVariable Long id, @RequestBody(required = false) Note n) {
        return service.requestRecheck(userId, id, n == null ? null : n.note());
    }

    @PostMapping("/claims/{id}/withdraw")
    public Map<String, Object> withdraw(@Auth Long userId, @PathVariable Long id, @RequestBody(required = false) Note n) {
        return service.withdraw(userId, id, n == null ? null : n.note());
    }

    @PostMapping("/claims/{id}/reverse")
    public Map<String, Object> reverse(@Auth Long userId, @PathVariable Long id, @RequestBody Note n) {
        return service.reverse(userId, id, n.note());
    }

    @PostMapping("/claims/{id}/flag")
    public Map<String, Object> flag(@Auth Long userId, @PathVariable Long id, @RequestBody Note n) {
        return service.flag(userId, id, n.note());
    }

    @PostMapping("/claims/{id}/resolve-flag")
    public Map<String, Object> resolveFlag(@Auth Long userId, @PathVariable Long id, @RequestBody(required = false) Note n) {
        return service.resolveFlag(userId, id, n == null ? null : n.note());
    }
}

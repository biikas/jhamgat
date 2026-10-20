package np.groupexpenses.expense;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/api")
@RequiredArgsConstructor
public class ExpenseController {
    private final ExpenseService service;

    public record Reason(String reason) {}
    public record Ask(Long suggestedAmountMinor, String reason) {}
    public record Respond(String response, boolean resolve) {}
    public record AdjResponse(boolean accept, String note) {}
    public record Remind(Long userId) {}
    public record Approve(Long lockVersion, Long moneyAccountId) {}

    @PostMapping("/expenses")
    public Map<String, Object> create(@Auth Long userId, @RequestBody ExpenseService.ExpenseInput in) { return service.create(userId, in); }

    @GetMapping("/expenses/{id}")
    public Map<String, Object> view(@Auth Long userId, @PathVariable Long id) { return service.view(userId, id); }

    @PutMapping("/expenses/{id}")
    public Map<String, Object> edit(@Auth Long userId, @PathVariable Long id, @RequestBody ExpenseService.ExpenseInput in) {
        service.edit(userId, id, in);
        return service.view(userId, id);
    }

    @PostMapping("/expenses/{id}/approve")
    public Map<String, Object> approve(@Auth Long userId, @PathVariable Long id, @RequestBody(required = false) Approve a) {
        Map<String, Object> myMoney = service.approveAsPayer(userId, id, a == null ? null : a.lockVersion(), a == null ? null : a.moneyAccountId());
        Map<String, Object> v = service.view(userId, id);
        if (myMoney != null) v.put("myMoney", myMoney);
        return v;
    }

    @PostMapping("/expenses/{id}/decline")
    public Map<String, Object> decline(@Auth Long userId, @PathVariable Long id, @RequestBody Reason r) {
        service.declineAsPayer(userId, id, r.reason());
        return service.view(userId, id);
    }

    @PostMapping("/expenses/{id}/void")
    public Map<String, Object> voidExpense(@Auth Long userId, @PathVariable Long id, @RequestBody Reason r) {
        service.voidExpense(userId, id, r.reason());
        return service.view(userId, id);
    }

    @PostMapping("/expenses/{id}/adjustments")
    public Map<String, Object> adjust(@Auth Long userId, @PathVariable Long id, @RequestBody ExpenseService.AdjustmentInput in) {
        return service.proposeAdjustment(userId, id, in);
    }

    @PostMapping("/adjustments/{id}/respond")
    public Map<String, Object> respondAdjustment(@Auth Long userId, @PathVariable Long id, @RequestBody AdjResponse r) {
        return service.respondAdjustment(userId, id, r.accept(), r.note());
    }

    @PostMapping("/adjustments/{id}/cancel")
    public void cancelAdjustment(@Auth Long userId, @PathVariable Long id) { service.cancelAdjustment(userId, id); }

    @PostMapping("/expenses/{id}/questions")
    public Map<String, Object> ask(@Auth Long userId, @PathVariable Long id, @RequestBody Ask a) {
        return service.ask(userId, id, a.suggestedAmountMinor(), a.reason());
    }

    @PostMapping("/questions/{id}/respond")
    public void respond(@Auth Long userId, @PathVariable Long id, @RequestBody Respond r) { service.respond(userId, id, r.response(), r.resolve()); }

    @PostMapping("/expenses/{id}/remind")
    public Map<String, Object> remind(@Auth Long userId, @PathVariable Long id, @RequestBody Remind r) {
        return service.remind(userId, id, r.userId());
    }
}

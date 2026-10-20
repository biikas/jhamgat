package np.groupexpenses.personal;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.auth.RecentAuth;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;
import java.util.Map;

/** My Money: private to the signed-in person. The owner always comes from the session, never the request. */
@RestController
@RequestMapping("/api/me/money")
@RequiredArgsConstructor
public class MyMoneyController {
    private final AccountService accounts;
    private final TransactionService transactions;
    private final SourceLinker linker;
    private final DebtService debts;
    private final OverviewService overview;
    private final TaskSync tasks;
    private final MoneyAccess access;
    private final PeriodService period;

    public record Confirm(String confirm) {}

    // ------------------------------------------------------------------ setup

    @GetMapping
    public Map<String, Object> status(@Auth Long me) { return accounts.status(me); }

    @PostMapping("/enable")
    public Map<String, Object> enable(@Auth Long me, @RequestBody(required = false) AccountService.EnableInput in) { return accounts.enable(me, in); }

    @PatchMapping("/settings")
    public Map<String, Object> settings(@Auth Long me, @RequestBody AccountService.SettingsInput in) { return accounts.settings(me, in); }

    /** {@code from}/{@code to}: the month shown for "this month" figures (the app sends the current Nepali month). */
    @GetMapping("/overview")
    public Map<String, Object> overview(@Auth Long me, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate from, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate to) { return overview.overview(me, from, to); }

    @GetMapping("/obligations")
    public Map<String, Object> obligations(@Auth Long me) { return overview.obligationsView(me); }

    @GetMapping("/reports/spending")
    public Map<String, Object> spending(@Auth Long me, @RequestParam(required = false) String month) { return overview.spending(me, month); }

    @GetMapping("/export")
    public Map<String, Object> export(@Auth Long me) { return overview.export(me); }

    /** Turns My Money off and deletes every private record. Shared bills and payments stay as they are. */
    @DeleteMapping
    public Map<String, Object> delete(@Auth Long me, @RequestBody Confirm in) {
        if (in == null || !"DELETE".equals(in.confirm())) throw ApiException.bad("CONFIRM_REQUIRED", "Type DELETE to confirm.");
        RecentAuth.require();
        overview.wipe(me);
        return Map.of("deleted", true);
    }

    // ------------------------------------------------------------------ diary, stats, budgets

    @GetMapping("/period")
    public Map<String, Object> period(@Auth Long me, @RequestParam(required = false) String month, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate from, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate to) {
        return period.month(me, month, from, to);
    }

    @GetMapping("/daily-totals")
    public Map<String, Object> dailyTotals(@Auth Long me, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate from, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate to) { return period.dailyTotals(me, from, to); }

    @GetMapping("/year")
    public Map<String, Object> year(@Auth Long me, @RequestParam(required = false) Integer year) { return period.year(me, year); }

    @GetMapping("/stats")
    public Map<String, Object> stats(@Auth Long me, @RequestParam(required = false) String month, @RequestParam(required = false) String type,
                                     @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate from, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate to, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate prevFrom) {
        return period.stats(me, month, type, from, to, prevFrom);
    }

    @GetMapping("/budgets")
    public Map<String, Object> budgets(@Auth Long me, @RequestParam(required = false) String month, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate from, @RequestParam(required = false) @org.springframework.format.annotation.DateTimeFormat(iso = org.springframework.format.annotation.DateTimeFormat.ISO.DATE) java.time.LocalDate to) {
        return period.budgets(me, month, from, to);
    }

    @PutMapping("/budgets")
    public Map<String, Object> setBudget(@Auth Long me, @RequestBody PeriodService.BudgetInput in) { return period.setBudget(me, in); }

    @GetMapping("/search")
    public Map<String, Object> search(@Auth Long me, @RequestParam(required = false) String q, @RequestParam(required = false) String categoryId,
                                      @RequestParam(required = false) Long accountId) {
        return period.search(me, q, categoryId, accountId);
    }

    @GetMapping(value = "/export.csv", produces = "text/csv")
    public org.springframework.http.ResponseEntity<String> csv(@Auth Long me) {
        return org.springframework.http.ResponseEntity.ok()
                .header("Content-Disposition", "attachment; filename=\"my-money.csv\"")
                .contentType(org.springframework.http.MediaType.parseMediaType("text/csv; charset=UTF-8"))
                .body("\uFEFF" + period.csv(me)); // BOM so Excel reads Nepali names correctly
    }

    // ------------------------------------------------------------------ accounts

    @GetMapping("/accounts")
    public List<Map<String, Object>> accounts(@Auth Long me) { return accounts.list(me); }

    @PostMapping("/accounts")
    public Map<String, Object> createAccount(@Auth Long me, @RequestBody AccountService.AccountInput in) { return accounts.create(me, in); }

    @GetMapping("/accounts/{id}")
    public Map<String, Object> account(@Auth Long me, @PathVariable Long id, @RequestParam(required = false) Instant before,
                                       @RequestParam(required = false) Long beforeId) {
        return accounts.detail(me, id, before, beforeId);
    }

    @PatchMapping("/accounts/{id}")
    public Map<String, Object> patchAccount(@Auth Long me, @PathVariable Long id, @RequestBody AccountService.AccountPatch in) {
        return accounts.patch(me, id, in);
    }

    @PostMapping("/accounts/{id}/reconciliation-preview")
    public Map<String, Object> preview(@Auth Long me, @PathVariable Long id, @RequestBody AccountService.PreviewInput in) {
        return accounts.preview(me, id, in);
    }

    @PostMapping("/accounts/{id}/reconciliations")
    public Map<String, Object> reconcile(@Auth Long me, @PathVariable Long id, @RequestBody AccountService.ReconcileInput in) {
        return accounts.reconcile(me, id, in);
    }

    // ------------------------------------------------------------------ transactions

    @GetMapping("/transactions")
    public Map<String, Object> transactions(@Auth Long me, @RequestParam(required = false) Long accountId,
                                            @RequestParam(required = false) Instant before, @RequestParam(required = false) Long beforeId) {
        return transactions.list(me, accountId, before, beforeId);
    }

    @PostMapping("/transactions")
    public Map<String, Object> create(@Auth Long me, @RequestBody TransactionService.TxnInput in) { return transactions.create(me, in); }

    @GetMapping("/transactions/{id}")
    public Map<String, Object> transaction(@Auth Long me, @PathVariable Long id) { return transactions.detail(me, id); }

    @PostMapping("/transactions/{id}/correct")
    public Map<String, Object> correct(@Auth Long me, @PathVariable Long id, @RequestBody TransactionService.CorrectInput in) {
        return transactions.correct(me, id, in);
    }

    @PostMapping("/transactions/{id}/reverse")
    public Map<String, Object> reverse(@Auth Long me, @PathVariable Long id, @RequestBody TransactionService.ReverseInput in) {
        return transactions.reverse(me, id, in);
    }

    // ------------------------------------------------------------------ shared records

    @GetMapping("/sources/{type}/{id}/{role}")
    public Map<String, Object> source(@Auth Long me, @PathVariable String type, @PathVariable Long id, @PathVariable String role) {
        return linker.context(me, type, id, role);
    }

    @PostMapping("/source-links")
    public Map<String, Object> link(@Auth Long me, @RequestBody SourceLinker.LinkInput in) { return linker.link(me, in); }

    @PostMapping("/source-links/{id}/unlink")
    public Map<String, Object> unlink(@Auth Long me, @PathVariable Long id, @RequestBody SourceLinker.UnlinkInput in) {
        return linker.unlink(me, id, in);
    }

    @GetMapping("/tasks")
    public List<Map<String, Object>> tasks(@Auth Long me) {
        access.requireEnabled(me);
        tasks.sync(me);
        return tasks.open(me);
    }

    @PostMapping("/tasks/{id}/acknowledge")
    public Map<String, Object> acknowledge(@Auth Long me, @PathVariable Long id, @RequestBody(required = false) TaskSync.AckInput in) {
        tasks.acknowledge(me, id, in);
        return Map.of("resolved", true);
    }

    // ------------------------------------------------------------------ loans

    @GetMapping("/debts")
    public List<Map<String, Object>> debts(@Auth Long me) { return debts.list(me); }

    @PostMapping("/debts")
    public Map<String, Object> createDebt(@Auth Long me, @RequestBody DebtService.DebtInput in) { return debts.create(me, in); }

    @GetMapping("/debts/{id}")
    public Map<String, Object> debt(@Auth Long me, @PathVariable Long id) { return debts.detail(me, id); }

    @PatchMapping("/debts/{id}")
    public Map<String, Object> patchDebt(@Auth Long me, @PathVariable Long id, @RequestBody DebtService.DebtPatch in) { return debts.patch(me, id, in); }

    @PostMapping("/debts/{id}/repayments")
    public Map<String, Object> repay(@Auth Long me, @PathVariable Long id, @RequestBody DebtService.MoveInput in) { return debts.repay(me, id, in); }

    @PostMapping("/debts/{id}/advances")
    public Map<String, Object> advance(@Auth Long me, @PathVariable Long id, @RequestBody DebtService.MoveInput in) { return debts.advance(me, id, in); }

    @PostMapping("/debts/{id}/adjustments")
    public Map<String, Object> adjust(@Auth Long me, @PathVariable Long id, @RequestBody DebtService.AdjustInput in) { return debts.adjust(me, id, in); }
}

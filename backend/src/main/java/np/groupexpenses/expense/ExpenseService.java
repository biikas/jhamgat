package np.groupexpenses.expense;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.chat.ChatService;
import np.groupexpenses.chat.Message;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import np.groupexpenses.expense.Repos.*;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.group.Group;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.outing.Outing;
import np.groupexpenses.outing.OutingRepository;
import np.groupexpenses.payment.Ledger;
import np.groupexpenses.personal.PersonalEntities;
import np.groupexpenses.personal.SourceLinker;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.payment.PaymentRepos.ClaimRepository;
import np.groupexpenses.payment.PaymentRepos.ReminderRepository;
import np.groupexpenses.payment.PaymentRepos.ClaimEventRepository;
import np.groupexpenses.payment.Reminder;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserLookup;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.*;
import java.util.*;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class ExpenseService {
    static final long MAX_TOTAL_MINOR = 100_000_000_00L; // NPR 10 crore sanity cap
    static final ZoneId NEPAL = ZoneId.of("Asia/Kathmandu");

    private final ExpenseRepository expenses;
    private final ShareRepository shares;
    private final RevisionRepository revisions;
    private final QuestionRepository questions;
    private final AdjustmentRepository adjustments;
    private final AdjustmentShareRepository adjustmentShares;
    private final ClaimRepository claims;
    private final ReminderRepository reminders;
    private final ClaimEventRepository claimEventRepo;
    private final OutingRepository outings;
    private final GroupAccess access;
    private final ExpenseAccess expenseAccess;
    private final ActivityService activity;
    private final ChatService chat;
    private final UserLookup users;
    private final FileService files;
    private final SourceLinker myMoney;

    public record ShareInput(Long userId, Long amountMinor) {}

    public record ExpenseInput(String clientRequestId, Long groupId, Long outingId, String title, String category,
                               String merchant, String note, LocalDate expenseDate, Long totalMinor, Long payerId,
                               String splitMode, List<ShareInput> shares, Long receiptFileId, boolean confirmDuplicate,
                               String reason, Long moneyAccountId) {}

    public record AdjustmentInput(Long totalMinor, String splitMode, List<ShareInput> shares, String reason, Long questionId) {}

    // ------------------------------------------------------------------ create & approve

    @Transactional
    public Map<String, Object> create(Long userId, ExpenseInput in) {
        if (in.clientRequestId() == null || in.clientRequestId().isBlank()) {
            throw ApiException.bad("VALIDATION", "Missing request id.");
        }
        Optional<Expense> replay = expenses.findByAuthorIdAndClientRequestId(userId, in.clientRequestId());
        if (replay.isPresent()) return Map.of("expenseId", replay.get().getId(), "replayed", true, "status", replay.get().getStatus());

        access.requireActive(in.groupId(), userId);
        Group g = access.group(in.groupId());
        if (g.getArchivedAt() != null) throw ApiException.conflict("GROUP_ARCHIVED", "This group is archived. Unarchive it to add bills.");
        Outing outing = resolveOuting(in.groupId(), in.outingId());
        long total = validateBasics(in.title(), in.totalMinor());
        Long payerId = in.payerId() == null ? userId : in.payerId();
        if (!access.isActive(in.groupId(), payerId)) throw ApiException.bad("PAYER_INVALID", "The person who paid must be a group member.");
        List<ExpenseShare> computed = computeShares(in.groupId(), total, in.splitMode(), in.shares(), Set.of());
        if (in.receiptFileId() != null) files.requireOwned(in.receiptFileId(), userId, StoredFile.Purpose.RECEIPT);

        if (!in.confirmDuplicate()) {
            Instant since = Instant.now().minus(Duration.ofHours(24));
            Optional<Expense> dup = expenses.findByGroupIdAndPayerIdAndTotalMinorAndCreatedAtAfter(in.groupId(), payerId, total, since)
                    .stream().filter(x -> x.getStatus() != Expense.Status.VOIDED && x.getStatus() != Expense.Status.PAYER_DECLINED)
                    .findFirst();
            if (dup.isPresent()) {
                throw ApiException.conflict("POSSIBLE_DUPLICATE",
                        "A " + Money.format(total) + " bill paid by the same person was added recently: \"" + dup.get().getTitle()
                                + "\". Review it, or continue if this is a separate purchase.",
                        Map.of("existingExpenseId", dup.get().getId(), "existingTitle", dup.get().getTitle()));
            }
        }

        Expense e = new Expense();
        e.setGroupId(in.groupId());
        e.setOutingId(outing == null ? null : outing.getId());
        e.setTitle(in.title().trim());
        e.setCategory(in.category() == null ? "OTHER" : in.category());
        e.setMerchant(blankToNull(in.merchant()));
        e.setNote(blankToNull(in.note()));
        e.setExpenseDate(in.expenseDate() == null ? LocalDate.now(NEPAL) : in.expenseDate());
        e.setTotalMinor(total);
        e.setPayerId(payerId);
        e.setAuthorId(userId);
        e.setSplitMode(normaliseMode(in.splitMode()));
        e.setClientRequestId(in.clientRequestId());
        e.setReceiptFileId(in.receiptFileId());
        e.setStatus(payerId.equals(userId) ? Expense.Status.POSTED : Expense.Status.AWAITING_PAYER_APPROVAL);
        e = expenses.save(e);
        saveShares(e.getId(), computed);
        revision(e, "CREATED", null, userId);

        Map<String, Object> myMoneyResult = null;
        if (e.getStatus() == Expense.Status.POSTED) {
            onPosted(e, userId);
            myMoneyResult = myMoney.recordFromShared(userId, PersonalEntities.SRC_EXPENSE, e.getId(), PersonalEntities.ROLE_PAYER_FUNDING, in.moneyAccountId());
        } else {
            User author = users.get(userId);
            activity.notify(payerId, "EXPENSES", "PAYER_APPROVAL",
                    author.firstName() + " recorded that you paid " + Money.format(total) + " for " + e.getTitle(),
                    "Nobody needs to pay anything until you accept. Check the amount and split.",
                    e.getGroupId(), userId, "EXPENSE", e.getId(), true);
        }
        Map<String, Object> out = new LinkedHashMap<>(Map.of("expenseId", e.getId(), "replayed", false, "status", e.getStatus()));
        if (myMoneyResult != null) out.put("myMoney", myMoneyResult);
        return out;
    }

    @Transactional
    public void approveAsPayer(Long userId, Long expenseId, Long expectedLockVersion) {
        approveAsPayer(userId, expenseId, expectedLockVersion, null);
    }

    /** Accepting as payer can also record which of your own accounts paid the bill (My Money). */
    @Transactional
    public Map<String, Object> approveAsPayer(Long userId, Long expenseId, Long expectedLockVersion, Long moneyAccountId) {
        Expense e = expenses.lockById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        if (!userId.equals(e.getPayerId())) throw ApiException.forbidden("Only the named payer can accept this bill.");
        if (e.getStatus() == Expense.Status.POSTED) return null; // repeated tap
        if (e.getStatus() != Expense.Status.AWAITING_PAYER_APPROVAL) throw ApiException.conflict("STATE", "This bill is no longer awaiting your approval.");
        // The payer accepts exactly the version they were shown, never a later edit.
        if (expectedLockVersion == null || expectedLockVersion != e.getLockVersion()) {
            throw ApiException.conflict("STALE", "This bill changed since you opened it. Check the new amount before accepting.");
        }
        e.setStatus(Expense.Status.POSTED);
        expenses.save(e);
        revision(e, "APPROVED", null, userId);
        activity.resolveFor(userId, "EXPENSE", e.getId(), "PAYER_APPROVAL");
        activity.notify(e.getAuthorId(), "EXPENSES", "PAYER_APPROVED", users.get(userId).firstName() + " accepted " + e.getTitle(),
                "The bill is now posted.", e.getGroupId(), userId, "EXPENSE", e.getId(), false);
        onPosted(e, userId);
        return myMoney.recordFromShared(userId, PersonalEntities.SRC_EXPENSE, e.getId(), PersonalEntities.ROLE_PAYER_FUNDING, moneyAccountId);
    }

    @Transactional
    public void declineAsPayer(Long userId, Long expenseId, String reason) {
        Expense e = expenseAccess.get(expenseId);
        if (!userId.equals(e.getPayerId())) throw ApiException.forbidden("Only the named payer can decline this bill.");
        if (e.getStatus() != Expense.Status.AWAITING_PAYER_APPROVAL) throw ApiException.conflict("STATE", "This bill is no longer awaiting your approval.");
        e.setStatus(Expense.Status.PAYER_DECLINED);
        e.setStatusReason(reason);
        expenses.save(e);
        revision(e, "DECLINED", reason, userId);
        activity.resolveFor(userId, "EXPENSE", e.getId(), "PAYER_APPROVAL");
        activity.notify(e.getAuthorId(), "EXPENSES", "PAYER_DECLINED", users.get(userId).firstName() + " declined " + e.getTitle(),
                reason == null ? "Nobody needs to pay anything for it." : "Reason: " + reason, e.getGroupId(), userId, "EXPENSE", e.getId(), false);
    }

    private void onPosted(Expense e, Long actorId) {
        boolean firstTime = e.getPostedAt() == null;
        e.setPostedAt(Instant.now());
        expenses.save(e);
        if (firstTime) chat.postCard(e.getGroupId(), e.getOutingId(), e.getAuthorId(), Message.Kind.EXPENSE, e.getId(), e.getTitle());
        User payer = users.get(e.getPayerId());
        String context = e.getTitle() + " · paid by " + payer.firstName() + outingSuffix(e);
        for (ExpenseShare s : shares.findByExpenseIdOrderByPosition(e.getId())) {
            if (s.getUserId().equals(e.getPayerId())) continue;
            activity.notify(s.getUserId(), "EXPENSES", "SHARE_DUE", "Your share: " + Money.format(s.getAmountMinor()),
                    context, e.getGroupId(), e.getPayerId(), "EXPENSE", e.getId(), true);
        }
        if (e.getOutingId() != null) {
            outings.findById(e.getOutingId()).ifPresent(o -> {
                if (o.getStatus() == Outing.Status.PLANNED || o.getStatus() == Outing.Status.ACTIVE) {
                    o.setStatus(Outing.Status.SETTLING);
                    outings.save(o);
                }
            });
        }
    }

    // ------------------------------------------------------------------ edit, void, adjust

    /** Direct edit: only while no payment has been reported or recorded. */
    @Transactional
    public void edit(Long userId, Long expenseId, ExpenseInput in) {
        Expense e = expenses.lockById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        requireAuthorOrPayer(e, userId);
        if (!(e.isLive() || e.getStatus() == Expense.Status.AWAITING_PAYER_APPROVAL)) throw ApiException.conflict("STATE", "This bill can't be edited.");
        if (hasMoneyActivity(e.getId())) {
            throw ApiException.conflict("USE_ADJUSTMENT",
                    "Payments already exist on this bill, so it can't be edited directly. Suggest a change instead; payments already made are kept.");
        }
        if (in.reason() == null || in.reason().isBlank()) throw ApiException.bad("REASON_REQUIRED", "Say briefly why you're changing this bill.");
        long total = validateBasics(in.title(), in.totalMinor());
        List<ExpenseShare> before = shares.findByExpenseIdOrderByPosition(e.getId());
        List<ExpenseShare> after = computeShares(e.getGroupId(), total, in.splitMode(), in.shares(), partiesOf(e, before));
        long oldTotal = e.getTotalMinor();
        e.setTitle(in.title().trim());
        if (in.category() != null) e.setCategory(in.category());
        e.setMerchant(blankToNull(in.merchant()));
        e.setNote(blankToNull(in.note()));
        if (in.expenseDate() != null) e.setExpenseDate(in.expenseDate());
        e.setTotalMinor(total);
        e.setSplitMode(normaliseMode(in.splitMode()));
        if (in.receiptFileId() != null && !in.receiptFileId().equals(e.getReceiptFileId())) {
            files.requireOwned(in.receiptFileId(), userId, StoredFile.Purpose.RECEIPT);
            e.setReceiptFileId(in.receiptFileId());
        }
        e.setVersionNo(e.getVersionNo() + 1);
        expenses.save(e);
        shares.deleteByExpenseId(e.getId());
        shares.flush();
        saveShares(e.getId(), after);
        revision(e, "EDITED", in.reason(), userId);
        if (e.isLive() && !userId.equals(e.getPayerId())) {
            // Someone else changed a bill the payer had accepted: obligations pause until the payer accepts again.
            e.setStatus(Expense.Status.AWAITING_PAYER_APPROVAL);
            expenses.save(e);
            activity.resolve("EXPENSE", e.getId(), "SHARE_DUE");
            activity.notify(e.getPayerId(), "EXPENSES", "PAYER_APPROVAL", users.get(userId).firstName() + " changed " + e.getTitle() + ". Accept again?",
                    Money.format(oldTotal) + " → " + Money.format(total) + ". Reason: " + in.reason(), e.getGroupId(), userId, "EXPENSE", e.getId(), true);
        }
        notifyShareChanges(e, before, after, userId, in.reason(), oldTotal);
    }

    /** People already on a bill (shares or payments) may stay on it in an edit or adjustment even if they left the group. */
    private Set<Long> partiesOf(Expense e, List<ExpenseShare> current) {
        Set<Long> ids = new HashSet<>();
        current.forEach(x -> ids.add(x.getUserId()));
        claims.findByExpenseIdOrderByIdAsc(e.getId()).forEach(c -> { ids.add(c.getSenderId()); ids.add(c.getRecipientId()); });
        return ids;
    }

    @Transactional
    public void voidExpense(Long userId, Long expenseId, String reason) {
        Expense e = expenses.lockById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        requireAuthorOrPayer(e, userId);
        if (e.getStatus() == Expense.Status.VOIDED) return;
        boolean moneyMoved = claims.findByExpenseIdOrderByIdAsc(e.getId()).stream()
                .anyMatch(c -> c.getStatus() == PaymentClaim.Status.CONFIRMED || PaymentClaim.RESERVING.contains(c.getStatus()));
        if (moneyMoved) {
            throw ApiException.conflict("HAS_PAYMENTS",
                    "Some people have already paid, so this bill can't be removed. Suggest a change instead; payments already made are kept.");
        }
        if (reason == null || reason.isBlank()) throw ApiException.bad("REASON_REQUIRED", "Say briefly why you're removing this bill.");
        e.setStatus(Expense.Status.VOIDED);
        e.setStatusReason(reason);
        e.setVersionNo(e.getVersionNo() + 1);
        expenses.save(e);
        revision(e, "VOIDED", reason, userId);
        activity.resolve("EXPENSE", e.getId(), null);
        for (ExpenseShare s : shares.findByExpenseIdOrderByPosition(e.getId())) {
            if (s.getUserId().equals(userId)) continue;
            activity.notify(s.getUserId(), "EXPENSES", "EXPENSE_VOIDED", e.getTitle() + " was removed",
                    "You don't need to pay anything for it now. Reason: " + reason, e.getGroupId(), userId, "EXPENSE", e.getId(), false);
        }
    }

    @Transactional
    public Map<String, Object> proposeAdjustment(Long userId, Long expenseId, AdjustmentInput in) {
        Expense e = expenses.lockById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        requireAuthorOrPayer(e, userId);
        if (!e.isLive()) throw ApiException.conflict("STATE", "Only posted bills can be adjusted.");
        if (!adjustments.findByExpenseIdAndStatus(e.getId(), Adjustment.Status.PENDING).isEmpty()) {
            throw ApiException.conflict("ADJUSTMENT_PENDING", "Another adjustment is waiting for responses. Resolve it first.");
        }
        if (in.reason() == null || in.reason().isBlank()) throw ApiException.bad("REASON_REQUIRED", "Say briefly why the bill is changing.");
        long total = validateBasics(e.getTitle(), in.totalMinor());
        List<ExpenseShare> before = shares.findByExpenseIdOrderByPosition(e.getId());
        List<ExpenseShare> after = computeShares(e.getGroupId(), total, in.splitMode(), in.shares(), partiesOf(e, before));
        Map<Long, Long> oldBy = before.stream().collect(Collectors.toMap(ExpenseShare::getUserId, ExpenseShare::getAmountMinor));
        Map<Long, Long> newBy = new LinkedHashMap<>();
        after.forEach(s -> newBy.put(s.getUserId(), s.getAmountMinor()));
        if (oldBy.equals(newBy) && total == e.getTotalMinor()) throw ApiException.bad("NO_CHANGE", "The proposed split is the same as the current one.");

        Adjustment a = new Adjustment();
        a.setExpenseId(e.getId());
        a.setBaseVersionNo(e.getVersionNo());
        a.setProposerId(userId);
        a.setOldTotalMinor(e.getTotalMinor());
        a.setNewTotalMinor(total);
        a.setReason(in.reason().trim());
        a.setQuestionId(in.questionId());
        a.setSplitModeProposed(normaliseMode(in.splitMode()));
        a = adjustments.save(a);

        Set<Long> everyone = new LinkedHashSet<>(oldBy.keySet());
        everyone.addAll(newBy.keySet());
        int pos = 0;
        boolean anyPending = false;
        for (Long u : everyone) {
            AdjustmentShare s = new AdjustmentShare();
            s.setAdjustmentId(a.getId());
            s.setUserId(u);
            s.setOldAmountMinor(oldBy.getOrDefault(u, 0L));
            s.setNewAmountMinor(newBy.getOrDefault(u, 0L));
            s.setPosition(newBy.containsKey(u) ? new ArrayList<>(newBy.keySet()).indexOf(u) : 1000 + pos);
            boolean changed = s.getOldAmountMinor() != s.getNewAmountMinor();
            boolean needsAck = !u.equals(userId) && (changed && !u.equals(e.getPayerId())
                    || u.equals(e.getPayerId()) && !userId.equals(e.getPayerId()));
            s.setAck(needsAck ? AdjustmentShare.Ack.PENDING : AdjustmentShare.Ack.NOT_REQUIRED);
            anyPending |= needsAck;
            adjustmentShares.save(s);
            pos++;
        }
        // The payer must acknowledge a change proposed by someone else, even if their own share is unchanged.
        if (!userId.equals(e.getPayerId()) && !everyone.contains(e.getPayerId())) {
            AdjustmentShare s = new AdjustmentShare();
            s.setAdjustmentId(a.getId());
            s.setUserId(e.getPayerId());
            s.setPosition(2000);
            s.setAck(AdjustmentShare.Ack.PENDING);
            adjustmentShares.save(s);
            anyPending = true;
        }

        if (!anyPending) {
            apply(e, a, userId);
            return Map.of("adjustmentId", a.getId(), "status", "APPLIED");
        }
        String who = users.get(userId).firstName();
        for (AdjustmentShare s : adjustmentShares.findByAdjustmentIdOrderByPosition(a.getId())) {
            if (s.getAck() != AdjustmentShare.Ack.PENDING) continue;
            String body = s.getOldAmountMinor() == s.getNewAmountMinor()
                    ? "Total " + Money.format(a.getOldTotalMinor()) + " → " + Money.format(a.getNewTotalMinor()) + ". Reason: " + a.getReason()
                    : "Your share " + Money.format(s.getOldAmountMinor()) + " → " + Money.format(s.getNewAmountMinor()) + ". Reason: " + a.getReason();
            activity.notify(s.getUserId(), "EXPENSES", "ADJUSTMENT_ACK", who + " proposed a change to " + e.getTitle(), body,
                    e.getGroupId(), userId, "EXPENSE", e.getId(), true);
        }
        return Map.of("adjustmentId", a.getId(), "status", "PENDING");
    }

    @Transactional
    public Map<String, Object> respondAdjustment(Long userId, Long adjustmentId, boolean accept, String note) {
        // Lock the bill before reading the adjustment so concurrent responses are serialised.
        Long expenseId = adjustments.expenseIdOf(adjustmentId).orElseThrow(() -> ApiException.notFound("Adjustment"));
        Expense e = expenses.lockById(expenseId).orElseThrow();
        Adjustment a = adjustments.findById(adjustmentId).orElseThrow();
        if (a.getStatus() != Adjustment.Status.PENDING) {
            return Map.of("status", a.getStatus(), "alreadyResolved", true);
        }
        if (e.getVersionNo() != a.getBaseVersionNo()) {
            a.setStatus(Adjustment.Status.CANCELLED);
            a.setResolvedAt(Instant.now());
            adjustments.save(a);
            throw ApiException.conflict("STALE", "The bill changed since this adjustment was proposed, so it was withdrawn. Refresh to see the latest.");
        }
        AdjustmentShare mine = adjustmentShares.findByAdjustmentIdOrderByPosition(a.getId()).stream()
                .filter(s -> s.getUserId().equals(userId) && s.getAck() == AdjustmentShare.Ack.PENDING).findFirst()
                .orElseThrow(() -> ApiException.forbidden("Your response isn't needed for this change."));
        mine.setAck(accept ? AdjustmentShare.Ack.ACCEPTED : AdjustmentShare.Ack.REJECTED);
        mine.setNote(blankToNull(note));
        adjustmentShares.save(mine);
        activity.resolveFor(userId, "EXPENSE", e.getId(), "ADJUSTMENT_ACK");
        String who = users.get(userId).firstName();

        if (!accept) {
            a.setStatus(Adjustment.Status.REJECTED);
            a.setResolvedAt(Instant.now());
            adjustments.save(a);
            activity.resolve("EXPENSE", e.getId(), "ADJUSTMENT_ACK");
            activity.notify(a.getProposerId(), "EXPENSES", "ADJUSTMENT_REJECTED", who + " didn't accept the change to " + e.getTitle(),
                    (note == null || note.isBlank() ? "" : "\"" + note + "\" · ") + "The bill stays as it was.", e.getGroupId(), userId, "EXPENSE", e.getId(), false);
            return Map.of("status", "REJECTED");
        }
        boolean allDone = adjustmentShares.findByAdjustmentIdOrderByPosition(a.getId()).stream()
                .allMatch(s -> s.getAck() == AdjustmentShare.Ack.ACCEPTED || s.getAck() == AdjustmentShare.Ack.NOT_REQUIRED);
        if (allDone) {
            apply(e, a, userId);
            return Map.of("status", "APPLIED");
        }
        return Map.of("status", "PENDING");
    }

    @Transactional
    public void cancelAdjustment(Long userId, Long adjustmentId) {
        Long expenseId = adjustments.expenseIdOf(adjustmentId).orElseThrow(() -> ApiException.notFound("Adjustment"));
        expenses.lockById(expenseId);
        Adjustment a = adjustments.findById(adjustmentId).orElseThrow();
        if (!a.getProposerId().equals(userId)) throw ApiException.forbidden("Only the person who proposed this can withdraw it.");
        if (a.getStatus() != Adjustment.Status.PENDING) return;
        a.setStatus(Adjustment.Status.CANCELLED);
        a.setResolvedAt(Instant.now());
        adjustments.save(a);
        activity.resolve("EXPENSE", a.getExpenseId(), "ADJUSTMENT_ACK");
    }

    private void apply(Expense e, Adjustment a, Long actorId) {
        List<ExpenseShare> before = shares.findByExpenseIdOrderByPosition(e.getId());
        List<AdjustmentShare> proposed = adjustmentShares.findByAdjustmentIdOrderByPosition(a.getId());
        shares.deleteByExpenseId(e.getId());
        shares.flush();
        List<ExpenseShare> after = new ArrayList<>();
        int pos = 0;
        for (AdjustmentShare s : proposed) {
            if (s.getNewAmountMinor() > 0) after.add(new ExpenseShare(e.getId(), s.getUserId(), s.getNewAmountMinor(), pos++));
        }
        shares.saveAll(after);
        long oldTotal = e.getTotalMinor();
        e.setTotalMinor(a.getNewTotalMinor());
        e.setSplitMode(a.getSplitModeProposed() == null ? "EXACT" : a.getSplitModeProposed());
        e.setVersionNo(e.getVersionNo() + 1);
        e.setStatus(Expense.Status.ADJUSTED);
        expenses.save(e);
        a.setStatus(Adjustment.Status.APPLIED);
        a.setResolvedAt(Instant.now());
        adjustments.save(a);
        revision(e, "ADJUSTED", a.getReason(), a.getProposerId());
        if (a.getQuestionId() != null) {
            questions.findById(a.getQuestionId()).ifPresent(q -> {
                if (q.getStatus() == SplitQuestion.Status.OPEN) {
                    q.setStatus(SplitQuestion.Status.RESOLVED);
                    q.setOutcome("ADJUSTED");
                    q.setResolvedAt(Instant.now());
                    questions.save(q);
                }
            });
        }
        refreshReviewFlag(e);
        notifyShareChanges(e, before, after, a.getProposerId(), a.getReason(), oldTotal);
        // Anyone now overpaid needs an explicit refund; nothing is moved to another bill automatically.
        List<PaymentClaim> cl = claims.findByExpenseIdOrderByIdAsc(e.getId());
        for (Long u : Ledger.participantsAndClaimants(after, cl)) {
            if (u.equals(e.getPayerId())) continue;
            Ledger.Position p = Ledger.position(e, after, cl, u);
            if (p.overpaid() > 0) {
                activity.notify(e.getPayerId(), "PAYMENTS", "REFUND_DUE",
                        "Refund " + Money.format(p.overpaid()) + " to " + users.get(u).firstName(),
                        e.getTitle() + " was adjusted after they paid. Record the refund once you've sent it.",
                        e.getGroupId(), u, "EXPENSE", e.getId(), true);
            }
            if (p.outstanding() == 0) activity.resolveFor(u, "EXPENSE", e.getId(), "SHARE_DUE");
        }
    }

    // ------------------------------------------------------------------ split questions

    @Transactional
    public Map<String, Object> ask(Long userId, Long expenseId, Long suggestedAmountMinor, String reason) {
        Expense e = expenseAccess.get(expenseId);
        if (!e.isLive()) throw ApiException.conflict("STATE", "This bill isn't active.");
        boolean participant = shares.findByExpenseIdOrderByPosition(e.getId()).stream().anyMatch(s -> s.getUserId().equals(userId));
        if (!participant || userId.equals(e.getPayerId())) throw ApiException.forbidden("Only people sharing this bill can question it.");
        if (reason == null || reason.isBlank()) throw ApiException.bad("REASON_REQUIRED", "Add a short reason so Bikash knows what to check.");
        boolean open = questions.findByExpenseIdAndStatus(e.getId(), SplitQuestion.Status.OPEN).stream().anyMatch(q -> q.getAskerId().equals(userId));
        if (open) throw ApiException.conflict("QUESTION_OPEN", "You already have an open question on this bill.");
        SplitQuestion q = new SplitQuestion();
        q.setExpenseId(e.getId());
        q.setVersionNo(e.getVersionNo());
        q.setAskerId(userId);
        q.setSuggestedAmountMinor(suggestedAmountMinor);
        q.setReason(reason.trim());
        q = questions.save(q);
        refreshReviewFlag(e);
        String who = users.get(userId).firstName();
        Set<Long> notify = new LinkedHashSet<>(List.of(e.getPayerId(), e.getAuthorId()));
        for (Long u : notify) {
            activity.notify(u, "EXPENSES", "SPLIT_QUESTION", who + " questioned the split on " + e.getTitle(),
                    "\"" + reason.trim() + "\"" + (suggestedAmountMinor != null ? " · suggests " + Money.format(suggestedAmountMinor) : ""),
                    e.getGroupId(), userId, "EXPENSE", e.getId(), true);
        }
        return Map.of("questionId", q.getId());
    }

    @Transactional
    public void respond(Long userId, Long questionId, String response, boolean resolve) {
        SplitQuestion q = questions.findById(questionId).orElseThrow(() -> ApiException.notFound("Question"));
        Expense e = expenseAccess.get(q.getExpenseId());
        boolean responder = userId.equals(e.getPayerId()) || userId.equals(e.getAuthorId());
        boolean asker = userId.equals(q.getAskerId());
        if (!responder && !asker) throw ApiException.forbidden("You can't respond to this question.");
        if (q.getStatus() == SplitQuestion.Status.RESOLVED) return;
        if (responder && response != null && !response.isBlank()) {
            q.setResponse(response.trim());
            q.setResponderId(userId);
            q.setRespondedAt(Instant.now());
            activity.notify(q.getAskerId(), "EXPENSES", "QUESTION_ANSWERED", users.get(userId).firstName() + " replied about " + e.getTitle(),
                    "\"" + response.trim() + "\"", e.getGroupId(), userId, "EXPENSE", e.getId(), false);
        }
        if (resolve) {
            q.setStatus(SplitQuestion.Status.RESOLVED);
            q.setResolvedAt(Instant.now());
            q.setOutcome(asker ? "ACCEPTED_BY_ASKER" : "EXPLAINED");
        }
        questions.save(q);
        refreshReviewFlag(e);
        if (resolve && questions.findByExpenseIdAndStatus(e.getId(), SplitQuestion.Status.OPEN).isEmpty()) {
            activity.resolve("EXPENSE", e.getId(), "SPLIT_QUESTION");
        }
    }

    private void refreshReviewFlag(Expense e) {
        List<SplitQuestion> all = questions.findByExpenseIdOrderByIdAsc(e.getId());
        Expense.ReviewFlag flag = all.isEmpty() ? Expense.ReviewFlag.NONE
                : all.stream().anyMatch(q -> q.getStatus() == SplitQuestion.Status.OPEN) ? Expense.ReviewFlag.NEEDS_REVIEW
                : Expense.ReviewFlag.RESOLVED;
        if (flag != e.getReviewFlag()) {
            e.setReviewFlag(flag);
            expenses.save(e);
        }
    }

    // ------------------------------------------------------------------ reminders

    @Transactional
    public Map<String, Object> remind(Long userId, Long expenseId, Long toUserId) {
        if (toUserId == null) throw ApiException.bad("VALIDATION", "Choose who to remind.");
        Expense e = expenseAccess.get(expenseId);
        if (!userId.equals(e.getPayerId())) throw ApiException.forbidden("Only the person who paid can send reminders.");
        Ledger.Position p = Ledger.position(e, shares.findByExpenseIdOrderByPosition(e.getId()), claims.findByExpenseIdOrderByIdAsc(e.getId()), toUserId);
        User to = users.get(toUserId);
        if (p.available() <= 0) {
            throw ApiException.conflict("NOTHING_TO_REMIND", p.pending() > 0
                    ? to.firstName() + " says they already paid. Check your bank or wallet and confirm it instead."
                    : to.firstName() + " has nothing left to pay.");
        }
        boolean disputed = questions.findByExpenseIdAndStatus(e.getId(), SplitQuestion.Status.OPEN).stream().anyMatch(q -> q.getAskerId().equals(toUserId));
        if (disputed) throw ApiException.conflict("DISPUTED", to.firstName() + " has questioned this split. Reply to their question first.");
        int hour = LocalTime.now(NEPAL).getHour();
        if (inQuietHours(hour, to.getQuietStartHour(), to.getQuietEndHour())) {
            throw ApiException.conflict("QUIET_HOURS", "It's quiet hours for " + to.firstName() + " (" + to.getQuietStartHour()
                    + ":00–" + to.getQuietEndHour() + ":00). Try again later.");
        }
        long outingKey = e.getOutingId() == null ? 0L : e.getOutingId();
        if (!reminders.findByOutingKeyAndToUserIdAndSentAtAfter(outingKey, toUserId, Instant.now().minus(Duration.ofHours(24))).isEmpty()) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "REMINDER_LIMIT",
                    to.firstName() + " already got a reminder for this outing in the last 24 hours.");
        }
        Reminder r = new Reminder();
        r.setExpenseId(e.getId());
        r.setOutingKey(outingKey);
        r.setFromUserId(userId);
        r.setToUserId(toUserId);
        reminders.save(r);
        if (to.isNotifyReminders()) {
            activity.notify(toUserId, "PAYMENTS", "REMINDER", "A friendly nudge from " + users.get(userId).firstName(),
                    Money.format(p.available()) + " for " + e.getTitle() + " whenever you're ready.", e.getGroupId(), userId, "EXPENSE", e.getId(), false);
        }
        return Map.of("sent", true);
    }

    static boolean inQuietHours(int hour, int start, int end) {
        return start > end ? (hour >= start || hour < end) : (hour >= start && hour < end);
    }

    // ------------------------------------------------------------------ views

    public Map<String, Object> view(Long viewerId, Long expenseId) {
        Expense e = expenseAccess.requireView(expenseId, viewerId);
        List<ExpenseShare> sh = shares.findByExpenseIdOrderByPosition(e.getId());
        List<PaymentClaim> cl = claims.findByExpenseIdOrderByIdAsc(e.getId());
        boolean isPayer = viewerId.equals(e.getPayerId());
        boolean isAuthor = viewerId.equals(e.getAuthorId());
        boolean isParticipant = sh.stream().anyMatch(s -> s.getUserId().equals(viewerId)) && !isPayer;
        boolean seesAll = isPayer || isAuthor;

        Set<Long> ids = new HashSet<>(List.of(e.getPayerId(), e.getAuthorId()));
        sh.forEach(s -> ids.add(s.getUserId()));
        cl.forEach(c -> { ids.add(c.getSenderId()); ids.add(c.getRecipientId()); });
        var people = users.summaries(ids);

        List<SplitQuestion> qs = questions.findByExpenseIdOrderByIdAsc(e.getId());
        Set<Long> openAskers = qs.stream().filter(q -> q.getStatus() == SplitQuestion.Status.OPEN).map(SplitQuestion::getAskerId).collect(Collectors.toSet());

        List<Map<String, Object>> shareRows = new ArrayList<>();
        for (ExpenseShare s : sh) {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("user", people.get(s.getUserId()));
            row.put("amount", s.getAmountMinor());
            row.put("isPayer", s.getUserId().equals(e.getPayerId()));
            row.put("isMe", s.getUserId().equals(viewerId));
            if (seesAll || s.getUserId().equals(viewerId)) {
                Ledger.Position p = Ledger.position(e, sh, cl, s.getUserId());
                row.put("position", p.toMap());
                if (isPayer && !s.getUserId().equals(e.getPayerId())) {
                    row.put("canRemind", e.isLive() && p.available() > 0 && !openAskers.contains(s.getUserId()));
                }
            }
            shareRows.add(row);
        }
        // People who are no longer on the split but still have money on the bill (e.g. after an adjustment).
        if (seesAll) {
            for (Long u : Ledger.participantsAndClaimants(sh, cl)) {
                if (u.equals(e.getPayerId()) || sh.stream().anyMatch(s -> s.getUserId().equals(u))) continue;
                Ledger.Position p = Ledger.position(e, sh, cl, u);
                if (p.confirmed() == 0 && p.pending() == 0) continue;
                Map<String, Object> row = new LinkedHashMap<>();
                row.put("user", people.get(u));
                row.put("amount", 0L);
                row.put("isPayer", false);
                row.put("isMe", u.equals(viewerId));
                row.put("removedFromSplit", true);
                row.put("position", p.toMap());
                shareRows.add(row);
            }
        }

        Map<String, Object> v = new LinkedHashMap<>();
        v.put("id", e.getId());
        v.put("groupId", e.getGroupId());
        v.put("groupName", access.group(e.getGroupId()).getName());
        v.put("outing", e.getOutingId() == null ? null : outings.findById(e.getOutingId()).map(o -> Map.of("id", o.getId(), "title", o.getTitle())).orElse(null));
        v.put("title", e.getTitle());
        v.put("category", e.getCategory());
        v.put("merchant", e.getMerchant());
        v.put("note", e.getNote());
        v.put("expenseDate", e.getExpenseDate());
        v.put("total", e.getTotalMinor());
        v.put("payer", people.get(e.getPayerId()));
        v.put("author", people.get(e.getAuthorId()));
        v.put("status", e.getStatus());
        v.put("statusReason", e.getStatusReason());
        v.put("versionNo", e.getVersionNo());
        v.put("splitMode", e.getSplitMode());
        v.put("reviewFlag", e.getReviewFlag());
        v.put("receiptFileId", e.getReceiptFileId());
        v.put("createdAt", e.getCreatedAt());
        v.put("lockVersion", e.getLockVersion());
        v.put("myRole", isPayer ? "PAYER" : isParticipant ? "PARTICIPANT" : isAuthor ? "AUTHOR" : "VIEWER");
        // Whoever raised the bill follows its repayments too, even when someone else paid and they have a share.
        v.put("isAuthor", isAuthor);
        v.put("shares", shareRows);
        v.put("participantCount", sh.size());
        if (isParticipant || (!isPayer && cl.stream().anyMatch(c -> viewerId.equals(c.getSenderId()) || viewerId.equals(c.getRecipientId())))) {
            v.put("me", Ledger.position(e, sh, cl, viewerId).toMap());
        }
        if (isPayer || isAuthor) v.put("payerSummary", Ledger.payerSummary(e, sh, cl).toMap());

        List<PaymentClaim> visible = cl.stream().filter(c -> viewerId.equals(c.getSenderId()) || viewerId.equals(c.getRecipientId())).toList();
        v.put("claims", visible.stream().map(c -> claimRow(c, people)).toList());

        v.put("questions", qs.stream().filter(q -> seesAll || q.getAskerId().equals(viewerId)).map(q -> {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", q.getId());
            m.put("asker", people.getOrDefault(q.getAskerId(), users.summary(q.getAskerId())));
            m.put("versionNo", q.getVersionNo());
            m.put("suggestedAmount", q.getSuggestedAmountMinor());
            m.put("reason", q.getReason());
            m.put("status", q.getStatus());
            m.put("response", q.getResponse());
            m.put("respondedAt", q.getRespondedAt());
            m.put("outcome", q.getOutcome());
            m.put("createdAt", q.getCreatedAt());
            m.put("mine", q.getAskerId().equals(viewerId));
            return m;
        }).toList());

        List<Map<String, Object>> adjs = new ArrayList<>();
        for (Adjustment a : adjustments.findByExpenseIdOrderByIdAsc(e.getId())) {
            List<AdjustmentShare> as = adjustmentShares.findByAdjustmentIdOrderByPosition(a.getId());
            boolean involved = seesAll || as.stream().anyMatch(s -> s.getUserId().equals(viewerId));
            if (!involved) continue;
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", a.getId());
            m.put("proposer", users.summary(a.getProposerId()));
            m.put("oldTotal", a.getOldTotalMinor());
            m.put("newTotal", a.getNewTotalMinor());
            m.put("reason", a.getReason());
            m.put("status", a.getStatus());
            m.put("createdAt", a.getCreatedAt());
            m.put("mine", a.getProposerId().equals(viewerId));
            m.put("shares", as.stream().filter(s -> seesAll || s.getUserId().equals(viewerId)).map(s -> Map.of(
                    "user", users.summary(s.getUserId()), "oldAmount", s.getOldAmountMinor(), "newAmount", s.getNewAmountMinor(),
                    "ack", s.getAck(), "note", s.getNote() == null ? "" : s.getNote())).toList());
            m.put("awaitingMe", as.stream().anyMatch(s -> s.getUserId().equals(viewerId) && s.getAck() == AdjustmentShare.Ack.PENDING));
            adjs.add(m);
        }
        v.put("adjustments", adjs);
        v.put("timeline", timeline(e, visible, people));
        v.put("actions", actions(e, viewerId, sh, cl, isPayer, isAuthor, isParticipant, openAskers));
        return v;
    }

    /** Small per-viewer summary for chat cards and lists. */
    public Map<String, Object> card(Long viewerId, Expense e) {
        List<ExpenseShare> sh = shares.findByExpenseIdOrderByPosition(e.getId());
        List<PaymentClaim> cl = claims.findByExpenseIdOrderByIdAsc(e.getId());
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", e.getId());
        m.put("title", e.getTitle());
        m.put("total", e.getTotalMinor());
        m.put("payer", users.summary(e.getPayerId()));
        m.put("status", e.getStatus());
        m.put("reviewFlag", e.getReviewFlag());
        m.put("expenseDate", e.getExpenseDate());
        m.put("outingId", e.getOutingId());
        boolean isPayer = viewerId.equals(e.getPayerId());
        boolean isParticipant = sh.stream().anyMatch(s -> s.getUserId().equals(viewerId));
        m.put("myRole", isPayer ? "PAYER" : isParticipant ? "PARTICIPANT" : "VIEWER");
        if (isPayer) {
            m.put("payerSummary", Ledger.payerSummary(e, sh, cl).toMap());
        } else if (isParticipant || cl.stream().anyMatch(c -> viewerId.equals(c.getSenderId()))) {
            m.put("me", Ledger.position(e, sh, cl, viewerId).toMap());
        }
        return m;
    }

    private Map<String, Object> claimRow(PaymentClaim c, Map<Long, np.groupexpenses.user.UserSummary> people) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", c.getId());
        m.put("kind", c.getKind());
        m.put("sender", people.getOrDefault(c.getSenderId(), users.summary(c.getSenderId())));
        m.put("recipient", people.getOrDefault(c.getRecipientId(), users.summary(c.getRecipientId())));
        m.put("amount", c.getAmountMinor());
        m.put("status", c.getStatus());
        m.put("origin", c.getOrigin());
        m.put("method", c.getMethod());
        m.put("createdAt", c.getCreatedAt());
        m.put("confirmedAt", c.getConfirmedAt());
        m.put("proposedAmount", c.getProposedAmountMinor());
        m.put("flagged", c.getFlaggedAt() != null);
        return m;
    }

    private List<Map<String, Object>> timeline(Expense e, List<PaymentClaim> visibleClaims, Map<Long, np.groupexpenses.user.UserSummary> people) {
        List<Map<String, Object>> t = new ArrayList<>();
        for (ExpenseRevision r : revisions.findByExpenseIdOrderByIdAsc(e.getId())) {
            String who = users.summary(r.getActorId()).name();
            String text = switch (r.getKind()) {
                case "CREATED" -> (e.getStatus() == Expense.Status.AWAITING_PAYER_APPROVAL || !r.getActorId().equals(e.getPayerId())
                        ? "Recorded by " + who : "Posted by " + who) + " · " + Money.format(r.getTotalMinor());
                case "APPROVED" -> "Accepted by " + who + " (payer)";
                case "DECLINED" -> "Declined by " + who;
                case "EDITED" -> "Edited by " + who + " · v" + r.getVersionNo() + " · " + Money.format(r.getTotalMinor());
                case "ADJUSTED" -> "Changed · v" + r.getVersionNo() + " · " + Money.format(r.getTotalMinor()) + " · proposed by " + who;
                case "VOIDED" -> "Removed by " + who;
                default -> r.getKind();
            };
            t.add(event(r.getCreatedAt(), "BILL", text, r.getReason()));
        }
        if (!visibleClaims.isEmpty()) {
            var events = claimEvents(visibleClaims.stream().map(PaymentClaim::getId).toList());
            Map<Long, PaymentClaim> byId = visibleClaims.stream().collect(Collectors.toMap(PaymentClaim::getId, c -> c));
            for (var ev : events) {
                PaymentClaim c = byId.get(ev.getClaimId());
                String actor = users.summary(ev.getActorId()).name();
                String amt = Money.format(ev.getAmountMinor() == null ? c.getAmountMinor() : ev.getAmountMinor());
                String text = switch (ev.getType()) {
                    case "REPORTED" -> (c.getKind() == PaymentClaim.Kind.REFUND ? "Refund " : "") + amt + " paid by " + actor + ", waiting to be confirmed";
                    case "RECORDED" -> amt + " marked as received by " + actor;
                    case "CONFIRMED" -> actor + " confirmed getting " + amt;
                    case "NOT_RECEIVED" -> actor + " marked " + amt + " as not received";
                    case "AMOUNT_DIFFERS" -> actor + " says " + amt + " arrived, not " + Money.format(c.getAmountMinor());
                    case "RECHECK_REQUESTED" -> actor + " asked for the payment to be checked again";
                    case "CORRECTION_ACCEPTED" -> actor + " accepted the corrected amount " + amt;
                    case "WITHDRAWN" -> actor + " cancelled their payment of " + amt;
                    case "REVERSED" -> actor + " reversed the confirmation of " + amt;
                    case "FLAGGED" -> actor + " flagged a possible error on " + amt;
                    default -> ev.getType();
                };
                t.add(event(ev.getCreatedAt(), "PAYMENT", text, ev.getNote()));
            }
        }
        t.sort(Comparator.comparing(m -> (Instant) m.get("at")));
        return t;
    }

    private List<np.groupexpenses.payment.ClaimEvent> claimEvents(List<Long> claimIds) {
        return claimEventRepo.findByClaimIdInOrderByIdAsc(claimIds);
    }

    private static Map<String, Object> event(Instant at, String type, String text, String note) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("at", at);
        m.put("type", type);
        m.put("text", text);
        m.put("note", note);
        return m;
    }

    private List<String> actions(Expense e, Long viewerId, List<ExpenseShare> sh, List<PaymentClaim> cl,
                                 boolean isPayer, boolean isAuthor, boolean isParticipant, Set<Long> openAskers) {
        List<String> a = new ArrayList<>();
        if (e.getStatus() == Expense.Status.AWAITING_PAYER_APPROVAL && isPayer) a.add("APPROVE_AS_PAYER");
        if (e.isLive()) {
            if (isParticipant) {
                Ledger.Position p = Ledger.position(e, sh, cl, viewerId);
                if (p.available() > 0) a.add("PAY");
                if (p.pending() > 0) a.add("VIEW_PENDING");
                if ("SETTLED".equals(p.state())) a.add("VIEW_SETTLEMENT");
                if (!openAskers.contains(viewerId)) a.add("QUESTION");
            }
            if (isPayer) {
                if (cl.stream().anyMatch(c -> c.getRecipientId().equals(viewerId) && c.getStatus() == PaymentClaim.Status.AWAITING_CONFIRMATION)) a.add("CONFIRM_CLAIMS");
                a.add("REVIEW_REPAYMENTS");
                a.add("RECORD_PAYMENT");
                if (Ledger.payerSummary(e, sh, cl).refundsDue() > 0) a.add("RECORD_REFUND");
            }
        }
        if (isPayer || isAuthor) {
            boolean money = hasMoneyActivity(e.getId());
            if ((e.isLive() || e.getStatus() == Expense.Status.AWAITING_PAYER_APPROVAL) && !money) a.add("EDIT");
            if (e.isLive() && money) a.add("ADJUST");
            if (e.getStatus() != Expense.Status.VOIDED && cl.stream().noneMatch(c -> c.getStatus() == PaymentClaim.Status.CONFIRMED
                    || PaymentClaim.RESERVING.contains(c.getStatus()))) a.add("VOID");
        }
        return a;
    }

    // ------------------------------------------------------------------ helpers

    private Outing resolveOuting(Long groupId, Long outingId) {
        if (outingId == null) return null;
        Outing o = outings.findById(outingId).filter(x -> x.getGroupId().equals(groupId))
                .orElseThrow(() -> ApiException.notFound("Outing"));
        if (o.getStatus() == Outing.Status.ARCHIVED) {
            throw ApiException.conflict("OUTING_ARCHIVED", "This outing is archived. Add the bill to General expenses or reopen the outing.");
        }
        return o;
    }

    private long validateBasics(String title, Long totalMinor) {
        if (title == null || title.isBlank()) throw ApiException.bad("TITLE_REQUIRED", "Give the bill a short name, like \"Dinner\".");
        if (title.trim().length() > 80) throw ApiException.bad("TITLE_TOO_LONG", "Keep the name under 80 characters.");
        if (totalMinor == null || totalMinor <= 0) throw ApiException.bad("TOTAL_REQUIRED", "Enter the total that was actually paid.");
        if (totalMinor > MAX_TOTAL_MINOR) throw ApiException.bad("TOTAL_TOO_LARGE", "That amount looks too large. Check the total.");
        return totalMinor;
    }

    List<ExpenseShare> computeShares(Long groupId, long total, String splitMode, List<ShareInput> input, Set<Long> alreadyOnBill) {
        if (input == null || input.isEmpty()) throw ApiException.bad("NO_PARTICIPANTS", "Choose at least one person who shared this bill.");
        LinkedHashSet<Long> seen = new LinkedHashSet<>();
        for (ShareInput s : input) {
            if (s.userId() == null || !seen.add(s.userId())) throw ApiException.bad("DUPLICATE_PARTICIPANT", "Each person can appear once in a split.");
            if (!access.isActive(groupId, s.userId()) && !alreadyOnBill.contains(s.userId())) throw ApiException.bad("PARTICIPANT_INVALID", "Everyone in the split must be a current group member.");
        }
        List<ExpenseShare> out = new ArrayList<>();
        if ("EXACT".equals(normaliseMode(splitMode))) {
            long sum = 0;
            int pos = 0;
            for (ShareInput s : input) {
                long amt = s.amountMinor() == null ? 0 : s.amountMinor();
                if (amt < 0) throw ApiException.bad("SHARE_NEGATIVE", "Shares can't be negative.");
                if (amt == 0) continue;
                if (amt > total) throw ApiException.bad("SHARE_TOO_LARGE", "One share can't be more than the whole bill.");
                sum = Math.addExact(sum, amt);
                out.add(new ExpenseShare(null, s.userId(), amt, pos++));
            }
            if (sum != total) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "SPLIT_MISMATCH",
                        "Shares add up to " + Money.format(sum) + " but the bill is " + Money.format(total) + ".",
                        Map.of("allocated", sum, "total", total, "difference", total - sum));
            }
            if (out.isEmpty()) throw ApiException.bad("NO_PARTICIPANTS", "Choose at least one person who shared this bill.");
        } else {
            List<Long> parts = Money.equalSplit(total, input.size());
            int i = 0;
            for (ShareInput s : input) out.add(new ExpenseShare(null, s.userId(), parts.get(i), i++));
        }
        return out;
    }

    private void saveShares(Long expenseId, List<ExpenseShare> computed) {
        for (ExpenseShare s : computed) s.setExpenseId(expenseId);
        shares.saveAll(computed);
    }

    private void revision(Expense e, String kind, String reason, Long actorId) {
        ExpenseRevision r = new ExpenseRevision();
        r.setExpenseId(e.getId());
        r.setVersionNo(e.getVersionNo());
        r.setKind(kind);
        r.setTitle(e.getTitle());
        r.setTotalMinor(e.getTotalMinor());
        r.setSplitMode(e.getSplitMode());
        r.setSharesCsv(shares.findByExpenseIdOrderByPosition(e.getId()).stream()
                .map(s -> s.getUserId() + ":" + s.getAmountMinor()).collect(Collectors.joining(",")));
        r.setReason(reason);
        r.setActorId(actorId);
        revisions.save(r);
    }

    private void notifyShareChanges(Expense e, List<ExpenseShare> before, List<ExpenseShare> after, Long actorId, String reason, long oldTotal) {
        Map<Long, Long> oldBy = before.stream().collect(Collectors.toMap(ExpenseShare::getUserId, ExpenseShare::getAmountMinor));
        Map<Long, Long> newBy = after.stream().collect(Collectors.toMap(ExpenseShare::getUserId, ExpenseShare::getAmountMinor));
        Set<Long> all = new LinkedHashSet<>(oldBy.keySet());
        all.addAll(newBy.keySet());
        String who = users.get(actorId).firstName();
        for (Long u : all) {
            if (u.equals(actorId) || u.equals(e.getPayerId()) && !actorId.equals(e.getAuthorId())) continue;
            long o = oldBy.getOrDefault(u, 0L), n = newBy.getOrDefault(u, 0L);
            if (o == n && oldTotal == e.getTotalMinor()) continue;
            String body = o == n ? "Total changed to " + Money.format(e.getTotalMinor()) + "; your share is unchanged."
                    : "Your share " + Money.format(o) + " → " + Money.format(n) + ".";
            activity.notify(u, "EXPENSES", "EXPENSE_CHANGED", who + " changed " + e.getTitle(), body + " Reason: " + reason,
                    e.getGroupId(), actorId, "EXPENSE", e.getId(), false);
            if (n == 0) activity.resolveFor(u, "EXPENSE", e.getId(), "SHARE_DUE");
            else if (o == 0 && !u.equals(e.getPayerId()) && e.isLive()) {
                activity.notify(u, "EXPENSES", "SHARE_DUE", "Review your " + Money.format(n) + " share",
                        e.getTitle() + " · paid by " + users.get(e.getPayerId()).firstName(), e.getGroupId(), e.getPayerId(), "EXPENSE", e.getId(), true);
            }
        }
    }

    private boolean hasMoneyActivity(Long expenseId) {
        return claims.findByExpenseIdOrderByIdAsc(expenseId).stream().anyMatch(c -> c.getStatus() != PaymentClaim.Status.WITHDRAWN);
    }

    private void requireAuthorOrPayer(Expense e, Long userId) {
        if (!userId.equals(e.getAuthorId()) && !userId.equals(e.getPayerId())) {
            throw ApiException.forbidden("Only the person who added or paid this bill can change it.");
        }
    }

    private String outingSuffix(Expense e) {
        if (e.getOutingId() == null) return " · General expenses";
        return outings.findById(e.getOutingId()).map(o -> " · " + o.getTitle()).orElse("");
    }

    private static String normaliseMode(String m) {
        return "EXACT".equalsIgnoreCase(m) ? "EXACT" : "EQUAL";
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }
}

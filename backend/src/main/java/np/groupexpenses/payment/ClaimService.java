package np.groupexpenses.payment;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Money;
import np.groupexpenses.expense.Expense;
import np.groupexpenses.expense.ExpenseShare;
import np.groupexpenses.expense.Repos.ExpenseRepository;
import np.groupexpenses.expense.Repos.ShareRepository;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.outing.OutingRepository;
import np.groupexpenses.personal.PersonalEntities;
import np.groupexpenses.personal.SourceLinker;
import np.groupexpenses.payment.PaymentRepos.ClaimEventRepository;
import np.groupexpenses.payment.PaymentRepos.ClaimRepository;
import np.groupexpenses.profile.ProfileService;
import np.groupexpenses.profile.ReceivingProfile;
import np.groupexpenses.profile.ReceivingProfileRepository;
import np.groupexpenses.user.User;
import np.groupexpenses.user.UserLookup;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.*;

/**
 * Payment claims. Rules that protect people from paying twice:
 * a report reserves money but never settles it; only the recipient confirms; nothing auto-converts.
 */
@Service
@RequiredArgsConstructor
public class ClaimService {
    private static final Set<String> METHODS = Set.of("QR", "BANK_TRANSFER", "WALLET", "CASH", "OTHER");

    private final ClaimRepository claims;
    private final ClaimEventRepository events;
    private final ExpenseRepository expenses;
    private final ShareRepository shares;
    private final OutingRepository outings;
    private final ReceivingProfileRepository profiles;
    private final ProfileService profileService;
    private final GroupAccess access;
    private final ActivityService activity;
    private final UserLookup users;
    private final FileService files;
    private final SourceLinker myMoney;

    public record ReportInput(String clientRequestId, Long amountMinor, String method, String reference, Instant sentAt,
                              Long proofFileId, Long destinationProfileId, boolean usedPreviousDestination,
                              boolean acknowledgeExcess, Long moneyAccountId) {}

    public record RecordInput(String clientRequestId, Long senderId, Long amountMinor, String method, String reference,
                              Instant sentAt, String note, boolean acknowledgePending, Long moneyAccountId) {}

    public record RefundInput(String clientRequestId, Long toUserId, Long amountMinor, String method, String reference, Long moneyAccountId) {}

    // ------------------------------------------------------------------ pay context

    public Map<String, Object> payContext(Long userId, Long expenseId) {
        Expense e = expenses.findById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        List<ExpenseShare> sh = shares.findByExpenseIdOrderByPosition(e.getId());
        if (sh.stream().noneMatch(s -> s.getUserId().equals(userId)) || userId.equals(e.getPayerId())) {
            throw ApiException.forbidden("You don't have a share to pay on this bill.");
        }
        List<PaymentClaim> cl = claims.findByExpenseIdOrderByIdAsc(e.getId());
        Ledger.Position p = Ledger.position(e, sh, cl, userId);
        User payer = users.get(e.getPayerId());
        User me = users.get(userId);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("expenseId", e.getId());
        m.put("title", e.getTitle());
        m.put("total", e.getTotalMinor());
        m.put("live", e.isLive());
        m.put("outingTitle", e.getOutingId() == null ? "General expenses" : outings.findById(e.getOutingId()).map(o -> o.getTitle()).orElse(""));
        m.put("recipient", users.summary(e.getPayerId()));
        m.put("position", p.toMap());
        m.put("destination", profiles.findFirstByUserIdAndRetiredAtIsNullAndIsDefaultTrue(e.getPayerId()).map(profileService::view).orElse(null));
        m.put("otherDestinations", profiles.findByUserIdAndRetiredAtIsNullOrderByIdAsc(e.getPayerId()).stream()
                .filter(x -> !x.isDefault()).map(profileService::view).toList());
        m.put("reference", "GE" + e.getId() + " " + me.firstName());
        m.put("recipientFirstName", payer.firstName());
        m.put("pendingClaims", cl.stream().filter(c -> c.getSenderId().equals(userId) && PaymentClaim.RESERVING.contains(c.getStatus()))
                .map(c -> Map.of("id", c.getId(), "amount", c.getAmountMinor(), "status", c.getStatus())).toList());
        return m;
    }

    /** A participant asks the bill payer to add receiving details. Resolved when they add one. */
    public Map<String, Object> requestPaymentDetails(Long userId, Long expenseId) {
        Expense e = expenses.findById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        if (shares.findByExpenseIdOrderByPosition(e.getId()).stream().noneMatch(s -> s.getUserId().equals(userId))) {
            throw ApiException.forbidden("You don't have a share on this bill.");
        }
        if (!activity.hasOpen(e.getPayerId(), "PROFILE", e.getPayerId(), "PAYMENT_DETAILS_REQUEST")) {
            activity.notify(e.getPayerId(), "PAYMENTS", "PAYMENT_DETAILS_REQUEST",
                    users.get(userId).firstName() + " asked how to pay you for " + e.getTitle(),
                    "Add your payment QR or account so friends can pay you. It's optional; cash works too.",
                    e.getGroupId(), userId, "PROFILE", e.getPayerId(), true);
        }
        return Map.of("requested", true);
    }

    // ------------------------------------------------------------------ sender reports

    @Transactional
    public Map<String, Object> report(Long userId, Long expenseId, ReportInput in) {
        requireRequestId(in.clientRequestId());
        Optional<PaymentClaim> replay = claims.findByCreatedByAndClientRequestId(userId, in.clientRequestId());
        if (replay.isPresent()) return replayFor(userId, replay.get(), expenseId);

        Expense e = expenses.lockById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        // Re-check after taking the lock: a concurrent retry with the same request id may have just committed.
        Optional<PaymentClaim> lockedReplay = claims.findByCreatedByAndClientRequestId(userId, in.clientRequestId());
        if (lockedReplay.isPresent()) return replayFor(userId, lockedReplay.get(), expenseId);
        if (!e.isLive()) throw ApiException.conflict("STATE", "This bill isn't active, so payments can't be added to it.");
        List<ExpenseShare> sh = shares.findByExpenseIdOrderByPosition(e.getId());
        if (sh.stream().noneMatch(s -> s.getUserId().equals(userId)) || userId.equals(e.getPayerId())) {
            throw ApiException.forbidden("You don't have a share to pay on this bill.");
        }
        long amount = requireAmount(in.amountMinor());
        // How they paid is optional in the app; "OTHER" when not given.
        String method = requireMethod(in.method() == null || in.method().isBlank() ? "OTHER" : in.method());
        List<PaymentClaim> cl = claims.findByExpenseIdOrderByIdAsc(e.getId());
        Ledger.Position p = Ledger.position(e, sh, cl, userId);
        String payerName = users.get(e.getPayerId()).firstName();
        if (amount > p.available()) {
            if (p.available() == 0 && p.pending() > 0 && !in.acknowledgeExcess()) {
                throw ApiException.conflict("ALREADY_REPORTED",
                        "You've already told " + payerName + " you paid " + Money.format(p.pending())
                                + ". It's waiting for them to confirm, so there's nothing more to pay right now.", p.toMap());
            }
            if (!in.acknowledgeExcess()) {
                throw ApiException.conflict("EXCEEDS_AVAILABLE",
                        "That's more than the " + Money.format(p.available()) + " you have left to pay. If you already sent more by mistake, "
                                + "save it anyway and " + payerName + " will send back the difference.", p.toMap());
            }
        }

        PaymentClaim c = new PaymentClaim();
        c.setExpenseId(e.getId());
        c.setGroupId(e.getGroupId());
        c.setKind(PaymentClaim.Kind.PAYMENT);
        c.setSenderId(userId);
        c.setRecipientId(e.getPayerId());
        c.setCreatedBy(userId);
        c.setAmountMinor(amount);
        c.setMethod(method);
        c.setReference(blankToNull(in.reference()));
        c.setSentAt(validSentAt(in.sentAt()));
        c.setClientRequestId(in.clientRequestId());
        c.setExcessAcknowledged(amount > p.available());
        applyDestination(c, e.getPayerId(), in.destinationProfileId(), in.usedPreviousDestination(), method);
        if (in.proofFileId() != null) {
            files.requireOwned(in.proofFileId(), userId, StoredFile.Purpose.PROOF);
            c.setProofFileId(in.proofFileId());
        }
        c = claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "REPORTED", c.isUsedPreviousDestination() ? "Sent to previous payment details" : null, amount));

        String sender = users.get(userId).firstName();
        activity.notify(e.getPayerId(), "PAYMENTS", "CONFIRM_CLAIM",
                sender + " says they paid you " + Money.format(amount) + " for " + e.getTitle(),
                "Check your bank or wallet, then confirm you got it." + (c.isUsedPreviousDestination() ? " Sent to your previous payment details." : ""),
                e.getGroupId(), userId, "CLAIM", c.getId(), true);
        Ledger.Position after = Ledger.position(e, sh, claims.findByExpenseIdOrderByIdAsc(e.getId()), userId);
        if (after.available() == 0) activity.resolveFor(userId, "EXPENSE", e.getId(), "SHARE_DUE");
        return withMyMoney(view(userId, c.getId()), userId, c.getId(), PersonalEntities.ROLE_SENDER_OUTFLOW, in.moneyAccountId());
    }

    private void applyDestination(PaymentClaim c, Long recipientId, Long shownProfileId, boolean usedPrevious, String method) {
        ReceivingProfile current = profiles.findFirstByUserIdAndRetiredAtIsNullAndIsDefaultTrue(recipientId).orElse(null);
        if (shownProfileId == null) {
            c.setDestinationSnapshot(method.equals("CASH") ? "Cash, handed over in person" : "Arranged directly with the recipient");
            return;
        }
        ReceivingProfile shown = profiles.findById(shownProfileId).filter(x -> x.getUserId().equals(recipientId))
                .orElseThrow(() -> ApiException.bad("DESTINATION_INVALID", "Those payment details don't belong to this person."));
        boolean shownIsActive = shown.getRetiredAt() == null;
        if ((current == null || !current.getId().equals(shown.getId())) && !shownIsActive && !usedPrevious) {
            throw ApiException.conflict("DESTINATION_CHANGED",
                    "These payment details changed since you opened this screen. Review the new details. "
                            + "If you already sent money using the old ones, say so and we'll keep that record.",
                    current == null ? Map.of() : Map.of("current", profileService.view(current)));
        }
        c.setDestinationProfileId(shown.getId());
        c.setDestinationSnapshot(shown.snapshot());
        c.setUsedPreviousDestination(!shownIsActive);
    }

    // ------------------------------------------------------------------ recipient records

    @Transactional
    public Map<String, Object> record(Long userId, Long expenseId, RecordInput in) {
        requireRequestId(in.clientRequestId());
        Optional<PaymentClaim> replay = claims.findByCreatedByAndClientRequestId(userId, in.clientRequestId());
        if (replay.isPresent()) return replayFor(userId, replay.get(), expenseId);

        Expense e = expenses.lockById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        Optional<PaymentClaim> lockedReplay = claims.findByCreatedByAndClientRequestId(userId, in.clientRequestId());
        if (lockedReplay.isPresent()) return replayFor(userId, lockedReplay.get(), expenseId);
        if (!userId.equals(e.getPayerId())) throw ApiException.forbidden("Only the person who paid the bill can record money they received.");
        if (!e.isLive()) throw ApiException.conflict("STATE", "This bill isn't active.");
        List<ExpenseShare> sh = shares.findByExpenseIdOrderByPosition(e.getId());
        if (in.senderId() == null || sh.stream().noneMatch(s -> s.getUserId().equals(in.senderId())) || in.senderId().equals(userId)) {
            throw ApiException.bad("SENDER_INVALID", "Choose someone who shares this bill.");
        }
        long amount = requireAmount(in.amountMinor());
        List<PaymentClaim> cl = claims.findByExpenseIdOrderByIdAsc(e.getId());
        Ledger.Position p = Ledger.position(e, sh, cl, in.senderId());
        String sender = users.get(in.senderId()).firstName();
        if (p.pending() > 0 && !in.acknowledgePending()) {
            throw ApiException.conflict("PENDING_EXISTS",
                    sender + " already said they paid " + Money.format(p.pending()) + ". If that's the same money, confirm their payment instead "
                            + "of recording it again.", p.toMap());
        }
        if (amount > p.outstanding()) {
            throw ApiException.conflict("EXCEEDS_OUTSTANDING",
                    "Only " + Money.format(p.outstanding()) + " is left for " + sender + " to pay.", p.toMap());
        }
        PaymentClaim c = new PaymentClaim();
        c.setExpenseId(e.getId());
        c.setGroupId(e.getGroupId());
        c.setSenderId(in.senderId());
        c.setRecipientId(userId);
        c.setCreatedBy(userId);
        c.setAmountMinor(amount);
        c.setMethod(requireMethod(in.method() == null ? "CASH" : in.method()));
        c.setReference(blankToNull(in.reference()));
        c.setSentAt(validSentAt(in.sentAt()));
        c.setOrigin(PaymentClaim.Origin.RECIPIENT_RECORDED);
        c.setStatus(PaymentClaim.Status.CONFIRMED);
        c.setConfirmedAt(Instant.now());
        c.setResponseNote(blankToNull(in.note()));
        c.setDestinationSnapshot(c.getMethod().equals("CASH") ? "Cash, handed over in person" : "Recorded by recipient");
        c.setClientRequestId(in.clientRequestId());
        c = claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "RECORDED", blankToNull(in.note()), amount));
        String me = users.get(userId).firstName();
        activity.notify(in.senderId(), "PAYMENTS", "RECORDED_BY_RECIPIENT",
                me + " recorded " + Money.format(amount) + " from you for " + e.getTitle(),
                "Recorded by " + me + ". If this isn't right, open it and flag an error.", e.getGroupId(), userId, "CLAIM", c.getId(), false);
        afterSettlementChange(e, in.senderId());
        return withMyMoney(view(userId, c.getId()), userId, c.getId(), PersonalEntities.ROLE_RECIPIENT_INFLOW, in.moneyAccountId());
    }

    @Transactional
    public Map<String, Object> recordRefund(Long userId, Long expenseId, RefundInput in) {
        requireRequestId(in.clientRequestId());
        Optional<PaymentClaim> replay = claims.findByCreatedByAndClientRequestId(userId, in.clientRequestId());
        if (replay.isPresent()) return replayFor(userId, replay.get(), expenseId);
        if (in.toUserId() == null) throw ApiException.bad("VALIDATION", "Choose who you refunded.");
        Expense e = expenses.lockById(expenseId).orElseThrow(() -> ApiException.notFound("Expense"));
        Optional<PaymentClaim> lockedReplay = claims.findByCreatedByAndClientRequestId(userId, in.clientRequestId());
        if (lockedReplay.isPresent()) return replayFor(userId, lockedReplay.get(), expenseId);
        if (!userId.equals(e.getPayerId())) throw ApiException.forbidden("Only the bill payer records refunds.");
        List<ExpenseShare> sh = shares.findByExpenseIdOrderByPosition(e.getId());
        List<PaymentClaim> cl = claims.findByExpenseIdOrderByIdAsc(e.getId());
        Ledger.Position p = Ledger.position(e, sh, cl, in.toUserId());
        long due = p.overpaid() - p.refundPending();
        long amount = requireAmount(in.amountMinor());
        if (due <= 0) throw ApiException.conflict("NO_REFUND_DUE", "No refund is due to this person.");
        if (amount > due) throw ApiException.conflict("EXCEEDS_REFUND", "Only " + Money.format(due) + " is due as a refund.");
        PaymentClaim c = new PaymentClaim();
        c.setExpenseId(e.getId());
        c.setGroupId(e.getGroupId());
        c.setKind(PaymentClaim.Kind.REFUND);
        c.setSenderId(userId);
        c.setRecipientId(in.toUserId());
        c.setCreatedBy(userId);
        c.setAmountMinor(amount);
        c.setMethod(requireMethod(in.method() == null ? "OTHER" : in.method()));
        c.setReference(blankToNull(in.reference()));
        c.setSentAt(Instant.now());
        c.setDestinationSnapshot("Refund arranged directly");
        c.setClientRequestId(in.clientRequestId());
        c = claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "REPORTED", "Refund of overpayment", amount));
        activity.notify(in.toUserId(), "PAYMENTS", "CONFIRM_CLAIM",
                users.get(userId).firstName() + " says they sent back " + Money.format(amount) + " for " + e.getTitle(),
                "Check your bank or wallet, then confirm you got it.", e.getGroupId(), userId, "CLAIM", c.getId(), true);
        if (amount == due) activity.resolveFor(userId, "EXPENSE", e.getId(), "REFUND_DUE");
        return withMyMoney(view(userId, c.getId()), userId, c.getId(), PersonalEntities.ROLE_SENDER_OUTFLOW, in.moneyAccountId());
    }

    // ------------------------------------------------------------------ recipient responses

    @Transactional
    public Map<String, Object> confirm(Long userId, Long claimId, Long expectedLockVersion) {
        return confirm(userId, claimId, expectedLockVersion, null);
    }

    /** Confirming can also record, in the same transaction, which of your own accounts the money reached. */
    @Transactional
    public Map<String, Object> confirm(Long userId, Long claimId, Long expectedLockVersion, Long moneyAccountId) {
        PaymentClaim c = requireClaim(claimId);
        if (!userId.equals(c.getRecipientId())) throw ApiException.forbidden("Only the person who received the money can confirm it.");
        if (c.getStatus() == PaymentClaim.Status.CONFIRMED) {
            Map<String, Object> v = view(userId, claimId);
            v.put("alreadyConfirmed", true);
            return v;
        }
        if (c.getStatus() == PaymentClaim.Status.AMOUNT_DIFFERS) {
            throw ApiException.conflict("STATE", "You said a different amount arrived. The sender needs to review that first.");
        }
        if (c.getStatus() != PaymentClaim.Status.AWAITING_CONFIRMATION && c.getStatus() != PaymentClaim.Status.NOT_RECEIVED) {
            throw ApiException.conflict("STATE", "This report was " + c.getStatus().name().toLowerCase().replace('_', ' ') + " and can't be confirmed.");
        }
        checkStale(c, expectedLockVersion);
        Expense e = expenses.lockById(c.getExpenseId()).orElseThrow();
        c.setStatus(PaymentClaim.Status.CONFIRMED);
        c.setConfirmedAt(Instant.now());
        claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "CONFIRMED", null, c.getAmountMinor()));
        activity.resolve("CLAIM", c.getId(), "CONFIRM_CLAIM");
        activity.resolve("CLAIM", c.getId(), "CLAIM_RETURNED");
        String me = users.get(userId).firstName();
        Long debtor = c.getKind() == PaymentClaim.Kind.PAYMENT ? c.getSenderId() : c.getRecipientId();
        Ledger.Position p = Ledger.position(e, shares.findByExpenseIdOrderByPosition(e.getId()), claims.findByExpenseIdOrderByIdAsc(e.getId()), debtor);
        String tail = c.getKind() == PaymentClaim.Kind.REFUND ? "Refund complete."
                : p.outstanding() == 0 ? "Your share of " + e.getTitle() + " is fully paid."
                : Money.format(p.confirmed()) + " paid; " + Money.format(p.outstanding()) + " left to pay.";
        activity.notify(c.getSenderId(), "PAYMENTS", "CLAIM_CONFIRMED",
                me + " got your " + Money.format(c.getAmountMinor()), tail, e.getGroupId(), userId, "CLAIM", c.getId(), false);
        afterSettlementChange(e, debtor);
        return withMyMoney(view(userId, claimId), userId, claimId, PersonalEntities.ROLE_RECIPIENT_INFLOW, moneyAccountId);
    }

    @Transactional
    public Map<String, Object> notReceived(Long userId, Long claimId, String note, Long expectedLockVersion) {
        PaymentClaim c = requireRecipientAwaiting(userId, claimId);
        checkStale(c, expectedLockVersion);
        if (note == null || note.isBlank()) throw ApiException.bad("NOTE_REQUIRED", "Add a short note, like \"Nothing in my eSewa yet\".");
        c.setStatus(PaymentClaim.Status.NOT_RECEIVED);
        c.setResponseNote(note.trim());
        claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "NOT_RECEIVED", note.trim(), c.getAmountMinor()));
        activity.resolve("CLAIM", c.getId(), "CONFIRM_CLAIM");
        Expense e = expenses.findById(c.getExpenseId()).orElseThrow();
        activity.notify(c.getSenderId(), "PAYMENTS", "CLAIM_RETURNED",
                users.get(userId).firstName() + " hasn't received your " + Money.format(c.getAmountMinor()),
                "Check the transfer status in your banking app or contact your provider before sending again.",
                e.getGroupId(), userId, "CLAIM", c.getId(), true);
        return view(userId, claimId);
    }

    @Transactional
    public Map<String, Object> amountDiffers(Long userId, Long claimId, Long actualMinor, String note, Long expectedLockVersion) {
        PaymentClaim c = requireRecipientAwaiting(userId, claimId);
        checkStale(c, expectedLockVersion);
        long actual = requireAmount(actualMinor);
        if (actual == c.getAmountMinor()) throw ApiException.bad("SAME_AMOUNT", "That's the reported amount. Confirm it instead.");
        c.setStatus(PaymentClaim.Status.AMOUNT_DIFFERS);
        c.setProposedAmountMinor(actual);
        c.setResponseNote(blankToNull(note));
        claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "AMOUNT_DIFFERS", blankToNull(note), actual));
        activity.resolve("CLAIM", c.getId(), "CONFIRM_CLAIM");
        Expense e = expenses.findById(c.getExpenseId()).orElseThrow();
        activity.notify(c.getSenderId(), "PAYMENTS", "CLAIM_RETURNED",
                users.get(userId).firstName() + " received " + Money.format(actual) + ", not " + Money.format(c.getAmountMinor()),
                "Check the difference. What you entered is kept as it was.", e.getGroupId(), userId, "CLAIM", c.getId(), true);
        return view(userId, claimId);
    }

    @Transactional
    public Map<String, Object> reverse(Long userId, Long claimId, String reason) {
        PaymentClaim c = requireClaim(claimId);
        if (!userId.equals(c.getRecipientId())) throw ApiException.forbidden("Only the recipient can reverse a confirmation.");
        if (c.getStatus() != PaymentClaim.Status.CONFIRMED) throw ApiException.conflict("STATE", "Only a confirmed payment can be reversed.");
        if (reason == null || reason.isBlank()) throw ApiException.bad("REASON_REQUIRED", "Say why you're reversing this confirmation.");
        Expense e = expenses.lockById(c.getExpenseId()).orElseThrow();
        c.setStatus(PaymentClaim.Status.REVERSED);
        c.setResponseNote(reason.trim());
        claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "REVERSED", reason.trim(), c.getAmountMinor()));
        activity.resolve("CLAIM", c.getId(), "CLAIM_FLAGGED");
        activity.notify(c.getSenderId(), "PAYMENTS", "CLAIM_REVERSED",
                users.get(userId).firstName() + " reversed the confirmation of " + Money.format(c.getAmountMinor()),
                "Reason: " + reason.trim() + ". Talk to them and check your banking app before paying again.",
                e.getGroupId(), userId, "CLAIM", c.getId(), false);
        return view(userId, claimId);
    }

    @Transactional
    public Map<String, Object> resolveFlag(Long userId, Long claimId, String note) {
        PaymentClaim c = requireClaim(claimId);
        if (!userId.equals(c.getRecipientId())) throw ApiException.forbidden("Only the recipient can respond to this flag.");
        if (c.getFlaggedAt() == null) return view(userId, claimId);
        events.save(new ClaimEvent(c.getId(), userId, "FLAG_ANSWERED", blankToNull(note), null));
        activity.resolve("CLAIM", c.getId(), "CLAIM_FLAGGED");
        activity.notify(c.getSenderId(), "PAYMENTS", "FLAG_ANSWERED", users.get(userId).firstName() + " replied to your flag",
                note == null ? "The record stays as it is." : "\"" + note.trim() + "\"", c.getGroupId(), userId, "CLAIM", c.getId(), false);
        return view(userId, claimId);
    }

    // ------------------------------------------------------------------ sender responses

    @Transactional
    public Map<String, Object> acceptCorrection(Long userId, Long claimId) {
        PaymentClaim c = requireClaim(claimId);
        if (!userId.equals(c.getSenderId())) throw ApiException.forbidden("Only the sender can accept this correction.");
        if (c.getStatus() != PaymentClaim.Status.AMOUNT_DIFFERS) throw ApiException.conflict("STATE", "There's no corrected amount to accept.");
        Expense e = expenses.lockById(c.getExpenseId()).orElseThrow();
        c.setStatus(PaymentClaim.Status.CORRECTED);
        claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "CORRECTION_ACCEPTED", null, c.getProposedAmountMinor()));
        PaymentClaim n = new PaymentClaim();
        n.setExpenseId(c.getExpenseId());
        n.setGroupId(c.getGroupId());
        n.setKind(c.getKind());
        n.setSenderId(c.getSenderId());
        n.setRecipientId(c.getRecipientId());
        n.setCreatedBy(c.getRecipientId());
        n.setAmountMinor(c.getProposedAmountMinor());
        n.setMethod(c.getMethod());
        n.setReference(c.getReference());
        n.setSentAt(c.getSentAt());
        n.setStatus(PaymentClaim.Status.CONFIRMED);
        n.setOrigin(PaymentClaim.Origin.RECIPIENT_CORRECTED);
        n.setConfirmedAt(Instant.now());
        n.setDestinationProfileId(c.getDestinationProfileId());
        n.setDestinationSnapshot(c.getDestinationSnapshot());
        n.setCorrectedFromId(c.getId());
        n = claims.save(n);
        events.save(new ClaimEvent(n.getId(), c.getRecipientId(), "CONFIRMED", "Corrected amount, accepted by sender", n.getAmountMinor()));
        activity.resolve("CLAIM", c.getId(), "CLAIM_RETURNED");
        activity.notify(c.getRecipientId(), "PAYMENTS", "CORRECTION_ACCEPTED",
                users.get(userId).firstName() + " accepted " + Money.format(n.getAmountMinor()) + " as the amount received",
                e.getTitle(), e.getGroupId(), userId, "CLAIM", n.getId(), false);
        afterSettlementChange(e, c.getKind() == PaymentClaim.Kind.PAYMENT ? c.getSenderId() : c.getRecipientId());
        return view(userId, n.getId());
    }

    @Transactional
    public Map<String, Object> requestRecheck(Long userId, Long claimId, String note) {
        PaymentClaim c = requireClaim(claimId);
        if (!userId.equals(c.getSenderId())) throw ApiException.forbidden("Only the sender can ask for a recheck.");
        if (c.getStatus() != PaymentClaim.Status.NOT_RECEIVED && c.getStatus() != PaymentClaim.Status.AMOUNT_DIFFERS) {
            throw ApiException.conflict("STATE", "This report isn't waiting on you.");
        }
        c.setStatus(PaymentClaim.Status.AWAITING_CONFIRMATION);
        c.setProposedAmountMinor(null);
        claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "RECHECK_REQUESTED", blankToNull(note), c.getAmountMinor()));
        activity.resolve("CLAIM", c.getId(), "CLAIM_RETURNED");
        Expense e = expenses.findById(c.getExpenseId()).orElseThrow();
        activity.notify(c.getRecipientId(), "PAYMENTS", "CONFIRM_CLAIM",
                users.get(userId).firstName() + " asks you to check " + Money.format(c.getAmountMinor()) + " again",
                (note == null || note.isBlank() ? "" : "\"" + note.trim() + "\" · ") + "Check your bank or wallet, then confirm you got it.",
                e.getGroupId(), userId, "CLAIM", c.getId(), true);
        return view(userId, claimId);
    }

    /** Only for "I didn't actually send this". It never reverses a real transfer. */
    @Transactional
    public Map<String, Object> withdraw(Long userId, Long claimId, String note) {
        PaymentClaim c = requireClaim(claimId);
        if (!userId.equals(c.getSenderId())) throw ApiException.forbidden("Only the sender can withdraw a report.");
        if (c.getStatus() == PaymentClaim.Status.WITHDRAWN) return view(userId, claimId);
        if (!PaymentClaim.RESERVING.contains(c.getStatus())) throw ApiException.conflict("STATE", "This report can no longer be withdrawn.");
        c.setStatus(PaymentClaim.Status.WITHDRAWN);
        claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "WITHDRAWN", blankToNull(note), c.getAmountMinor()));
        activity.resolve("CLAIM", c.getId(), null);
        Expense e = expenses.findById(c.getExpenseId()).orElseThrow();
        activity.notify(c.getRecipientId(), "PAYMENTS", "CLAIM_WITHDRAWN",
                users.get(userId).firstName() + " cancelled their payment of " + Money.format(c.getAmountMinor()),
                "They said the money wasn't sent. Nothing to confirm.", e.getGroupId(), userId, "CLAIM", c.getId(), false);
        return view(userId, claimId);
    }

    @Transactional
    public Map<String, Object> flag(Long userId, Long claimId, String note) {
        PaymentClaim c = requireClaim(claimId);
        if (!userId.equals(c.getSenderId())) throw ApiException.forbidden("Only the sender can flag this record.");
        if (c.getStatus() != PaymentClaim.Status.CONFIRMED) throw ApiException.conflict("STATE", "Only confirmed records can be flagged.");
        if (note == null || note.isBlank()) throw ApiException.bad("NOTE_REQUIRED", "Say what looks wrong.");
        c.setFlaggedAt(Instant.now());
        c.setFlagNote(note.trim());
        claims.save(c);
        events.save(new ClaimEvent(c.getId(), userId, "FLAGGED", note.trim(), c.getAmountMinor()));
        activity.notify(c.getRecipientId(), "PAYMENTS", "CLAIM_FLAGGED",
                users.get(userId).firstName() + " flagged a possible error on " + Money.format(c.getAmountMinor()),
                "\"" + note.trim() + "\"", c.getGroupId(), userId, "CLAIM", c.getId(), true);
        return view(userId, claimId);
    }

    // ------------------------------------------------------------------ views

    public Map<String, Object> view(Long userId, Long claimId) {
        PaymentClaim c = requireClaim(claimId);
        boolean sender = userId.equals(c.getSenderId());
        boolean recipient = userId.equals(c.getRecipientId());
        if (!sender && !recipient) throw ApiException.notFound("Payment");
        Expense e = expenses.findById(c.getExpenseId()).orElseThrow();
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", c.getId());
        m.put("kind", c.getKind());
        m.put("expense", Map.of("id", e.getId(), "title", e.getTitle(), "groupName", access.group(e.getGroupId()).getName(),
                "outingTitle", e.getOutingId() == null ? "General expenses" : outings.findById(e.getOutingId()).map(o -> o.getTitle()).orElse("")));
        m.put("sender", users.summary(c.getSenderId()));
        m.put("recipient", users.summary(c.getRecipientId()));
        m.put("myRole", sender ? "SENDER" : "RECIPIENT");
        m.put("amount", c.getAmountMinor());
        m.put("method", c.getMethod());
        m.put("reference", c.getReference());
        m.put("sentAt", c.getSentAt());
        m.put("createdAt", c.getCreatedAt());
        m.put("status", c.getStatus());
        m.put("origin", c.getOrigin());
        m.put("destinationSnapshot", c.getDestinationSnapshot());
        m.put("usedPreviousDestination", c.isUsedPreviousDestination());
        m.put("excessAcknowledged", c.isExcessAcknowledged());
        m.put("proofFileId", c.getProofFileId());
        m.put("proposedAmount", c.getProposedAmountMinor());
        m.put("responseNote", c.getResponseNote());
        m.put("confirmedAt", c.getConfirmedAt());
        m.put("flagged", c.getFlaggedAt() != null);
        m.put("flagNote", c.getFlagNote());
        m.put("correctedFromId", c.getCorrectedFromId());
        m.put("lockVersion", c.getLockVersion());
        Long debtor = c.getKind() == PaymentClaim.Kind.PAYMENT ? c.getSenderId() : c.getRecipientId();
        m.put("position", Ledger.position(e, shares.findByExpenseIdOrderByPosition(e.getId()), claims.findByExpenseIdOrderByIdAsc(e.getId()), debtor).toMap());
        m.put("events", events.findByClaimIdInOrderByIdAsc(List.of(c.getId())).stream().map(ev -> {
            Map<String, Object> x = new LinkedHashMap<>();
            x.put("at", ev.getCreatedAt());
            x.put("actor", users.summary(ev.getActorId()));
            x.put("type", ev.getType());
            x.put("note", ev.getNote());
            x.put("amount", ev.getAmountMinor());
            return x;
        }).toList());
        List<String> actions = new ArrayList<>();
        if (recipient) {
            if (c.getStatus() == PaymentClaim.Status.AWAITING_CONFIRMATION || c.getStatus() == PaymentClaim.Status.NOT_RECEIVED) actions.add("CONFIRM");
            if (c.getStatus() == PaymentClaim.Status.AWAITING_CONFIRMATION) { actions.add("NOT_RECEIVED"); actions.add("AMOUNT_DIFFERS"); }
            if (c.getStatus() == PaymentClaim.Status.CONFIRMED) actions.add("REVERSE");
            if (c.getFlaggedAt() != null && activity.hasOpen(userId, "CLAIM", c.getId(), "CLAIM_FLAGGED")) actions.add("RESOLVE_FLAG");
        }
        if (sender) {
            if (PaymentClaim.RESERVING.contains(c.getStatus())) actions.add("WITHDRAW");
            if (c.getStatus() == PaymentClaim.Status.NOT_RECEIVED || c.getStatus() == PaymentClaim.Status.AMOUNT_DIFFERS) actions.add("RECHECK");
            if (c.getStatus() == PaymentClaim.Status.AMOUNT_DIFFERS) actions.add("ACCEPT_CORRECTION");
            if (c.getStatus() == PaymentClaim.Status.CONFIRMED && c.getFlaggedAt() == null) actions.add("FLAG");
        }
        m.put("actions", actions);
        return m;
    }

    /** Claims waiting for this person to confirm (recipient inbox, P07). */
    public List<Map<String, Object>> inbox(Long userId) {
        List<Map<String, Object>> out = new ArrayList<>();
        for (PaymentClaim c : claims.findByRecipientIdAndStatus(userId, PaymentClaim.Status.AWAITING_CONFIRMATION)) {
            Expense e = expenses.findById(c.getExpenseId()).orElseThrow();
            out.add(Map.of("id", c.getId(), "sender", users.summary(c.getSenderId()), "amount", c.getAmountMinor(),
                    "expenseTitle", e.getTitle(), "createdAt", c.getCreatedAt(), "kind", c.getKind()));
        }
        return out;
    }

    // ------------------------------------------------------------------ helpers

    /** Adds the optional My Money result; the shared action has already succeeded either way. */
    private Map<String, Object> withMyMoney(Map<String, Object> view, Long userId, Long claimId, String role, Long accountId) {
        Map<String, Object> r = myMoney.recordFromShared(userId, PersonalEntities.SRC_CLAIM, claimId, role, accountId);
        if (r != null) view.put("myMoney", r);
        return view;
    }

    private void afterSettlementChange(Expense e, Long debtorId) {
        List<ExpenseShare> sh = shares.findByExpenseIdOrderByPosition(e.getId());
        Ledger.Position p = Ledger.position(e, sh, claims.findByExpenseIdOrderByIdAsc(e.getId()), debtorId);
        if (p.outstanding() == 0) activity.resolveFor(debtorId, "EXPENSE", e.getId(), "SHARE_DUE");
        if (p.overpaid() > p.refundPending() && !activity.hasOpen(e.getPayerId(), "EXPENSE", e.getId(), "REFUND_DUE")) {
            activity.notify(e.getPayerId(), "PAYMENTS", "REFUND_DUE",
                    "Refund " + Money.format(p.overpaid() - p.refundPending()) + " to " + users.get(debtorId).firstName(),
                    "They paid more than their share of " + e.getTitle() + ". Record the refund once you've sent it.",
                    e.getGroupId(), debtorId, "EXPENSE", e.getId(), true);
        }
    }

    private PaymentClaim requireClaim(Long id) {
        return claims.findById(id).orElseThrow(() -> ApiException.notFound("Payment"));
    }

    private PaymentClaim requireRecipientAwaiting(Long userId, Long claimId) {
        PaymentClaim c = requireClaim(claimId);
        if (!userId.equals(c.getRecipientId())) throw ApiException.forbidden("Only the recipient can respond to this report.");
        if (c.getStatus() != PaymentClaim.Status.AWAITING_CONFIRMATION) {
            throw ApiException.conflict("STATE", "This report has already been answered. Refresh to see its status.");
        }
        return c;
    }

    /** Recipient decisions must name the exact version they were shown. */
    private static void checkStale(PaymentClaim c, Long expected) {
        if (expected == null || expected != c.getLockVersion()) {
            throw ApiException.conflict("STALE", "This payment changed while you were looking at it. Refresh before acting.");
        }
    }

    private Map<String, Object> replayFor(Long userId, PaymentClaim c, Long expenseId) {
        if (!c.getExpenseId().equals(expenseId)) {
            throw ApiException.conflict("REQUEST_ID_REUSED", "This request id was already used for a different bill.");
        }
        Map<String, Object> v = view(userId, c.getId());
        v.put("replayed", true);
        return v;
    }

    private static void requireRequestId(String id) {
        if (id == null || id.isBlank()) throw ApiException.bad("VALIDATION", "Missing request id.");
    }

    private static long requireAmount(Long amount) {
        if (amount == null || amount <= 0) throw ApiException.bad("AMOUNT_REQUIRED", "Enter an amount greater than zero.");
        return amount;
    }

    private static String requireMethod(String method) {
        String m = method == null ? "" : method.toUpperCase();
        if (!METHODS.contains(m)) throw ApiException.bad("METHOD_INVALID", "Choose how the money was sent.");
        return m;
    }

    private static Instant validSentAt(Instant sentAt) {
        Instant now = Instant.now();
        if (sentAt == null) return now;
        // A phone clock running ahead means "just now"; only a clearly future date is a mistake.
        if (sentAt.isAfter(now.plus(java.time.Duration.ofDays(1)))) throw ApiException.bad("SENT_AT_FUTURE", "The payment time can't be in the future.");
        return sentAt.isAfter(now) ? now : sentAt;
    }

    private static String blankToNull(String s) {
        return s == null || s.isBlank() ? null : s.trim();
    }
}

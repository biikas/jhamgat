package np.groupexpenses.personal;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.time.LocalDate;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

/**
 * My Money: a private cash journal per person. Every table is scoped by {@code ownerId}; nothing here is
 * ever readable by group members or admins. Account balances are never stored: they are the sum of the
 * signed, append-only {@link Entry} rows. Corrections append a reversal and a replacement.
 */
public final class PersonalEntities {
    private PersonalEntities() {}

    // ------------------------------------------------------------------ vocabulary

    /** Account types. NPR only in Release A. */
    public static final List<String> ACCOUNT_TYPES = List.of("CASH", "BANK", "WALLET");

    /** Transaction kinds. Direction and source role decide the sign of each entry. */
    public static final String OPENING = "OPENING", INCOME = "INCOME", EXPENSE = "EXPENSE", TRANSFER = "TRANSFER",
            GROUP_FUNDING = "GROUP_FUNDING", GROUP_REPAYMENT = "GROUP_REPAYMENT", GROUP_REFUND = "GROUP_REFUND",
            BORROW = "BORROW", LEND = "LEND", DEBT_REPAYMENT = "DEBT_REPAYMENT", EXPENSE_REFUND = "EXPENSE_REFUND",
            BALANCE_ADJUSTMENT = "BALANCE_ADJUSTMENT", REVERSAL = "REVERSAL";

    /** How a transaction counts in reports. Everything that isn't spending or income is cash flow only. */
    public static final String SPENDING = "SPENDING", INCOME_CLASS = "INCOME", SPENDING_REFUND = "SPENDING_REFUND",
            CASH_ONLY = "CASH_ONLY";

    /** Stable ids; labels live in the app. New ids are only ever appended. */
    public static final List<String> SPENDING_CATEGORIES = List.of("FOOD", "TRANSPORT", "HOME", "SHOPPING", "HEALTH", "EDUCATION",
            "ENTERTAINMENT", "OTHER", "BILLS", "TRAVEL", "GIFT", "PERSONAL");
    public static final List<String> INCOME_CATEGORIES = List.of("SALARY", "OTHER_INCOME", "BUSINESS", "ALLOWANCE", "BONUS");

    /** Where a group bill's own category lands in personal reports and budgets. */
    public static String fromBillCategory(String c) {
        return switch (c == null ? "" : c) {
            case "FOOD" -> "FOOD";
            case "TRANSPORT" -> "TRANSPORT";
            case "TICKETS" -> "ENTERTAINMENT";
            case "STAY" -> "TRAVEL";
            case "SHOPPING" -> "SHOPPING";
            default -> "OTHER";
        };
    }

    /** A budget row for the whole month rather than one category. */
    public static final String BUDGET_TOTAL = "TOTAL";

    /** Shared records a person can connect to their own cash. */
    public static final String SRC_EXPENSE = "EXPENSE", SRC_CLAIM = "PAYMENT_CLAIM";
    public static final String ROLE_PAYER_FUNDING = "PAYER_FUNDING", ROLE_SENDER_OUTFLOW = "SENDER_OUTFLOW",
            ROLE_RECIPIENT_INFLOW = "RECIPIENT_INFLOW";
    public static final String RECORDED_NEW = "RECORDED_NEW", MATCHED_EXISTING = "MATCHED_EXISTING",
            INCLUDED_IN_OPENING = "INCLUDED_IN_OPENING", ACCOUNT_NOT_TRACKED = "ACCOUNT_NOT_TRACKED";
    public static final List<String> RESOLUTIONS = List.of(RECORDED_NEW, MATCHED_EXISTING, INCLUDED_IN_OPENING, ACCOUNT_NOT_TRACKED);

    // ------------------------------------------------------------------ entities

    @Entity(name = "PersonalProfile")
    @Table(name = "personal_profile")
    @Getter @Setter @NoArgsConstructor
    public static class Profile {
        @Id
        private Long ownerId;
        private Instant enabledAt;
        /** Reports and linking tasks start here. Older shared records stay visible as dues only. */
        private LocalDate reportingStartDate;
        @Column(length = 40)
        private String timezone = "Asia/Kathmandu";
        private Long defaultAccountId;
        /** Display preference only; not access control. */
        private boolean hideAmounts;
        @Version
        private Long lockVersion;
    }

    @Entity(name = "PersonalAccount")
    @Table(name = "personal_account", indexes = @Index(name = "ix_personal_account_owner", columnList = "ownerId"))
    @Getter @Setter @NoArgsConstructor
    public static class Account {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        @Column(length = 60, nullable = false)
        private String name;
        /** CASH, BANK, WALLET */
        @Column(length = 10, nullable = false)
        private String type;
        /** Optional bank or wallet name, e.g. eSewa. */
        @Column(length = 40)
        private String institution;
        @Column(length = 3, nullable = false)
        private String currency = "NPR";
        /** The opening balance includes every real movement at or before this time. */
        private Instant openingAt;
        /** Counts toward "spendable" money. Excluded savings stay in total funds. */
        private boolean spendable = true;
        private Instant archivedAt;
        /** Bumped on every posted entry; a balance-check preview is only valid for the version it saw. */
        private long journalVersion;
        private Instant createdAt = Instant.now();
        @Version
        private long lockVersion;
    }

    @Entity(name = "PersonalTransaction")
    @Table(name = "personal_transaction",
            uniqueConstraints = @UniqueConstraint(name = "uk_personal_tx_request", columnNames = {"ownerId", "clientRequestId"}),
            indexes = @Index(name = "ix_personal_tx_owner_time", columnList = "ownerId,occurredAt,id"))
    @Getter @Setter @NoArgsConstructor
    public static class Txn {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        @Column(length = 24, nullable = false)
        private String kind;
        @Column(length = 24, nullable = false)
        private String reportingClass = CASH_ONLY;
        /** What it counted as before it was matched to a group record (kept for the history). */
        @Column(length = 24)
        private String originalReportingClass;
        /** Magnitude, always positive (zero only for a zero opening balance). Entries carry the signs. */
        private long amountMinor;
        private Long accountId;
        /** Transfers: the receiving account. */
        private Long toAccountId;
        private Instant occurredAt;
        @Column(length = 24)
        private String categoryId;
        @Column(length = 120)
        private String payeeLabel;
        @Column(length = 500)
        private String note;
        @Column(length = 64)
        private String clientRequestId;
        private Long reversesId;
        private Long reversedById;
        private Long replacesId;
        /** EXPENSE_REFUND: the expense it refunds. */
        private Long refundOfId;
        private Long debtId;
        private Instant createdAt = Instant.now();
        @Version
        private long lockVersion;

        public boolean isActive() { return reversedById == null && !REVERSAL.equals(kind); }
    }

    @Entity(name = "PersonalEntry")
    @Table(name = "personal_entry", indexes = {
            @Index(name = "ix_personal_entry_account", columnList = "ownerId,accountId,occurredAt"),
            @Index(name = "ix_personal_entry_tx", columnList = "transactionId")})
    @Getter @Setter @NoArgsConstructor
    public static class Entry {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        private Long transactionId;
        private Long accountId;
        /** Signed paisa: positive = money into the account. */
        private long amountMinor;
        /** Copied from the transaction so balance-as-of queries need no join. */
        private Instant occurredAt;
        private Instant createdAt = Instant.now();

        public Entry(Long ownerId, Long transactionId, Long accountId, long amountMinor, Instant occurredAt) {
            this.ownerId = ownerId;
            this.transactionId = transactionId;
            this.accountId = accountId;
            this.amountMinor = amountMinor;
            this.occurredAt = occurredAt;
        }
    }

    @Entity(name = "PersonalReconciliation")
    @Table(name = "personal_reconciliation", indexes = @Index(name = "ix_personal_recon_account", columnList = "ownerId,accountId"))
    @Getter @Setter @NoArgsConstructor
    public static class Reconciliation {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        private Long accountId;
        private Instant cutoffAt;
        private long recordedMinor;
        private long observedMinor;
        private long differenceMinor;
        private long journalVersion;
        private Long adjustmentTransactionId;
        @Column(length = 500)
        private String reason;
        private Instant checkedAt = Instant.now();
        /** Set when a later backdated change touches the history this check covered. */
        private Instant staleAt;
    }

    /** One row per write request: same key + same payload replays; same key + different payload is a conflict. */
    @Entity(name = "PersonalRequest")
    @Table(name = "personal_request",
            uniqueConstraints = @UniqueConstraint(name = "uk_personal_request", columnNames = {"ownerId", "scope", "clientRequestId"}))
    @Getter @Setter @NoArgsConstructor
    public static class Request {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        @Column(length = 32, nullable = false)
        private String scope;
        @Column(length = 64, nullable = false)
        private String clientRequestId;
        @Column(length = 64, nullable = false)
        private String payloadHash;
        private Long resultRef;
        private Instant createdAt = Instant.now();
    }

    /** How one side of a shared record (a bill or a payment) was reflected in this person's own cash. */
    @Entity(name = "PersonalSourceLink")
    @Table(name = "personal_source_link", uniqueConstraints = {
            @UniqueConstraint(name = "uk_personal_link_source", columnNames = {"ownerId", "sourceType", "sourceId", "role"}),
            @UniqueConstraint(name = "uk_personal_link_tx", columnNames = {"transactionId"})})
    @Getter @Setter @NoArgsConstructor
    public static class SourceLink {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        @Column(length = 20, nullable = false)
        private String sourceType;
        /** For payments, the first record of a corrected family, so a correction never looks like new money. */
        private Long sourceId;
        @Column(length = 24, nullable = false)
        private String role;
        @Column(length = 24, nullable = false)
        private String resolution;
        private Long transactionId;
        private Long accountId;
        /** The shared amount when linked; a later difference opens a review task. */
        private long sourceAmountMinor;
        /** The contradiction the owner reviewed and chose to keep; the same one doesn't reopen. */
        @Column(length = 80)
        private String ackSignature;
        @Column(length = 500)
        private String note;
        private Instant createdAt = Instant.now();
    }

    /** Durable to-do: a money movement to place, or a contradiction to review. Reading never resolves it. */
    @Entity(name = "PersonalTask")
    @Table(name = "personal_task", uniqueConstraints = @UniqueConstraint(name = "uk_personal_task_open", columnNames = {"openKey"}),
            indexes = @Index(name = "ix_personal_task_owner", columnList = "ownerId,status"))
    @Getter @Setter @NoArgsConstructor
    public static class Task {
        public static final String LINK = "LINK", REVIEW = "REVIEW";
        public static final String OPEN = "OPEN", RESOLVED = "RESOLVED";

        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        @Column(length = 12, nullable = false)
        private String type;
        @Column(length = 20, nullable = false)
        private String sourceType;
        private Long sourceId;
        @Column(length = 24, nullable = false)
        private String role;
        @Column(length = 80)
        private String signature;
        @Column(length = 12, nullable = false)
        private String status = OPEN;
        @Column(length = 24)
        private String resolution;
        /** Unique while open (one open task per owner/type/source/role); cleared when resolved. */
        @Column(length = 160)
        private String openKey;
        private Instant createdAt = Instant.now();
        private Instant resolvedAt;
    }

    @Entity(name = "PersonalDebt")
    @Table(name = "personal_debt", indexes = @Index(name = "ix_personal_debt_owner", columnList = "ownerId"))
    @Getter @Setter @NoArgsConstructor
    public static class Debt {
        public static final String BORROWED = "BORROWED", LENT = "LENT";

        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        @Column(length = 10, nullable = false)
        private String direction;
        /** A private label ("Sita", "Uncle"). Never linked to or shown to another user. */
        @Column(length = 80, nullable = false)
        private String counterpartyLabel;
        @Column(length = 500)
        private String note;
        private LocalDate dueDate;
        private Instant createdAt = Instant.now();
        @Version
        private long lockVersion;
    }

    /** Principal history. Outstanding is always the sum of these deltas. */
    @Entity(name = "PersonalDebtEvent")
    @Table(name = "personal_debt_event", indexes = @Index(name = "ix_personal_debt_event", columnList = "debtId"))
    @Getter @Setter @NoArgsConstructor
    public static class DebtEvent {
        public static final String OPENING = "OPENING", ADVANCE = "ADVANCE", REPAYMENT = "REPAYMENT",
                ADJUSTMENT = "ADJUSTMENT", REVERSAL = "REVERSAL";

        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        private Long debtId;
        @Column(length = 12, nullable = false)
        private String kind;
        /** Positive raises what is owed (by you when BORROWED, to you when LENT). */
        private long principalDeltaMinor;
        private Long transactionId;
        private Instant occurredAt;
        @Column(length = 500)
        private String reason;
        private Long reversesId;
        private Instant createdAt = Instant.now();
    }

    /** Readable history of what happened to a transaction (created, reclassified, linked, reversed). */
    @Entity(name = "PersonalAudit")
    @Table(name = "personal_audit", indexes = @Index(name = "ix_personal_audit_tx", columnList = "ownerId,transactionId"))
    @Getter @Setter @NoArgsConstructor
    public static class Audit {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        private Long transactionId;
        @Column(length = 24, nullable = false)
        private String action;
        @Column(length = 500)
        private String detail;
        private Instant createdAt = Instant.now();

        public Audit(Long ownerId, Long transactionId, String action, String detail) {
            this.ownerId = ownerId;
            this.transactionId = transactionId;
            this.action = action;
            this.detail = detail;
        }
    }

    /** Monthly spending budget, per category or TOTAL. A plan only: it never moves or reserves money. */
    @Entity(name = "PersonalBudget")
    @Table(name = "personal_budget", uniqueConstraints = @UniqueConstraint(name = "uk_personal_budget", columnNames = {"ownerId", "categoryId"}))
    @Getter @Setter @NoArgsConstructor
    public static class Budget {
        @Id @GeneratedValue(strategy = GenerationType.IDENTITY)
        private Long id;
        private Long ownerId;
        @Column(length = 24, nullable = false)
        private String categoryId;
        private long amountMinor;
        private Instant updatedAt = Instant.now();
    }

    // ------------------------------------------------------------------ repositories

    public interface BudgetRepository extends JpaRepository<Budget, Long> {
        List<Budget> findByOwnerIdOrderByIdAsc(Long ownerId);
        Optional<Budget> findByOwnerIdAndCategoryId(Long ownerId, String categoryId);

        @Modifying
        @Query("delete from PersonalBudget b where b.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface ProfileRepository extends JpaRepository<Profile, Long> {}

    public interface AccountRepository extends JpaRepository<Account, Long> {
        List<Account> findByOwnerIdOrderByIdAsc(Long ownerId);
        Optional<Account> findByIdAndOwnerId(Long id, Long ownerId);

        @Lock(LockModeType.PESSIMISTIC_WRITE)
        @Query("select a from PersonalAccount a where a.id in :ids and a.ownerId = :owner order by a.id")
        List<Account> lockOwned(@Param("ids") Collection<Long> ids, @Param("owner") Long owner);

        @Modifying
        @Query("delete from PersonalAccount a where a.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface TxnRepository extends JpaRepository<Txn, Long> {
        Optional<Txn> findByIdAndOwnerId(Long id, Long ownerId);
        Optional<Txn> findByReversesId(Long reversesId);
        Optional<Txn> findFirstByReplacesIdAndOwnerId(Long replacesId, Long ownerId);
        List<Txn> findByRefundOfIdAndOwnerId(Long refundOfId, Long ownerId);
        List<Txn> findByDebtIdAndOwnerIdOrderByOccurredAtAscIdAsc(Long debtId, Long ownerId);
        List<Txn> findByOwnerIdOrderByIdAsc(Long ownerId);

        @Query("select t from PersonalTransaction t where t.ownerId = :owner and t.occurredAt >= :from and t.occurredAt < :to")
        List<Txn> inRange(@Param("owner") Long owner, @Param("from") Instant from, @Param("to") Instant to);

        /** Newest first with a (time, id) cursor. Reversal wrappers are listed under the record they reverse. */
        @Query("select t from PersonalTransaction t where t.ownerId = :owner and t.kind <> 'REVERSAL' "
                + "and (t.occurredAt < :before or (t.occurredAt = :before and t.id < :beforeId)) "
                + "order by t.occurredAt desc, t.id desc")
        List<Txn> page(@Param("owner") Long owner, @Param("before") Instant before, @Param("beforeId") Long beforeId,
                       org.springframework.data.domain.Pageable page);

        @Query("select t from PersonalTransaction t where t.ownerId = :owner and t.kind <> 'REVERSAL' "
                + "and (t.accountId = :account or t.toAccountId = :account) "
                + "and (t.occurredAt < :before or (t.occurredAt = :before and t.id < :beforeId)) "
                + "order by t.occurredAt desc, t.id desc")
        List<Txn> pageForAccount(@Param("owner") Long owner, @Param("account") Long account, @Param("before") Instant before,
                                 @Param("beforeId") Long beforeId, org.springframework.data.domain.Pageable page);

        /** Unlinked, active, single-account candidates for matching a shared record. */
        @Query("select t from PersonalTransaction t where t.ownerId = :owner and t.kind in :kinds and t.reversedById is null "
                + "and t.amountMinor = :amount and t.id not in (select l.transactionId from PersonalSourceLink l where l.ownerId = :owner and l.transactionId is not null) "
                + "order by t.occurredAt desc")
        List<Txn> matchCandidates(@Param("owner") Long owner, @Param("kinds") Collection<String> kinds, @Param("amount") long amount);

        /** Search by words in payee or note, optionally one category and/or one account ('' / 0 = any). */
        @Query("select t from PersonalTransaction t where t.ownerId = :owner and t.kind <> 'REVERSAL' "
                + "and (:q = '' or lower(t.payeeLabel) like :q or lower(t.note) like :q) "
                + "and (:cat = '' or t.categoryId = :cat) "
                + "and (:acc = 0 or t.accountId = :acc or t.toAccountId = :acc) order by t.occurredAt desc, t.id desc")
        List<Txn> search(@Param("owner") Long owner, @Param("q") String q, @Param("cat") String cat, @Param("acc") Long acc,
                         org.springframework.data.domain.Pageable page);

        @Modifying
        @Query("delete from PersonalTransaction t where t.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface EntryRepository extends JpaRepository<Entry, Long> {
        List<Entry> findByTransactionIdOrderByIdAsc(Long transactionId);
        List<Entry> findByOwnerIdOrderByIdAsc(Long ownerId);

        @Query("select e.accountId, sum(e.amountMinor) from PersonalEntry e where e.ownerId = :owner group by e.accountId")
        List<Object[]> balances(@Param("owner") Long owner);

        @Query("select coalesce(sum(e.amountMinor), 0) from PersonalEntry e where e.ownerId = :owner and e.accountId = :account and e.occurredAt <= :cutoff")
        long balanceAt(@Param("owner") Long owner, @Param("account") Long account, @Param("cutoff") Instant cutoff);

        @Query("select coalesce(sum(e.amountMinor), 0) from PersonalEntry e where e.ownerId = :owner and e.accountId = :account")
        long balance(@Param("owner") Long owner, @Param("account") Long account);

        /**
         * Balance just after one row of the newest-first list, for running balances. Reversed records and their
         * reversals cancel out, so both are left out and the running figure moves only on active rows.
         */
        @Query("select coalesce(sum(e.amountMinor), 0) from PersonalEntry e, PersonalTransaction t where e.transactionId = t.id "
                + "and e.ownerId = :owner and e.accountId = :account and t.reversedById is null and t.kind <> 'REVERSAL' "
                + "and (t.occurredAt < :at or (t.occurredAt = :at and t.id <= :txId))")
        long balanceThrough(@Param("owner") Long owner, @Param("account") Long account, @Param("at") Instant at, @Param("txId") Long txId);

        @Query("select e from PersonalEntry e where e.ownerId = :owner and e.transactionId in :ids")
        List<Entry> forTransactions(@Param("owner") Long owner, @Param("ids") Collection<Long> ids);

        @Modifying
        @Query("delete from PersonalEntry e where e.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface ReconciliationRepository extends JpaRepository<Reconciliation, Long> {
        List<Reconciliation> findByOwnerIdAndAccountIdOrderByCheckedAtDesc(Long ownerId, Long accountId);
        List<Reconciliation> findByOwnerIdOrderByIdAsc(Long ownerId);

        @Modifying
        @Query("update PersonalReconciliation r set r.staleAt = :now where r.ownerId = :owner and r.accountId = :account "
                + "and r.staleAt is null and r.cutoffAt >= :at")
        int markStale(@Param("owner") Long owner, @Param("account") Long account, @Param("at") Instant at, @Param("now") Instant now);

        @Modifying
        @Query("delete from PersonalReconciliation r where r.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface RequestRepository extends JpaRepository<Request, Long> {
        Optional<Request> findByOwnerIdAndScopeAndClientRequestId(Long ownerId, String scope, String clientRequestId);

        @Modifying
        @Query("delete from PersonalRequest r where r.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface SourceLinkRepository extends JpaRepository<SourceLink, Long> {
        Optional<SourceLink> findByOwnerIdAndSourceTypeAndSourceIdAndRole(Long ownerId, String sourceType, Long sourceId, String role);
        Optional<SourceLink> findByIdAndOwnerId(Long id, Long ownerId);
        Optional<SourceLink> findByTransactionId(Long transactionId);
        List<SourceLink> findByOwnerId(Long ownerId);

        @Modifying
        @Query("delete from PersonalSourceLink l where l.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface TaskRepository extends JpaRepository<Task, Long> {
        List<Task> findByOwnerIdAndStatusOrderByIdAsc(Long ownerId, String status);
        Optional<Task> findByIdAndOwnerId(Long id, Long ownerId);
        List<Task> findByOwnerIdOrderByIdAsc(Long ownerId);

        @Modifying
        @Query("delete from PersonalTask t where t.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface DebtRepository extends JpaRepository<Debt, Long> {
        List<Debt> findByOwnerIdOrderByIdDesc(Long ownerId);
        Optional<Debt> findByIdAndOwnerId(Long id, Long ownerId);

        @Lock(LockModeType.PESSIMISTIC_WRITE)
        @Query("select d from PersonalDebt d where d.id = :id and d.ownerId = :owner")
        Optional<Debt> lockOwned(@Param("id") Long id, @Param("owner") Long owner);

        @Modifying
        @Query("delete from PersonalDebt d where d.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface DebtEventRepository extends JpaRepository<DebtEvent, Long> {
        List<DebtEvent> findByDebtIdOrderByOccurredAtAscIdAsc(Long debtId);
        Optional<DebtEvent> findByTransactionId(Long transactionId);
        List<DebtEvent> findByOwnerIdOrderByIdAsc(Long ownerId);

        @Query("select coalesce(sum(e.principalDeltaMinor), 0) from PersonalDebtEvent e where e.debtId = :debt")
        long outstanding(@Param("debt") Long debt);

        @Query("select e.debtId, sum(e.principalDeltaMinor) from PersonalDebtEvent e where e.ownerId = :owner group by e.debtId")
        List<Object[]> outstandingByDebt(@Param("owner") Long owner);

        @Modifying
        @Query("delete from PersonalDebtEvent e where e.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }

    public interface AuditRepository extends JpaRepository<Audit, Long> {
        List<Audit> findByOwnerIdAndTransactionIdOrderByIdAsc(Long ownerId, Long transactionId);

        @Modifying
        @Query("delete from PersonalAudit a where a.ownerId = :owner")
        void deleteOwned(@Param("owner") Long owner);
    }
}

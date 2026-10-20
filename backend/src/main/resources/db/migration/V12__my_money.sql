-- My Money (Release A): a private cash journal per person. Additive only; no existing table changes.
-- Every row is owner-scoped. Balances are never stored: they are SUM(personal_entry.amount_minor).

create table personal_profile (
    owner_id bigint not null,
    enabled_at datetime(6),
    reporting_start_date date,
    timezone varchar(40),
    default_account_id bigint,
    hide_amounts bit not null default 0,
    lock_version bigint,
    primary key (owner_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table personal_account (
    id bigint not null auto_increment,
    owner_id bigint,
    name varchar(60) not null,
    type varchar(10) not null,
    institution varchar(40),
    currency varchar(3) not null,
    opening_at datetime(6),
    spendable bit not null,
    archived_at datetime(6),
    journal_version bigint not null,
    created_at datetime(6),
    lock_version bigint not null,
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_personal_account_owner on personal_account (owner_id);

create table personal_transaction (
    id bigint not null auto_increment,
    owner_id bigint,
    kind varchar(24) not null,
    reporting_class varchar(24) not null,
    original_reporting_class varchar(24),
    amount_minor bigint not null,
    account_id bigint,
    to_account_id bigint,
    occurred_at datetime(6),
    category_id varchar(24),
    payee_label varchar(120),
    note varchar(500),
    client_request_id varchar(64),
    reverses_id bigint,
    reversed_by_id bigint,
    replaces_id bigint,
    refund_of_id bigint,
    debt_id bigint,
    created_at datetime(6),
    lock_version bigint not null,
    primary key (id),
    constraint uk_personal_tx_request unique (owner_id, client_request_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_personal_tx_owner_time on personal_transaction (owner_id, occurred_at, id);
create index ix_personal_tx_refund_of on personal_transaction (refund_of_id);
create index ix_personal_tx_replaces on personal_transaction (replaces_id);

create table personal_entry (
    id bigint not null auto_increment,
    owner_id bigint,
    transaction_id bigint,
    account_id bigint,
    amount_minor bigint not null,
    occurred_at datetime(6),
    created_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_personal_entry_account on personal_entry (owner_id, account_id, occurred_at);
create index ix_personal_entry_tx on personal_entry (transaction_id);

create table personal_reconciliation (
    id bigint not null auto_increment,
    owner_id bigint,
    account_id bigint,
    cutoff_at datetime(6),
    recorded_minor bigint not null,
    observed_minor bigint not null,
    difference_minor bigint not null,
    journal_version bigint not null,
    adjustment_transaction_id bigint,
    reason varchar(500),
    checked_at datetime(6),
    stale_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_personal_recon_account on personal_reconciliation (owner_id, account_id);

create table personal_request (
    id bigint not null auto_increment,
    owner_id bigint,
    scope varchar(32) not null,
    client_request_id varchar(64) not null,
    payload_hash varchar(64) not null,
    result_ref bigint,
    created_at datetime(6),
    primary key (id),
    constraint uk_personal_request unique (owner_id, scope, client_request_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table personal_source_link (
    id bigint not null auto_increment,
    owner_id bigint,
    source_type varchar(20) not null,
    source_id bigint,
    role varchar(24) not null,
    resolution varchar(24) not null,
    transaction_id bigint,
    account_id bigint,
    source_amount_minor bigint not null,
    ack_signature varchar(80),
    note varchar(500),
    created_at datetime(6),
    primary key (id),
    constraint uk_personal_link_source unique (owner_id, source_type, source_id, role),
    constraint uk_personal_link_tx unique (transaction_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table personal_task (
    id bigint not null auto_increment,
    owner_id bigint,
    type varchar(12) not null,
    source_type varchar(20) not null,
    source_id bigint,
    role varchar(24) not null,
    signature varchar(80),
    status varchar(12) not null,
    resolution varchar(24),
    open_key varchar(160),
    created_at datetime(6),
    resolved_at datetime(6),
    primary key (id),
    constraint uk_personal_task_open unique (open_key)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_personal_task_owner on personal_task (owner_id, status);

create table personal_debt (
    id bigint not null auto_increment,
    owner_id bigint,
    direction varchar(10) not null,
    counterparty_label varchar(80) not null,
    note varchar(500),
    due_date date,
    created_at datetime(6),
    lock_version bigint not null,
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_personal_debt_owner on personal_debt (owner_id);

create table personal_debt_event (
    id bigint not null auto_increment,
    owner_id bigint,
    debt_id bigint,
    kind varchar(12) not null,
    principal_delta_minor bigint not null,
    transaction_id bigint,
    occurred_at datetime(6),
    reason varchar(500),
    reverses_id bigint,
    created_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_personal_debt_event on personal_debt_event (debt_id);
create index ix_personal_debt_event_tx on personal_debt_event (transaction_id);

create table personal_audit (
    id bigint not null auto_increment,
    owner_id bigint,
    transaction_id bigint,
    action varchar(24) not null,
    detail varchar(500),
    created_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_personal_audit_tx on personal_audit (owner_id, transaction_id);

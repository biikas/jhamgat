-- Admin panel: staff accounts (separate from app users), an audit trail of every admin action,
-- account suspension, and handling fields for user reports and support tickets.

create table admin_user (
    id bigint not null auto_increment,
    username varchar(50) not null,
    display_name varchar(100) not null,
    password_hash varchar(100) not null,
    role varchar(20) not null,
    active bit not null,
    must_change_password bit not null,
    failed_attempts integer not null,
    locked_until datetime(6),
    last_login_at datetime(6),
    created_at datetime(6) not null,
    created_by bigint,
    primary key (id),
    constraint uk_admin_user_username unique (username)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table admin_audit (
    id bigint not null auto_increment,
    admin_id bigint,
    admin_username varchar(50) not null,
    action varchar(40) not null,
    target_type varchar(30),
    target_id bigint,
    detail varchar(1000),
    ip varchar(64),
    created_at datetime(6) not null,
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create index idx_admin_audit_created_at on admin_audit (created_at);
create index idx_admin_audit_target on admin_audit (target_type, target_id);

alter table app_user
    add column suspended_at datetime(6),
    add column suspended_reason varchar(500);

alter table content_report
    add column resolved_at datetime(6),
    add column resolved_by bigint,
    add column resolution_note varchar(1000);

alter table support_ticket
    add column admin_reply varchar(2000),
    add column replied_at datetime(6),
    add column internal_note varchar(2000),
    add column handled_by bigint,
    add column updated_at datetime(6);

-- Dashboard and list filters.
create index idx_app_user_created_at on app_user (created_at);
create index idx_expense_created_at on expense (created_at);
create index idx_payment_claim_status_created_at on payment_claim (status, created_at);
create index idx_content_report_status_created_at on content_report (status, created_at);
create index idx_support_ticket_status_created_at on support_ticket (status, created_at);
create index idx_sms_log_created_at on sms_log (created_at);

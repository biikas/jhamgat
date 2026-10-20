-- Group Expenses schema v1 (MySQL 5.7+/8, InnoDB, utf8mb4).
-- Generated from the JPA entities with the Hibernate MySQL dialect, then given readable constraint/index names.
-- Money is stored as BIGINT paisa. Timestamps are UTC (hibernate.jdbc.time_zone=UTC).

create table activity_item (
        action_required bit not null,
        event_count integer not null,
        unread bit not null,
        actor_id bigint,
        created_at datetime(6),
        group_id bigint,
        id bigint not null auto_increment,
        ref_id bigint,
        resolved_at datetime(6),
        user_id bigint,
        body varchar(255),
        category varchar(255),
        ref_type varchar(255),
        title varchar(255),
        type varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table adjustment (
        base_version_no integer not null,
        created_at datetime(6),
        expense_id bigint,
        id bigint not null auto_increment,
        lock_version bigint not null,
        new_total_minor bigint not null,
        old_total_minor bigint not null,
        proposer_id bigint,
        question_id bigint,
        resolved_at datetime(6),
        reason varchar(500),
        split_mode_proposed varchar(255),
        status enum ('APPLIED','CANCELLED','PENDING','REJECTED'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table adjustment_share (
        position integer not null,
        adjustment_id bigint,
        id bigint not null auto_increment,
        new_amount_minor bigint not null,
        old_amount_minor bigint not null,
        user_id bigint,
        note varchar(500),
        ack enum ('ACCEPTED','NOT_REQUIRED','PENDING','REJECTED'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table app_user (
        mask_lock_screen bit not null,
        notify_expenses bit not null,
        notify_messages bit not null,
        notify_payments bit not null,
        notify_plans bit not null,
        notify_reminders bit not null,
        quiet_end_hour integer not null,
        quiet_start_hour integer not null,
        created_at datetime(6),
        deleted_at datetime(6),
        id bigint not null auto_increment,
        terms_accepted_at datetime(6),
        display_name varchar(255),
        phone varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table auth_session (
        created_at datetime(6),
        id bigint not null auto_increment,
        last_seen_at datetime(6),
        recent_auth_at datetime(6),
        revoked_at datetime(6),
        user_id bigint,
        device_name varchar(255),
        token_hash varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table claim_event (
        actor_id bigint,
        amount_minor bigint,
        claim_id bigint,
        created_at datetime(6),
        id bigint not null auto_increment,
        note varchar(500),
        type varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table content_report (
        created_at datetime(6),
        id bigint not null auto_increment,
        reporter_id bigint,
        target_id bigint,
        details varchar(1000),
        reason varchar(255),
        status varchar(255),
        target_type varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table expense (
        expense_date date,
        version_no integer not null,
        author_id bigint,
        created_at datetime(6),
        group_id bigint,
        id bigint not null auto_increment,
        lock_version bigint not null,
        outing_id bigint,
        payer_id bigint,
        posted_at datetime(6),
        receipt_file_id bigint,
        total_minor bigint not null,
        status_reason varchar(500),
        note varchar(1000),
        category varchar(255),
        client_request_id varchar(255),
        merchant varchar(255),
        split_mode varchar(255),
        title varchar(255),
        review_flag enum ('NEEDS_REVIEW','NONE','RESOLVED'),
        status enum ('ADJUSTED','AWAITING_PAYER_APPROVAL','PAYER_DECLINED','POSTED','VOIDED'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table expense_revision (
        version_no integer not null,
        actor_id bigint,
        created_at datetime(6),
        expense_id bigint,
        id bigint not null auto_increment,
        total_minor bigint not null,
        reason varchar(500),
        shares_csv varchar(2000),
        kind varchar(255),
        split_mode varchar(255),
        title varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table expense_share (
        position integer not null,
        amount_minor bigint not null,
        expense_id bigint,
        id bigint not null auto_increment,
        user_id bigint,
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table friend_group (
        require_approval bit not null,
        archived_at datetime(6),
        created_at datetime(6),
        created_by bigint,
        id bigint not null auto_increment,
        currency varchar(255),
        description varchar(255),
        group_type varchar(255),
        name varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table invite (
        created_at datetime(6),
        created_by bigint,
        expires_at datetime(6),
        group_id bigint,
        id bigint not null auto_increment,
        outing_id bigint,
        revoked_at datetime(6),
        code varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table membership (
        muted bit not null,
        group_id bigint,
        id bigint not null auto_increment,
        invited_by bigint,
        joined_at datetime(6),
        left_at datetime(6),
        requested_at datetime(6),
        user_id bigint,
        role enum ('ADMIN','MEMBER','OWNER'),
        status enum ('ACTIVE','DENIED','LEFT','PENDING','REMOVED'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table message (
        pinned bit not null,
        created_at datetime(6),
        deleted_at datetime(6),
        edited_at datetime(6),
        group_id bigint,
        id bigint not null auto_increment,
        image_file_id bigint,
        outing_id bigint,
        ref_id bigint,
        reply_to_id bigint,
        sender_id bigint,
        body varchar(4000),
        client_id varchar(255),
        kind enum ('EXPENSE','IMAGE','PLAN','SYSTEM','TEXT'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table otp_challenge (
        attempts integer not null,
        consumed bit not null,
        created_at datetime(6),
        expires_at datetime(6),
        id bigint not null auto_increment,
        user_id bigint,
        code_hash varchar(255),
        phone varchar(255),
        purpose varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table outing (
        budget_per_person_minor bigint,
        created_at datetime(6),
        end_at datetime(6),
        group_id bigint,
        id bigint not null auto_increment,
        organiser_id bigint,
        pinned_by bigint,
        repeated_from_id bigint,
        start_at datetime(6),
        updated_at datetime(6),
        status_reason varchar(500),
        pinned_note varchar(1000),
        notes varchar(2000),
        activity_type varchar(255),
        location varchar(255),
        map_link varchar(255),
        title varchar(255),
        status enum ('ACTIVE','ARCHIVED','CANCELLED','PLANNED','SETTLING'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table payment_claim (
        excess_acknowledged bit not null,
        used_previous_destination bit not null,
        amount_minor bigint not null,
        confirmed_at datetime(6),
        corrected_from_id bigint,
        created_at datetime(6),
        created_by bigint,
        destination_profile_id bigint,
        expense_id bigint,
        flagged_at datetime(6),
        group_id bigint,
        id bigint not null auto_increment,
        lock_version bigint not null,
        proof_file_id bigint,
        proposed_amount_minor bigint,
        recipient_id bigint,
        sender_id bigint,
        sent_at datetime(6),
        destination_snapshot varchar(500),
        flag_note varchar(500),
        response_note varchar(500),
        client_request_id varchar(255),
        method varchar(255),
        reference varchar(255),
        kind enum ('PAYMENT','REFUND'),
        origin enum ('RECIPIENT_CORRECTED','RECIPIENT_RECORDED','SENDER_REPORTED'),
        status enum ('AMOUNT_DIFFERS','AWAITING_CONFIRMATION','CONFIRMED','CORRECTED','NOT_RECEIVED','REVERSED','WITHDRAWN'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table reaction (
        id bigint not null auto_increment,
        message_id bigint,
        user_id bigint,
        emoji varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table receiving_profile (
        is_default bit not null,
        created_at datetime(6),
        id bigint not null auto_increment,
        qr_file_id bigint,
        replaced_by_id bigint,
        retired_at datetime(6),
        user_id bigint,
        qr_payload varchar(2000),
        account_identifier varchar(255),
        decode_status varchar(255),
        decoded_name varchar(255),
        provider_label varchar(255),
        recipient_name varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table reminder (
        expense_id bigint,
        from_user_id bigint,
        id bigint not null auto_increment,
        outing_key bigint,
        sent_at datetime(6),
        to_user_id bigint,
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table rsvp (
        id bigint not null auto_increment,
        outing_id bigint,
        updated_at datetime(6),
        user_id bigint,
        response enum ('GOING','INVITED','MAYBE','NOT_GOING'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table split_question (
        version_no integer not null,
        asker_id bigint,
        created_at datetime(6),
        expense_id bigint,
        id bigint not null auto_increment,
        resolved_at datetime(6),
        responded_at datetime(6),
        responder_id bigint,
        suggested_amount_minor bigint,
        reason varchar(500),
        response varchar(500),
        outcome varchar(255),
        status enum ('OPEN','RESOLVED'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table stored_file (
        created_at datetime(6),
        id bigint not null auto_increment,
        owner_id bigint,
        size_bytes bigint not null,
        content_type varchar(255),
        storage_key varchar(255),
        purpose enum ('CHAT_IMAGE','PROOF','QR','RECEIPT'),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table support_ticket (
        consent_to_view_records bit not null,
        claim_id bigint,
        created_at datetime(6),
        expense_id bigint,
        id bigint not null auto_increment,
        user_id bigint,
        body varchar(2000),
        category varchar(255),
        contact_phone varchar(255),
        reference varchar(255),
        status varchar(255),
        subject varchar(255),
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table user_block (
        blocked_id bigint,
        blocker_id bigint,
        created_at datetime(6),
        id bigint not null auto_increment,
        primary key (id)
    ) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

alter table app_user add constraint uk_app_user_phone unique (phone);
alter table auth_session add constraint uk_auth_session_token_hash unique (token_hash);
alter table expense add constraint uk_expense_author_id_client_request_id unique (author_id, client_request_id);
alter table expense_share add constraint uk_expense_share_expense_id_user_id unique (expense_id, user_id);
alter table invite add constraint uk_invite_code unique (code);
alter table membership add constraint uk_membership_group_id_user_id unique (group_id, user_id);
alter table payment_claim add constraint uk_payment_claim_created_by_client_request_id unique (created_by, client_request_id);
alter table reaction add constraint uk_reaction_message_id_user_id_emoji unique (message_id, user_id, emoji);
alter table rsvp add constraint uk_rsvp_outing_id_user_id unique (outing_id, user_id);
alter table user_block add constraint uk_user_block_blocker_id_blocked_id unique (blocker_id, blocked_id);

create index idx_activity_item_user_id_created_at on activity_item (user_id, created_at);
create index idx_expense_group_id on expense (group_id);
create index idx_expense_outing_id on expense (outing_id);
create index idx_message_group_id_id on message (group_id, id);
create index idx_message_outing_id_id on message (outing_id, id);
create index idx_payment_claim_expense_id on payment_claim (expense_id);
create index idx_payment_claim_recipient_id_status on payment_claim (recipient_id, status);
create index idx_payment_claim_sender_id on payment_claim (sender_id);
create index idx_membership_user_id on membership (user_id);
create index idx_outing_group_id_start_at on outing (group_id, start_at);
create index idx_adjustment_expense_id_status on adjustment (expense_id, status);
create index idx_adjustment_share_adjustment_id on adjustment_share (adjustment_id);
create index idx_expense_revision_expense_id on expense_revision (expense_id);
create index idx_split_question_expense_id_status on split_question (expense_id, status);
create index idx_claim_event_claim_id on claim_event (claim_id);
create index idx_receiving_profile_user_id_retired_at on receiving_profile (user_id, retired_at);
create index idx_otp_challenge_phone_purpose_created_at on otp_challenge (phone, purpose, created_at);
create index idx_activity_item_ref_type_ref_id on activity_item (ref_type, ref_id);
create index idx_reminder_outing_key_to_user_id_sent_at on reminder (outing_key, to_user_id, sent_at);
create index idx_invite_group_id on invite (group_id);
create index idx_message_sender_id_client_id on message (sender_id, client_id);
create index idx_expense_group_id_payer_id_total_minor on expense (group_id, payer_id, total_minor);
create index idx_expense_share_user_id on expense_share (user_id);
create index idx_auth_session_user_id on auth_session (user_id);
create index idx_support_ticket_user_id on support_ticket (user_id);
create index idx_expense_receipt_file_id on expense (receipt_file_id);
create index idx_payment_claim_proof_file_id on payment_claim (proof_file_id);
create index idx_message_image_file_id on message (image_file_id);
create index idx_receiving_profile_qr_file_id on receiving_profile (qr_file_id);
create index idx_payment_claim_destination_profile_id on payment_claim (destination_profile_id);

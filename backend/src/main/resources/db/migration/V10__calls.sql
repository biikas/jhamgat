-- One-to-one voice calls (WebRTC). The offer/answer hold each phone's session description, kept only for setup.
create table call_log (
    id bigint not null auto_increment,
    group_id bigint not null,
    caller_id bigint not null,
    callee_id bigint not null,
    status varchar(16) not null,
    offer_sdp text,
    answer_sdp text,
    created_at datetime(6),
    answered_at datetime(6),
    ended_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index ix_call_log_callee on call_log (callee_id, status);
create index ix_call_log_caller on call_log (caller_id, status);

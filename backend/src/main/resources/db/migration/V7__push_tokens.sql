-- Devices that receive push notifications (Firebase Cloud Messaging registration tokens).
create table push_token (
    id bigint not null auto_increment,
    user_id bigint,
    token varchar(512) not null,
    platform varchar(10),
    created_at datetime(6),
    last_seen_at datetime(6),
    primary key (id),
    constraint uk_push_token_token unique (token)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create index idx_push_token_user_id on push_token (user_id);

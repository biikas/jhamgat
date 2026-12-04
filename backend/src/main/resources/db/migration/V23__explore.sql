-- Explore: places people saved (Google allows storing place IDs; details are always fetched fresh) and the questions
-- asked, for daily limits, cost tracking and "recent searches". Only place IDs from Google are kept.
create table explore_saved_place (
    id bigint not null auto_increment,
    user_id bigint not null,
    place_id varchar(300) not null,
    label varchar(200) not null,
    kind varchar(100),
    created_at datetime(6),
    primary key (id),
    constraint uk_explore_saved_user_place unique (user_id, place_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table explore_query (
    id bigint not null auto_increment,
    user_id bigint not null,
    question varchar(1000) not null,
    reply text,
    place_ids text,
    status varchar(20) not null,
    input_tokens bigint,
    output_tokens bigint,
    searches int,
    millis bigint,
    created_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create index idx_explore_query_user_created on explore_query (user_id, created_at);
create index idx_explore_query_created on explore_query (created_at);

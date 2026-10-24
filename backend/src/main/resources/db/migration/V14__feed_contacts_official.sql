-- News feed: the official Jhamgat account (verified), posts for your contacts or chosen people, view counts.
alter table app_user add column verified bit not null default 0;
alter table app_user add column official bit not null default 0;

alter table post add column view_count integer not null default 0;

-- Who can see a CONTACTS or SELECTED post: the people picked from the author's contacts when posting.
create table post_audience (
    id bigint not null auto_increment,
    post_id bigint not null,
    user_id bigint not null,
    primary key (id),
    constraint uk_post_audience_post_id_user_id unique (post_id, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index idx_post_audience_user_id_post_id on post_audience (user_id, post_id);

-- One row per person who saw a post (not the author).
create table post_view (
    id bigint not null auto_increment,
    post_id bigint not null,
    user_id bigint not null,
    created_at datetime(6) not null,
    primary key (id),
    constraint uk_post_view_post_id_user_id unique (post_id, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

-- "Needs you" items someone removed from their Dashboard; they still show in that chat.
create table home_dismissal (
    id bigint not null auto_increment,
    user_id bigint not null,
    item_key varchar(120) not null,
    created_at datetime(6) not null,
    primary key (id),
    constraint uk_home_dismissal_user_id_item_key unique (user_id, item_key)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

-- System lines in chat ("Bikash created Trip") remember who did it, so that person reads "You created Trip".
alter table message add column actor_id bigint;

-- Small settings changed from the admin panel (e.g. the oldest app version still allowed).
create table app_setting (
    setting_key varchar(60) not null,
    setting_value varchar(500),
    updated_at datetime(6),
    primary key (setting_key)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

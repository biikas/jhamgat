-- Stories: photos and short videos (up to 10 s) for your contacts, chosen people or close friends, gone after 24 hours.
-- Early access: only people whose phone is in app_setting feature.stories.phones can post or see stories.
create table story (
    id bigint not null auto_increment,
    author_id bigint not null,
    media_type varchar(10) not null,
    file_id bigint not null,
    -- Videos: text, stickers and drawing as a transparent PNG laid over the video.
    overlay_file_id bigint,
    trim_start_ms integer not null default 0,
    duration_ms integer not null default 5000,
    -- Video look: filter name and adjustments, applied while it plays (photos have them baked in).
    style varchar(300),
    caption varchar(300),
    -- Interactive stickers (a poll), as JSON.
    stickers varchar(2000),
    audience varchar(12) not null,
    allow_replies bit not null default 1,
    view_count integer not null default 0,
    created_at datetime(6) not null,
    expires_at datetime(6) not null,
    deleted_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index idx_story_author_id_expires_at on story (author_id, expires_at);
create index idx_story_expires_at on story (expires_at);

create table story_audience (
    id bigint not null auto_increment,
    story_id bigint not null,
    user_id bigint not null,
    primary key (id),
    constraint uk_story_audience_story_id_user_id unique (story_id, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index idx_story_audience_user_id on story_audience (user_id);

-- Who saw a story and when; their reaction and poll answer, if any.
create table story_view (
    id bigint not null auto_increment,
    story_id bigint not null,
    user_id bigint not null,
    created_at datetime(6) not null,
    reaction varchar(16),
    reacted_at datetime(6),
    poll_choice integer,
    voted_at datetime(6),
    primary key (id),
    constraint uk_story_view_story_id_user_id unique (story_id, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table story_close_friend (
    id bigint not null auto_increment,
    owner_id bigint not null,
    friend_id bigint not null,
    created_at datetime(6) not null,
    primary key (id),
    constraint uk_story_close_friend_owner_id_friend_id unique (owner_id, friend_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

-- Stories from these people are hidden from my tray (they aren't told).
create table story_mute (
    id bigint not null auto_increment,
    user_id bigint not null,
    muted_id bigint not null,
    created_at datetime(6) not null,
    primary key (id),
    constraint uk_story_mute_user_id_muted_id unique (user_id, muted_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

-- A chat message sent from a story (a reply or a reaction) shows that story.
alter table message add column story_id bigint;

alter table stored_file modify column purpose enum ('AVATAR','CHAT_IMAGE','POST_IMAGE','POST_VIDEO','PROOF','QR','RECEIPT','STORY_IMAGE','STORY_VIDEO');

insert into app_setting (setting_key, setting_value, updated_at) values ('feature.stories.phones', '9814301921', utc_timestamp(6));

-- Which app version each person is on (admin Users). The app reports it when it checks for updates;
-- apps older than 0.1.18 don't report, so they show as "0.1.17 or older".
alter table app_user add column app_version varchar(30);
alter table app_user add column app_build integer;
alter table app_user add column app_seen_at datetime(6);

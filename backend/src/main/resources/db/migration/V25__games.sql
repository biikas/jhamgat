-- Games: Chess, Ludo and Callbreak played inside a chat, points earned by playing, and cosmetic rewards.
-- Additive only. Points are never bought or cashed out; spending them never lowers a leaderboard rank.
create table game (
    id bigint not null auto_increment,
    group_id bigint not null,
    kind varchar(16) not null,
    status varchar(16) not null,
    created_by bigint not null,
    config text,
    seats text,
    state mediumtext,
    version bigint not null default 0,
    winners varchar(100),
    message_id bigint,
    created_at datetime(6),
    updated_at datetime(6),
    finished_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index idx_game_group on game (group_id, id);

create table points_entry (
    id bigint not null auto_increment,
    user_id bigint not null,
    points int not null,
    reason varchar(40) not null,
    ref varchar(80),
    created_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index idx_points_user on points_entry (user_id, created_at);
create index idx_points_created on points_entry (created_at);

alter table message add column game_id bigint null;
alter table app_user add column avatar_frame varchar(32) null;
alter table app_user add column name_style varchar(32) null;
alter table app_user add column trek_level int not null default 1;
alter table app_user add column streak_days int not null default 0;
alter table app_user add column streak_date date null;
alter table app_user add column owned_items varchar(1000) null;

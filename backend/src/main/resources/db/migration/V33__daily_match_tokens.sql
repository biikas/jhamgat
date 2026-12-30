-- Christmas 2026 release: rating, daily challenge, quick match, word-game tokens.

-- "Rate Jhamgat": when this account tapped Rate (Google doesn't tell apps who has rated).
alter table app_user add column rated_at datetime(6) null;

-- Quick match with strangers: a game that belongs to no chat. Only its seated players can see it.
alter table game modify group_id bigint null;
alter table game add column public_match bit not null default 0;

-- "Aaja ko Jhamgat": one result per person per day per daily game.
create table daily_result (
    id bigint not null auto_increment,
    play_day date not null,
    game varchar(16) not null,
    user_id bigint not null,
    hints int not null,
    seconds int not null,
    created_at datetime(6) not null,
    primary key (id),
    unique key uk_daily_result (play_day, game, user_id),
    index idx_daily_result_rank (play_day, game, hints, seconds),
    index idx_daily_result_user (user_id, game, play_day)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

-- Daily play tokens (the new word game: 5 a day).
create table game_token_use (
    id bigint not null auto_increment,
    play_day date not null,
    game varchar(16) not null,
    user_id bigint not null,
    used int not null,
    primary key (id),
    unique key uk_game_token_use (play_day, game, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

-- Trips: a plan's day-by-day schedule and its shared packing list.
create table outing_item (
    id bigint not null auto_increment,
    outing_id bigint not null,
    kind varchar(8) not null,          -- PLAN (a stop on a day) or PACK (something to bring)
    day_no int null,                   -- 1 = the trip's first day (PLAN only)
    time_text varchar(16) null,        -- "7:00", "Morning"… as typed
    title varchar(200) not null,
    done bit not null default 0,
    done_by bigint null,
    assignee_id bigint null,           -- PACK: who's bringing it
    created_by bigint not null,
    created_at datetime(6) not null,
    primary key (id),
    index idx_outing_item (outing_id, kind, day_no)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

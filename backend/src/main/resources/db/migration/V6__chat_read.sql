-- Read receipts: how far each member has read each group chat.
create table chat_read (
    id bigint not null auto_increment,
    group_id bigint not null,
    user_id bigint not null,
    last_read_id bigint not null,
    updated_at datetime(6) not null,
    primary key (id),
    constraint uk_chat_read_group_id_user_id unique (group_id, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

-- Existing history counts as read, so nobody gets a flood of "unread" messages after this release.
insert into chat_read (group_id, user_id, last_read_id, updated_at)
select m.group_id, m.user_id, coalesce((select max(x.id) from message x where x.group_id = m.group_id), 0), utc_timestamp(6)
from membership m
where m.status = 'ACTIVE';

-- "Delete chat" in a one-to-one chat: everything up to this message is gone for this person only.
alter table chat_read add column cleared_up_to bigint not null default 0;

-- "Delete for me": a message hidden for one person; the other person still has it.
create table message_hidden (
    id bigint not null auto_increment,
    message_id bigint not null,
    user_id bigint not null,
    created_at datetime(6) not null,
    primary key (id),
    constraint uk_message_hidden_message_id_user_id unique (message_id, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;
create index idx_message_hidden_user_id on message_hidden (user_id);

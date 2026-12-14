-- Jhamgat assistant: a private conversation per person, facts they asked it to remember, and reminders it sends
-- into their Jhamgat chat at the time they chose.
create table assistant_turn (
    id bigint not null auto_increment primary key,
    user_id bigint not null,
    role varchar(16) not null,
    body varchar(4000) not null,
    created_at datetime(6) not null,
    index idx_assistant_turn_user (user_id, id)
);

create table assistant_memory (
    id bigint not null auto_increment primary key,
    user_id bigint not null,
    fact varchar(300) not null,
    created_at datetime(6) not null,
    index idx_assistant_memory_user (user_id, id)
);

create table assistant_reminder (
    id bigint not null auto_increment primary key,
    user_id bigint not null,
    text varchar(300) not null,
    due_at datetime(6) not null,
    status varchar(16) not null default 'PENDING',
    created_at datetime(6) not null,
    sent_at datetime(6),
    index idx_assistant_reminder_due (status, due_at),
    index idx_assistant_reminder_user (user_id, status, due_at)
);

-- One-to-one chats are groups of two with kind DIRECT; direct_key ("minUserId:maxUserId") keeps one chat per pair.
alter table friend_group add column kind varchar(16) not null default 'GROUP';
alter table friend_group add column direct_key varchar(64);
create unique index uk_friend_group_direct_key on friend_group (direct_key);

-- Polls in chats: a poll is a chat message (kind TEXT, so older apps show its text) pointing at a poll.
alter table message add column poll_id bigint null;
create table chat_poll (
  id bigint not null auto_increment primary key,
  group_id bigint not null,
  message_id bigint null,
  created_by bigint not null,
  question varchar(300) not null,
  multiple bit not null,
  anonymous bit not null,
  allow_add bit not null,
  closes_at datetime(6) null,
  closed_at datetime(6) null,
  created_at datetime(6) not null,
  index idx_chat_poll_group (group_id)
);
create table chat_poll_option (
  id bigint not null auto_increment primary key,
  poll_id bigint not null,
  position int not null,
  text varchar(100) not null,
  added_by bigint null,
  index idx_chat_poll_option_poll (poll_id)
);
create table chat_poll_vote (
  id bigint not null auto_increment primary key,
  poll_id bigint not null,
  option_id bigint not null,
  user_id bigint not null,
  created_at datetime(6) not null,
  unique key uk_chat_poll_vote (option_id, user_id),
  index idx_chat_poll_vote_poll (poll_id)
);
-- Link previews, fetched by the server (so people's phones never contact the linked site) and kept for a while.
create table link_preview (
  url_hash varchar(64) not null primary key,
  url varchar(2048) not null,
  final_url varchar(2048) null,
  title varchar(300) null,
  description varchar(600) null,
  site_name varchar(120) null,
  image_file varchar(80) null,
  image_type varchar(40) null,
  ok bit not null,
  fetched_at datetime(6) not null
);

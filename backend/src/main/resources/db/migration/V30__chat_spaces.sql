-- Spaces (Jhamgat Desktop): a community with text channels and voice rooms, like a Discord server.
-- Each channel is backed by a friend_group of kind CHANNEL (text) or VOICE, so messages, reactions, media, reads and
-- members reuse the chat. Those groups never appear in the phone's chat list (filtered by kind).
create table chat_space (
  id bigint not null auto_increment primary key,
  name varchar(60) not null,
  emoji varchar(16) null,
  color varchar(9) null,
  description varchar(200) null,
  owner_id bigint not null,
  invite_code varchar(16) not null,
  created_at datetime(6) not null,
  unique key uk_chat_space_invite (invite_code)
);
create table chat_space_member (
  id bigint not null auto_increment primary key,
  space_id bigint not null,
  user_id bigint not null,
  role varchar(10) not null,
  joined_at datetime(6) not null,
  unique key uk_chat_space_member (space_id, user_id),
  index idx_chat_space_member_user (user_id)
);
create table chat_space_channel (
  id bigint not null auto_increment primary key,
  space_id bigint not null,
  group_id bigint not null,
  name varchar(40) not null,
  kind varchar(8) not null,
  topic varchar(200) null,
  position int not null,
  created_at datetime(6) not null,
  index idx_chat_space_channel_space (space_id),
  unique key uk_chat_space_channel_group (group_id)
);

-- Archive a chat just for me (like WhatsApp); friend_group.archived_at is the owner's group-wide archive.
alter table membership add column archived_by_me_at datetime(6) null;

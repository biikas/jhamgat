-- Nepali stickers (the key; body keeps a readable fallback), @mentions, and a shared chat theme per group.
alter table message add column sticker varchar(32);
alter table message add column mention_ids varchar(1000);
alter table friend_group add column theme varchar(32);

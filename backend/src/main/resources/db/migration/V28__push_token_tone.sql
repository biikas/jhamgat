-- The notification sound each device chose in the app (null = Jhamgat's classic sound). Android fixes a channel's
-- sound when it is created, so the server sends to the channel ids for this sound ("chat2_bowl" and so on).
alter table push_token add column tone varchar(20) null;

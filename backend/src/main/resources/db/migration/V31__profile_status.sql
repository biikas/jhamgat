-- A short status on your profile ("At the gym 🏋️"), optionally clearing itself after a while.
alter table app_user add column status_text varchar(140) null;
alter table app_user add column status_emoji varchar(16) null;
alter table app_user add column status_until datetime(6) null;

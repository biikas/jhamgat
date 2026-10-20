-- Profile photos: an optional image per user, stored like other uploads with purpose AVATAR.
alter table app_user add column avatar_file_id bigint;

alter table stored_file modify column purpose enum ('AVATAR','CHAT_IMAGE','PROOF','QR','RECEIPT');

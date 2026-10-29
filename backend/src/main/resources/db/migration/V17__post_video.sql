-- Videos from the official Jhamgat account in the news feed; the post's photo, if any, is shown before it plays.
alter table post add column video_file_id bigint;
alter table stored_file modify column purpose enum ('AVATAR','CHAT_IMAGE','POST_IMAGE','POST_VIDEO','PROOF','QR','RECEIPT');

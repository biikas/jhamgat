-- Chat: video and voice messages (the file is in image_file_id; media_seconds is the clip length).
alter table message modify column kind enum ('EXPENSE','IMAGE','PLAN','SYSTEM','TEXT','VIDEO','VOICE');
alter table message add column media_seconds int null;
alter table stored_file modify column purpose enum ('AVATAR','CHAT_IMAGE','CHAT_VIDEO','CHAT_VOICE','POST_IMAGE','POST_VIDEO','PROOF','QR','RECEIPT','STORY_IMAGE','STORY_VIDEO');

-- "Own a business": advertising requests, followed up in the admin portal.
create table business_inquiry (
    id bigint not null auto_increment primary key,
    user_id bigint,
    business_name varchar(120),
    category varchar(24),
    contact_name varchar(120),
    contact_phone varchar(20),
    email varchar(160),
    location varchar(160),
    interests varchar(200),
    budget varchar(16),
    message varchar(1500),
    status varchar(16) not null default 'NEW',
    internal_note varchar(1500),
    created_at datetime(6),
    updated_at datetime(6),
    index idx_business_inquiry_status (status, id),
    index idx_business_inquiry_user (user_id, created_at)
);

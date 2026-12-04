-- Facebook-style comments: one level of replies (a reply to a reply stays under the same top comment and
-- mentions that person), a photo, GIF or Nepali sticker in a comment, and one reaction per person per comment.
alter table post_comment
    add column parent_id bigint null,
    add column reply_to_user_id bigint null,
    add column image_file_id bigint null,
    add column gif varchar(512) null,
    add column sticker varchar(32) null,
    modify column body varchar(1000) null;
create index idx_post_comment_parent_id on post_comment (parent_id);
create index idx_post_comment_image_file_id on post_comment (image_file_id);

create table comment_reaction (
    id bigint not null auto_increment,
    comment_id bigint not null,
    user_id bigint not null,
    emoji varchar(16) not null,
    created_at datetime(6) not null,
    primary key (id),
    constraint uk_comment_reaction_comment_id_user_id unique (comment_id, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

alter table stored_file modify column purpose enum ('AVATAR','CHAT_IMAGE','COMMENT_IMAGE','POST_IMAGE','POST_VIDEO','PROOF','QR','RECEIPT','STORY_IMAGE','STORY_VIDEO');

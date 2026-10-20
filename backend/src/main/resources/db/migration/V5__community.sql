-- Community: posts (public, or visible to one group), supports and comments. No friends or follows.
create table post (
    id bigint not null auto_increment,
    author_id bigint not null,
    visibility varchar(10) not null,
    group_id bigint,
    topic varchar(20) not null,
    body varchar(2000),
    place varchar(200),
    image_file_id bigint,
    support_count integer not null,
    comment_count integer not null,
    created_at datetime(6) not null,
    deleted_at datetime(6),
    hidden_at datetime(6),
    hidden_reason varchar(500),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table post_support (
    id bigint not null auto_increment,
    post_id bigint not null,
    user_id bigint not null,
    created_at datetime(6) not null,
    primary key (id),
    constraint uk_post_support_post_id_user_id unique (post_id, user_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create table post_comment (
    id bigint not null auto_increment,
    post_id bigint not null,
    author_id bigint not null,
    body varchar(1000) not null,
    created_at datetime(6) not null,
    deleted_at datetime(6),
    hidden_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create index idx_post_visibility_id on post (visibility, id);
create index idx_post_group_id_id on post (group_id, id);
create index idx_post_author_id_created_at on post (author_id, created_at);
create index idx_post_image_file_id on post (image_file_id);
create index idx_post_support_user_id on post_support (user_id);
create index idx_post_comment_post_id_id on post_comment (post_id, id);
create index idx_post_comment_author_id_created_at on post_comment (author_id, created_at);

alter table stored_file modify column purpose enum ('AVATAR','CHAT_IMAGE','POST_IMAGE','PROOF','QR','RECEIPT');

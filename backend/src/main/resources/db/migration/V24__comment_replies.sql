-- Replies to comments on news-feed posts: one level deep, a reply points at the top-level comment it answers.
alter table post_comment add column parent_id bigint null;
create index idx_post_comment_parent on post_comment (parent_id);

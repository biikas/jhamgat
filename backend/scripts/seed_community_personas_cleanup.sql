-- Removes the sample community people created by seed_community_personas.sql, with their posts, supports and
-- comments (including supports/comments they left on other posts). Real users are never matched: sample
-- people have no phone number and the marker terms_accepted_at value.
start transaction;
create temporary table seed_users as
    select id from app_user where phone is null and deleted_at is null and terms_accepted_at = '2026-10-01 00:00:00.123456';
create temporary table seed_posts as select id from post where author_id in (select id from seed_users);
delete from post_support where post_id in (select id from seed_posts) or user_id in (select id from seed_users);
delete from post_comment where post_id in (select id from seed_posts) or author_id in (select id from seed_users);
delete from post where id in (select id from seed_posts);
update post p set p.support_count = (select count(*) from post_support s where s.post_id = p.id),
                  p.comment_count = (select count(*) from post_comment c where c.post_id = p.id and c.deleted_at is null and c.hidden_at is null);
delete from app_user where id in (select id from seed_users);
commit;

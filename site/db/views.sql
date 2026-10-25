-- Run once as MySQL root (sudo mysql group_expenses < db/views.sql). The site's user can read nothing else:
-- GRANT SELECT ON group_expenses.site_block, site_news, site_news_image TO 'jhamgat_site'@'127.0.0.1'.
CREATE OR REPLACE SQL SECURITY DEFINER VIEW site_news AS
  SELECT p.id, p.body, p.image_file_id, p.created_at, p.support_count, p.comment_count
    FROM post p JOIN app_user u ON u.id = p.author_id
   WHERE u.official = 1 AND p.visibility = 'PUBLIC' AND p.deleted_at IS NULL AND p.hidden_at IS NULL;
CREATE OR REPLACE SQL SECURITY DEFINER VIEW site_news_image AS
  SELECT n.id AS post_id, f.storage_key, f.content_type
    FROM site_news n JOIN stored_file f ON f.id = n.image_file_id;

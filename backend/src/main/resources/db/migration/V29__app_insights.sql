-- Admin insights. Screen visits the app reports (the screen's route pattern such as /groups/:id, never content),
-- and phones Google said no longer have the app (push token unregistered), kept so the admin can see who left.
create table app_screen_visit (
  id bigint not null auto_increment primary key,
  user_id bigint not null,
  visit_key varchar(40) not null,
  screen varchar(80) not null,
  started_at datetime(6) not null,
  millis bigint not null,
  closed_app bit not null,
  app_build int null,
  index idx_screen_visit_started (started_at),
  index idx_screen_visit_user (user_id, started_at)
);
create table app_uninstall (
  id bigint not null auto_increment primary key,
  user_id bigint not null,
  platform varchar(10) null,
  detected_at datetime(6) not null,
  token_created_at datetime(6) null,
  token_last_seen_at datetime(6) null,
  back_at datetime(6) null,
  index idx_uninstall_user (user_id),
  index idx_uninstall_detected (detected_at)
);

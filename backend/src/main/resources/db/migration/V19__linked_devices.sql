-- Linked devices (Jhamgat Web): a browser signs in by scanning a QR code with the phone app.
-- APP = the phone itself; WEB = a linked browser, which always signs out 7 days after linking.
alter table auth_session
    add column kind varchar(16) not null default 'APP',
    add column expires_at datetime(6) null,
    add column linked_by_session_id bigint null,
    add column client_ip varchar(64) null,
    add column user_agent varchar(255) null;
create index idx_auth_session_linked_by on auth_session (linked_by_session_id);

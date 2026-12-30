-- Jhamgat Premium. Paid by arrangement over WhatsApp; an admin grants it from the admin panel.

-- Fast checks: until when this person is Premium (null = never), and the animated avatar effect they picked.
alter table app_user add column premium_until datetime(6) null;
alter table app_user add column avatar_aura varchar(16) null;

-- Every grant, extension or revoke, for the record.
create table premium_subscription (
    id bigint not null auto_increment,
    user_id bigint not null,
    plan varchar(8) not null,
    days int not null,
    price int null,
    starts_at datetime(6) not null,
    ends_at datetime(6) not null,
    status varchar(12) not null,
    granted_by bigint null,
    note varchar(300) null,
    created_at datetime(6) not null,
    primary key (id),
    key ix_premium_sub_user (user_id)
);

-- "I want to buy": a person chose a plan and was sent to WhatsApp to pay. The admin approves or rejects it.
create table premium_request (
    id bigint not null auto_increment,
    user_id bigint not null,
    plan varchar(8) not null,
    price int not null,
    status varchar(12) not null,
    created_at datetime(6) not null,
    decided_at datetime(6) null,
    decided_by bigint null,
    note varchar(300) null,
    primary key (id),
    key ix_premium_req_status (status, created_at)
);

-- Per-person daily counters: chat effects, friend nudges, and messages to the Premium guide.
create table premium_daily (
    user_id bigint not null,
    usage_day date not null,
    effects int not null default 0,
    nudges int not null default 0,
    sales int not null default 0,
    primary key (user_id, usage_day)
);

-- Chat effects (thunder, rain, lava...) and nudges: kind TEXT with a readable body, so older apps show plain text.
alter table message add column effect varchar(16) null;
alter table message add column nudge varchar(24) null;

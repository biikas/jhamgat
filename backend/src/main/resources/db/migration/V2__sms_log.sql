-- Outbox of every text message (sign-in codes etc.). Until an SMS provider (Sparrow) is connected,
-- messages are only recorded here with status LOGGED.
create table sms_log (
    id bigint not null auto_increment,
    phone varchar(20) not null,
    message varchar(500) not null,
    purpose varchar(20) not null,
    provider varchar(30) not null,
    status varchar(20) not null,
    provider_reference varchar(100),
    error varchar(500),
    created_at datetime(6) not null,
    sent_at datetime(6),
    primary key (id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

create index idx_sms_log_phone_created on sms_log (phone, created_at);

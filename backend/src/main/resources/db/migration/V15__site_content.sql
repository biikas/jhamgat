-- jhamgat.com content, edited in the admin panel (Website) and read by the separate website project.
create table site_block (
    block_key varchar(40) not null,
    content mediumtext not null,
    updated_at datetime(6),
    updated_by varchar(50),
    primary key (block_key)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

-- My Money: monthly spending budgets per category (or TOTAL). A plan only; it never moves or reserves money.
create table personal_budget (
    id bigint not null auto_increment,
    owner_id bigint,
    category_id varchar(24) not null,
    amount_minor bigint not null,
    updated_at datetime(6),
    primary key (id),
    constraint uk_personal_budget unique (owner_id, category_id)
) engine=InnoDB default charset=utf8mb4 collate=utf8mb4_unicode_ci;

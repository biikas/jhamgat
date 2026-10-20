-- Calls tab: each person can clear calls from their own call log.
alter table call_log add column caller_hidden bit not null default 0;
alter table call_log add column callee_hidden bit not null default 0;

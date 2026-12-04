-- Who can see my phone number (like WhatsApp): CHATS = people I share an active group or direct chat with,
-- NOBODY = hidden. Lets members save each other to their phone contacts.
alter table app_user add column phone_visibility varchar(10) not null default 'CHATS';

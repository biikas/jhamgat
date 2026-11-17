-- GIFs in chat: "noto/<codepoint>" (Jhamgat's own animated emoji library) or a media.tenor.com URL.
-- The message stays kind TEXT with body "GIF", so older apps show a plain "GIF" line.
alter table message add column gif varchar(512) null;
-- Mute for 8 hours / 1 week / always: muted with muted_until null = always.
alter table membership add column muted_until datetime(6) null;

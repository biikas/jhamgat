-- Starter community content: 8 sample people (NO phone number, so nobody can sign in as them and they can
-- never clash with a real person's number) with public posts, supports and comments between themselves.
-- Run once:   mysql group_expenses < seed_community_personas.sql
-- Remove all: see seed_community_personas_cleanup.sql
-- Marker: every sample person is created with terms_accepted_at = '2026-10-01 00:00:00.123456'.

start transaction;

set @marker = '2026-10-01 00:00:00.123456';
set @now = utc_timestamp(6);

insert into app_user (display_name, phone, created_at, terms_accepted_at, mask_lock_screen, notify_expenses, notify_messages,
                      notify_payments, notify_plans, notify_reminders, quiet_start_hour, quiet_end_hour)
values ('Sujata Karki', null, @now - interval 12 day, @marker, 1, 1, 1, 1, 1, 1, 21, 8);
set @sujata = last_insert_id();
insert into app_user (display_name, phone, created_at, terms_accepted_at, mask_lock_screen, notify_expenses, notify_messages, notify_payments, notify_plans, notify_reminders, quiet_start_hour, quiet_end_hour)
values ('Aayush Thapa', null, @now - interval 12 day, @marker, 1, 1, 1, 1, 1, 1, 21, 8);
set @aayush = last_insert_id();
insert into app_user (display_name, phone, created_at, terms_accepted_at, mask_lock_screen, notify_expenses, notify_messages, notify_payments, notify_plans, notify_reminders, quiet_start_hour, quiet_end_hour)
values ('Pratiksha Gurung', null, @now - interval 11 day, @marker, 1, 1, 1, 1, 1, 1, 21, 8);
set @pratiksha = last_insert_id();
insert into app_user (display_name, phone, created_at, terms_accepted_at, mask_lock_screen, notify_expenses, notify_messages, notify_payments, notify_plans, notify_reminders, quiet_start_hour, quiet_end_hour)
values ('Rohan Maharjan', null, @now - interval 11 day, @marker, 1, 1, 1, 1, 1, 1, 21, 8);
set @rohan = last_insert_id();
insert into app_user (display_name, phone, created_at, terms_accepted_at, mask_lock_screen, notify_expenses, notify_messages, notify_payments, notify_plans, notify_reminders, quiet_start_hour, quiet_end_hour)
values ('Nisha Tamang', null, @now - interval 10 day, @marker, 1, 1, 1, 1, 1, 1, 21, 8);
set @nisha = last_insert_id();
insert into app_user (display_name, phone, created_at, terms_accepted_at, mask_lock_screen, notify_expenses, notify_messages, notify_payments, notify_plans, notify_reminders, quiet_start_hour, quiet_end_hour)
values ('Kiran Adhikari', null, @now - interval 10 day, @marker, 1, 1, 1, 1, 1, 1, 21, 8);
set @kiran = last_insert_id();
insert into app_user (display_name, phone, created_at, terms_accepted_at, mask_lock_screen, notify_expenses, notify_messages, notify_payments, notify_plans, notify_reminders, quiet_start_hour, quiet_end_hour)
values ('Sneha Shrestha', null, @now - interval 9 day, @marker, 1, 1, 1, 1, 1, 1, 21, 8);
set @sneha = last_insert_id();
insert into app_user (display_name, phone, created_at, terms_accepted_at, mask_lock_screen, notify_expenses, notify_messages, notify_payments, notify_plans, notify_reminders, quiet_start_hour, quiet_end_hour)
values ('Bibek Rai', null, @now - interval 9 day, @marker, 1, 1, 1, 1, 1, 1, 21, 8);
set @bibek = last_insert_id();

-- Posts (all public), spread over the last 9 days. Counts are recalculated at the end.
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@aayush, 'PUBLIC', 'TRIP', 'Jomsom and Muktinath in 5 days: jeep from Pokhara about NPR 3,500 each way per person, teahouses NPR 800 to 1,500 a night. We added one shared bill per day in Jhamgat instead of tracking every cup of tea. Much easier.', 'Jomsom, Mustang', 0, 0, @now - interval 214 hour);
set @p_mustang = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@sujata, 'PUBLIC', 'FOOD', 'Rooftop cafe near Boudha stupa: butter tea and momo for 6 of us came to NPR 2,700. Go around 4 pm for the sunset over the stupa.', 'Boudha, Kathmandu', 0, 0, @now - interval 190 hour);
set @p_boudha = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@pratiksha, 'PUBLIC', 'MONEY_TIP', 'If someone only joined for dessert, use "Different amounts" instead of splitting equally. Nobody feels cheated and it takes ten seconds.', null, 0, 0, @now - interval 170 hour);
set @p_dessert = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@rohan, 'PUBLIC', 'PLAN_IDEA', 'Chandragiri cable car day: return tickets are about NPR 1,000 for locals and weekdays are quiet. Has anyone gone with a group of 10? Is there a group rate?', 'Chandragiri', 0, 0, @now - interval 150 hour);
set @p_chandragiri = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@kiran, 'PUBLIC', 'FOOD', 'Newari khaja set in Patan Durbar Square, about NPR 450 per person: samay baji, choila and aloo tama. Big enough to share after a walk around the square.', 'Patan Durbar Square', 0, 0, @now - interval 130 hour);
set @p_patan = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@nisha, 'PUBLIC', 'QUESTION', 'How do you handle the friend who always "forgets" to pay back? We are thinking of adding every bill the same night so it is on record and the app does the reminding.', null, 0, 0, @now - interval 118 hour);
set @p_forget = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@sneha, 'PUBLIC', 'TRIP', 'Bandipur weekend: bus from Kathmandu about NPR 700, homestay about NPR 2,000 a room with dinner. Quiet, walkable, and no cars in the old bazaar.', 'Bandipur', 0, 0, @now - interval 100 hour);
set @p_bandipur = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@bibek, 'PUBLIC', 'PLAN_IDEA', 'Weekly futsal in Kupondole: the court is NPR 2,500 an hour, so NPR 250 each for 10 of us. One person books and adds the bill, everyone pays back by QR before the next game.', 'Kupondole, Lalitpur', 0, 0, @now - interval 80 hour);
set @p_futsal = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@sujata, 'PUBLIC', 'MONEY_TIP', 'Add the receipt photo when the total is big. It saves the "was it really that much?" conversation later.', null, 0, 0, @now - interval 64 hour);
set @p_receipt = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@aayush, 'PUBLIC', 'QUESTION', 'Best way to split a hotel room when three people stay two nights and one of them only stays one night?', null, 0, 0, @now - interval 50 hour);
set @p_hotel = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@pratiksha, 'PUBLIC', 'FOOD', 'A Thakali kitchen in Thamel does unlimited dal bhat refills for NPR 550. Good for big groups, and they are fine with one person paying for the table.', 'Thamel, Kathmandu', 0, 0, @now - interval 36 hour);
set @p_thamel = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@rohan, 'PUBLIC', 'PLAN_IDEA', 'Godawari picnic: entry is cheap, everyone brought one dish from home and we only split the taxi. Total NPR 300 each for a full day out.', 'Godawari, Lalitpur', 0, 0, @now - interval 22 hour);
set @p_godawari = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@kiran, 'PUBLIC', 'PLAN_IDEA', 'Tihar card night idea: everyone brings snacks and one person hosts. Put the snack bill in Jhamgat so the host is not out of pocket.', null, 0, 0, @now - interval 9 hour);
set @p_tihar = last_insert_id();
insert into post (author_id, visibility, topic, body, place, support_count, comment_count, created_at) values
(@sneha, 'PUBLIC', 'QUESTION', 'Paragliding in Pokhara: is NPR 8,000 to 10,000 per person still the usual rate? Planning it for 4 friends in November.', 'Sarangkot, Pokhara', 0, 0, @now - interval 3 hour);
set @p_paragliding = last_insert_id();

-- Supports (only between sample people).
insert into post_support (post_id, user_id, created_at) values
(@p_mustang, @sujata, @now - interval 200 hour), (@p_mustang, @rohan, @now - interval 190 hour), (@p_mustang, @sneha, @now - interval 98 hour), (@p_mustang, @bibek, @now - interval 70 hour),
(@p_boudha, @aayush, @now - interval 180 hour), (@p_boudha, @kiran, @now - interval 120 hour), (@p_boudha, @nisha, @now - interval 110 hour),
(@p_dessert, @sujata, @now - interval 160 hour), (@p_dessert, @nisha, @now - interval 115 hour), (@p_dessert, @aayush, @now - interval 90 hour), (@p_dessert, @bibek, @now - interval 70 hour), (@p_dessert, @sneha, @now - interval 60 hour),
(@p_chandragiri, @bibek, @now - interval 140 hour), (@p_chandragiri, @pratiksha, @now - interval 120 hour),
(@p_patan, @sujata, @now - interval 125 hour), (@p_patan, @rohan, @now - interval 100 hour), (@p_patan, @sneha, @now - interval 95 hour),
(@p_forget, @pratiksha, @now - interval 110 hour), (@p_forget, @kiran, @now - interval 100 hour), (@p_forget, @aayush, @now - interval 90 hour), (@p_forget, @bibek, @now - interval 80 hour), (@p_forget, @sujata, @now - interval 70 hour), (@p_forget, @rohan, @now - interval 60 hour),
(@p_bandipur, @nisha, @now - interval 95 hour), (@p_bandipur, @aayush, @now - interval 70 hour),
(@p_futsal, @rohan, @now - interval 75 hour), (@p_futsal, @kiran, @now - interval 60 hour), (@p_futsal, @aayush, @now - interval 50 hour),
(@p_receipt, @pratiksha, @now - interval 60 hour), (@p_receipt, @nisha, @now - interval 40 hour),
(@p_hotel, @sneha, @now - interval 45 hour),
(@p_thamel, @bibek, @now - interval 30 hour), (@p_thamel, @kiran, @now - interval 20 hour), (@p_thamel, @sujata, @now - interval 12 hour),
(@p_godawari, @nisha, @now - interval 18 hour),
(@p_tihar, @sneha, @now - interval 6 hour), (@p_tihar, @pratiksha, @now - interval 4 hour),
(@p_paragliding, @aayush, @now - interval 2 hour);

-- Comments (only between sample people).
insert into post_comment (post_id, author_id, body, created_at) values
(@p_mustang, @sneha, 'Did you need a permit for Muktinath? Planning the same route.', @now - interval 205 hour),
(@p_mustang, @aayush, 'Yes, ACAP and TIMS. Get them in Pokhara, it takes an hour.', @now - interval 200 hour),
(@p_chandragiri, @bibek, 'We went with 12 people, they gave a small discount for booking together at the counter.', @now - interval 135 hour),
(@p_forget, @pratiksha, 'Same night, every time. Once the bill is in, the reminder is not personal anymore.', @now - interval 112 hour),
(@p_forget, @kiran, 'And use the QR. Nobody can say they did not have change.', @now - interval 104 hour),
(@p_hotel, @nisha, 'Count person-nights: 3 x 2 + 1 = 7. Divide the room total by 7, then each person pays per night they stayed. Use "Different amounts".', @now - interval 47 hour),
(@p_hotel, @aayush, 'Perfect, that is exactly what we needed. Thanks!', @now - interval 44 hour),
(@p_paragliding, @aayush, 'We paid NPR 9,000 last March including the video. Book a day ahead in season.', @now - interval 2 hour),
(@p_thamel, @rohan, 'Can confirm, the refills never stop.', @now - interval 25 hour);

-- Keep the counters exact.
update post p set p.support_count = (select count(*) from post_support s where s.post_id = p.id),
                  p.comment_count = (select count(*) from post_comment c where c.post_id = p.id and c.deleted_at is null and c.hidden_at is null)
where p.author_id in (@sujata, @aayush, @pratiksha, @rohan, @nisha, @kiran, @sneha, @bibek);

commit;

select u.id, u.display_name, count(p.id) posts from app_user u left join post p on p.author_id = u.id
where u.terms_accepted_at = @marker group by u.id, u.display_name order by u.id;

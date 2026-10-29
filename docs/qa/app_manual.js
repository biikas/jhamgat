const path = require('path');
const { P, H1, H2, bullets, steps, note, table, cover, toc, build } = require('./lib');

const children = [
  ...cover({ title: 'App User Manual', subtitle: 'Every screen of the Jhamgat Android app, step by step', audience: 'Users and QA', version: '0.1.14 (build 16)' }),
  ...toc(),

  H1('1. Welcome'),
  P('Jhamgat helps friends and family in Nepal chat, plan outings, split bills and settle up, and keep track of their own money. Jhamgat **never moves money**: you pay in your own bank or wallet app, then tell Jhamgat, and your friend confirms.'),
  H2('1.1 The five tabs'),
  table(['Tab', 'What it is for'], [
    ['Home', 'The news feed: posts from your contacts and from the official Jhamgat account.'],
    ['Chats', 'Group chats and one-to-one chats. Bills, plans and calls start here.'],
    ['Dashboard', 'Your money at a glance: My Money, what you get back, what you need to pay, Needs you, plans.'],
    ['Activity', 'All your notifications. A red number shows things waiting for you.'],
    ['Profile', 'Your photo, payment details, settings, privacy, help and sign out.'],
  ], [0.2, 0.8]),

  H1('2. Install and sign in'),
  ...steps([
    'Install **Jhamgat** from Google Play (testers: use the testing link you were given).',
    'Open the app and tap **Get started**.',
    'Enter your Nepali mobile number (98XXXXXXXX) and continue.',
    'Enter the 6-digit code. If it does not arrive, wait 30 seconds and tap resend.',
    'New users: enter your name and accept the terms.',
    'Choose a profile photo (camera or gallery) or one of 66 Nepali avatars. This is required.',
    'Allow notifications and contacts when asked, so you get messages and can find friends.',
  ]),
  note('Contacts are used only to find which of your friends are on Jhamgat. You can still use the app without them.'),

  H1('3. Home (news feed)'),
  H2('3.1 Reading the feed'),
  ...bullets([
    'Posts from your contacts and the verified **Jhamgat** account (blue tick) appear here, newest first.',
    'Tap **Support** to show you like a post; tap the comment icon to comment.',
    'Tap a post to open it with all comments. Pull down to refresh.',
    'Use the ⋯ menu on someone\'s post to **report** it or **block** the person.',
  ]),
  H2('3.2 Sharing a post'),
  ...steps(['Tap **Share something**.', 'Write your post and optionally add a photo.', 'Choose who can see it: **My contacts** or **Only share with…** (pick people).', 'Tap **Post**.']),
  H2('3.3 Your own posts'),
  P('On your posts you can see how many people **viewed** and **supported** them, and who. Use the ⋯ menu to **delete** a post; it disappears for everyone.'),

  H1('4. Chats'),
  H2('4.1 The chat list'),
  ...bullets([
    'Filters at the top: All, Unread, Groups, People. Search by name.',
    'Your own last message shows as "You: …" with its tick.',
    'Tap **+** to start a **New chat** (one person) or a **New group**.',
  ]),
  H2('4.2 Inside a chat'),
  table(['Feature', 'How'], [
    ['Send', 'Type and tap send. Up to 2,000 characters.'],
    ['Photo / sticker', 'Tap the attach or sticker button. Nepali stickers are included.'],
    ['React', 'Long-press a message and pick an emoji.'],
    ['Reply', 'Long-press a message → Reply.'],
    ['Edit / delete', 'Long-press your own message.'],
    ['Pin', 'Long-press → Pin; pinned messages show at the top.'],
    ['Mention', 'Type @ and choose a group member.'],
    ['Typing', 'You see "typing…" when the other person is writing.'],
    ['Online / last seen', 'Under the name: "online" or "last seen today at 4:15 PM".'],
  ], [0.22, 0.78]),
  H2('4.3 Ticks'),
  table(['Ticks', 'Meaning'], [
    ['✓ grey', 'Sent to Jhamgat.'],
    ['✓✓ grey', 'Delivered to the other phone.'],
    ['✓✓ purple', 'Seen (in a group: seen by everyone).'],
  ], [0.22, 0.78]),
  H2('4.4 Groups'),
  ...bullets([
    '**Create**: Chats → + → New group → pick people → name → Create.',
    '**Invite**: in the group, open the members screen → share the invite code or link. If approval is on, admins approve new people.',
    '**Manage**: owners and admins can rename, change the theme, make admins, remove members and change approval.',
    '**Leave** or **mute** from the group menu. Bills you are part of stay visible.',
    '**Needs you** strip at the top of the chat shows what this group needs from you.',
  ]),

  H1('5. Voice calls'),
  ...steps(['Open a one-to-one chat and tap the **phone icon**.', 'The other phone rings full-screen; they tap **Answer** or **Decline**.', 'During the call you can mute or use the speaker. Tap the red button to end.', 'Press Back to use the app during the call: a green **Tap to return to call** bar with the timer stays at the top.']),
  P('Missed and declined calls appear in the chat and in the calls list. If a call cannot connect within about 25 seconds, the app says so; try again on Wi-Fi.'),

  H1('6. Bills'),
  H2('6.1 Adding a bill'),
  ...steps([
    'In a group chat, tap **+** → **Bill** (or Add bill).',
    'Enter the title (e.g. "Momo dinner") and the amount in NPR.',
    'Choose **who paid** (you or someone else) and **who shares** it.',
    'Choose the split: **Equal** or **Exact amounts** (exact amounts must add up to the total).',
    'Optionally add a category, date and a receipt photo (the receipt is private).',
    'Tap **Save**. The bill appears as a card in the chat.',
  ]),
  note('If you say someone else paid, that person must approve the bill before it counts. They can also decline it.'),
  H2('6.2 Other bill actions'),
  ...bullets(['**Question my share** if you think your share is wrong.', '**Remind** people who still owe (bill payer).', '**Adjust** a posted bill; everyone involved acknowledges the change.', '**Void** a bill that was a mistake.']),

  H1('7. Paying and confirming'),
  H2('7.1 When you owe'),
  ...steps([
    'Open the bill (or tap **Pay** in Needs you).',
    'See your friend\'s payment details: their QR (eSewa, Khalti, Fonepay, bank) or account.',
    'Pay in **your own** bank or wallet app, or pay in cash.',
    'Back in Jhamgat tap **I\'ve paid**, enter the amount and method, and optionally attach a screenshot as proof (only you and your friend can see it).',
    'Wait for your friend to confirm. You can **withdraw** your report if you made a mistake.',
  ]),
  H2('7.2 When someone pays you'),
  ...steps(['You get a notification and a **Confirm** item in Needs you.', 'Check your bank or wallet.', 'Tap **Confirm** if you got it, **Not received** if you did not, or **Amount differs** if the amount is different.']),
  H2('7.3 Your payment details'),
  P('Profile → **How friends pay you**: add your QR code image, provider and account so friends know where to pay.'),

  H1('8. Plans (outings)'),
  ...steps(['In a group, open **Outings** → **New plan**.', 'Add name, date and time, place, and an optional budget.', 'Members answer **Going**, **Maybe** or **Not going**.', 'Add bills to the plan during or after it. When it is over, archive it; cancel if it is called off.']),

  H1('9. Dashboard'),
  table(['Part', 'What it shows'], [
    ['My Money', 'The main card: your total, accounts, **Add money** and **Open**.'],
    ['You\'ll get back / You need to pay', 'Totals across all groups.'],
    ['Needs you', 'Payments to confirm, bills to approve, shares to pay. Tap × or swipe to remove one from the Dashboard (Undo is shown); it still shows in that group\'s chat.'],
    ['Plans', 'Upcoming outings.'],
  ], [0.3, 0.7]),

  H1('10. Activity'),
  P('Every notification in one list: messages, bills, payments, plans, groups, posts and news from Jhamgat. Tap an item to open it. Use **Mark all read** to clear the badges.'),

  H1('11. My Money'),
  P('A private money manager only you can see (not your friends, not Jhamgat staff).'),
  ...steps([
    'Dashboard → My Money → **Turn on**.',
    'Add your **cash in hand**.',
    'Add bank or wallet accounts (**Add a bank or wallet account**).',
    'Record spending, income and transfers with **Record** (a calculator is built in).',
    'Set monthly budgets and see stats by category. Months follow the Nepali calendar (e.g. Kartik 2083).',
    'Track **Loans** (borrowed and lent) and repayments.',
    'When you pay a group bill, you can link it to an account so it is counted once.',
  ]),
  P('**My Money settings** (Settings, export and turn off) lets you export to Excel (CSV) or turn My Money off and delete its data.'),

  H1('12. Profile and settings'),
  table(['Item', 'What it does'], [
    ['Name and photo', 'Tap to change your name, photo or avatar.'],
    ['How friends pay you', 'Your QR codes and payment details.'],
    ['Notifications', 'Turn notification types on or off (money, chats, plans, groups, posts, news).'],
    ['Privacy', 'See and **Unblock** blocked people.'],
    ['Devices and phone number', 'Signed-in phones; sign out other devices; change your number.'],
    ['Export your data', 'Download a copy of your data.'],
    ['Help and support', 'Send a request to the Jhamgat team and see replies. Lost your number? **Start account recovery**.'],
    ['Coming later', 'Features planned for the future.'],
    ['Privacy policy and terms', 'Legal pages.'],
    ['Sign out', 'Signs this phone out.'],
    ['Delete account', 'Permanently deletes your account after confirmation. Bills shared with friends keep a record so their totals stay correct.'],
  ], [0.3, 0.7]),

  H1('13. Updates'),
  P('When a new version is available, Jhamgat shows an **Update** card; tap **Update** to open Google Play or **Later** to be reminded the next day. If an update is required, a full-screen **Update Jhamgat** message appears and the app can be used only after updating.'),

  H1('14. Troubleshooting'),
  table(['Problem', 'Try this'], [
    ['Code did not arrive', 'Wait 30 seconds and tap resend. Check the number. Contact support if it continues.'],
    ['Messages arrive late', 'Check the internet connection; pull down to refresh; make sure Jhamgat is not battery-restricted (Android Settings → Apps → Jhamgat → Battery → Unrestricted).'],
    ['No notifications', 'Profile → Notifications are on; Android notifications for Jhamgat are allowed.'],
    ['Call stays "Connecting…"', 'Try both phones on Wi-Fi. Some mobile networks block direct calls (being fixed).'],
    ['Friend not in New chat list', 'Their number must be saved in your contacts and they must be on Jhamgat.'],
    ['Payment shows "Awaiting confirmation"', 'Your friend has not confirmed yet. Remind them in the chat.'],
    ['Signed out unexpectedly', 'Sign in again; your data is safe. Check Devices for unknown phones.'],
  ], [0.32, 0.68]),
];

build(path.join(__dirname, 'Jhamgat-App-User-Manual.docx'), 'App User Manual', children).then(() => console.log('ok'));

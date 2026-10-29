const path = require('path');
const { P, H1, H2, bullets, steps, note, table, cover, toc, build } = require('./lib');

const children = [
  ...cover({ title: 'Admin Manual', subtitle: 'How to use the Jhamgat admin panel', audience: 'Jhamgat staff and QA', version: 'Admin panel for API schema V15' }),
  ...toc(),

  H1('1. Getting started'),
  P('The admin panel is the staff website for looking after Jhamgat: people, groups, bills, payments, the news feed, notifications, the website, reports and support. Everything you change is written to the **Audit log** with your name.'),
  table(['What', 'Value'], [
    ['Address', 'http://103.198.9.103:7788/admin'],
    ['Browser', 'Any modern browser (Chrome, Edge, Safari, Firefox). Works on a laptop; usable on a phone.'],
    ['Account', 'Given by a super admin. There is no self sign-up.'],
  ], [0.25, 0.75]),
  H2('1.1 Signing in'),
  ...steps(['Open the address above.', 'Enter your **Username** and **Password**.', 'Press **Sign in**. You land on the Dashboard.', 'If you were given a temporary password, change it at once: **Change password** (bottom of the left menu).']),
  note('Never share an admin account. Each person has their own, so the audit log shows who did what. Sign out (bottom of the left menu) when you use a shared computer.', 'warn'),
  H2('1.2 Roles'),
  table(['Can do', 'Support', 'Super admin'], [
    ['See dashboards, users, groups, bills, payments', 'Yes', 'Yes'],
    ['Handle reports and support tickets', 'Yes', 'Yes'],
    ['Suspend / unsuspend users, sign them out, remove a photo', 'Yes', 'Yes'],
    ['Hide or restore posts and comments; post as Jhamgat', 'Yes', 'Yes'],
    ['Send a notification to one user', 'Yes', 'Yes'],
    ['Send a notification to **everyone**', 'No', 'Yes'],
    ['See private files (payment proofs, receipts) without the user\'s consent', 'No', 'Yes'],
    ['Edit the website (jhamgat.com)', 'No', 'Yes'],
    ['Change app versions (force update)', 'No', 'Yes'],
    ['Manage admin users', 'No', 'Yes'],
  ], [0.6, 0.2, 0.2]),
  H2('1.3 The layout'),
  P('The left menu has every page: Dashboard, Users, Groups, Bills, Payments, Community, Notifications, Website, Reports, Support tickets, SMS log, Audit log, System, Admin users (super admin only), then Change password and Sign out. Red numbers next to Reports and Support tickets show how many are waiting.'),
  P('Most list pages have **filters** at the top (search box and drop-downs) and a **Search** or **Filter** button. Click any name, bill or group to open its detail page.'),

  H1('2. Dashboard'),
  P('A quick health check. The top row shows what needs attention; red tiles mean action is needed. Click any tile to jump to the matching list.'),
  table(['Tile / section', 'Meaning'], [
    ['Open reports', 'Content people reported, waiting for review.'],
    ['Open tickets', 'Support requests not yet resolved.'],
    ['Payments not received', 'Payments the payer said they did not get (possible disputes).'],
    ['Awaiting confirmation', 'Payments waiting for the payer to confirm.'],
    ['Awaiting payer approval', 'Bills where the named payer has not approved yet.'],
    ['Split questioned', 'Bills where someone questioned their share.'],
    ['Users, Unfinished sign-ups, Suspended, Groups', 'Counts; click to see the list.'],
    ['Community posts, 7 days / SMS today', 'Activity in the last week / SMS sent today (red if any failed).'],
    ['Charts', 'New users, bills added, and payments confirmed (NPR) per day.'],
    ['Latest bills, Open support tickets, Open reports, Bills by category', 'Short lists with links.'],
  ], [0.38, 0.62]),

  H1('3. Users'),
  H2('3.1 Finding a person'),
  ...steps(['Open **Users**.', 'Type a name or mobile number in the search box.', 'Choose a status: All, Active, Unfinished sign-up, Suspended or Deleted.', 'Press **Search**, then click the name.']),
  H2('3.2 The user page'),
  table(['Section', 'What you see / can do'], [
    ['Header', 'Name, phone, user number, join date. Buttons: **Sign out of all devices**, **Lift suspension** (if suspended).'],
    ['Profile', 'Photo or avatar, notification settings. **Remove photo** if it is inappropriate (the user will be asked to choose a new one).'],
    ['Payment details', 'How friends pay them (provider, masked account, QR).'],
    ['My Money', '**Usage summary only**: whether it is on, and how many accounts, records, budgets and loans. Amounts, names and notes are never shown (privacy promise).'],
    ['Groups', 'Every group they are in, with role and status.'],
    ['Bills they paid / Bills they\'re part of', 'Links to each bill.'],
    ['Payments', 'Payments they sent or received.'],
    ['Devices', 'Signed-in phones and when they were last used.'],
    ['Recent SMS', 'Sign-in codes sent to their number.'],
    ['Support tickets / Reports about this person', 'Their help requests and any reports against them.'],
    ['Send a notification', 'Title + message; rings on their phone and stays in their Activity.'],
    ['Suspend account', 'Reason (required, kept in the audit log). Signs them out everywhere and blocks sign-in. Their bills, payments and messages stay, so other people\'s records are not affected.'],
    ['Admin actions on this account', 'History of what staff did to this account.'],
  ], [0.3, 0.7]),
  note('Suspend only for clear abuse or fraud, and always write a clear reason. Lifting the suspension lets them sign in again with all their data.'),

  H1('4. Groups'),
  P('**Groups** lists all group chats (filter All / Active / Archived, search by name). A group page shows the members (role and status), plans (outings) and bills of that group, with links to each one. Direct one-to-one chats are not shown as groups.'),

  H1('5. Bills'),
  ...steps(['Open **Bills**.', 'Filter by status (Posted, Awaiting payer approval, Payer declined, Adjusted, Voided, or **Split questioned**), category, or search.', 'Click a bill to open it.']),
  table(['Bill page section', 'What it shows'], [
    ['Header', 'Title, status badge, bill number, version, group and who added it.'],
    ['Details', 'Amount, payer, split type, date, category. The receipt is **private**: support admins see it only when the user gave consent in a support ticket.'],
    ['Who owes what', 'Each person\'s share, how much is paid and confirmed.'],
    ['Payments on this bill', 'Every "I\'ve paid" report with status and proof (proof is private, same rule).'],
    ['Bill history / Payment events', 'Every change and every payment step, with time and person.'],
    ['Split questions / Adjustments', 'Questions about shares and proposed changes.'],
    ['Support tickets about this bill', 'Linked help requests.'],
  ], [0.3, 0.7]),
  note('Admins cannot change amounts or mark payments as confirmed. Money facts only change when the people in the group act. This protects everyone\'s records.'),

  H1('6. Payments'),
  P('All payments recorded in the app. Filter by status (Awaiting confirmation, Confirmed, Not received, Amount differs, Withdrawn, Reversed, Corrected), kind (Payments or Refunds) and **Flagged only** (payments someone flagged as suspicious). A payment counts only once the person paid confirms it. Use this page together with Support tickets to help with disputes.'),

  H1('7. Community (news feed)'),
  H2('7.1 Post as Jhamgat'),
  P('Posts from the official, verified Jhamgat account go to **everyone\'s** feed and also appear in the News section of jhamgat.com.'),
  ...steps(['Open **Community**.', 'In **Post as Jhamgat**, write the post (keep it short and friendly).', 'Optionally add a photo (JPG or PNG).', 'Press **Publish to everyone**.', 'If people should be alerted too, also send a notification (section 8).']),
  H2('7.2 Moderating posts'),
  ...bullets([
    'Filter posts by who can see them (Everyone, Contacts, Chosen people, Group) and by status (Visible, Hidden, Deleted by author, All).',
    'Open a post to see it, its comments and history.',
    'To remove it: write a reason and press **Hide post**. **Make visible again** reverses it.',
    'Individual comments have **Hide / Unhide** buttons.',
  ]),

  H1('8. Notifications'),
  table(['Option', 'How'], [
    ['Send to all users (super admin)', 'Title + message (up to 250 characters) → **Send to everyone**. Goes to every active account. Use it for news everyone needs: new features, updates, planned downtime.'],
    ['Send to one user', 'User ID or mobile number + title + message → **Send**. For example to follow up on a support ticket.'],
    ['Sent', 'List of everything sent, by whom and when.'],
  ], [0.3, 0.7]),
  note('A notification to everyone rings every phone. Check spelling, keep it short, and never send more than one a day. There is no undo.', 'warn'),

  H1('9. Website (super admin)'),
  P('Controls the words on https://jhamgat.com. Each section of the site (announcement bar, hero, statement, Nepal, features, how it works, money, stats, news, testimonials, FAQ, download, footer, SEO) is a card here.'),
  ...steps(['Open **Website** and expand the section you want.', 'Edit the fields. For lists, put one item per line, with parts separated by " | " exactly as in the existing lines.', 'Tick or untick **Show** to show or hide a section.', 'Press **Save section**. The site updates within about a minute (usually 15 seconds).', 'Open jhamgat.com on a phone and a laptop to check.']),
  P('News on the site comes from the official Jhamgat posts (section 7.1), not from this page.'),

  H1('10. Reports'),
  P('When a user reports a message, person, payment QR, bill, post or comment, it appears here.'),
  ...steps(['Open **Reports** (default filter: Needs review). Filter by type if needed.', 'Open a report: read **The report** (who, why) and **What was reported**.', 'Take action if needed, e.g. **Remove message from chat**, hide a post, or suspend the user from their page.', 'Under **Decision**, set the status (Reviewing, Action taken, Dismissed) and write a note (required to close; staff only).', 'Press **Save**. The history keeps every step.']),

  H1('11. Support tickets'),
  P('Help requests from the app (Profile → Help and support) and account recovery requests. Each has a reference like GE-XXXX and a topic: Payment, Account recovery, QR, Upload, Other.'),
  ...steps(['Open **Support tickets** (default filter: Open).', 'Open a ticket and read the request and any linked bill or payment.', 'Under **Respond**, choose the status (Received, In progress, Waiting on user, Resolved, Closed).', 'Write a **Reply to the user** (shown in the app) and, if useful, an **Internal note** (staff only).', 'Press **Save**.']),
  note('If a user gives consent in the ticket, support admins can see the private receipt or proof linked to it. Use that access only for this ticket.'),

  H1('12. SMS log, Audit log and System'),
  table(['Page', 'Use'], [
    ['SMS log', 'Every SMS the system tried to send, with status: **Logged (not sent)**, Sent, Failed. While SMS is not connected, sign-in codes show as Logged.'],
    ['Audit log', 'Every admin action, who did it and when. Filter by admin. Use it to check what happened before changing anything.'],
    ['System → App versions (super admin)', 'Minimum version code (must update) and Latest version code (offered), plus an optional "What\'s new" message. The version code is the number after "+" (0.1.14+16 → 16).'],
    ['System → Server / Records', 'Server and database status and record counts.'],
  ], [0.32, 0.68]),
  H2('12.1 Forcing an app update'),
  ...steps(['Make sure the new build is **live on Google Play** for everyone first.', 'Open **System**.', 'Set **Latest version code** to the new build number to offer the update (people can choose Later).', 'Only when everyone must update (e.g. an important fix), also raise **Minimum version code**. Older apps then show a full-screen "Update Jhamgat".', 'Press **Save**.']),
  note('Never raise the minimum above a build that is not yet available on Play, or people will be locked out.', 'danger'),

  H1('13. Admin users (super admin)'),
  ...bullets([
    '**Add an admin**: name, username (3 to 50 letters, numbers, dot, dash or underscore), role → **Create admin**. A temporary password is shown once; use **Copy** and send it privately.',
    '**Change role** or untick **Active** to remove access, then **Save**. Accounts are deactivated, never deleted, so the audit log stays complete.',
    '**Reset password** gives a new temporary password.',
    'You cannot deactivate yourself or remove the last active super admin.',
  ]),

  H1('14. Good practice'),
  ...bullets([
    'Look before you act: open the user, bill or post and read its history first.',
    'Always write a clear reason when suspending, hiding or closing.',
    'Keep My Money and payment proofs private. Never copy users\' data out of the panel.',
    'Use test accounts for testing, never real users.',
    'Report anything strange in the panel to the development team with a screenshot and the time.',
  ]),
];

build(path.join(__dirname, 'Jhamgat-Admin-Manual.docx'), 'Admin Manual', children).then(() => console.log('ok'));

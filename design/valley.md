# Jhamgat · Valley

Open [the interactive study](valley.html) in this checkout. The three phones show the same outing from different starting points. Try Chats → Chiya gang → View plan → Add a shared bill. Data is fictional. The prototype illustrates layout and navigation. Secondary actions sometimes stop at a sheet.

## The signature detail

Give each outing a small paper ticket. Show the day and time first, then the name and meeting point. A perforated rule separates the details from attendance. Reserve that shape for plans. A saved place becomes a ticket only when someone proposes a time. In a long conversation, collapse it to one line after scrolling and let a tap expand it. When the outing ends, replace the pin with a link to its summary.

Use Figtree at 27/800 for screen titles, 19/700 for sections, 16/500 for messages and 14/500 for previews. Use 20 px gutters and 48 px minimum interaction areas in Flutter. Keep one active teal (#006951), ink (#192D29), warm white (#FFFEFA) and paper (#F7EBD2). Let avatars, photography and game art supply other colours. Keep amounts aligned and use text for every payment state. Replace the elastic tab bounce with a short fade and respect reduced motion.

## Applying the design across the app

| Area | Design decision |
| --- | --- |
| Welcome, sign-in, recovery, setup | Show the mark and one example outing on welcome. Give each step one question, one action and inline errors. Preserve invite context through sign-in. |
| Explore, place, saved, search | Lead with one local photograph. Put distance, likely cost and opening information where available in plain rows. Keep Save and Suggest in chat within reach. |
| Chats, calls, contacts, join | Keep search visible. Use one + sheet for chat, group, join and outing. Calls gets its own start-call action. Keep linked devices under Profile. |
| Conversation, group, members, invites | Tap the title for group details. Keep calls accessible in the conversation. Use the composer + for attachments, places, bills and games. Keep moderation under group settings. |
| Plans, discussion, repeat, summary | Reuse the ticket. Show changes to meeting details in the thread. Repeat copies the itinerary and asks for a fresh date and attendance. |
| Community, stories, posts, people | Lead with the author and audience. Give photos room. Show the audience again before publishing. Let a place in a post open Explore. |
| Money, accounts, loans, reports | Keep a visible Shared / Personal switch in the full app. Open Shared on items needing review. Personal holds accounts, transaction history, reconciliation, loans and reports. The mock condenses both into one view. |
| Bills, scans, edits, disputes | Show the total and payer first. Keep equal split quick. Put existing scan and item assignment beside manual entry. Show the difference per person before saving corrections. |
| Repayment, confirmation, refund | Separate reported, received and outstanding amounts. Show payer, recipient and original bill. Make confirmation explicit and keep a question action nearby. |
| Activity, offline, profile, security | Group activity by what needs action and what already happened. Show queued changes on affected rows. Keep account deletion in a separate section. |
| Games, assistant, business | Keep games in chat tools and business in Profile. Give the assistant a named entry in search. Avoid persistent overlays. |
| Desktop | Use the same four destinations in a rail. Keep the chat list beside the thread and open plan details in a dismissible pane. |

## Features to test in order

1. **Find a time and place together.** Share up to three saved places with proposed times. Friends mark every combination that works. The organizer turns one into a plan. Keep a tie unresolved until someone chooses. Test whether a group can agree without retyping details.
2. **Let diners claim their own items.** Build on the existing receipt scanner. Each participant picks their dishes, including shared plates. The payer reviews unclaimed items and the total before posting. Test with a shared plate and a late arrival.
3. **Show what changed since the last visit.** On reopening a plan, show only changed time, meeting point or personal share, with old and new values. Link to the edit history. Test whether someone who missed the conversation can identify where to meet and what they owe.

Start with the shell, Chats and one group outing. Compare finding Join, starting a call, opening a plan and reviewing a reported payment against the current build. Check large text, Nepali names, offline retry and a first-time user with no groups before applying the pattern elsewhere.

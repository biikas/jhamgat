# Jhamgat market ready redesign

**Product direction, complete journey, launch strategy and implementation handoff**  
Prepared 3 December 2026 · Research checked 2 December 2026

## The recommendation

Make Jhamgat the app that helps an existing group of friends **find a place, agree a plan, split the cost and confirm repayment**. Keep the ambition broad, but make the launch promise specific: **“Your next jhamgat, sorted.”** The defensible opportunity to test is the completed local outing, with its conversation and money history connected.

I recommend an AI-first **Explore** page, followed by **Chats, Community and Money**. Put Profile behind the avatar and unresolved actions behind the bell. Preserve the useful financial foundation already built. Rework the navigation, decision points and language before expanding the feature count.

The companion [interactive prototype](../docs/redesign/index.html) contains 68 screen routes, design notes, a journey map and a launch/revenue overview. It uses local sample data and an illustrative café image. AI responses, SMS, place information, payment-app handoff and account operations are simulated. It is a design and interaction handoff, not a new production release.

## What was reviewed, and what is still unknown

The review covered all **68 supplied screenshots**, the supplied product overview, the Flutter navigation and feature flows, and the relevant Spring services for Explore, plans, shared bills, payment claims, receiving profiles, community and the private journal. This was a source and experience review, not a line-by-line audit of every file, penetration test or production certification. Existing application files and the substantial uncommitted work were preserved.

The screenshots explicitly use a local emulator with demo people and balances. The overview reports that 0.1.20 is public, Explore is on an internal track, Ncell OTP delivery is failing, website startup takes about 20 seconds and billing alerts are not configured. Those are **supplied claims to recheck**, not measurements made here. Both public URLs failed in the web retrieval tool, so Play installs, reviews, live release state and live performance were not independently verified. [Supplied overview](/Users/mbank/Desktop/Jhamgat-Overview/Jhamgat-Overview.md:3)

Current code is more complete than the older README: Sparrow SMS, FCM, receipt scanning, Flyway and admin functionality exist in source. Do not plan a rebuild from the README’s old “not done” list. The detailed [source audit](../research_notes/Jhamgat%20market%20ready%20redesign/implementation.md) records precise file references and limitations.

Actual retention, active groups, activation conversion, API invoices, support load, acquisition cost, available team capacity and merchant demand remain unknown. Numerical targets and prices in this document are proposed experiments, not observed traction or revenue forecasts.

## 1. A clearer product structure

| Destination | The job it owns | First useful action |
|---|---|---|
| **Explore** | Find a suitable local place or activity; continue an existing idea | Ask with a budget/group size, browse a category, or resume a plan |
| **Chats** | Keep people, plans and shared bills together | Open the group’s current plan or unresolved bill |
| **Community** | Stay connected with friends and shared-interest circles | Post an update, discuss a question, or turn a place into a plan |
| **Money** | Explain shared obligations and offer an optional private diary | Review a share, confirm a report, or add a private record |
| Avatar / Profile | Identity, preferences, receiving details and account controls | Edit a setting without competing with the main task |
| Bell / Attention | Unfinished actions across the app | Resolve a payment, review a bill or answer an invitation |

The existing shell opens on Community with five tabs; Explore and My Money are separate pushed routes. This creates the current competition between Home, Dashboard and My Money. The proposal gives discovery and money clear permanent homes. [Current shell](/Users/mbank/Desktop/group-expenses/mobile/lib/shell.dart:16), [router](/Users/mbank/Desktop/group-expenses/mobile/lib/router.dart:59)

### Keep, change, add and defer

| Area | Decision | What the implementation work means |
|---|---|---|
| Groups, invitations, RSVP, plans | Keep and simplify | Reuse the services; unify plan cards and preserve the destination through sign-in |
| Equal/exact splitting, receipt review | Keep | Short two-step entry, explicit final review and existing draft/retry safeguards |
| Recipient-confirmed repayments | Keep as the central trust rule | Use consistent copy across bill, chat, attention and Money |
| Receiving profiles | Promote | Put “How friends pay you” in Money and after the first paid-by-me bill |
| My Money journal | Keep, optional | Use a Personal tab and explicit recorded-balance labels |
| Explore | Promote and harden | AI landing, bounded answers, manual browsing, area selection and clear source treatment |
| Community | Give each space a purpose | Ordinary friend posts, member-only topic circles, optional place tips; explicit audience and moderation controls |
| Create a group independently or while planning | Keep and polish | Start a familiar group without an event; preserve a chosen place when planning |
| One place vote | Small addition after core reliability | New shared state with one vote per person and an organizer-confirmed decision |
| Persistent AI plan history | Later, deliberate work | Current recent questions are not a complete durable assistant conversation |
| Calls, story tray, videos, GIF/theme galleries | De-emphasize | Retain compatible history/settings during migration; stop giving them prime launch space |
| Public stranger discovery / unsolicited DMs | Defer | Adds a separate acquisition, privacy and moderation problem |
| Booking, provider-verified payments, stored-value wallet | Defer | New contracts and backend capabilities; a plan must never imply a reservation or transfer |
| Lending, financial-data sales, paid access to debt history | Omit | They do not strengthen the initial group-outing job |

This is a product simplification, not a recommendation to delete existing users’ data or break old deep links.

## 2. The complete experience

### A. First visit and invitation-first onboarding

A new person sees one promise: more time together, with less planning and repayment friction. Phone verification is followed by a display name. Photo selection is optional; receiving details, the diary and permissions wait until relevant.

An invited person sees the inviter, group and non-sensitive plan preview first. After verification, they return to that invitation and join the correct group. They are not diverted to a generic homepage. Old chat and bills remain subject to existing visibility rules; a new member does not inherit past expenses.

The current setup copy says a photo can be added later, while routing requires an avatar. Remove that inconsistency. Retain the existing destination-preserving authentication behavior. [Setup](/Users/mbank/Desktop/group-expenses/mobile/lib/features/auth/setup.dart:60), [avatar redirect](/Users/mbank/Desktop/group-expenses/mobile/lib/router.dart:73)

**Acceptance:** sign in on both NTC and Ncell, handle an incorrect/expired code, resend with a cooldown, recover from a delayed SMS and reach the original invitation. Contact and location denial must not block joining. Recovery needs a defined verification process, not just a support ticket.

### B. Explore: an assistant that helps people decide

Give Explore two clear modes: Discover, with a prompt and concrete local starting points, and AI chat, with an ongoing planning conversation and history. Example: “A cozy momo place for four, under NPR 800 each.” Offer café, food, outdoors and things-to-do categories, saved places and the next group plan. Keep specialized categories available in search rather than showing every possible service on the first screen. A visible Explore Plus entry explains the optional larger AI allowance; history, plans and money remain free. Reopening an AI thread consumes no answer, while each successful new AI follow-up consumes one.

For a useful answer, show a short recommendation, the assumptions being used, a small shortlist and clear actions: **Refine, Save, View details, Plan with friends**. Ask a follow-up only when it changes the result. A returning user should also see their unfinished plan or confirmation task without having to ask the assistant.

Keep these sources distinct:

- Provider facts: name, address, opening information, review/rating counts and supported facilities.
- Jhamgat suggestions: why a kind of place might fit the group and possible activity sequence.
- User inputs: budget, date, group size and preferences.
- Unknowns: exact availability, current menu prices, reservation status or accessibility details not supplied by a reliable source.

A budget is an estimate. “Open now” needs current source data. A distance calculation is not a travel time. Do not generate fake ratings or describe a venue as verified because it appeared in search.

The existing backend already gives Claude search/detail tools and restricts displayed cards to tool-returned place IDs. Keep that foundation, but evaluate current Google terms for the exact data path. Google documents an explicit Maps Experience Agent Tools route for LLM grounding; ordinary Places data has separate attribution, storage and derived-content restrictions. An available tool does not establish that every use of Maps reviews in Claude is permitted. [Explore assistant](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/explore/ExploreAssistant.java:30), [Maps service terms](https://cloud.google.com/maps-platform/terms/maps-service-terms), [Places policies](https://developers.google.com/maps/documentation/places/web-service/policies)

**Minimum working release:** English, Nepali and Romanized Nepali intent tests; manual city/area entry; 3–5 results; provider-linked details; saved place references; plan draft creation; report-answer control; a direct category-search fallback. Booking and general autonomous actions can wait.

### C. Place → plan → people

A place page answers the practical group questions: where it is, approximate cost, information freshness, what is known about seating/facilities and how to check details. “Plan with friends” carries the place into an editable draft.

The draft asks for a title, group, date/time and optional per-person budget. A person with no group can create one and continue. They review before posting. A plan is an invitation, not a reservation, and it creates no debt.

The group sees one durable plan card with RSVP, location, budget and the next action. A lightweight place vote can settle a decision; the organizer explicitly adopts a result rather than a vote silently changing the destination. After the outing, the same plan links to bills and its summary.

The current place-to-plan function stops with a toast if no eligible group exists. This is a high-priority activation fix. [Place bridge](/Users/mbank/Desktop/group-expenses/mobile/lib/features/explore/places_ui.dart:140)

### D. Chats: polish what supports the outing

Keep familiar text/photo conversation, group membership, replies and the existing bill/plan cards. Put **Chat, Plans and Bills** inside a group. A compact attention strip should point to one relevant unresolved task rather than repeating several dashboards.

Use chat for conversation, the plan for agreed details and the bill for money truth. A read tick is not an RSVP. A read notification is not an acknowledged share. A disappearing message must not remove a financial record. Existing advanced messaging can remain accessible, but avoid spending the next release competing on calls, stickers or theme quantity.

### E. Add and split a bill

Step one captures title, actual total, who paid and optional receipt. A scan produces a reviewable draft. The user checks totals and tax treatment before continuing. Step two selects participants and equal/exact shares. A final review shows the total, payer, each share and audience.

Reuse integer-paisa calculations, persistent drafts, idempotent requests and versioned history. If one person enters a bill paid by someone else, require the named payer’s approval. If a bill changes after payment activity, use the existing adjustment/acceptance flow; do not overwrite history. [Add-bill flow](/Users/mbank/Desktop/group-expenses/mobile/lib/features/expenses/add_expense.dart:19), [ledger](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/payment/Ledger.java:41)

**Acceptance examples:** NPR 100 / 3 becomes 33.34 + 33.33 + 33.33; exact shares must equal the total; retries create one bill; a timeout keeps the draft and checks server status before retrying; receipt access is limited to the proper participants.

### F. Pay, report, confirm and resolve

The sender reviews recipient name, amount, method, identifier/QR and bill context. They pay in their own bank/wallet app. Provide same-phone QR guidance only where the chosen payment app supports it. Returning to Jhamgat asks **“Did you send the money?”**; it must not assume success.

A report records what was sent, method and optional reference/proof. It becomes **“Awaiting Asha’s confirmation.”** It remains outstanding while reserving that amount against another payment attempt. The recipient checks their account and chooses Received, Not received or Amount differs. Only confirmation reduces outstanding debt. Partial confirmations leave the remaining balance visible.

| State | User-facing meaning | Next action |
|---|---|---|
| To pay | No confirmed repayment for this amount | Review recipient and pay externally |
| Reported | Sender says money was sent | Recipient checks; sender avoids a duplicate payment |
| Confirmed | Recipient acknowledged receipt | Show receipt and remaining share |
| Part paid | Some amount is confirmed | Show exact remaining amount |
| Not received / amount differs | A report is disputed | Private explanation and auditable resolution |
| Withdrawn / reversed | A previous report or confirmation was corrected | Retain history and recalculate explicitly |
| Unknown submission result | A network response was lost | Check by request identity before retrying |

Never flatten disputed claims into an ordinary waiting badge. Never clear a debt from a screenshot, app resume or client success flag. The source already models these distinctions; make the UI preserve them. [Claim states](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/payment/PaymentClaim.java:13), [claim service](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/payment/ClaimService.java:108)

### G. Money: shared and private, side by side

Default to **Shared**: You owe, You’ll get back, and a short confirmation queue. Use separate amounts on a white canvas, a flat people ledger with initials and a direct payment-review row. Pending is a subset of outstanding—not an additional amount. Do not net balances across friends into an imaginary wallet balance.

**Personal** is an optional private diary, beside Shared in an underline tab bar. Show recorded account balances with last-checked dates, recent entries, a monthly spending view and a simple budget. Label these as manually recorded, not bank balances. Preserve the current Nepali calendar capability in implementation and test date boundaries and local formatting.

Example: you pay a NPR 2,400 meal for four. Your spending is NPR 600; the other NPR 1,800 is a receivable, not personal consumption. When friends reimburse you, the cash account changes, but it is not new income. Paying back a previously recorded share is not another expense. Moving money between your own accounts is neither spending nor income. The current source-linking and journal logic is valuable here. [Private diary semantics](/Users/mbank/Desktop/group-expenses/mobile/lib/features/money/my_money.dart:169), [source linking](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/personal/SourceLinker.java:83)

### H. How friends pay you

Make this reachable from Money and Profile, and gently offer it after a user first pays for a group. Show one preferred method, optional alternatives and a preview of what a friend sees. Include provider, account-holder name, masked identifier and optional receiving QR.

Retain recent Jhamgat authentication for changes and immutable destination snapshots on old payments. An uploaded QR means “Added by Bikash,” not “Bank verified.” Never ask for banking credentials. Fix Unicode-aware name matching: the current ASCII-only normalization can strip Nepali names to empty strings and suppress a mismatch warning. [Receiving lifecycle](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/profile/ProfileService.java:67), [name comparison](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/profile/ProfileService.java:163)

### I. Community with a concrete purpose

Keep **Friends / Circles / Saved** within Community. Friends can share ordinary updates, questions, place tips or recaps; a place is optional. Named, member-only circles provide a home for shared-interest discussion. Show the audience explicitly, allow comments and keep Plan this contextual to relevant posts. Group chat remains the coordination space for plans and bills. Start with arrival statuses inside a plan, not a public map of friends. Any future precise location sharing requires separate, temporary consent and clear stop controls. The edition 04 specification describes the interaction and privacy details.

Seed a small editorial collection and known-friend recommendations so a new user is not faced with an empty social network. Do not invent reviews or verified visits. Public local contributions are a later expansion with explicit opt-in, reporting, blocking and an owned moderation queue. Current posting is contact-based; a public local feed would be new product and backend work. [Community visibility](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/community/CommunityService.java:72)

Private spending, proof images and friend debt activity never become public recap content. If a merchant pays for a placement, label it visibly and keep sponsorship separate from the assistant’s claims about relevance. Google Play requires UGC reporting/blocking and moderation, and in-app reporting for AI-generated content. [UGC policy](https://support.google.com/googleplay/android-developer/answer/9876937?hl=en), [AI content policy](https://support.google.com/googleplay/android-developer/answer/13985936?hl=en)

## 3. Visual and interaction direction

Keep the recognizable Jhamgat mark and its Nepali identity. Design edition 04 uses white surfaces, restrained teal in discovery, clear Manrope typography and neutral financial rows. The welcome shows a compact group-plan example with brief entrance motion instead of a character animation. Money uses platform sans-serif, aligned figures and simple initials. Explore, Community and Money have distinct layouts within the shared system. A person should recognize a state from its words and icon, not color alone. See the companion design edition for complete tokens, new Explore flows, subscriptions, review timing and admin controls.

| Token / behavior | Proposed direction |
|---|---|
| Primary | Teal `#087F73` with white text |
| Main surface | White `#FFFFFF` |
| Secondary surface | Mint `#E7F5F1` |
| Main text | Deep ink `#182B2C` |
| Typography | Manrope and the existing wordmark; platform sans-serif with tabular figures in Money |
| Shape | Restrained 7–13 px corners on revised surfaces; flat financial rows; little shadow inside the app |
| Navigation | Four labeled tabs; preserve scroll and draft state per tab |
| Touch | At least 44 logical px hit areas; physical-device verification |
| Accessibility | Contrast checked against actual surface; scalable text; labels, focus states and reduced motion |
| Copy | “Recorded balance,” “Awaiting confirmation,” “Price estimate,” “Only you” |

The desktop frame is a review tool, not the proposed desktop production layout. The phone screens are the mobile concept. Visual assets and sample prices are illustrative. The live app needs licensed/provider-attributed place photography rather than the concept’s generated café.

## 4. What must be ready before broader acquisition

| Priority | Finding / work | Release evidence |
|---|---|---|
| P0 | Recheck supplied Ncell SMS failures and release configuration | Real-device sign-in on target carriers; rate limits; no public debug-code path |
| P0 | Preserve ledger and permission invariants while moving screens | Run existing ScenarioTest/MyMoneyTest and end-to-end role tests against staging |
| P0 | Fix no-group planning dead end | First user goes from discovery to plan and invitation without losing context |
| P0 | Make release reproducible | Commit/review deployed work, verify migrations, backup restore and rollback procedure |
| P1 | Align Explore deadlines | One bounded request budget, cancellation, recoverable status and category fallback |
| P1 | Durable usage controls | Atomic quota reservation, concurrency limit and global spend ceiling, not only alerts |
| P1 | Complete Explore data lifecycle | Explain clear-history semantics; verify export, deletion and provider retention restrictions |
| P1 | Fix receiving-name localization | Tests with Devanagari, mixed-script and blank/unknown QR holder names |
| P1 | Manual/stale location handling | Area selection without permission; do not silently present stale location as current |
| P1 | Community/account requirements | Moderation owner, report/block behavior, external deletion resource and accurate disclosures |
| P2 | Structured tips and one small vote | Instrument plan conversion and repeat use before adding more social mechanics |

The Explore server can perform several long model steps while the mobile request has a shorter overall timeout. Its AI quota checks count rows before saving the request result; simultaneous requests can pass the same check. Browse limits are in-memory. These are source-based reliability risks to address and test, not measured production incidents. [Assistant limits](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/explore/ExploreAssistant.java:28), [mobile timeout](/Users/mbank/Desktop/group-expenses/mobile/lib/core/api.dart:64), [quotas](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/explore/ExploreController.java:75)

Account deletion must be discoverable in-app and through a web resource, with disclosed retained-data reasons. Do not present outstanding debts as a blanket prohibition on deletion. Verify how newly added Explore tables participate in export, deletion and retention. [Deletion source](/Users/mbank/Desktop/group-expenses/backend/src/main/java/np/groupexpenses/user/MeController.java:201), [Google Play User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311?hl=en)

## 5. Go-to-market: one geography, real repeat groups

Start with existing **3–8-person friend groups in Kathmandu Valley**, especially the person who usually organizes the outing or pays first. This is a test cohort, not a proven market segment. Focus on everyday cafés, food, futsal and day activities rather than asking people to adopt a new super-app identity.

The substitutes are strong. Splitwise provides shared expenses and paid extras; Google Maps already has shared place lists; local wallet/bank apps move money; existing messengers contain the friend graph. WhatsApp announced expanded event invitations and account-free invitation participation in November 2026, so generic chat and planning are insufficient differentiation. [Splitwise Pro](https://kb.splitwise.com/pro/what-is-splitwise-pro), [Maps lists](https://support.google.com/maps/answer/7280933?hl=en-kh), [Meta event announcement](https://about.fb.com/news/2026/11/whatsapp-events-brings-people-together-beyond-the-group-chat/)

Nepal’s payment activity demonstrates familiar digital rails, not demand for Jhamgat. NRB’s mid-September–mid-October 2026 table reports approximately 78.1 million QR, 54.9 million wallet and 66.0 million mobile-banking transactions. These overlap and are not unique people or an addressable-market estimate. [NRB Asoj 2083 indicators](https://www.nrb.org.np/contents/uploads/2026/11/PSD_06.2083.pdf)

### A 90-day learning plan

The following are proposed decision gates, not benchmarks. Report raw counts with percentages because small pilots are noisy.

| Period | Work | Proposed gate |
|---|---|---|
| Days 1–30 | Interview 12 organizers; observe 10 existing groups; fix sign-in and the full plan/split/payment journey | At least 8/10 organizers finish core tasks without coaching; zero unresolved money-integrity defects |
| Days 31–60 | Expand to 30 groups across two recruiting networks; test useful invitations in existing messaging apps | At least 40% of activated groups with a full 30-day window create a second real plan without founder prompting |
| Days 61–90 | Interview 10 venues; test a small paid referral offer only if group repeat behavior holds | Three venues agree to explicit paid pilots; two renew after seeing attributable results; user trust/completion does not deteriorate |

This uses one consistent set of pilot gates for the mockup and handoff; the research notes contain alternative thresholds for discussion. Do not change the definition halfway through a cohort to improve a chart.

**Activation:** at least three genuine participating members and one shared plan or bill that another member responds to. **Qualified outing:** people acknowledge it happened and another participant reviews a shared expense, where one exists. Track no-cost outings separately. **Repeat:** a second real plan within 30 days among groups with a complete observation window, separating founder-prompted activity.

Also track invitation-open → join conversion, time to first plan, place-selection → plan conversion, share-review completion, payment-report → recipient-confirmation time, dispute rate, crash-free core journeys and cost per activated/retained group. Downloads, AI messages and feed impressions are supporting metrics.

For distribution, give the organizer immediate utility and a useful invitation to share. Run small opt-in demos through clubs, coworkers and sports organizers; these are potential channels, not existing partnerships. Test two short demonstrations: “Find three places under your budget, pick one, split once,” and “I sent it versus I received it.” Compare activated groups per channel. Avoid cash rewards for raw installs while learning whether the habit is real.

## 6. Revenue: charge for demonstrated value

Keep viewing balances, basic splitting, reporting/confirming repayments and accessing financial history free. A group product loses its loop if the invited friend must pay to understand a debt.

| Revenue experiment | Proposed offer | What must be proven first |
|---|---|---|
| Confirmed venue referral | Hypothesis: NPR 50–100 per completed party visit, with a pilot cap | Independent attribution, merchant agreement, duplicate/cancellation rules and useful demand |
| Merchant promotion package | Alternative hypothesis: NPR 1,500–3,000/month for clearly labeled local placement and aggregate results | Venue renewal and user relevance; do not stack fees without extra value |
| Explore Plus | Current prototype hypothesis: NPR 199/month for 50 successful AI answers per subscription month | Measured cost, repeat usage, willingness to pay and valid digital billing eligibility |

The current offer charges only for a larger AI-answer allowance. Conversation history, saved places, group plans and financial records remain free. Do not move existing receipt scanning behind a new paywall without a migration decision. Richer trip organization or advanced exports are possible later experiments, not benefits promised by this mockup. A paid tier must not lock someone out of an existing financial obligation.

**Important eligibility dependency:** Google’s current table supports Nepal developer registration but not merchant registration. The actual developer entity and payments profile were not verified. Resolve the applicable setup and Play billing requirements before promising subscriptions; the friend-payment wallet flow is not an approved workaround for selling digital features. [Country table](https://support.google.com/googleplay/android-developer/answer/9306917?hl=en), [Payments policy](https://support.google.com/googleplay/android-developer/answer/9858738?hl=en)

### Transparent unit economics

Illustration, not a forecast: **1,000 active groups × 2 outings/month × 20% partner visits × NPR 75 = NPR 30,000 gross monthly referral revenue.** Every input needs evidence. Five merchants paying NPR 2,000 each would produce NPR 10,000 gross; that is an alternative scenario, not revenue to assume on top automatically.

Deduct API usage, SMS, infrastructure, storage, moderation/support, merchant sales/service time, disputes/credits, taxes and applicable store/payment costs. Measure contribution per completed outing and per retained group before buying significant traffic.

A sample discovery workload illustrates why AI limits matter: one Text Search Enterprise request ($0.035), three Place Details Enterprise requests (3 × $0.020), and 3,000 input/600 output Sonnet 5.5 tokens at the retrieved $2/$10 per million rates ($0.012) total **$0.107 per session** at initial marginal paid rates. This ignores free allowances, retries, photos, other tools, hosting, SMS and tax. It is not a measurement of the current implementation. A permitted Maps grounding route may have different economics. Recheck pricing and available models before implementation. [Maps pricing](https://developers.google.com/maps/billing-and-pricing/pricing), [Claude pricing](https://platform.claude.com/docs/en/about-claude/pricing)

Use field masks tied to the UI, fetch details on interaction, cap tool calls and retries, and maintain a global spend ceiling. “Open now,” ratings and reviews can change the Maps SKU. Cache only what the provider terms allow. The right metric is cost per useful plan, not cost per impressive answer. [Places fields and SKUs](https://developers.google.com/maps/documentation/places/web-service/data-fields)

## 7. Implementation order and handoff

1. **Baseline and trust:** document the current production build/configuration, review uncommitted work, run staging money/permission tests and measure authentication/provider latency. Fix the release blockers above.
2. **Navigation and design system:** introduce the four destinations and reusable tokens/components behind a feature flag. Redirect existing Home/Dashboard/Profile/Money links to compatible destinations. Preserve history and drafts.
3. **Core journey:** promote Explore, add create-group-and-continue, simplify plan cards, unify bill/claim states and promote receiving details. Keep established services wherever possible.
4. **Private Money polish:** expose Shared/Personal, preserve source-linked accounting, add clear reconciliation status and complete migration checks for existing journals.
5. **Focused Community:** ship ordinary friend posts and a small moderated circle pilot, with optional place tips and editorial collections. Add public participation only after audience controls and moderation are working.
6. **Pilot and learn:** compare task completion and repeat groups against the old journey, then decide whether a vote, premium tool or merchant referral solves an observed problem.

Do not promise a calendar estimate until team capacity and production debt are known. The 90-day schedule is a learning/rollout plan, not a guaranteed engineering completion estimate.

### Prototype coverage and limits

The original 45 routes, now extended to 68, cover onboarding/invitation, AI exploration and conversation history, browse/detail/save/area selection, chats, plan creation/RSVP/voting, receipt review, equal/exact splits, bill review, external payment handoff, report/pending/recipient confirmation/dispute, shared Money, private records/accounts/budget, receiving details, community creation/detail, profile/privacy/attention and eight recovery-state variants.

Local interactions demonstrate form validation, plan creation, saved state, AI threads and follow-ups, friend chat messages, exact/equal arithmetic, payment reports and explicit recipient confirmation, partial repayments, private records, transfers, balance checks and Unicode receiving names. Role switching is a visible prototype-only control. Production must enforce permissions server-side.

Provider calls, real SMS, invitations, moderation, bank-app launches, QR validation, file upload persistence, account deletion and exports of live data are not implemented by this prototype. Advanced settings and historical feature migrations are specified rather than rebuilt in the concept. Refreshing/resetting returns to sample data; no live user records are changed.

See [local prototype verification](../docs/redesign/review/verification.json) for the exact interaction and responsive checks performed. Those results do not certify the production app. The most useful next review is to have an organizer and an invited friend each complete the prototype without guidance, then prioritize the steps where they hesitate.

## Supporting evidence

- [Implementation audit and source references](../research_notes/Jhamgat%20market%20ready%20redesign/implementation.md)
- [Market, distribution and revenue research](../research_notes/Jhamgat%20market%20ready%20redesign/market.md)
- [Platform, source attribution and trust research](../research_notes/Jhamgat%20market%20ready%20redesign/platform.md)
- [Interactive prototype](../docs/redesign/index.html)

# Jhamgat / Design edition 04

**Visual system, richer Explore, subscriptions, review timing and admin controls**  
3 December 2026 · Design proposal and local interactive prototype

## A more distinctive Jhamgat

Keep the approved product: **Explore → make a plan → chat → split → confirm repayment → go again.** The four destinations remain Explore, Chats, Community and Money. This revision changes the visual language and adds a clear model for paid AI use, feedback and operational controls.

The design leads with clear typography, white space and the recognizable Jhamgat mark. Explore offers discovery and a dedicated AI conversation. Community supports friends and shared-interest circles. Money uses a flat, neutral ledger with aligned numbers and initials. Existing illustrated avatars remain in social contexts; financial rows use simple monograms.

This edition supersedes the earlier welcome character animation, decorative Explore treatment and dark Money summary card. The new mockup contains **68 mobile screen routes**, additional recovery states, a desktop configuration preview and a visual direction board. All people, balances, venues and transactions are sample data. The café photograph is an illustrative concept image, not evidence of a real venue. The prototype has no live AI, banking, Play Billing, SMS or production-admin connection.

## Edition 04: the refinements that matter

This edition responds to the latest screen review with a simpler welcome, a more direct Explore experience, a restrained financial layout and an easy-to-find paid offer. The six-slot verification, deliberate empty states, groups, community, review timing and admin controls from the prior revision remain. The complete journey, launch strategy and revenue hypotheses are still part of this handoff.

### Welcome: show the product clearly

The welcome screen leads with **Good plans. Better company.** and a compact Friday Friends example: a short conversation followed by an agreed place and time. The preview explains the purpose of Jhamgat before asking the person to get started or join an invitation. It is a static product example, not a live group or an interactive message thread.

There is no character illustration or looping animation. A brief entrance transition introduces the preview once, and reduced-motion preferences remove it. The actions remain available without waiting for the transition. Production should render the content locally, retain readable text at larger font sizes, and respect the platform’s disabled-animation setting.

The remaining café images are illustrative placeholders for fictional venues. Replace these with licensed, verified venue imagery before launch; do not publish generated imagery as a real place photograph.

### Sign-in and verification

“Mobile number” is the field label. A separate **NP +977** segment identifies Nepal and the country code. The input holds only the ten-digit national number, supports mobile numeric entry and platform autofill, and retains the number when the person returns to edit it. This release assumes Nepal numbers; do not show a country picker that cannot work.

The verification screen shows six equal digit slots with one accessible underlying input. This supports full-code paste, one-time-code autofill, ordinary backspace behavior and a single clear screen-reader label. A thin focus treatment identifies the next digit. The user can edit the number without starting an unrelated journey.

| State | User experience | Production requirement |
|---|---|---|
| SMS requested | “Check your messages” with the destination number | Show only after the server accepts the request; handle delayed delivery separately |
| Resend cooling down | “Resend in 0:30”; disabled until zero | Prototype uses 30 seconds; server returns the authoritative next-resend time |
| Resend available | “Resend code” becomes an action | Rate-limit by account/number and relevant abuse signals; do not rely on the button |
| Incorrect code | Inline error; keep the number and entry context | Limit attempts; no public debug-code endpoint |
| Expired code | Explain expiry and allow a new code when eligible | Define code TTL and invalidate superseded challenges |
| Verification complete | Resume the exact invitation or onboarding destination | Bind the challenge to the number and requested session |

The sample code 123456 is strictly local demo behavior. The preview does not implement a live challenge, SMS provider, expiry or abuse protection. Production must not contain a shared verification code. Terms and privacy links need actual published destinations before release.

### Explore: preferences at the moment they help

Explore has two adjacent modes: **Discover** for local starting points and **AI chat** for a planning conversation. Discover keeps a short question field, two editorial suggestions, a place and the next plan. **Preferences** sits inside the composer, where its purpose is clear. It remains optional, editable and independent of private Money records. Production must show the constraints used in an answer and when an individual question overrides a saved preference.

Keep the chosen-area chip visible. Label it as a chosen area unless device location was actually used. Do not invent nearby distance when location is missing.

| Situation | Screen behavior | Next action |
|---|---|---|
| No permission requested | Use the selected area, with no automatic permission sheet | “Use my current location” is optional in the area chooser |
| Permission denied | Keep Explore working; show “Location is off. We’ll use [area].” | Choose another area; explain Settings only if required |
| Device location switched off | Explain the device setting separately from permission | Offer appropriate system settings or manual area |
| Approximate location only | Use an area-level result, avoid precise-distance claims | Manual correction remains available |
| No saved places | “A place for your ‘we should go.’” with a first-place action | Browse or start with Somewhere quiet |
| No active group plan | Omit the sample continuation card in the live empty state | Offer an optional first plan after discovery |
| AI unavailable or allowance exhausted | Preserve the question and keep editorial discovery open | Browse, saved ideas, plans and money remain usable |

The local preview includes separate Location off and Empty shortlist routes. It simulates denial and never requests real device coordinates. The initial sample account includes an existing Friday plan; production must render the no-plan state from real account data.

Ask for permissions in context and continue gracefully after denial. These recommendations follow Android’s guidance on runtime permission requests and explaining access. [Android permission requests](https://developer.android.com/training/permissions/requesting), [Explaining access](https://developer.android.com/training/permissions/explaining-access)

### AI chat: one continuous planning conversation

The AI chat tab has a persistent message field, three useful starter questions and recent conversations. A new question opens a thread; follow-ups remain attached to that thread. History lets the person reopen an existing conversation or begin a fresh one. This is separate from the Chats tab, which holds conversations with friends and groups.

The local prototype stores threads in memory for the current session. It shows previous turns, a latest sample answer and a route back to the conversation history. Resetting or refreshing clears that demo history. All answers are simulated; this is not a Claude connection or evidence that the provider searched current venues.

A successfully generated new answer or follow-up consumes one unit. Reopening history, reading an answer and switching between Discover and AI chat consume none. History and follow-up capability are included on both Free and Plus; a follow-up that generates a new answer still uses the current tier’s allowance. Keep a blocked or failed follow-up attached to its original thread and preserve its draft for retry after the allowance resets, service is restored or an upgrade is verified.

Production needs account-scoped thread storage and access checks, request cancellation, durable message IDs, an idempotent answer link and an explicit clear-history action. The quota service owns metering across devices. Deleting a conversation must not restore spent allowance. Include conversations in the export and deletion design; explain provider retention separately. Never silently attach private group messages, payment proof or Money records to the assistant’s context.

### Premium: visible and specific

**Explore Plus** is directly available in the Discover and AI chat headers, with a second quiet entry on Discover. A subscriber sees a route to subscription management. The offer compares Free and Plus side by side: the paid difference is a larger AI-answer allowance. Chat history, saved places, group plans, bills and financial records stay available on Free.

The `paywallEnabled` switch controls proactive offers to free accounts independently of the allowance row. Hiding allowance counts must not hide the paid offer when that offer is enabled. Conversely, hiding the offer does not disable quota enforcement. A paid account must retain access to subscription management even when new sales are disabled. The full purchase, cancellation and eligibility rules below still apply.

### Two editorial discovery experiences

**Somewhere quiet** becomes a distinct, calm page: a cup illustration, a short promise, two readable options, estimated budgets and the questions that matter before leaving. Do not promise silence or claim measured noise data. A venue’s atmosphere varies by hour. The editorial page uses no AI answer; “Tailor this with AI” clearly enters the metered flow.

**An afternoon out** becomes a three-stop route with an illustrated path, time suggestions, a compact duration/people/budget summary and a clear “Make this our afternoon” action. The route illustration is not a navigable map. Walking times, opening hours, access and entry fees need real checks before live release. The selected template must become an editable itinerary in production; the prototype demonstrates a basic editable plan, not multi-stop route persistence or navigation.

Use short comparison reasons, source/freshness labels and one planning action in AI answers. Add weather-aware alternatives, opening-time checks and transport-aware routes only when reliable provider data and useful error states are ready. Accessibility, dietary and allergen claims require explicit venue confirmation; they should not be inferred from a picture or general language-model knowledge.

### “A little attention” and Money

The attention screen now has a small Updates header, a quiet icon and a larger, lighter headline: **A little attention.** The original supporting sentence stays: **Finish a task, then get back to life.** Section labels and action rows carry the rest of the hierarchy.

Money uses **Shared / Personal** underline tabs and a white canvas. Shared shows **You owe** and **You’ll get back** as two separate amounts directly on the page. They are never combined into a net balance. Add a bill and Get paid are the primary actions; Records sits with the group section. A payment-review row leads into a flat people ledger with initials, aligned figures and clear states. Pending money remains outstanding, and the user must check their bank/wallet before confirming receipt.

Personal uses the same financial typography and row structure: one recorded balance, account rows, a small spending bar and recent records. “Recorded,” “entered by you” and private visibility are explicit. The compact sample bar reflects existing recorded spending against the budget; it is not a new bank-data visualization. All numbers use the existing demo ledger, and transfers still preserve the combined balance. Receiving profiles, split review, external payment handoff, partial payments and recipient confirmation retain their existing behavior.

Acceptance includes zero accidental settlement from app return, correct partial repayments, exact integer-paisa splitting, no balance netting across friends and no private financial data in posts. Visual improvements must not hide uncertain or pending states. The sample ledger must be replaced with account-scoped real records in production.

### Groups: familiar creation and sharing

Chats now has a direct **New group** action. Give the group a name, choose known friends, or start alone and invite later. Creating a group does not require a place, date or bill. The prototype keeps a new group’s messages and plan separate from Friday Friends, with a deliberately empty first conversation.

Invitations use **Share invite link**, **Copy link** and a destination-aware join preview. There is no required typed invitation code. The production action invokes the operating system’s native share sheet, allowing the person to choose WhatsApp, Messages or another installed app. The browser preview explains this handoff and copies only a local preview URL; it does not send a message or issue a real token.

Use opaque, revocable invitation tokens and an explicit admin policy for expiry and join approval. Show inviter and safe group context before sign-in; never expose old messages, contact lists, bills or receiving details publicly. Preserve the token through authentication, and revalidate it before joining. An expired or reset token must fail safely. Joining does not assign historical expenses. Reset links, remove members and approve requests are production requirements, not completed mock controls.

WhatsApp provides a useful behavioral reference for shareable invitations with admin control over who can join. Jhamgat should retain its own group, history and consent rules. [Meta: WhatsApp group controls](https://about.fb.com/news/2023/03/new-groups-features-on-whatsapp/)

### Community: friends plus circles

Keep the tab name **Community**. The proposed structure is **Friends / Circles / Saved**. It gives ordinary posts a place while keeping broader discussions understandable.

| Space | Purpose | Audience and behavior |
|---|---|---|
| Friends | Everyday updates, questions, place tips and outing recaps | Author explicitly selects Friends; place is optional |
| Circles | A shared interest such as Patan Coffee Club | Named membership, rules and discussions; join before posting |
| Group chat | Organizing with an existing group | Messages, plans and bills stay together |
| Saved | Private return to useful posts | Saving does not republish a post |

Do not require every post to sell a place or become a plan. Keep a contextual “Make a plan here” action when a location makes it useful. Start with text and the existing safe media pipeline; expand polls, rich media or public discovery only after the moderation workload is understood.

The preview demonstrates optional-place posting, selecting a named audience, a member-only circle, a local comment and a circle post that does not appear in Friends. These are UI state demonstrations; production access control must check membership for reads, comments, media, notifications and links. A private group post must not appear on a friend-only feed for non-members. Add report/block at the post and comment level, clear circle rules, moderator permissions, rate limits and removal/appeal handling before a real circle pilot. Do not infer that demonstration member counts or conversations are live.

Seed a small number of opt-in circles with clear hosts. Measure useful replies and plans created from posts, alongside report rates and repeat visits. Avoid engagement incentives that reward harassment, copying, spam or endless scrolling.

### Friends’ location: choose arrival status first

The first release should offer **Not set / On my way / Arrived** inside a plan. The person intentionally chooses a status; this shares no GPS coordinates. The preview demonstrates this lower-friction option and an illustrative meeting point.

Do not add a public map of friends or persistent background tracking. If live location is later validated, it needs a separate explicit opt-in, plan-member audience, short duration (a proposed 15/30/60-minute choice), a persistent sharing indicator, automatic expiry and a prominent **Stop sharing** action. The user chooses the duration; plan completion, removal from the group or revocation must end access. Never start sharing because someone tapped Going or opened Community. Do not retain a location history for advertising or expose precise location to a public circle. Apply age-appropriate privacy defaults and a separate safeguarding review before offering precise sharing to minors. Live location is a future specification, not a working capability of this prototype.

### Admin: visibility is separate from enforcement

These fields are now demonstrated in the admin preview. Every setting must be backed by a server-owned, versioned policy before production; browser storage in this prototype is only for review.

| Setting | Proposed default | Meaning |
|---|---|---|
| `showAllowance` | true | Show the proactive allowance entry in Discover, AI chat, answers and Profile; independent of Plus offers |
| `showAllowanceCount` | true | Show remaining/total counts; off uses “About your Explore plan” |
| `freeLimit` | 5 | Successful answers per authenticated free account, per period |
| `freeWindow` | week | Day/week/month reset; Asia/Kathmandu, Monday for weekly |
| `plusLimit` | 50 | Illustrative paid-cycle allowance; honor purchased promises |
| `paywallEnabled` | true | Show optional Plus entry points and upgrade offers to free accounts; independent of allowance visibility |
| `aiEnabled` | true | Operational service switch; an outage is not personal exhaustion |
| Individual override | none | Account ID, free answer limit, expiry and reason |

**Important precedence:** service availability → verified paid entitlement or active free account override → free default → used/reserved answers. Visibility flags never change that calculation. Hiding the entry does not make AI unlimited. Once a user attempts an exhausted request, explain the actual limit and exact reset time even when proactive counts are hidden. Keep the question, provide free continuation, and offer Plus only when the offer is enabled.

An override changes the allowance for one account, not a device or all members of its groups. The admin editor demonstrates demo-bikash, demo-asha and demo-riya; the current app account is demo-bikash. An override uses the normal free reset window and does not alter a paid subscriber’s contract. Example: 2 answers used out of 5; raising this account to 9 leaves **7**, not 9. Hiding the count leaves 7. On expiry, falling back to 5 leaves 3 in that same period. If usage already exceeds the fallback limit, remaining is zero until reset; do not delete answers or invent a charge.

Save override account, limit, expiry in UTC, reason, actor, policy version and before/after values. Render expiry in the admin’s labeled local time. The preview accepts 1–100 answers for a free policy/override; the production range is a controlled business decision. Add a separate permission for account overrides and make support access auditable. Remove draft override and Publish are distinct actions. Do not encode a person’s phone number into shareable analytics events.

Server metering must atomically reserve capacity across simultaneous requests and devices. Consume once after a successful delivered result, refund/release failed reservations and use an idempotency key for retries. AI provider cost controls remain separate from user quotas. Policy changes must not erase used counts. The local demo preserves counts when limits, visibility and overrides change; changing its free period changes the demo bucket. **Production period changes need a scheduled migration** so switching day/week/month cannot accidentally grant fresh usage. Lowering paid promises must wait until the applicable renewal and meet store/product disclosure requirements.

Retain the review timing, billing and service safeguards below. No paywall should appear in sign-in, invitation acceptance, debt review, repayment confirmation, account deletion or a support conversation.

### Review timing stays experience-based

Request the native store review on a calm return to Explore after enough real use. Proposed defaults remain account age 7 days, 2 completed outings and 120 days between attempts. Eligibility must not depend on a favorable opinion, payment amount, purchase or positive support response. Do not interrupt OTP, an AI answer, a payment dispute or a group invitation. Product feedback remains available separately without gating the store review. Admin can disable requests, with conservative lower bounds; Google controls whether the native sheet actually appears. [Google Play in-app review](https://developer.android.com/guide/playcore/in-app-review)

### Implementation order and limits of this delivery

1. Ship the low-risk visual and authentication refinements with real device accessibility checks.
2. Add server-enforced usage policy, idempotent metering, visibility controls and audited account overrides; then connect the existing admin portal.
3. Preserve independent groups, destination-aware invite links and audience-safe posts while polishing Money against real balances.
4. Pilot one or two moderated interest circles. Test arrival statuses before considering precise live location.
5. Validate store eligibility, subscription economics and native review integration before enabling offers or requests.

This delivery edits the local design prototype and its handoff documents. Production Flutter screens, backend endpoints, real admin configuration, SMS, live maps, subscriptions and precise location sharing are not implemented by these mockup changes. The complete screen atlas includes all routes and continuation views, with detailed launch/revenue and implementation research afterward.

---

## 1. Visual direction: fresh, local and assured

### The selected palette

| Role | Color | Use |
|---|---|---|
| Primary teal | #087F73 | Main actions, active navigation, links and the Jhamgat mark |
| Deep ink | #182B2C | Headlines and important text on light surfaces |
| Paper | #FFFFFF | Main app canvas; most task screens |
| Quiet surface | #F4F7F6 | Secondary containers and form fields |
| Finance ink | #232323 | Neutral financial controls and typography; key amounts use #17201C |
| Finance divider | #E5E5E5 | Underline tabs and ledger separation |
| Soft mint | #E7F5F1 | Selection, supporting actions and calm confirmations |
| Fresh lime | #D9F279 | Limited supporting accent on retained editorial screens; dark text only |
| Warm coral | #EF8966 | Small attention accents; not body text or payment status alone |
| Slate | #5C6D6D | Supporting text on light surfaces |
| Divider | #E2E8E6 | Borders, rows and quiet separation |

A cobalt-led direction was considered for sharper technology positioning, but would weaken continuity with Jhamgat’s existing mark. An all-coral direction would be sociable but too dominant across money tasks. Teal with small lime and warm accents offers the best balance for this product. These are design judgments, to validate with users rather than claim as universal color psychology.

Manrope gives discovery and social screens a contemporary, compact character; retain the custom Jhamgat wordmark. Money uses the platform sans-serif with tabular figures and moderate weights. Headlines have tight but readable spacing. Body text uses a comfortable line height. Use a Nepali-capable system fallback; test Devanagari shaping and dynamic font sizes on real Android devices. Do not force Latin metrics onto Nepali text.

### The details that make it feel designed

- **Explore:** Discover and AI chat are clear neighboring modes. A light composer, restrained starter rows and contextual preferences keep the first task obvious. Explore Plus is visible without a large promotional banner.
- **Chats:** familiar rows and conversation bubbles, with a distinct plan card and one actionable bill reminder. Avoid making every message look like a dashboard tile.
- **Community:** familiar friend posts and member-only interest circles. Visible authors and audiences, optional place references, and lightweight discussions.
- **Money:** a flat white ledger, neutral financial controls, initials, aligned amounts and a visible payment-review row. Shared and Personal are underline tabs. Personal balances are explicitly recorded rather than live bank funds.
- **Forms:** persistent labels, predictable fields and a single primary action. Save decorative shapes for discovery, not payment confirmation.
- **Navigation:** white bottom bar, clear labels and a restrained active indicator. Profile and settings stay behind the avatar.

Use an 8-point spacing system with 4-point adjustments, restrained 7–13 px corners in the revised surfaces, and 44–48 dp minimum touch targets in the Flutter build. The browser prototype is a review artifact; device text scaling and touch targets still require platform testing. Use 4.5:1 contrast for normal text and 3:1 for large text and essential non-text controls as acceptance targets. Some pale accents are decorative only. Motion should be brief and functional, with reduced-motion support.

Google’s Material 3 Expressive research is useful background for using hierarchy, shape and color deliberately; the Jhamgat direction is a product-specific interpretation, not a copy of another app. [Google Design research](https://design.google/library/expressive-material-design-google-research)

## 2. Explore: help a group decide

A blank chatbot asks people to invent a task. Jhamgat should offer a concrete local starting point and make the answer easy to act on.

| Capability | Product behavior | Release priority |
|---|---|---|
| A question with constraints | Accept area, group size, budget, food needs and time in natural language; expose understood constraints for correction | Core |
| Optional preferences | Budget, dietary preference, transport and access needs; editable per outing; never infer budget from private financial data | Core |
| Three-place comparison | Compare estimated cost, atmosphere and group fit; show unknown opening/access data clearly | Core, with provider validation |
| Short afternoon itinerary | Two or three realistic stops, approximate duration, budget and editable time; distinguish editorial templates from new AI generation | Core editorial templates; generated routes later |
| Browse without AI | Categories, manual location, filters and saved references remain usable after AI allowance exhaustion | Core |
| AI chat and history | Start a planning thread, follow up in context and reopen it without another charge; preserve the question after a failure or limit | Core |
| A useful continuation | Resume an existing plan or saved place without starting a new AI request | Core |
| Share a shortlist | Let a group vote on a small set of places; organizer confirms the final choice | Next after pilot evidence |
| Group-fit preferences | Members voluntarily contribute dietary/access constraints to one plan; sharing is explicit | Later, after privacy and adoption testing |
| Freshness-aware decisions | Display source, checked time and uncertain fields. A suggestion is not a reservation | Production requirement |
| Voice, long trips, bookings | Add only after the short outing works reliably | Defer |

The mock includes Discover and AI chat modes, per-session conversation history, a place comparison, a three-stop Patan template and editable preferences. These are local demonstrations. A real itinerary must use permitted current map/route data; do not invent walking time, availability, safety or accessibility. Prefer a short answer with two or three choices to a long travel article.

If the user asks “under NPR 800, vegetarian, four people,” show those constraints above the shortlist. If a venue’s seating or dietary handling is uncertain, say so and offer a verified contact route. Do not claim to reserve, order or pay unless an actual authorized integration exists.

Editorial routes do not consume an AI answer. A new AI request to tailor one does. Keep sponsorship visibly labeled, and exclude private chat, payment proof and money diary data from recommendation prompts by default. The original platform research explains the remaining Maps grounding, attribution, storage and cost checks.

## 3. Free answers and Explore Plus

### A simple proposal to test

**Free: 5 successful AI answers per week. Plus: 50 per subscription month.** These are configurable pilot values, not an established business model. One successful new answer or follow-up consumes one unit. Reading an existing answer, reopening AI chat history, browsing, saving, planning, messaging friends, splitting and confirming repayments consumes none. Both tiers can use follow-up questions; each successful new AI answer is counted. Only the larger AI allowance is paid in this proposal.

The mockup uses **NPR 199/month as an illustrative price**. Do not launch that price with those limits without validating unit economics and store eligibility. At the original report’s illustrative $0.107 per discovery session, 50 fully used sessions would cost $5.35 before support, SMS, taxes or store costs. A price test and an allowance test must therefore be evaluated together; cheaper permitted workloads, fewer tool calls or different limits may be necessary.

Measure cost per successful answer, cost per completed plan, free-to-paid conversion, allowance exhaustion, paid allowance utilization, cancellations and refunds. Calculate the maximum sustainable allowance from actual net receipts and measured high-percentile costs, not just average token usage. The server needs a hard monetary ceiling even if the customer has credits left.

### Where the offer appears

1. **Before use:** an optional “5 of 5 answers left this week” row near the composer opens a plain-language usage screen. Admin can hide the row or its counts without changing enforcement.
2. **One answer left:** when counts are enabled, change the row to “1 answer left this week.” Avoid an interrupting modal.
3. **The next request after exhaustion:** keep the question, explain the exact allowance and reset date, then offer “More answers with Explore Plus” and “Keep browsing for free.” Do not discard the question.
4. **Voluntary discovery:** Explore Plus is visible in Discover and AI chat while offers are enabled, with an additional entry on Discover and allowance/subscription routes in Profile. Its visibility is independent of the allowance row. Do not show offers during sign-in, invitations, billing, repayment, disputes or account deletion.
5. **A Plus user reaches their own limit:** show the reset date and free browsing. Do not offer the same plan again or imply “unlimited” usage.

For free weekly allowances, reset Monday at 00:00 Asia/Kathmandu; daily and monthly alternatives can be configured. Use the server’s clock and return the exact reset timestamp. Paid monthly allowances follow the verified subscription cycle, including month-end date handling. Changing the free period must have a migration rule; it must not accidentally grant every account a fresh allowance. Honor a paid subscriber’s promised allowance through the current paid cycle.

### What a unit means

Define a successful answer as a completed, valid response delivered and durably stored for the user, within the permitted feature scope. One request may make bounded provider/tool calls, but those do not individually become surprise customer charges. Failed provider calls, invalid requests, safety refusals and canceled work before a delivered answer do not consume an answer. If a network retry retrieves an already delivered answer, return the same result and charge once.

An unclear question can receive a simple deterministic clarification without spending a unit. If a follow-up invokes the AI to generate a new answer, tell the user it counts. Do not silently change this definition by model or cohort.

### Purchase and lifecycle

Use one easy-to-understand monthly plan initially. A Free / Plus comparison makes the paid difference explicit: more AI answers. The offer shows included allowance, actual localized store price, billing period, renewal, cancellation and whether there is a trial before checkout. This concept has **no trial**, no annual preselection and no fabricated discount. Provide free continuation, restore purchases and subscription management.

The mock demonstrates canceled, pending and simulated verified purchases, restoration and cancellation of renewal while retaining access through the displayed date. Production must also handle grace period, account hold, expiry, revocation/refund, purchase ownership and out-of-app changes using verified store state. A return from checkout is not proof of payment. [Subscription lifecycle](https://developer.android.com/google/play/billing/subscriptions), [Play subscription configuration and disclosure](https://support.google.com/googleplay/android-developer/answer/140504)

Google’s current country table lists Nepal developer registration as supported and merchant registration as unsupported. The actual developer entity and payments profile remain unverified. Resolve the applicable eligible setup before enabling sale; a local wallet transfer for friends is not a substitute for compliant billing of digital AI access. Until the setup is resolved, keep paid checkout disabled in production and use an honestly labeled availability/interest screen if useful. The local checkout is explicitly a preview. [Registration table](https://support.google.com/googleplay/android-developer/answer/9306917?hl=en), [Payments policy](https://support.google.com/googleplay/android-developer/answer/9858738?hl=en)

## 4. When to ask for an app review

**Recommended moment:** a user who has been registered for at least 7 days and participated in at least 2 completed outings returns to Explore after finishing their task. An outing counts once per distinct plan after its end time and a member action such as RSVP plus organizer completion; do not use AI message count or app opens as a substitute. A standalone bill can count as a separate experienced workflow in a later experiment, with an explicit definition.

Use a calm return to Explore, after navigation and layout settle. Never interrupt typing, a receipt scan, an invitation, a payment handoff or confirmation, an open dialog, or a purchase. Defer until a neutral idle moment. This scheduling is based on task state, not whether someone expressed a favorable opinion. Users who report issues remain eligible under the same experience rules.

The proposed application cooldown is **120 days between attempts**, configurable upward or down to a product guardrail of 90 days. These are Jhamgat recommendations, not Google’s quota. Do not request again during the same session or immediately after a subscription offer. Store the last attempt across devices. An app version update must not reset that history.

Call the native Play review flow without a custom satisfaction question, incentive, star selector or overlay. Google determines whether its sheet appears, and the app cannot reliably infer that a review was submitted. A Profile “Rate Jhamgat on Google Play” action should open the listing directly because a button that requests the quota-limited native flow could appear broken. [Google Play in-app review guidance](https://developer.android.com/guide/playcore/in-app-review)

The prototype includes a **review-timing inspector**, clearly labeled as a design tool. It demonstrates eligibility and cooldown; it deliberately does not imitate a store-owned rating form. Private product feedback is a separate option available to everyone, regardless of sentiment or subscription status. No chat history, bank proof or money diary is attached automatically.

Collect `review_request_attempted` and subsequent normal product engagement. Do not record invented `review_submitted` events. Review quantity is a supporting measure, not the primary success metric. Use feedback categories and core-task completion to guide improvements.

## 5. Admin controls that change behavior safely

The desktop preview is available from the prototype sidebar. It lets an admin draft, preview, publish locally, export and reset a configuration. Its history records before/after values and a reason. Only local demo configuration persists in browser storage; no real customer allowance or production setting changes.

| Area | Example controls | Production owner and guardrail |
|---|---|---|
| Free AI | Limit, reset period, rollout cohort | Server quota policy; changes versioned and migration explicit |
| Paid AI | Allowance, store product mapping, feature entitlement | Verified entitlement service; preserve existing paid-cycle promises |
| Offers | Offer availability and entry points | Disable purchase until eligibility, product details and verification work |
| AI operations | Enable/pause, total daily spend, tool cap, timeout | Server reservation and cost accounting; pause means service issue, not user limit |
| Reviews | Enabled, minimum age, completed outings, cooldown | Experience rules plus native store restrictions; no sentiment targeting |
| Experiments | Cohort, start/end dates, exclusion rules | Stable assignment, reproducible analysis and easy rollback |
| Audit | Actor, reason, diff, version, effective date and rollback | Immutable server records and role-based access |

The current desktop mock implements the first five areas as form and copy previews, plus a local change history. It does not implement production roles, a real spend meter, two-person approval, scheduling or experiment assignment. Those are specified here for the production admin panel. The app preview reads the saved configuration; serve the folder from one local origin for reliable cross-tab synchronization.

Billing price, currency, tax display and subscription renewal terms come from the store product details. Do not let an arbitrary admin text field overwrite the price shown to customers. Admin copy must not conceal a materially different billing period or allowance. Use stable product IDs and approved localizations.

### Server contract for implementation

- `GET /explore/usage` returns tier, policy version, used, reserved, remaining, period start, reset timestamp, availability and store offer references. The client renders this state; it does not decide eligibility.
- `POST /explore/questions` requires an account-scoped idempotency key. In one atomic transaction, check entitlement, concurrency, quota and cost availability, then reserve a unit. Do not use count-then-later-insert logic.
- On a valid stored result, mark the reservation consumed and attach the result ID. On provider failure, release it. Retry with the same key returns the prior request state. Reconcile abandoned reservations with a lease and provider/result status; never blindly refund a delivered answer.
- A paid purchase is verified on the backend against the correct package, product and purchase token. Associate ownership safely, acknowledge in time and process store lifecycle notifications idempotently. Synchronize refunds, revocation and expiration.
- Use separate outcomes for `ALLOWANCE_EXHAUSTED`, `AI_PAUSED`, `PROVIDER_UNAVAILABLE`, `REQUEST_IN_PROGRESS` and `ENTITLEMENT_PENDING`. The UI already illustrates the relevant distinctions.
- Read a versioned configuration at request admission. A new config must not change the result midway through a reserved request. Keep a rollback pointer and a planned activation time.
- Bound calls, retries, tokens, concurrent work and estimated monetary reservation. Settle estimates against actual usage and alert on discrepancies. Manual browse also has provider costs and rate limits; free means no AI credit charge, not infinite infrastructure.

### Review eligibility service

Keep account age, qualifying outing IDs and last request attempt on the server. Atomically record an attempt before the app calls the native flow, so multiple devices cannot request together. Track app lifecycle to avoid prompting during background transitions or active work. If the API fails or suppresses the sheet, do not loop or show a replacement modal. Keep the direct store listing action available independently.

Admin guardrails are also server-side: a browser user cannot set a negative allowance, bypass a stop switch or change a real subscription by editing local storage. Sensitive production changes need authenticated permissions and an audit trail. The mock’s reset and role-switch controls are strictly design tools.

## 6. Rollout and acceptance

Retain the original 10-group, then 30-group Kathmandu Valley pilot and venue revenue experiments. Add this sequence:

1. Validate the new visuals with five organizers and five invited friends. Ask them to find a place, create a plan and locate a pending repayment without coaching. Include at least two Nepali-language sessions and low-end Android devices.
2. Ship usage metering invisibly first. Observe successful-answer distribution, provider cost and repeated questions before choosing the launch allowance.
3. Introduce a visible free allowance, with precise resets and free fallback. Check whether the restriction reduces completed plans or repeat groups.
4. Test the offer only after store eligibility, truthful price details, server verification and unit economics pass. Existing financial records remain free throughout.
5. Enable reviews for a small cohort using experience and cooldown rules. Measure accidental interruptions and complaints, not only rating volume.
6. Expand only if the original money-integrity, task-completion and repeat-use gates still hold.

### Essential production checks

- Two simultaneous requests with one answer remaining result in one admitted request, not two consumed answers.
- A timed-out request that actually completed cannot be charged twice or refunded incorrectly on retry.
- One account on two devices has one shared allowance and one review-attempt history.
- Weekly reset, subscription anniversary and month-end boundaries work in Nepal time; local clock changes do not bypass limits.
- Provider outage uses no customer credit and does not trigger a subscription offer.
- Pending, canceled, refunded and expired purchases never create a false paid entitlement; cancellation retains valid paid-through access.
- Config changes and rollback preserve in-flight work and existing paid promises.
- All 68 routes, large text, keyboard focus and screen readers work on target devices; no label relies on color alone.
- Reopening history uses no answer; each delivered follow-up uses exactly one. Failed or blocked follow-ups preserve the correct thread and draft.
- Allowance visibility and offer visibility work independently; paid subscription management remains reachable when new offers are disabled.
- A recipient must still explicitly confirm repayment. Monetization does not change money math, ownership or privacy.

Browser checks in this handoff cover the local demonstration, including responsive rendering and important interaction paths. They do not certify production billing, API quotas, store reviews, accessibility or payment integrations. The implementation order and known source risks remain in the original product handoff and research appendix.

## Delivery map

- **Interactive app:** all 68 mobile routes, journey notes and local state transitions.
- **Screen collection:** updated visual overview and direct links to every route.
- **Visual direction:** palette, typography and key destination previews.
- **Admin prototype:** configurable free/paid limits, review timing, pause/cost controls, local publishing and export.
- **Complete PDF handoff:** this revision, the approved product and launch strategy, every mobile screen with continuation views, desktop admin views, recovery states and the implementation/market/platform research.

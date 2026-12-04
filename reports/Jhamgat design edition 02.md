# Jhamgat / Design edition 02

**Visual system, richer Explore, subscriptions, review timing and admin controls**  
3 December 2026 · Design proposal and local interactive prototype

## A more distinctive Jhamgat

Keep the approved product: **Explore → make a plan → chat → split → confirm repayment → go again.** The four destinations remain Explore, Chats, Community and Money. This revision changes the visual language and adds a clear model for paid AI use, feedback and operational controls.

The design now leads with confident typography, white space and one recognizable teal. Explore feels like an invitation to get out; Community reads like a local recommendation; Money presents quiet, precise records. The same generic card treatment no longer carries every experience. The Jhamgat logo and existing illustrated avatars remain familiar anchors.

The previous cream, sage and serif direction is superseded. The new mockup contains **57 mobile screen routes**, additional recovery states, a desktop configuration preview and a visual direction board. All people, balances, venues and transactions are sample data. The café photograph is an illustrative concept image, not evidence of a real venue. The prototype has no live AI, banking, Play Billing, SMS or production-admin connection.

## 1. Visual direction: fresh, local and assured

### The selected palette

| Role | Color | Use |
|---|---|---|
| Primary teal | #087F73 | Main actions, active navigation, links and the Jhamgat mark |
| Deep ink | #182B2C | Headlines, important text and the Explore composer |
| Paper | #FFFFFF | Main app canvas; most task screens |
| Quiet surface | #F4F7F6 | Secondary containers and form fields |
| Soft mint | #E7F5F1 | Selection, supporting actions and calm confirmations |
| Fresh lime | #D9F279 | A small expressive brand accent; dark text only |
| Warm coral | #EF8966 | Small attention accents; not body text or payment status alone |
| Slate | #5C6D6D | Supporting text on light surfaces |
| Divider | #E2E8E6 | Borders, rows and quiet separation |

A cobalt-led direction was considered for sharper technology positioning, but would weaken continuity with Jhamgat’s existing mark. An all-coral direction would be sociable but too dominant across money tasks. Teal with small lime and warm accents offers the best balance for this product. These are design judgments, to validate with users rather than claim as universal color psychology.

Manrope gives headings a contemporary, compact character; retain the custom Jhamgat wordmark. Headlines use a strong weight and tight but readable spacing. Body text uses moderate weight and a comfortable line height. Use a Nepali-capable system fallback; test Devanagari shaping and dynamic font sizes on real Android devices. Do not force Latin metrics onto Nepali text.

### The details that make it feel designed

- **Explore:** one bold opening, one dark composer and a compact allowance line. A small lime “go together” mark adds personality. The place photograph has a job: help someone imagine the outing.
- **Chats:** familiar rows and conversation bubbles, with a distinct plan card and one actionable bill reminder. Avoid making every message look like a dashboard tile.
- **Community:** an editorial local feature, a visible author and a useful tip. Warm photography supports the recommendation; reaction counts do not become the headline.
- **Money:** stronger number hierarchy, separate warm “you owe” and mint “you’ll get back” summaries, with words and icons repeating the meaning. Personal balances remain explicitly recorded rather than live bank funds.
- **Forms:** persistent labels, predictable fields and a single primary action. Save decorative shapes for discovery, not payment confirmation.
- **Navigation:** white bottom bar, clear labels and a restrained active indicator. Profile and settings stay behind the avatar.

Use an 8-point spacing system with 4-point adjustments, 12–18 px surface corners and 44–48 dp minimum touch targets in the Flutter build. The browser prototype is a review artifact; device text scaling and touch targets still require platform testing. Use 4.5:1 contrast for normal text and 3:1 for large text and essential non-text controls as acceptance targets. Some pale accents are decorative only. Motion should be brief and functional, with reduced-motion support.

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
| A useful continuation | Resume an existing plan or saved question; preserve work after a failure or limit | Core |
| Share a shortlist | Let a group vote on a small set of places; organizer confirms the final choice | Next after pilot evidence |
| Group-fit preferences | Members voluntarily contribute dietary/access constraints to one plan; sharing is explicit | Later, after privacy and adoption testing |
| Freshness-aware decisions | Display source, checked time and uncertain fields. A suggestion is not a reservation | Production requirement |
| Voice, long trips, bookings | Add only after the short outing works reliably | Defer |

The mock includes a place comparison, a three-stop Patan template and editable preferences. These are local demonstrations. A real itinerary must use permitted current map/route data; do not invent walking time, availability, safety or accessibility. Prefer a short answer with two or three choices to a long travel article.

If the user asks “under NPR 800, vegetarian, four people,” show those constraints above the shortlist. If a venue’s seating or dietary handling is uncertain, say so and offer a verified contact route. Do not claim to reserve, order or pay unless an actual authorized integration exists.

Editorial routes do not consume an AI answer. A new AI request to tailor one does. Keep sponsorship visibly labeled, and exclude private chat, payment proof and money diary data from recommendation prompts by default. The original platform research explains the remaining Maps grounding, attribution, storage and cost checks.

## 3. Free answers and Explore Plus

### A simple proposal to test

**Free: 5 successful AI answers per week. Plus: 50 per subscription month.** These are configurable pilot values, not an established business model. One successful new answer or follow-up consumes one unit. Reading an existing answer, browsing, saving, planning, chatting, splitting and confirming repayments consumes none.

The mockup uses **NPR 199/month as an illustrative price**. Do not launch that price with those limits without validating unit economics and store eligibility. At the original report’s illustrative $0.107 per discovery session, 50 fully used sessions would cost $5.35 before support, SMS, taxes or store costs. A price test and an allowance test must therefore be evaluated together; cheaper permitted workloads, fewer tool calls or different limits may be necessary.

Measure cost per successful answer, cost per completed plan, free-to-paid conversion, allowance exhaustion, paid allowance utilization, cancellations and refunds. Calculate the maximum sustainable allowance from actual net receipts and measured high-percentile costs, not just average token usage. The server needs a hard monetary ceiling even if the customer has credits left.

### Where the offer appears

1. **Before use:** a quiet “5 of 5 answers left this week” row near the composer. It opens a plain-language usage screen.
2. **One answer left:** change the row to “1 answer left this week.” Avoid an interrupting modal.
3. **The next request after exhaustion:** keep the question, explain the exact allowance and reset date, then offer “More answers with Explore Plus” and “Keep browsing for free.” Do not discard the question.
4. **Voluntary discovery:** Profile → Explore Plus & allowance. Do not show the offer during sign-in, invitations, billing, repayment, disputes or account deletion.
5. **A Plus user reaches their own limit:** show the reset date and free browsing. Do not offer the same plan again or imply “unlimited” usage.

For free weekly allowances, reset Monday at 00:00 Asia/Kathmandu; daily and monthly alternatives can be configured. Use the server’s clock and return the exact reset timestamp. Paid monthly allowances follow the verified subscription cycle, including month-end date handling. Changing the free period must have a migration rule; it must not accidentally grant every account a fresh allowance. Honor a paid subscriber’s promised allowance through the current paid cycle.

### What a unit means

Define a successful answer as a completed, valid response delivered and durably stored for the user, within the permitted feature scope. One request may make bounded provider/tool calls, but those do not individually become surprise customer charges. Failed provider calls, invalid requests, safety refusals and canceled work before a delivered answer do not consume an answer. If a network retry retrieves an already delivered answer, return the same result and charge once.

An unclear question can receive a simple deterministic clarification without spending a unit. If a follow-up invokes the AI to generate a new answer, tell the user it counts. Do not silently change this definition by model or cohort.

### Purchase and lifecycle

Use one easy-to-understand monthly plan initially. The offer shows included allowance, actual localized store price, billing period, renewal, cancellation and whether there is a trial before checkout. This concept has **no trial**, no annual preselection and no fabricated discount. Provide free continuation, restore purchases and subscription management.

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
- All 57 routes, large text, keyboard focus and screen readers work on target devices; no label relies on color alone.
- A recipient must still explicitly confirm repayment. Monetization does not change money math, ownership or privacy.

Browser checks in this handoff cover the local demonstration, including responsive rendering and important interaction paths. They do not certify production billing, API quotas, store reviews, accessibility or payment integrations. The implementation order and known source risks remain in the original product handoff and research appendix.

## Delivery map

- **Interactive app:** all 57 mobile routes, journey notes and local state transitions.
- **Screen collection:** updated visual overview and direct links to every route.
- **Visual direction:** palette, typography and key destination previews.
- **Admin prototype:** configurable free/paid limits, review timing, pause/cost controls, local publishing and export.
- **Complete PDF handoff:** this revision, the approved product and launch strategy, every mobile screen with continuation views, desktop admin views, recovery states and the implementation/market/platform research.

The product is ready for design review and implementation planning. The production app still needs the release work and validation described in these documents.

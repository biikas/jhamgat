# Jhamgat platform readiness and trustworthy UX

Research checked 2 December 2026. Primary sources only. Facts below describe the linked documentation on this date; recommendations are explicitly identified as design or implementation judgments. This is a product-design input, not a determination of Jhamgat's regulatory status. No production settings, accounts, or app code were changed.

## 1. How should Claude and Google Maps support a useful, affordable discovery journey?

### Takeaway

Use AI to help a group decide and form a plan, with source-linked place information and explicit uncertainty. Google now documents a specific LLM grounding route; ordinary Places API content should not be treated as unrestricted material for a permanent AI database.

### Cited Findings

- Google's general terms restrict extracting/storing Maps content and creating derived content; they prohibit using it to train, test, validate, or improve AI models. Service-specific exceptions matter, so “Google Maps + Claude” alone does not establish a permitted implementation. — [Google Maps Platform terms, §3.2.3](https://cloud.google.com/maps-platform/terms)
- Current non-EEA service terms explicitly permit **Maps Experience Agent Tools** to ground an LLM, subject to source links and other conditions. Grounded output has specific caching exceptions: up to 30 days for evaluation/display optimization and up to two years in a user's chat history. Model training remains prohibited; Google's output must remain distinguishable. The customer's billing address determines the EEA/non-EEA terms, not simply the app audience. — [Service-specific terms, §10 and applicability](https://cloud.google.com/maps-platform/terms/maps-service-terms)
- Agent-tool sources must immediately follow their supported generated content and be reachable within one interaction. Developers must check the LLM's data handling: Google content must not be cached/stored by or used to improve the chosen LLM contrary to Maps terms. Pro options include more than five places, extended review/menu details, and traffic-aware routing. — [Maps Experience agent tools](https://developers.google.com/maps/ai/maps-experience-agent-tools)
- Places attribution is required even outside a map. For new implementations, use “Google Maps” attribution. Photos and reviews need the specified author/source treatment. Google's supplied AI summaries require their disclosure text and associated reporting/reference links. Place IDs may be stored under the documented exception; this does not allow unrestricted storage of full results or reviews. — [Places policies and attribution](https://developers.google.com/maps/documentation/places/web-service/policies)
- Places (New) requires explicit field masks; Google advises against `*` in production because it can increase cost and latency. — [Choose fields](https://developers.google.com/maps/documentation/places/web-service/choose-fields)
- Requested fields affect the SKU: `rating`, `priceLevel`, `priceRange`, and `currentOpeningHours` are Enterprise fields; reviews and review summaries are Enterprise + Atmosphere. A visually small “open now / rating / budget” card can therefore change the bill. — [Place data fields and SKU mapping](https://developers.google.com/maps/documentation/places/web-service/data-fields)
- Global pay-as-you-go examples in USD per 1,000 billable events, initial paid tier: Maps Grounding Essentials $7 (10,000 monthly free events); Maps Grounding Pro $14 (5,000 free); Text/Nearby Search Pro $32 (5,000 free each); Place Details Pro $17 (5,000 free); Place Details Enterprise $20 (1,000 free); Text Search Enterprise $35 (1,000 free). Volume, subscription, tax, and negotiated conditions may differ. — [Google's global pricing table](https://developers.google.com/maps/billing-and-pricing/pricing)
- Current Claude API documentation lists `claude-haiku-5-5` and `claude-sonnet-5-5`; do not assume a remembered model identifier or an old configuration remains valid. — [Claude model IDs](https://platform.claude.com/docs/en/models/overview)
- Current standard API prices per million tokens: Sonnet 5.5 input $2/output $10; Haiku 5.5 input $0.10/output $0.50 for prompts of at most 100,000 tokens, with higher rates above that threshold. Cache pricing is separate. — [Anthropic pricing](https://claude.com/pricing)
- Anthropic provides organization/workspace spend and rate controls. A spend-cap response is distinct from a temporary throttling response; retry loops cannot restore a spent budget. — [Claude limits](https://platform.claude.com/docs/en/api/rate-limits)

### Inferences

- **Product recommendation:** First screen: “What are we doing?” with three practical actions, such as “Find a place”, “Plan with friends”, and “Split a bill”. A natural-language composer is useful, but do not make typing the only way to start. Ask for city, group size, budget, and time only when relevant.
- **Architecture recommendation:** Evaluate Maps Experience Agent Tools for source-grounded answers. Alternatively, use Claude for intent/planning and render ordinary Places results as separately attributed cards, with the exact data path and permitted use reviewed. Do not simply persist raw reviews in chat logs, analytics, embeddings, or model-provider caches.
- **Recommendation:** Each discovery result should distinguish verified provider facts from Jhamgat/user inputs and estimates. Use “Price estimate”, “Hours unavailable”, or “Check with venue” when appropriate; never fabricate a venue's current prices, availability, accessibility, or opening status.
- **Cost recommendation:** Show three to five results; load detail and photos when selected; bind fields to actual visible components. Enforce tool-call limits in server code, not solely in model prompts. Avoid an open-ended loop that searches every time the model reflects.
- **Illustrative arithmetic, not a forecast:** At the cited rates, one 3,000-input/1,000-output-token turn costs $0.0008 on Haiku or $0.016 on Sonnet before caching, tool calls, and other charges. Adding one $0.007 Grounding Essentials request yields $0.0078/$0.023 at initial marginal paid rates. Real conversations may make several calls and send longer context. Model total cost per completed plan, not cost per message.
- **Launch guardrails recommendation:** Route routine intent extraction to the cheaper evaluated model; reserve stronger reasoning for multi-constraint plans. Cap output, history, calls, retries, and per-account/day usage; add a project spend ceiling and daily alert. Preserve manual search and ordinary group/expense work when AI budget or service availability is exhausted.

### Gaps

- Project billing address, enabled services, provider contracts, retention configuration, API account model availability, Kathmandu coverage, Nepali/Romanized-Nepali quality, actual token/tool usage, and current app model ID were not independently verified in this research. Validate with representative tasks before committing to architecture or subscription pricing.
- Google documentation establishes an available product route, not that every requested data field or AI feature has sufficient Nepal coverage. Use a small place-quality audit and measured latency/cost sample.

## 2. What does the social, account, and monetization experience need before release?

### Takeaway

A focused community of plans and useful local recommendations is more credible than a broad social feed. Its safety and privacy controls must be part of normal interactions; digital subscriptions and friend repayments are separate payment categories.

### Cited Findings

- Google Play's UGC policy requires terms acceptance before contribution, defined prohibited behavior, and ongoing moderation. Public UGC requires reporting content/users and blocking users; 1:1 interactions require blocking. A private group is still UGC because content is accessible to a subset of users. — [Google Play UGC policy](https://support.google.com/googleplay/android-developer/answer/9876937?hl=en)
- AI-generating apps must include in-app reporting/flagging of offensive content and use reports to inform filtering and moderation. — [Google Play AI-generated content policy](https://support.google.com/googleplay/android-developer/answer/13985936?hl=en)
- Apps offering account creation must provide a discoverable deletion request both in-app and on an external web resource. Deactivation is insufficient; retained data and legitimate reasons must be disclosed. Play also requires accurate Data safety disclosures, prohibits public disclosure of sensitive financial/payment data, and requires prominent disclosure/consent where sensitive-data handling exceeds reasonable user expectations. — [Google Play User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311?hl=en)
- Paid digital features/subscriptions generally use Play Billing unless a stated exception or eligible program applies. Play Billing must not be used for peer-to-peer payments, primarily physical goods/services, or the described bill-remittance categories. Regional alternative-billing programs have their own requirements. — [Google Play Payments policy](https://support.google.com/googleplay/android-developer/answer/9858738?hl=en)

### Inferences

- **Community recommendation:** Ship “Plans near you” and “From your circles”, containing structured outings, saved place lists, or firsthand recommendations. Defer an unrestricted Facebook-like feed, public friend debt displays, unsolicited DMs, and engagement-only reposts. This reduces moderation workload and gives the tab a reason to exist.
- **Interaction recommendation:** Every community item has a visible audience (“Public”, “Circle only”), report action, and user block action; every AI response has “Report answer”. Confirm a submitted report and expose a clear route for an appeal or support follow-up. Build a review queue and assign an owner before opening public posting.
- **Privacy recommendation:** “Only you” is the default for private spending, income, and payment identifiers. Show a pre-save audience summary when creating a shared bill: “Visible to these 4 members”. Share only that bill's relevant details; do not expose the owner's overall balance, private notes, other groups, or personal category history. Do not send the full ledger to the discovery assistant.
- **Account recommendation:** Profile → Privacy & account → Export records / Delete account. Explain what happens to shared records and any lawful retention before deletion. Model anonymized shared-history treatment deliberately; do not casually promise that every copy of a group record disappears.
- **Revenue recommendation:** Separate paid digital planner/organizer capabilities from settlement actions. Basic bill splitting and transparent repayment records should remain accessible. A digital premium tier needs a Play Billing design for applicable users; an external wallet button for premium features cannot simply reuse the friend-payment route. Treat venue commissions, physical-event sales, and sponsorships as separate offers with explicit commercial labeling and appropriate partner agreements.

### Gaps

- The app's actual age target, moderation operations, privacy policy, deletion endpoint, Data safety filing, merchant eligibility, subscription markets, and enrolled Play billing programs were not audited here. This research should not be labeled a compliance pass.
- No revenue conversion rate or willingness-to-pay data was established. Test offers with a small retained cohort before estimating subscription income.

## 3. How should repayments and failure states feel reliable?

### Takeaway

Distinguish recording a repayment from executing a transfer. Make uncertainty visible without blocking useful work: users should always know what was saved, what remains pending, and who can see it.

### Cited Findings

- Khalti's checkout documentation describes a merchant-account flow, redirects, transaction IDs, a lookup endpoint, and multiple statuses. It explicitly says only `Completed` is success; `Pending` must not be treated as successful. This merchant API documentation does not itself establish arbitrary peer-to-peer payout permissions. — [Khalti web checkout and lookup](https://docs.khalti.com/khalti-epayment/)
- Nepal Rastra Bank's Payment Systems Department licenses eligible PSPs and PSOs and publishes institution lists. Whether Jhamgat's proposed flow falls within a regulated activity, a permitted partner arrangement, or recordkeeping needs specific review; the existence of a QR image or payment-provider logo establishes none of these. — [NRB Payment Systems Department](https://www.nrb.org.np/departments/psd/)

### Inferences

- **Repayment recommendation:** Use a review sheet showing recipient display name, provider, masked identifier, currency, amount, bill/group, and source of recipient details. A user-uploaded QR should be labeled “Added by [person]”, with a prompt to verify the recipient inside the payment app; do not decorate it with “Verified” unless there is a real verification mechanism.
- **Two clear paths:** (1) “Open payment app” or “Show payment QR” for an external handoff; (2) “Record a payment” for cash/already-paid transfers. Returning to Jhamgat is not proof of success. Without trusted provider confirmation, use “Marked paid by you — awaiting [recipient]'s confirmation”. Recipient can confirm, report a mismatch, or undo a mistaken entry through an auditable correction.
- **Implementation recommendation:** For a contracted provider integration, verify status server-side; verify amount, recipient/merchant context, and transaction identity; process callbacks idempotently. Do not clear debt on a screenshot, app resume, HTTP 200 alone, or a client-supplied success flag. Do not automatically transfer funds or send reminders because an AI suggests it.
- **Dispute recommendation:** Keep pending, confirmed, failed/cancelled, and disputed states distinct. Preserve a timeline and explanation; disputed entries should not silently become settled. Reminders should be private and rate-limited, with a mute option.
- **Scope recommendation:** Position “My money” as private spending + shared balances. Avoid presenting a stored-value wallet, credit score, bank balance, lending product, or licensed payment service unless actually supported by verified product arrangements.

The following are proposed mockup states, not requirements quoted from a source:

| Situation | Minimum UI and copy | Action / state behavior |
|---|---|---|
| Location not granted | “Choose an area to explore” with current city chip | Type city/neighborhood; optional “Use my location”; no repeated permission gate |
| Place information unavailable | “Hours unavailable” / “Price estimate” | Show source and call/open map action; do not replace missing values with AI certainty |
| AI unavailable or rate limited | “The planner couldn't finish. Your request is saved.” | Retry for transient error; use manual search / create plan; avoid infinite automatic retries |
| AI allowance reached | “Your planning allowance is used for today” | Show reset time or paid option if applicable; retain search, plans, balances, and manual bill entry |
| Offline | Persistent compact “Offline” indicator; “Saved on this device” on queued edits | Read permitted cached first-party content; queue drafts with explicit sync status; do not promise fresh Maps results or completed payments |
| Empty group | “Invite your people, then make a plan” | Invite link plus create plan; joining preview shows host, purpose, and audience |
| Expense draft / sync conflict | “Not shared yet” / “This bill changed while you were offline” | Keep draft; show latest version and resolve before publishing; no silent overwrite |
| External payment handoff | “Continue in your payment app” | Review recipient and amount first; return to pending status until reliable confirmation |
| Manual payment claim | “Awaiting recipient confirmation” | Recipient confirms or flags mismatch; attach optional reference as evidence, not automatic proof |
| Pending provider payment | “Checking payment status — do not pay again yet” | Recheck status and support path; reference/time visible; no duplicate success or premature retry |
| Disputed repayment | “Payment needs review” with participants and timeline | Resolve amount/reference with other party; separate dispute from cash movement |
| Private versus group spending | “Only you” / “Visible to [group]” near Save | Audience preview before sharing; private income and complete ledger stay private |

### Gaps

- No bank, eSewa, Khalti, Fonepay, or other provider relationship, approved peer-to-peer mechanism, callback contract, QR-name validation, or NRB status was verified. Before moving money, confirm the exact permitted flow with the selected provider and qualified Nepal counsel. The mockup can safely demonstrate recording and external handoff without claiming the application transfers or holds funds.
- No claim is made that a specific external payment app supports a deep link or prefilled recipient/amount. Validate that ability against provider documentation before promising one-tap settlement.

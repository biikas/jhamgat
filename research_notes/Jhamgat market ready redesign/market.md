# Jhamgat: Nepal positioning, launch experiments, and revenue

Research date and retrieval date for every link below: **2 December 2026**. This is a product strategy recommendation, not evidence that demand or monetization has been validated. No company traction, partnerships, market share, or revenue is assumed. Prices, cohort sizes, and decision thresholds proposed below are hypotheses for a small test.

## 1. What market job should Jhamgat own, and what is the competitive context?

### Takeaway

Position Jhamgat as **“Make the plan. Split fairly. Settle with confidence.”** The strongest testable job is an existing group of friends completing a local outing, from choosing a place through confirming shared expenses. “Nepal's super app” is too broad a launch promise; AI conversation, messaging, payments, and a generic social feed already have powerful substitutes.

### Cited Findings

- Nepal Rastra Bank's latest indicator available in its archive was Asoj 2083, covering mid-October 2026 and published 20 November 2026. For the mid-September–mid-October month it reports **78,144,629 QR payment transactions**, **54,882,966 wallet transactions**, and **65,967,239 mobile banking transactions**. These categories must not be added to estimate unique people or a Jhamgat market size. — [NRB indicator archive](https://www.nrb.org.np/category/indicators/); [NRB Asoj 2083 table](https://www.nrb.org.np/contents/uploads/2026/11/PSD_06.2083.pdf)
- The same NRB table lists access counts of **28,418,753 wallets** and **30,769,444 mobile banking registrations/accounts**. It does not establish unique active people, Kathmandu group-outing demand, or willingness to install another app. — [NRB table](https://www.nrb.org.np/contents/uploads/2026/11/PSD_06.2083.pdf)
- Splitwise sells a subscription with unlimited expenses, expense search, receipt scanning/itemization, and currency conversion. Its official help says free users can add up to four expenses daily. It says transaction import has country limits. — [Splitwise Pro help](https://kb.splitwise.com/pro/what-is-splitwise-pro)
- eSewa describes sending funds to another eSewa user and withdrawal to a bank account. Khalti's current home page positions the merged Khalti/IME Pay offering across bills, QR payments, fund mobility, travel, movies, and events. These are existing payment and lifestyle substitutes; neither page proves a partnership with Jhamgat. — [eSewa official FAQ](https://blog.esewa.com.np/frequently-asked-questions/); [Khalti official site](https://khalti.com/)
- Google Maps supports saved place lists and sharing list links, so saving/recommending a venue alone is not a distinctive proposition. — [Google Maps list help](https://support.google.com/maps/answer/7280933?hl=en-kh)
- **Material current competitive change:** on 5 November 2026 Meta announced an Events Home, customized invites, RSVP tracking, and invitation links that can be used by people without WhatsApp accounts. Rollout was described as occurring over the following weeks. Avoid claiming WhatsApp lacks structured plans or guest participation. — [Meta announcement](https://about.fb.com/news/2026/11/whatsapp-events-brings-people-together-beyond-the-group-chat/)
- WhatsApp's official groups page also advertises polls, event reminders, and invite-link RSVPs. Its older event help has conflicting restrictions, so the newer announcement is the better evidence for the direction of competition, while availability should still be checked on a local device. — [WhatsApp groups](https://www.whatsapp.com/groups?lang=en); [older event help](https://faq.whatsapp.com/3313983622238973/?cms_platform=web)

### Inferences

**Recommended wedge:** discover a suitable local place → create a concrete plan → agree with friends → record what happened → split the cost → report payment → recipient confirms → reuse the group. This bundles a meaningful completed job, rather than bundling unrelated feature categories.

**Suggested initial customer:** existing Kathmandu Valley friend groups of 3–8 people, with one frequent organizer, doing affordable cafés, food outings, futsal, or day activities. Start with adults in college or early-career networks for an operationally simpler pilot. This is a recruitment hypothesis, not a demographic market-size claim. Existing users outside this cohort should retain safe access to their records.

| Substitute | What the user already gets | Jhamgat's testable reason to switch or supplement |
|---|---|---|
| Splitwise | Established shared-expense organization | A specific local plan and its bill stay connected; clear local payment handoff and recipient acknowledgment |
| Google Maps | Discovery, directions, place lists | Shortlist by the group's constraints, turn one selection into an agreed plan |
| WhatsApp/Messenger | Existing friend relationships and messages; WhatsApp now has strong event tooling | One durable place for the budget, attendance, expense history, and confirmation state |
| eSewa/Khalti/bank apps | Actual money movement and familiar payment rails | Explain who owes what and why; move to the user's chosen provider; return to an honest ledger state |
| Notes/spreadsheets/manual chat | No new app setup | Faster shared understanding and fewer follow-ups, demonstrated through observed tasks |

**Product implications:**

1. AI home should be a task starter with examples and quick paths: “Find a place”, “Plan with friends”, “Add a bill”. A blank general-purpose chatbot shifts too much work to the user. Continue an existing plan and outstanding confirmations above generic discovery for returning users.
2. Structured place cards must show budget assumptions, why they fit, location/source, and “Make a plan”; natural-language refinement remains available. Do not invent hours, availability, prices, walking times, ratings, or reservations.
3. Make the plan the shared object. Pin place, time, participants, estimated budget, vote, bill, and payment status together. Keep essential group conversation in context; do not attempt to win on a full messaging feature checklist.
4. Use an invite link that lets a guest see a non-sensitive plan preview before installing. Guest participation is worth prioritizing because the newest WhatsApp offering lowers install friction. Protect private chat, identities, detailed location, and balances behind the appropriate participation/authentication boundary.
5. Rename a general “Home” feed to **Community** only if it has a purpose: reusable local plans, short first-hand place notes, and questions that lead to an outing. Every public card should have a useful next action such as save, ask, or use this plan. Start with editorial/approved content if there is insufficient moderation capacity; defer an unrestricted feed, follower competition, reels, and stranger discovery.
6. My Money should explain **“you owe / you are owed / awaiting confirmation”** and offer a private spending diary. A claim by the payer is not verified settlement. Use “I sent NPR …” then “Awaiting recipient confirmation” and recipient “Received” or “I have not received it”. Retain correction/dispute history.
7. Keep core splitting, viewing balances, settling records, and accessing one's history free. The repeat group is the acquisition loop; restricting members' basic participation can damage it.

### Gaps

- Both supplied Jhamgat URLs returned accessibility/internal errors in web retrieval. This research does not independently verify the public listing's install count, rating, changelog, data-safety claims, business identity, or actual live behavior. Parent review of the repository/screenshots is a separate evidence source.
- No reliable unique-active-user estimate for the proposed Kathmandu cohort was established. NRB figures establish substantial use of payment systems, not demand for this product.
- No claim is made that Nepal has no competing expense or outing app. This is a substitute-based launch analysis, not an exhaustive competitor census.
- No verified wallet API contract, deep-link capability, automated payment reconciliation permission, or merchant partnership was found for Jhamgat.

## 2. How should Jhamgat test market readiness and acquire its first repeat groups?

### Takeaway

Measure **groups completing and repeating a real outing**, rather than chatbot messages, downloads, or feed views. Run a 90-day rollout in one small geography and expand only after users can reliably finish the core journey and groups return without founder prompting.

### Cited Findings

- The incumbent alternatives already cover paid expense features, shared place lists, and account-free event invitations. That makes end-to-end completion and a low-friction invitation experience a stronger differentiation test than merely launching those individual features. — [Splitwise Pro](https://kb.splitwise.com/pro/what-is-splitwise-pro); [Maps lists](https://support.google.com/maps/answer/7280933?hl=en-kh); [Meta Events update](https://about.fb.com/news/2026/11/whatsapp-events-brings-people-together-beyond-the-group-chat/)
- Google Maps' Places policy requires attribution and restricts storage/caching, with permitted exceptions including place IDs. Cost control must not rely on copying a permanent venue database from Places. — [Places policies](https://developers.google.com/maps/documentation/places/web-service/policies)

### Inferences

All counts and thresholds below are **proposed decision rules, not industry benchmarks or forecasts**. Write them down before the pilot, and revise only with an explicit explanation. At these sample sizes report raw counts alongside percentages and interview the failures; do not claim statistical certainty.

| Stage | Work and recruitment | Exit gate |
|---|---|---|
| Days 1–14: understand and repair | Interview 12 frequent organizers and several invited friends; recruit 10 existing groups. Observe their last real outing and unpaid-bill follow-ups. Audit production balance integrity, permissions, onboarding, notifications, deletion, and support. Test the complete prototype on lower-cost Android phones. | At least 8 of 10 organizers can create a plan and explain its next action without coaching; all tested splits conserve the original amount and all payment statuses are understood. Any security or ledger-integrity failure blocks wider rollout. |
| Days 15–30: closed pilot | Run with 30 groups total, ideally across two separate recruiting networks. Provide personal onboarding once, then observe real use. Test share links through the messaging apps people already use. Track where invitations, joining, split review, and confirmation fail. | At least 18/30 groups create a plan joined by two other participants within seven days. At least 12/30 complete an outing and acknowledge its shared bill within 14 days. Find the top abandonment reason and fix it before acquiring more groups. |
| Days 31–60: repeat and channel test | Allow the same groups to return unprompted. Run small demos with consenting college clubs, coworkers, or futsal organizers; these are recruitment targets, not existing partners. Publish short demonstrations centered on a real task, not a feature reel. Use unique invite/QR codes for each channel. | At least 30% of activated groups whose first activity is at least 28 days old complete a second qualified outing by day 28. Also aim for at least half of all groups' reported outgoing payment records to receive acknowledgment within seven days; unresolved/disputed states remain visible. |
| Days 61–90: revenue evidence and limited expansion | Interview 10 local venues and offer a tightly scoped, clearly labeled paid referral pilot only where attribution can be verified. Test willingness to pay for optional advanced features without charging until billing eligibility is resolved. Expand to one adjacent neighborhood only after repeat behavior holds. | At least three venues agree in writing to a paid test with explicit deliverables; at least two renew after seeing attributable results. User task completion and trust must not worsen after adding monetization. If retention misses the gate, fix the loop instead of increasing ad spend. |

**Metric definitions:**

- Activated group: a unique genuine group with a plan, a place/time, and at least three participants who actively join. Do not count placeholder users added only by the creator.
- Qualified completed outing: participants acknowledge it happened, and at least one shared expense is reviewed by another participant. Not every outing must involve money, but use the expense-linked definition consistently for the primary launch metric.
- Repeat rate: groups completing a second qualified outing within 28 days / activated groups with a full 28-day observation window. Separate voluntary repeats from founder-prompted repeats.
- Settlement tracking: count payer-reported, recipient-confirmed, partially paid, disputed, and reversed records separately. Calculate time to acknowledgment; never count a provider handoff as a verified payment.
- Acquisition cost per activated group: attributable cash acquisition spend / newly activated groups. Track founder/ambassador time separately; zero ad spend does not mean free acquisition.
- Net contribution per retained group: recognized group-associated revenue minus direct API, hosting, payment/store, support, moderation, refunds, and sales-servicing cost. Do not use unproven lifetime-value multiples to justify paid growth.

**Distribution loop:** an organizer gets utility immediately → sends a useful plan link to existing friends → friends join to vote/view or acknowledge a bill → the group reuses its last plan. Reward a completed group action, not raw installs, and avoid cash referral rewards in the first test because they can obscure demand and invite abuse.

**Practical creative:** a 20-second Nepali/English demonstration: “Three places under your budget → friends pick one → one person adds the bill → everyone knows their share.” A second demonstration can focus solely on “I sent it” versus “Received”. Test these with the same recruitment channel and compare activated groups, not video reach.

**Message to use:** “Your next jhamgat, sorted—from where to meet to who paid.” The language should promise coordination and clarity, without claiming Jhamgat moves or verifies money when it does not.

### Gaps

- Existing retention, MAU/WAU, install-to-sign-up conversion, cohort geography, crash rates, acquisition sources, and support load were not supplied to this research. The founder should extract these before setting numeric spend or growth targets.
- No venue willingness to pay, university agreement, influencer conversion, or organizer referral behavior has been validated. These are experiments to run.
- A 90-day plan cannot establish a guaranteed market outcome. Seasonality, holidays, sparse cohorts, and founder assistance may distort results.

## 3. What revenue should be tested, and what must the economics include?

### Takeaway

Test small, measurable **venue referrals for real-world outings** after repeat usage exists; keep core group participation free. Treat a consumer Premium tier as a later hypothesis because Nepal merchant eligibility and the developer's actual payment profile need to be resolved before an in-app digital subscription can be offered.

### Cited Findings

- Google's current developer-country table marks Nepal as supported for developer registration but unsupported for merchant registration. This does not establish the developer's actual payments-profile country or all possible eligible configurations. — [Google Play country table](https://support.google.com/googleplay/android-developer/answer/9306917?hl=en)
- Google Play's payments guidance distinguishes in-app digital functionality/subscriptions from physical goods/services and peer-to-peer payments; digital purchases generally require its billing system unless a policy exception applies. A payment handoff for friends does not automatically authorize using a local wallet to sell Jhamgat Premium. — [Google Play payments policy guidance](https://support.google.com/googleplay/android-developer/answer/10281818?hl=en)
- Google's global API price list, updated 17 November 2026, lists first paid-tier Text Search Pro at $32/1,000 and Place Details Pro at $17/1,000, each with a 5,000 monthly free usage cap. Enterprise Text Search is $35/1,000 and Enterprise Place Details $20/1,000, each with a 1,000 free cap. These are USD API prices, not Nepal consumer prices. — [Google Maps pricing](https://developers.google.com/maps/billing-and-pricing/pricing)
- Places billing follows the highest SKU required by the requested field mask; requesting fields beyond a basic name/location card can change the charge. — [Places usage and billing](https://developers.google.com/maps/documentation/places/web-service/usage-and-billing)
- The Claude pricing page retrieved on 2 December 2026 lists Sonnet 5.5 at $2 per million input tokens and $10 per million output tokens. Prices/model availability must be checked again before implementation, and the actual app model may differ. — [Claude API pricing](https://platform.claude.com/docs/en/about-claude/pricing)

### Inferences

**Recommended order of revenue tests:**

1. **First: venue referrals with proof.** Start with up to five independently recruited cafés or activity venues in the pilot neighborhood. Charge a proposed **NPR 50–100 per independently confirmed completed party visit**, with a fixed pilot cap agreed with the venue. These amounts are willingness-to-pay hypotheses. Define duplicate visits, cancellations, returns, abuse, refund responsibilities, invoice timing, and the exact counted action before starting. Do not charge for an unverified tap on directions or a payer-uploaded receipt. Do not place speculative partner logos in the live app.
2. **Second: simple merchant promotion package.** If the referral pilot demonstrates useful demand, test **NPR 1,500–3,000/month** for an explicitly sponsored, scoped local placement and aggregate performance reporting. This is an alternative test to the per-visit model, not an additional fee to stack without value. Cap sponsored density, label every paid placement, and preserve relevance. Do not sell friend balances, personal money records, private conversation, or precise user whereabouts.
3. **Later: optional personal/group Premium.** Test interest in **NPR 99 versus NPR 199 per organizer/month** for receipt OCR, advanced exports, larger planning history, or trip tools; a simpler free diary and core splitting remain available. Measure actual willingness through interviews and a transparent “not yet available” waitlist. Launch charging only after payment eligibility, policy, cancellation, and refunds are implemented. Do not present a wallet payment shortcut as an approved workaround.
4. **Defer:** banner-ad dependence, charging friends to receive/confirm money, sale of personal financial data, lending/credit, custody of user funds, and transaction commissions without a real contracted service. These do not strengthen the initial user job.

**Illustrative API workload—not a forecast:**

Suppose one successful discovery session uses one Text Search Enterprise request, three Place Details Enterprise requests, and a total of 3,000 input + 600 output Sonnet tokens. Using the rates above and ignoring free allowances, retries, and discounts:

- Places: $0.035 + 3 × $0.020 = **$0.095**.
- Model: 3,000/1,000,000 × $2 + 600/1,000,000 × $10 = **$0.012**.
- Combined: **$0.107 per session**; 1,000 sessions would be **$107** on that deliberately simplified marginal basis. This is calculated from [Maps pricing](https://developers.google.com/maps/billing-and-pricing/pricing) and [Claude pricing](https://platform.claude.com/docs/en/about-claude/pricing), not a quote or estimate of the existing implementation.

The invoice can be lower because each SKU has free allowances or higher because of extra detail/photos/routes, larger prompts, retries, or the chosen model. This does **not** include hosting, storage, analytics, authentication/SMS, monitoring, moderation, support, tax, FX/bank charges, or staff. Use the actual invoice conversion rate instead of inventing an NPR/USD rate. Instrument each API call and successful user action before projecting costs.

**Revenue scenario discipline:** five merchants paying a hypothetical NPR 2,000/month produce only **NPR 10,000 gross monthly revenue**, before sales/service costs and taxes. Ten thousand active users are not revenue unless a measured payer conversion or attributed transaction produces it. Show each assumption separately; do not present a large user-count multiplication as a growth forecast.

**Cost and trust controls:** use a bounded shortlist, request only fields required by the screen, fetch details on interaction, debounce input, rate-limit API use server-side, define retries and timeouts, and show a useful non-AI fallback. Store only data allowed by provider terms, including permissible place identifiers; do not assume broad caching is allowed. Keep sponsored eligibility separate from the assistant's claims about suitability. Measure conversion to a plan and completed outing per API rupee, not total chat engagement.

### Gaps

- Developer/entity/payment-profile location is unknown. Nepal's lack of Play merchant support is a concrete eligibility question, not proof that no lawful revenue route can exist.
- No contracted payment-provider, referral, merchant, store-fee, refund, or tax terms are known. Confirm actual terms before a paid pilot. The study does not recommend an entity workaround.
- Actual Claude model, prompt size, Maps API fields/SKUs, caching behavior, request counts, backend costs, support load, and invoice currency conversions are unmeasured.
- Proposed NPR prices have no market-validation status. A paid renewal is stronger evidence than a survey answer; only expand the monetization test after real delivery and retention evidence.

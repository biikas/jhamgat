# Jhamgat design edition 04

A local design and interaction handoff. Production Flutter and Spring application files were not changed.

## Open

- `index.html`: 68 mobile routes, design notes, journey and strategy.
- `screens.html`: screenshot collection linking to each route.
- `design.html`: visual direction and palette.
- `edition-04.html`: revised design, Explore, subscriptions, reviews and admin specification.
- `strategy.html`: approved product journey, launch and revenue plan.
- `admin.html`: local configuration preview and export.
- `evidence/`: implementation, market and platform source notes.
- `../../output/pdf/Jhamgat-Complete-Handoff.pdf`: complete consolidated book.
- `../../output/pdf/Jhamgat-UI-Mockups.pdf`: visual direction, mobile views and admin mockups.

For reliable shared configuration between admin and app tabs, serve this directory from one origin:

```sh
python3 -m http.server 4173 --bind 127.0.0.1 --directory docs/redesign
```

Open `http://127.0.0.1:4173/`. Direct file opening works for individual prototype views, but cross-file storage behavior varies by browser.

## What works locally

The approved discovery, plan, split, repayment-confirmation and private-money interactions remain. Explore now offers Discover and AI chat modes, per-session threads and follow-ups, history that reopens without a quota charge, and visible Plus entry points. Other flows include a three-place comparison, editable preferences, an editorial afternoon route, successful-answer metering, limit/reset display, failure without credit loss, a simulated subscription lifecycle, review eligibility/cooldown, and local admin draft/publish/history/export.

Default pilot values: 5 free AI answers per week, 50 Plus answers per subscription month, and an illustrative NPR 199 monthly price. None is a validated launch offer. Admin values are stored locally; all app sample data resets on refresh. The paid demo has no store connection.

The review-timing inspector is a design tool, not a shipped app screen. Production must call the unmodified native store review flow and accept that the store may not display it.

## Limitations

AI, Maps, SMS, actual banking, invitations, file persistence, Play Billing, real feedback submission, account deletion and production admin actions are simulated or specified. The quota logic demonstrates the UX; production requires atomic server reservation, durable idempotency, verified entitlements, shared device state and cost accounting. Admin spend/tool/timeout fields are configuration previews, not a running enforcement service. Rate app is a labeled demo action.

The welcome is a typographic product preview with brief, reduced-motion-aware entrance transitions. The café image is fictional concept photography. The Jhamgat mark and social avatar assets are retained; Money uses initials and a neutral ledger. Manrope and Lucide licenses are in `assets/`. `archive/v1/` preserves the previous source styling for comparison; it is not a separately packaged runnable site.

## Verification and reproducibility

Use the bundled Node dependencies with `NODE_PATH` when required. Browser scripts use installed Chrome through Playwright's `channel: 'chrome'`.

- `verify.cjs`: all routes at 1440, 390 and 320 px plus core financial/onboarding/plan interaction checks.
- `verify-v2.cjs`: AI allowances, failures, pending/verified/canceled purchases, review eligibility, admin synchronization, reset boundary, preferences and comparison.
- `verify-v3.cjs`: OTP/resend, allowance visibility and overrides, independent groups, invite previews and community states.
- `verify-v4.cjs`: Explore chat/history, independent Plus visibility and the revised Money interactions.
- `capture-v2.cjs`: screenshots and scroll continuation views, plus desktop admin sections.
- `build-edition.cjs`: editable HTML strategy/design/research pages.
- `build-gallery.cjs`: screenshot collection.
- `print-reports.cjs`: report PDFs through Chrome print styles.
- `build-pdfs.py`: complete PDF and UI-only PDF; ReportLab, Pillow, pypdf and fonttools.
- `inspect-pdfs.py`: page contact sheets, rendered-page consistency and PDF text checks after Poppler rendering.

Test results are stored in the `review/verification*.json` files. They apply to the local mock, not production readiness. PDFs are rendered and visually inspected before delivery.


## Edition 04 review

The welcome now shows a short Friday Friends conversation and plan. Explore has Discover and AI chat tabs, recent conversations and a visible Explore Plus offer. Free and Plus share history, saved places, plans and money features; the paid difference is the AI-answer allowance. Money uses white space, a neutral ledger, initials and Shared / Personal underline tabs, while preserving the existing calculations and payment-confirmation rules.

Six-slot OTP with resend timing, contextual preferences, location-off and empty-shortlist states, editorial Quiet/Afternoon flows, independent groups and share-link previews, friend posts and circles, arrival statuses, allowance visibility and expiring account overrides remain in the concept. Detailed requirements and production boundaries are in `../../reports/Jhamgat design edition 04.md`. All AI answers are simulated. Conversation history clears on reset or refresh; production persistence is specified, not connected.

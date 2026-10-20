# Group Expenses

*Make plans together. Split fairly. Know what is settled.*

Android app (Flutter) + Spring Boot API for groups of friends in Nepal to plan outings, split bills in NPR, pay each other **in their own banking app**, and confirm repayments. The app records money; it never moves it.

```
backend/   Spring Boot 3.5 · Java 17 · JPA · H2 (dev) / PostgreSQL (prod)
mobile/    Flutter 3.47 · Android · go_router · provider · dio
```

## Run it locally

```bash
# API against MySQL (prod profile, settings from backend/deploy/group-expenses.env)
cd backend && mvn -DskipTests package && deploy/run.sh
#   or quick local dev on an H2 file DB with demo data:  mvn spring-boot:run   (profile "dev")

# App on the Android emulator (reaches the host at 10.0.2.2)
cd mobile && flutter run      # real phone: --dart-define=API_BASE=http://<server>:18080
```

**Demo accounts** (OTP is shown on screen in debug builds; SMS isn't connected):

| Phone | Person | Role in seed |
|---|---|---|
| 9800000001 | Bikash Shah | Owner; paid Dinner NPR 3,200; Riya's NPR 800 awaits his confirmation |
| 9800000002 | Asha Rai | Admin; NPR 800 confirmed (settled) |
| 9800000003 | Milan Thapa | NPR 300 confirmed, NPR 500 remaining |
| 9800000004 | Riya Shrestha | Reported NPR 800, pending |
| 9800000005 | Nisha Gurung | Not in a group: use invite code **FRI-4829** or `adb shell am start -d groupexpenses://join/FRI-4829` |

`FRI-OLD1` is an expired invite (for the expired-invite path).

## Sign-in and SMS (temporary setup)

- **One flow for everyone:** enter a mobile number, then the 6-digit code. Existing numbers get their data back; new numbers are created and go through name setup.
- **SMS outbox:** no SMS provider is connected yet. Every message (sign-in codes and so on) is written to the **`sms_log`** table with `provider=LOG_ONLY` and `status=LOGGED`; nothing is actually sent.
- **Fixed code:** every code is **`123456`** (`app.otp.fixed-code`, env `APP_OTP_FIXED_CODE`). The code is not returned to the app.
- **Going live with Sparrow SMS:** add a `SmsSender` implementation (`backend/src/main/java/np/groupexpenses/sms/`) that calls Sparrow and updates the `sms_log` row (`SENT`/`FAILED`, provider reference). Then set `APP_OTP_FIXED_CODE` to empty so codes are random.

## Database (MySQL)

- Schema **`group_expenses`** on `172.16.56.67:3306` (utf8mb4). The `middleware` schema is untouched.
- **Flyway owns the schema.** Migrations live in `backend/src/main/resources/db/migration` (`V1__init.sql`: 25 tables, named unique keys and indexes). In `prod`, Hibernate only **validates**; it never alters tables. Schema changes go in a new `V2__...sql` file.
- Connections use **READ COMMITTED** (`spring.datasource.hikari.transaction-isolation`). This is required: under MySQL's default REPEATABLE READ, 8 parallel payment reports produced 5 claims for one NPR 500 share. With READ COMMITTED, exactly 1 succeeds and same-id retries return the same claim.
- Timestamps are stored in UTC; money is `BIGINT` paisa.
- The server is **MySQL 5.7.44**, which reached end of life in Oct 2023. Hibernate 6.6 warns it's below its supported minimum (8.0). Everything passes on it today, but plan an upgrade to 8.0.
- Start clean before go-live (removes demo data; Flyway rebuilds the tables on the next start):
  `DROP DATABASE group_expenses; CREATE DATABASE group_expenses DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;`

## Live server: 172.16.56.111

- **App:** Tomcat 10.1.40 at `/opt/tomcat`, `webapps/ROOT.war`. Public address: **`http://103.198.9.103:7788`** (routed by DevOps). Served internally on port **7788** (also still on 8080): `http://172.16.56.111:7788/api/health`. The 7788 connector is in `/opt/tomcat/conf/server.xml` (a backup was taken), and ufw allows 7788/tcp.
- **Database:** MySQL 8.0.46 **on the same server**, listening on 127.0.0.1 only. Schema `group_expenses`; the app connects as `group_expenses_app`, which has rights on that schema only. The admin user is `ge_admin`. Credentials are in `backend/deploy/server-172.16.56.111.credentials.txt` (gitignored).
- **Why local:** the earlier MySQL at 172.16.56.67 isn't reachable from this server; only VPN clients reach it.
- **Backups:** nightly at 02:15 (`/etc/cron.d/group-expenses-backup`) to `/var/backups/group-expenses`: a DB dump plus uploads, kept for 14 days.
- **Uploads:** `/home/mbank/group-expenses/uploads`.
- **Redeploy:** copy the new `ROOT.war` over `/opt/tomcat/webapps/ROOT.war`; Tomcat redeploys automatically and Flyway applies any new migrations.

## Deploy to Tomcat (WAR)

`mvn -DskipTests package` builds **`backend/target/group-expenses.war`**. A copy named **`dist/ROOT.war`** is ready to drop in.

**Requirements:** Tomcat **10.1+** on **Java 17+**, and network access from the Tomcat server to MySQL `172.16.56.67:3306`.

**All configuration is inside the WAR** (`application.yml`, `prod` section): MySQL URL and credentials, connection pool, upload folder, sign-in code mode. No `setenv.sh` is needed. Inside Tomcat the WAR always runs the `prod` profile.

1. Stop Tomcat. Delete `webapps/ROOT/` (the default welcome app) and any old `ROOT.war`.
2. Copy `dist/ROOT.war` to `webapps/`, then start Tomcat.
3. Check `curl http://<server>:8080/api/health` → `{"status":"ok"}`. On first start Flyway creates or migrates the `group_expenses` tables.
4. Uploads (receipts, proofs, QR images) are stored in **`<tomcat user's home>/group-expenses/uploads`**. That folder must be backed up.

Any setting can be overridden without rebuilding by setting the environment variable named in the yml (`DB_URL`, `DB_USERNAME`, `DB_PASSWORD`, `APP_UPLOAD_DIR`, `APP_OTP_EXPOSE`, `DB_POOL_SIZE`), e.g. in `bin/setenv.sh`. `backend/deploy/tomcat/setenv.sh.example` shows them all.

Behind nginx or a load balancer, add this to `conf/server.xml` inside `<Host>`:
`<Valve className="org.apache.catalina.valves.RemoteIpValve" remoteIpHeader="X-Forwarded-For" protocolHeader="X-Forwarded-Proto" />`

Undeploy and redeploy are leak-free: a listener stops the MySQL driver's cleanup thread.

## Deploy (standalone, without Tomcat)

Files in `backend/deploy/`:

| File | Purpose |
|---|---|
| `group-expenses.env.example` | Every setting, documented. Copy it to `group-expenses.env` (**chmod 600, never commit**). A filled-in `group-expenses.env` for the current DB is already there locally. |
| `run.sh` | Runs the WAR standalone (`java -jar group-expenses.war`) with the env file. |
| `group-expenses.service` | systemd unit, with install steps in its header (dedicated user, restart on failure, hardening). |
| `nginx-group-expenses.conf` | TLS reverse proxy on 443 → 127.0.0.1:18080; blocks `/api/dev/`; 12 MB uploads. |
| `../Dockerfile` | Container image (`docker build -t group-expenses-api backend`) with a health check. |

Checklist:
1. `mvn -DskipTests package` → `target/group-expenses.war`, which runs with `java -jar` too (Java 17 runtime on the server).
2. Fill in the env file. **`APP_UPLOAD_DIR` must be persistent and backed up** (receipts, proofs, QR images).
3. Start it. Flyway migrates on first boot; check `GET /api/health`.
4. Put it behind HTTPS (nginx config above), then rebuild the app with `--dart-define=API_BASE=https://api.<your-domain>`. The Android network config already blocks plain HTTP except for the dev hosts listed in `network_security_config.xml`.
5. Run the smoke tests against the deployed URL. They need `APP_DEMO_SEED=true` and `APP_OTP_EXPOSE=true`, so use them on staging:
   `API_BASE=https://... python3 backend/scripts/journey_checks.py` and `.../concurrency_check.py`.

Security switches (in the env file):
- `APP_OTP_EXPOSE=true` is **temporary**. Until an SMS provider is connected, the code is returned to the app, so anyone who can reach the server can sign in as any number. Keep the server private or behind a VPN until SMS is wired, then set it to `false`.
- `APP_DEMO_SEED`: demo users and a localhost-only reset endpoint. Keep `false` for real users.

## Tests

```bash
cd backend && mvn test     # Money rounding + full §17 scenario through the HTTP API
```

`ScenarioTest` walks the brief's arithmetic: 1,100 confirmed / 1,300 outstanding (800 pending) → Riya confirmed → Milan pays 500 → 2,400 recovered, outing total stays 3,200, repeat outing copies zero financial records. It also checks idempotent retries, the duplicate-report block, `SPLIT_MISMATCH`, 33.34/33.33/33.33 rounding and the possible-duplicate warning.

## Technical decisions

| Area | Decision | Why |
|---|---|---|
| Money | Integer **paisa** (`long`) everywhere, string parsing on the client, never floating point | Exact reconciliation; NPR 100 / 3 = 33.34 + 33.33 + 33.33 |
| Balances | **Never stored.** `Ledger` derives share, confirmed, pending, outstanding, available and overpaid from shares and claims | Every screen reconciles by construction; pending is a subset of outstanding |
| Payment truth | A sender's report reserves money, but **only the recipient's confirmation counts**. Nothing auto-converts | The brief's core trust rule; no fictitious "provider verified" |
| Idempotency | Client-generated `clientRequestId` on bills and claims (unique per author); drafts reuse it on every retry | Repeated taps, flaky networks and "uncertain" timeouts never duplicate |
| Concurrency | Pessimistic lock on the expense row when reserving or confirming; `@Version` on claims and expenses (`STALE` errors) | Two claims can't jointly exceed what's owed; stale confirms are rejected |
| History | Bills are versioned (`ExpenseRevision`); edits after money moves become **adjustments** that affected people must accept; payment destinations are immutable snapshots | Never silently rewrite settled history |
| Auth | Phone + OTP; opaque random session tokens, **SHA-256 hashed** in DB; recent-auth window (10 min) for changing payment details or phone | Sessions listable and revocable; a DB leak doesn't leak sessions |
| Privacy | Payment proofs visible only to sender and recipient; members joining later see no earlier bills; people who leave keep only "Outstanding records"; files are served through permission checks | §7, §10, §15 of the brief |
| QR | Server-side ZXing decode + EMVCo (NepalPay/Fonepay) tag-59 name extraction for preview and name-mismatch warning; always labelled "not verified" | Honest about what we can and can't verify |
| Home | "Needs your attention" is **derived from the ledger**, not from notifications | Correct even if a notification was missed or read |
| Chat | 4 s polling while open, 20 s badge polling | Simple and robust for launch; WebSocket/FCM are planned |
| Mobile | go_router with auth redirect that **preserves the destination** (deep link, invite, or the screen open when the session expired); token in Android Keystore via `flutter_secure_storage`; cleartext HTTP allowed only to the dev host | Journey A requirements |
| Display | Nepali lakh grouping (`NPR 1,00,000`), Figtree font, design tokens from the design file's `ge.css` | Matches the design system |

## What's implemented

All 12 prototype paths from §18 work against the real API, including: organiser and invitation-first onboarding with OTP error states, session expiry with return-to-destination, groups, roles, invites (link/QR/code, regenerate/revoke, approval), chat with plan and bill cards, replies, reactions, edit/delete placeholders, pinning, reporting and photos, outings (multi-day, budget-as-plan, RSVP, edit/cancel with notifications, archive with or without outstanding, settlement summary, export, plan again), the 5-step add-bill flow (receipt crop/rotate/**redact**, payer approval, equal/exact split, offline draft, uncertain-status check, duplicate warning), expense detail per role, split questions, adjustments with acknowledgements, external payment with a QR quiet zone, same-phone guidance and a neutral "Did you send it?" on return, report/confirm/not-received/amount-differs/withdraw/recheck/reverse/flag, recipient-recorded cash, overpayment → explicit refund, receiving profiles with re-auth, reminders (1 per person per outing per 24 h, quiet hours, never for pending or disputed amounts), Activity (unread ≠ unresolved), notification and quiet-hour settings, privacy and blocks, sessions and phone change, support tickets, data export, account deletion (debt doesn't block it), and a "Coming later" page.

## Independent review

A second reviewer audited the money and permission logic and found 12 issues, all fixed and covered by `ScenarioTest.reviewRegressions` and the journey checks:

- **OTP attempts:** guesses now claim an attempt atomically, so parallel requests can't exceed 5 (account-takeover risk).
- **Chat isolation:** another group's outing chat and reply quotes are no longer readable (cross-group leak).
- **Split totals:** EXACT shares are overflow-safe, and no single share may exceed the total.
- **Adjustment races:** responses lock the bill first and apply only when every acknowledgement is ACCEPTED, so a rejected adjustment can't slip through.
- **Version-tied actions:** confirm, not-received and amount-differs require the claim version the recipient saw. Payer approval requires the bill version the payer saw. A disputed (amount-differs) claim can't be confirmed for the full amount.
- **Re-approval:** a non-payer editing a posted bill sends it back to the payer for approval.
- **Idempotent replays:** re-checked after taking the lock, and matched to the right bill.
- **Former members:** people who left can stay on a bill during adjustments.
- **Visibility:** outing totals, "latest update" and chat images respect when the viewer joined.
- **Removed members:** need admin approval to rejoin.
- **Account deletion:** blocked only while payments reported *to you* await your answer.
- **Pending:** shown capped at outstanding; QR images require active co-membership.

## Not done yet / dependencies (deliberately not faked)

- **SMS OTP provider** (e.g. Sparrow SMS / Aakash SMS): codes are logged, and shown on screen in debug builds.
- **Push notifications (FCM)**: the in-app Activity feed is the source of truth; push needs a Firebase project.
- **Account recovery verification**: tickets are created; the verification mechanism is an open product decision.
- **Provider deep links ("open eSewa")**: only where a provider documents it; not available.
- **Production storage**: uploads go to local disk in dev; production should use private object storage with signed URLs.
- **Schema migrations**: dev uses Hibernate `ddl-auto=update`; add Flyway before the first production deploy (the prod profile uses `validate`).
- **Optional launch decision**: the guest (no-account) branch isn't built.
- **Later features** (polls, item splits/OCR, multiple payers, recurring bills, simplified settlement, Premium): listed in-app as "Later", not built.
- **Support console** (desktop appendix §21), **dark theme**, **Nepali translations**, **iOS**: not built.
- Retention period for deleted accounts' shared records: TBD (shown as such in the deletion screen).

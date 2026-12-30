# Jhamgat Desktop (Windows and macOS)

A chat-first Jhamgat app for computers. It talks straight to the Jhamgat API at **http://103.198.9.103:7788** (the same
address the phone app uses). It does not use web.jhamgat.com.

## Signing in
- **Scan with phone:** on the phone, open Chats → ⋮ → Linked devices → Link a device, then scan the QR.
- **Use phone number:** enter the number and the 6-digit SMS code. This only works for accounts already set up on the phone.

Either way the computer shows under **Linked devices** on the phone, which can log it out. Logging out on the phone also
logs out computers it linked by QR. Calls, money/receiving settings, linking devices and deleting the account stay on
the phone (the server refuses them for desktop sessions). A desktop stays signed in until logged out or unused for 30 days.

## What it does (0.3.0)
- **Messages:** right-click any message for reactions, reply, copy, edit, pin, reminder, message info (who read it),
  delete for me or for everyone. Double-click to react. ↑ edits your last message. *bold*, _italic_, ~strike~,
  `code`, links and @mentions (with suggestions in groups). Emoji-only messages show big.
- **Media:** paste or drag in photos and videos (up to 10 at once, with a caption), record voice messages, send the
  Nepali stickers and GIFs, full-screen photo viewer with arrows and Save.
- **Conversations:** opens at the first unread message, loads older history as you scroll up (server `beforeId`),
  pinned-message bar, find in conversation (⌘F / Ctrl+F) with highlights, typing indicator, messages show instantly
  and retry if sending fails, drafts kept per chat, pop a chat out into its own window.
- **Chat list:** right-click to pin to top (this computer), mute for 8 hours / 1 week / always, mark as read, open in
  a new window. Drafts show in the list.
- **App:** ⌘K / Ctrl+K command palette, keyboard shortcuts (⌘/ or Help menu), light/dark/system theme, offline
  banner, pop-up notifications with message preview on/off, Dock / taskbar unread count, spelling suggestions,
  Open at login.

## How it works
- `main.cjs`: the window (sandboxed, no Node in pages), menus, window size memory, Dock/taskbar unread badge.
- `server.cjs`: answers everything the pages fetch from `jhamgat://app/`. It serves the pages, proxies `/api/*` to the
  API and adds the token, handles sign-in (`/bff/link/*`, `/bff/otp/*`) and log-out. The token never reaches the page.
  It's stored in `session.bin` in the app's data folder, encrypted by the OS (Keychain / DPAPI).
- `policy.cjs`: only `jhamgat://app` can load in the window; clicked web links open in the normal browser; only
  notifications, copying and full screen are allowed.
- `src/login.html`: the sign-in page. The chat workspace comes from `../web/chat` (the same code as web.jhamgat.com/chats),
  bundled by `build-renderer.mjs` into `renderer/`.
- To use another API (e.g. a test server), set `JHAMGAT_API=http://host:port`, or put `{"api":"http://host:port"}` in
  `api.json` in the app data folder.

Backend: `DESKTOP` session kind; `POST /api/link/desktop/{start,poll}` (public, rate-limited, no web secret);
`/api/auth/otp/verify` with `"client":"DESKTOP"`. Tests: `backend/src/test/java/np/groupexpenses/DesktopAuthTest.java`.

## Development (Node 24; `npm ci` here and in ../web)
- `npm start`: build pages and run against the live API.
- `npm test`: window/permission policy tests (pop-outs, microphone for voice only).
- `npm run e2e`: the real app against a dev server with demo data (default http://127.0.0.1:18086, dev profile).
  It signs in with a code, then drives every feature above (a second demo user writes back), visits every section, then logs out. Screenshots and
  problems go to `E2E_OUT`. Use `E2E_PHONE=98000000NN` to avoid the 60 s resend wait between runs.
- `npm run build:mac`: DMGs and ZIPs for Apple Silicon and Intel (ad-hoc signed).
- `npm run build:win`: an x64 installer (.exe) and a portable ZIP.

## Not done yet
- Not code-signed or notarized. On a Mac, the first launch needs right-click → Open (or System Settings → Privacy &
  Security → Open Anyway). Windows SmartScreen shows "Unknown publisher" (More info → Run anyway).
- No auto-update: install new versions by hand.
- Plain HTTP to the IP, like the phone app. Move to HTTPS (api.jhamgat.com) before a wide release.

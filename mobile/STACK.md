# QaliFleet mobile app: stack and plan

Status: proposal, December 2026.

## What the app is for

The office works on the web ERP (`qali-suite`). The mobile app is for people in
the field, and for approvers away from a desk:

- **Drivers and operators:** sign in with a PIN, send the start-of-day report,
  start and stop driving (refused with a named reason when the truck is
  blocked), record trips, fuel, expenses and machine hours, send a renewal or an
  inspection booking with a photo of the document, get driving-hours reminders.
- **Approvers (Managing Director, Fleet manager, managers):** approve or reject
  renewals, waive fines (MD only), sign off PR/MRF first-approver stages, see
  reminders and the action list.

Dashboards, scorecards, trip costing and registers stay on the web.

## Where things live

| Repository | Holds | Who uses it |
|---|---|---|
| `qali-fleet` (this repo) | The Flutter app in `mobile/`, its Dart compliance rules, and the generated API client | Drivers, operators, approvers on phones |
| `qali-suite` | The backend: database, row-level security, business rules, the mobile API, push and reminder jobs. Also the web management screens (`app/dashboard/fleet`, approvals, settings, users) | Office staff, Fleet manager, MD, admins on the web |

The two repos meet at one place: **the mobile API contract**.

- qali-suite owns it. Its route handlers validate with zod, and an OpenAPI file
  is generated from those schemas (`openapi/mobile-v1.json`).
- qali-fleet consumes it. CI fetches the file at a pinned qali-suite tag and
  generates the Dart client. A breaking change needs a new version (`/v2`),
  because installed apps update slowly.
- Records, roles, companies and settings are managed on the web. The app never
  creates users or changes settings.
- The blocking rules exist twice, in `lib/fleet-compliance.js` (qali-suite) and
  in Dart here. One JSON file of test cases is the reference. It lives in
  qali-suite (`tests/fixtures/fleet-compliance.cases.json`) and is copied into
  this repo, and both test suites run it.

## Ground rules

1. **qali-suite is the only backend.** No second database or BaaS.
2. **The server decides.** The app can show a block offline, but the server
   re-checks it on sync and its answer wins.
3. **Offline first.** Everything a driver does is saved on the phone and sent
   when the network is back.
4. **Android first.** Most drivers have low-end Android phones. iOS is built
   from the same code for managers.

## Stack

| Concern | Choice |
|---|---|
| SDK | Flutter stable, pinned with FVM |
| Architecture | Feature-first: `data` / `domain` / `presentation` per feature |
| State and DI | Riverpod (with `riverpod_generator`) |
| Navigation | `go_router`, with redirects by sign-in state and role |
| Models | `freezed` + `json_serializable` |
| API client | Generated from the ERP's OpenAPI spec (built from its zod schemas) into a Dio client |
| HTTP | Dio, with interceptors for auth refresh, retry with backoff, `X-Company-Id`, and idempotency keys |
| Local database | Drift (SQLite): cached records plus an **outbox** of unsent actions |
| Background sync | `workmanager`, plus `connectivity_plus` to sync as soon as the network returns |
| Secure storage | `flutter_secure_storage` (Keystore / Keychain) |
| Document photos | `google_mlkit_document_scanner`, compressed with `flutter_image_compress`, uploaded to Cloudinary with a server-signed upload |
| Push | Firebase Cloud Messaging; `flutter_local_notifications` for the 4-hour break and 8-hour limit timers |
| SMS fallback (open decision) | Africa's Talking, sent from the server |
| Crashes and errors | Sentry |
| OTA fixes | Shorebird |
| Localisation | `intl` with ARB files: English first, Swahili ready |
| Lint | `very_good_analysis` |
| Tests | `flutter_test` + `mocktail`, golden tests, Patrol for end-to-end tests |
| CI/CD | GitHub Actions (analyze, test, build); Fastlane to Play internal testing and TestFlight |
| Flavours | dev / staging / prod, with `--dart-define-from-file` |

GPS tracking and maps are not in the prototype. Add them only if they are asked
for: `geolocator` for occasional fixes, or `flutter_background_geolocation` for
continuous tracking.

## Server work in qali-suite

What qali-suite has today (checked against `main` at `c6e9031`):

| Exists | Mobile use |
|---|---|
| `/api/v1` with company API keys (`apiKeyAuth`, `withApiKeyTenant`, response envelope helpers) | Copy the pattern. These keys are per company, for integrations; a phone needs a **per-user** token. |
| NextAuth 5 sessions in cookies | Web only. Mobile needs its own bearer tokens. |
| `lib/push.ts` with web-push (VAPID) and `push_subscriptions` | Browsers only. Add an FCM sender and native device tokens, and have `lib/push.ts` send to both. |
| `app/api/cron/notify-alerts` and other cron routes | Add a daily fleet reminders job. |
| Approvals module (`app/db/schema/approvals.ts`) | Send renewals and fine waivers through it, so web and mobile share one queue. |
| `app/api/upload` and `lib/cloudinary.js` | Add a signed direct upload for document photos. |
| `fleet_vehicles`, `fleet_trips`, `fleet_maintenance`, `app/dashboard/fleet` | The base the phase-1 patch builds on. |
| Tenant bridge in `app/db/tenant.ts` (session company is still a Mongo id, mapped to a Postgres UUID) | Mobile tokens carry the **Postgres UUID**, so mobile never depends on the bridge. |

To add:

1. **Mobile auth** under `/api/mobile/v1/auth`: office users sign in with email
   and password, drivers with a PIN on a registered device. Access tokens last
   15 minutes; refresh tokens rotate, are stored hashed, and can be revoked
   from the web. Tokens carry user id, company UUID and device id.
2. **`withMobileTenant`**, modelled on `withApiKeyTenant`: it checks the token,
   then opens the transaction with the company set, as the non-bypass role.
3. **Endpoints:** start-of-day report, driving sessions (start is refused with
   the block reason), trips, fuel, expenses, plant hours, document periods and
   renewals, inspection bookings, the approvals inbox, reminders, and a
   `GET /sync?since=` to pull changes.
4. **Idempotency:** every write takes an `Idempotency-Key`, so an outbox retry
   is never recorded twice.
5. **Blocking enforced on the server**, in the trip and fuel flows. The handover
   lists this as not yet done.
6. **Native push** (FCM) and the reminders cron.
7. **Web management screens** for the phase-1 tables: periods, renewals,
   bookings, the Fleet manager role, registered devices and driver PINs.
8. **OpenAPI** generated from the zod schemas and published with each release.

### Progress

| Item | State |
|---|---|
| Mobile auth (1), `withMobileTenant` (2), OpenAPI (8) | In qali-suite on branch `feat/mobile-sign-in`, with tests. Guide: `docs/MOBILE-API.md` in qali-suite. `npm run mobile:dev-phone` registers a test phone until the web screens exist. |
| App foundation (phase 1, part) | In `mobile/`: Flutter 3.50.3 app with company-phone enrolment, driver PIN sign-in, personal password sign-in, token refresh, offline start, home screen. 25 unit and widget tests, plus `test/live` run against a real server. CI in `.github/workflows/mobile.yml`. How to run: `mobile/README.md`. |
| Fleet phase-1 patch | Blocked on unpushed qali-suite work. See `erp/README.md`. |
| Everything else above | Not started. Still to do in the foundation: Drift outbox and sync, the generated API client, Sentry, FCM. |

The sign-in model as built: a **shared** phone is registered on the web and
enrolled with a one-time code; drivers then sign in on it with a 4–6 digit PIN
(locked for 15 minutes after five wrong tries), for one 12-hour shift. A
**personal** phone signs in with the web email and password, for 30 days.
Access tokens last 15 minutes, and refresh tokens rotate on every use and end
the session if one is reused.

## Layout

```
mobile/
  lib/
    app/          router, theme, flavours, bootstrap
    core/         api, db (Drift), sync/outbox, auth, errors, widgets
    compliance/   Dart port of fleet-compliance + shared test cases
    features/
      auth/  start_of_day/  driving/  trips/  fuel/  expenses/
      documents/  inspection_bookings/  approvals/  reminders/  plant_usage/
  test/  integration_test/
```

## Phases

0. **Backend groundwork (qali-suite):** land the fleet phase-1 patch on
   current `main`, then mobile auth, `withMobileTenant` and the OpenAPI file.
1. **Foundation (qali-fleet):** scaffold, flavours, CI, sign-in with device
   registration and PIN, sync engine, Dart compliance rules with shared tests.
2. **Driver day:** start-of-day report, start/stop driving with blocks, trips,
   fuel, expenses, renewal and booking uploads, hours reminders.
3. **Approvals:** renewals, fine waiver, PR/MRF first approver, push
   notifications.
4. **Plant:** machine hours against client or project.
5. **Hardening:** Patrol suite on low-end devices, Sentry release health, data
   protection review, Play Store and App Store release.

## Open questions

- Shared phones per truck, or one phone per driver? This decides how PIN sign-in
  and device registration work.
- GPS tracking: wanted, or out of scope?
- Reminder channel: in-app only, push, SMS or email? (Open in the handover.)
- Consent wording and data retention, under the Kenya Data Protection Act.
- Grace period after an inspection booking date (default 0 days).
- `technicalManagerId` now holds any manager (PR/MRF patch 0003). Name it
  `firstApproverId` in the mobile API.

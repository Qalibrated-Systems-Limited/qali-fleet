# QaliFleet server

The QaliFleet app's own backend, apart from QaliSuite: its own PostgreSQL
database, the phone API the app talks to, and the office pages where the
fleet is run.

| Part | Where |
|---|---|
| Phone API, `/api/mobile/v1` (sign-in, sync, records) | `app/api/mobile/v1/` |
| Office pages: Overview, Approvals, Records, Phones & PINs, Fleet setup, People | `app/(office)/` |
| Sign-in and the session checks | `app/actions/auth.ts`, `lib/server/tenant.ts` |
| Fleet rules shared with the app (events, approvals, setup) | `lib/mobile/` |
| Database access and its scopes | `lib/server/db.ts`, `lib/server/repositories/` |
| Schema | `db/migrations/` |
| Health check, `/api/health` | `app/api/health/route.ts` |

## How the data is kept apart

Several companies can share one server. Every table holds a `company_id`,
and PostgreSQL row-level security keeps each company to its own rows: the
server connects as `qalifleet_app`, which does not own the tables, and each
request sets its company on its transaction. With no company set a table
returns nothing. A phone credential (enrolment code, device secret, refresh
token) can see only its own row until it has proved itself.

## Roles

| Role | Can |
|---|---|
| Admin | Everything, including People |
| Fleet Manager, Operations Manager | Vehicles, drivers, phones and PINs; approve renewals; confirm cash |
| Managing Director | Approve renewals; see everything |
| Accountant, Finance Manager | Confirm the cash drivers declare |
| Driver | The phone app only, with a PIN on a company phone |

A role change, a password change or deactivating someone ends their
sessions everywhere, on the web and on phones, on their next request.

## Run it on your computer

Needs Node 22 and PostgreSQL 14 or later (or just Docker: see
`deploy/README.md`).

```bash
npm install --legacy-peer-deps
cp .env.example .env          # fill it in
```

Create the two database roles and the database once (as the postgres superuser):

```sql
CREATE ROLE qalifleet LOGIN PASSWORD '...';
CREATE ROLE qalifleet_app LOGIN PASSWORD '...';
CREATE DATABASE qalifleet OWNER qalifleet;
```

```bash
npm run db:migrate
npm run setup -- --company "Your Company" --admin-name "Your Name" --admin-email you@example.com
npm run dev                   # http://localhost:3100
```

`setup` prints a one-time password; you choose your own at the first sign-in.
Then on the office pages: Fleet setup (vehicles, drivers, documents), Phones &
PINs (company phones, PINs), People (office staff).

## Tests

```bash
npm test
```

The database tests need `.env.test` with `DATABASE_URL` and
`MIGRATION_DATABASE_URL` for a scratch database (they empty it), and
`TEST_ADMIN_DATABASE_URL`, a superuser on it, for the test fixtures. Without
`DATABASE_URL` they are skipped.

## Moving a fleet over from QaliSuite

In QaliSuite: QaliFleet → Fleet setup → Load or download → Download the
setup. Here: Fleet setup → Load or download → load that file. People and
PINs are not in the file: register the drivers' PINs and the office people
again here.

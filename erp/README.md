# ERP (qali-suite) patches

These change the `qali-suite` repository, not this one. They are kept here
until they can be pushed to `qali-suite`.

| File | Applies to | Notes |
|---|---|---|
| `qali-suite_fleet-phase1_uncommitted.patch` | `qali-suite` at the commit in `BASE.txt`, branch `feat/fleet-equipment-phase1` | Fleet document periods, renewals, inspection bookings, blocking rules, Fleet Manager role, tests. Files listed in `CHANGED_FILES.txt`. |
| `0003-PR-MRF-first-approver-is-a-manager.patch` | `qali-suite` purchase requests / MRF module | `git am` format. Every PR/MRF gets a first approver picked from all managerial roles. |

## Status (18 Dec 2026)

- **Fleet phase 1 does not apply to `qali-suite` main yet.** It was written on
  top of commit `548d7c1`, which exists only on Henry's machine. That commit sits
  on unpushed work: migrations 162–165 (fleet plant, fuel, daily reports, plant
  operators) and the `fleet-plant`, `fleet-fuel` and `fleet-daily-report`
  schema files, which the patch imports. GitHub `main` stops at migration 161.
  Get that work first. On the machine that has it, in the qali-suite folder:

      git fetch origin
      git bundle create qali-suite-fleet.bundle origin/main..feat/fleet-equipment-phase1

  Migration numbers will also need renumbering: `qali-suite` has since added
  `20261218T091450_phones_sign_in_on_registered_devices` as migration 162.
- **The PR/MRF patch is not for `qali-suite`.** It changes
  `src/app/api/purchase-requests/` and uses Prisma; qali-suite has no `src/`
  folder and uses Drizzle. Its target repository is still to be confirmed.

Apply in a `qali-suite` checkout, once the base work is available:

    git checkout 548d7c12c206bdf8775715881274dfec743c60a7 -b feat/fleet-equipment-phase1
    git apply --index /path/to/qali-suite_fleet-phase1_uncommitted.patch
    git am /path/to/0003-PR-MRF-first-approver-is-a-manager.patch

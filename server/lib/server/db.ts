import "server-only";
import { drizzle } from "drizzle-orm/postgres-js";
import { sql } from "drizzle-orm";
import postgres from "postgres";

/**
 * The database. Connects on first use, as DATABASE_URL: a role that does NOT
 * own the tables, so row-level security applies to every query
 * (db/migrations/0001_init.sql).
 *
 * Every query on company data runs inside one of the scopes below, which set
 * the company (or the one credential being checked) on the transaction with
 * set_config(..., true): transaction-local, so a pooled connection never
 * carries one request's company into the next. With nothing set, a table
 * returns no rows.
 */
let _db: ReturnType<typeof drizzle> | null = null;

function connect() {
  if (_db) return _db;
  if (!process.env.DATABASE_URL) throw new Error("DATABASE_URL is not set. See .env.example.");
  const client = postgres(process.env.DATABASE_URL, {
    max: Number(process.env.PGPOOL_MAX ?? 10),
    prepare: false,
    onnotice: () => {},
  });
  _db = drizzle(client);
  return _db;
}

export const db = new Proxy({} as ReturnType<typeof drizzle>, {
  get(_target, prop) {
    const real = connect() as unknown as Record<string | symbol, unknown>;
    const value = real[prop];
    return typeof value === "function" ? value.bind(real) : value;
  },
});

export type Tx = Parameters<Parameters<typeof db.transaction>[0]>[0];

/** One company's rows. `userId` is who is acting, for the audit log. */
export async function withTenant<T>(companyId: string, fn: (tx: Tx) => Promise<T>, userId?: string | null): Promise<T> {
  if (!companyId) throw new Error("withTenant called without a companyId");
  return db.transaction(async (tx) => {
    await tx.execute(sql`SELECT set_config('app.company_id', ${companyId}, true)`);
    if (userId) await tx.execute(sql`SELECT set_config('app.user_id', ${userId}, true)`);
    return fn(tx);
  });
}

/**
 * Signing in with an email and password, before the company is known: the
 * users table shows the one row with this email (policy sign_in_lookup), and
 * nothing else.
 */
export async function withSignInScope<T>(email: string, fn: (tx: Tx) => Promise<T>): Promise<T> {
  return db.transaction(async (tx) => {
    await tx.execute(sql`SELECT set_config('app.sign_in_email', ${email.trim().toLowerCase()}, true)`);
    return fn(tx);
  });
}

/** The setting each mobile credential's lookup policy reads. */
const MOBILE_CREDENTIAL_SETTINGS = {
  enrolment: "app.mobile_enrolment_hash",
  device: "app.mobile_device_hash",
  refresh: "app.mobile_refresh_hash",
} as const;

export type MobileCredential = keyof typeof MOBILE_CREDENTIAL_SETTINGS;

/**
 * A phone credential (enrolment code, device secret, refresh token) by its
 * hash, before the company is known: the matching table shows that one row,
 * for reading. `enter` then sets the company the ROW names, never one from
 * the request, and the rest of the transaction is an ordinary tenant one.
 */
export async function withMobileCredentialScope<T>(
  credential: MobileCredential,
  hash: string,
  fn: (tx: Tx, enter: (companyId: string, userId?: string | null) => Promise<void>) => Promise<T>,
): Promise<T> {
  if (!hash) throw new Error("withMobileCredentialScope called without a hash");
  const setting = MOBILE_CREDENTIAL_SETTINGS[credential];
  return db.transaction(async (tx) => {
    await tx.execute(sql`SELECT set_config(${setting}, ${hash}, true)`);
    const enter = async (companyId: string, userId?: string | null) => {
      if (!companyId) throw new Error("enter called without a companyId");
      await tx.execute(sql`SELECT set_config('app.company_id', ${companyId}, true)`);
      if (userId) await tx.execute(sql`SELECT set_config('app.user_id', ${userId}, true)`);
    };
    return fn(tx, enter);
  });
}

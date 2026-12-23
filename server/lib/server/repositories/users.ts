import { sql } from "drizzle-orm";
import type { Tx } from "../db";

/**
 * People on the QaliFleet server: office staff and drivers. One company each.
 * TENANT scope (row-level security), except findUserForSignIn, which runs
 * under withSignInScope and sees only the row for that email.
 */

type Row = Record<string, unknown>;
const rowsOf = (r: unknown) => r as unknown as Row[];
const iso = (v: unknown) => (v == null ? null : v instanceof Date ? v.toISOString() : String(v));

export interface UserRow {
  id: string;
  companyId: string;
  name: string;
  email: string;
  role: string;
  status: "active" | "inactive";
  phone: string;
  hasPassword: boolean;
  mustChangePassword: boolean;
  tokenVersion: number;
  lastSignInAt: string | null;
  createdAt: string;
}

function shape(r: Row): UserRow {
  return {
    id: String(r.id),
    companyId: String(r.company_id),
    name: String(r.name),
    email: String(r.email),
    role: String(r.role),
    status: r.status === "inactive" ? "inactive" : "active",
    phone: String(r.phone ?? ""),
    hasPassword: r.password_hash != null,
    mustChangePassword: Boolean(r.must_change_password),
    tokenVersion: Number(r.token_version ?? 0),
    lastSignInAt: iso(r.last_sign_in_at),
    createdAt: String(iso(r.created_at)),
  };
}

/** Under withSignInScope: the person with this email, with their password hash. */
export async function findUserForSignIn(tx: Tx, email: string) {
  const [r] = rowsOf(
    await tx.execute(sql`SELECT * FROM users WHERE lower(email) = ${email.trim().toLowerCase()}`),
  );
  if (!r) return null;
  return { ...shape(r), passwordHash: (r.password_hash as string) ?? null };
}

export async function listCompanyUsers(tx: Tx): Promise<UserRow[]> {
  return rowsOf(await tx.execute(sql`SELECT * FROM users ORDER BY lower(name)`)).map(shape);
}

export async function getUser(tx: Tx, id: string): Promise<(UserRow & { passwordHash: string | null }) | null> {
  const [r] = rowsOf(await tx.execute(sql`SELECT * FROM users WHERE id = ${id}`));
  return r ? { ...shape(r), passwordHash: (r.password_hash as string) ?? null } : null;
}

/** Anywhere on the server, not only this company: an email is one person. */
export async function emailTaken(tx: Tx, email: string): Promise<boolean> {
  const [r] = rowsOf(await tx.execute(sql`SELECT email_taken(${email}) AS taken`));
  return Boolean(r?.taken);
}

export async function countActiveUsers(tx: Tx): Promise<number> {
  const [r] = rowsOf(await tx.execute(sql`SELECT count(*)::int AS n FROM users WHERE status = 'active'`));
  return Number(r?.n ?? 0);
}

export async function createUser(
  tx: Tx,
  input: {
    id: string;
    companyId: string;
    name: string;
    email: string;
    role: string;
    phone?: string;
    passwordHash: string | null;
    mustChangePassword?: boolean;
    actor: { id?: string | null; name?: string | null };
  },
): Promise<UserRow> {
  const [r] = rowsOf(
    await tx.execute(sql`
      INSERT INTO users (id, company_id, name, email, role, phone, password_hash, must_change_password,
                         created_by_id, created_by_name)
      VALUES (${input.id}, ${input.companyId}, ${input.name.trim()}, ${input.email.trim().toLowerCase()}, ${input.role},
              ${input.phone ?? ""}, ${input.passwordHash}, ${Boolean(input.mustChangePassword)},
              ${input.actor.id ?? null}, ${input.actor.name ?? null})
      RETURNING *
    `),
  );
  return shape(r);
}

/**
 * Changes a person. A role or status change bumps their token version, so
 * every office cookie and phone session they hold stops working at once.
 */
export async function updateUser(
  tx: Tx,
  id: string,
  change: { name?: string; email?: string; role?: string; phone?: string; status?: "active" | "inactive" },
): Promise<UserRow | null> {
  const [before] = rowsOf(await tx.execute(sql`SELECT role, status FROM users WHERE id = ${id}`));
  if (!before) return null;
  const bump = (change.role != null && change.role !== before.role) || (change.status != null && change.status !== before.status);
  const [r] = rowsOf(
    await tx.execute(sql`
      UPDATE users SET
        name = COALESCE(${change.name ?? null}, name),
        email = COALESCE(${change.email?.trim().toLowerCase() ?? null}, email),
        role = COALESCE(${change.role ?? null}, role),
        phone = COALESCE(${change.phone ?? null}, phone),
        status = COALESCE(${change.status ?? null}, status),
        token_version = token_version + ${bump ? 1 : 0},
        updated_at = now()
      WHERE id = ${id}
      RETURNING *
    `),
  );
  return r ? shape(r) : null;
}

/** Sets a password (bcrypt hash) and ends every session they hold. */
export async function setPasswordHash(tx: Tx, id: string, hash: string, mustChange: boolean): Promise<boolean> {
  const rows = rowsOf(
    await tx.execute(sql`
      UPDATE users SET password_hash = ${hash}, must_change_password = ${mustChange},
                       token_version = token_version + 1, updated_at = now()
       WHERE id = ${id} RETURNING id
    `),
  );
  return rows.length > 0;
}

export async function noteSignIn(tx: Tx, id: string): Promise<void> {
  await tx.execute(sql`UPDATE users SET last_sign_in_at = now() WHERE id = ${id}`);
}

export async function getCompany(tx: Tx) {
  const [r] = rowsOf(await tx.execute(sql`SELECT id, name, slug, is_active, max_users FROM companies LIMIT 1`));
  if (!r) return null;
  return {
    id: String(r.id),
    name: String(r.name),
    slug: String(r.slug),
    isActive: Boolean(r.is_active),
    maxUsers: r.max_users == null ? null : Number(r.max_users),
  };
}

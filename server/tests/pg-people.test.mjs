/**
 * People and the office session, against a real database as the app role:
 * who is let in to the office pages, the last Admin, role changes and
 * password resets ending sessions, and the company's limit on people.
 * app/actions/people.ts, lib/server/tenant.ts. Skipped unless DATABASE_URL is set.
 */
import { describe, it, expect, beforeAll, afterAll, beforeEach, vi } from "vitest";
import postgres from "postgres";
import bcrypt from "bcryptjs";
import { randomUUID } from "node:crypto";

const DATABASE_URL = process.env.DATABASE_URL;
const ADMIN_URL = process.env.TEST_ADMIN_DATABASE_URL;
const suite = DATABASE_URL ? describe : describe.skip;

let signedIn = null;
vi.mock("server-only", () => ({}));
vi.mock("next/cache", () => ({ revalidatePath: vi.fn() }));
vi.mock("next/headers", () => ({
  cookies: async () => ({ get: (name) => (name === "qf_office" && signedIn ? { value: signedIn } : undefined) }),
  headers: async () => new Headers(),
}));

const { signOfficeSession, verifyOfficeSession } = await import("@/lib/server/officeSession");
const { currentOfficeUser } = await import("@/lib/server/tenant");
const { withTenant } = await import("@/lib/server/db");
const repo = await import("@/lib/server/repositories/mobileAuth");
const auth = await import("@/lib/server/mobileAuth");
const people = await import("@/app/actions/people");
const { passwordProblem, oneTimePassword } = await import("@/lib/passwords");

const form = (fields) => {
  const f = new FormData();
  for (const [k, v] of Object.entries(fields)) f.set(k, v);
  return f;
};

suite("people and the office session", () => {
  let admin;
  let co;
  let other;
  const U = {};

  beforeAll(() => {
    admin = postgres(ADMIN_URL, { max: 1, onnotice: () => {} });
  });
  afterAll(async () => {
    if (admin) await admin.end();
  });

  beforeEach(async () => {
    await admin`TRUNCATE companies CASCADE`;
    co = randomUUID();
    other = randomUUID();
    await admin`INSERT INTO companies (id, name, slug) VALUES (${co}, 'Haulage', ${"h-" + co.slice(0, 8)}), (${other}, 'Elsewhere', ${"e-" + other.slice(0, 8)})`;
    for (const [key, name, role, company] of [
      ["boss", "Grace Wanjiru", "Admin", co],
      ["fleet", "Peter Mwale", "Fleet Manager", co],
      ["driver", "John Banda", "Driver", co],
      ["outsider", "Kwame Mensah", "Admin", other],
    ]) {
      U[key] = randomUUID();
      await admin`
        INSERT INTO users (id, company_id, name, email, role, password_hash)
        VALUES (${U[key]}, ${company}, ${name}, ${key + "@example.test"}, ${role}, ${await bcrypt.hash("correct horse battery", 4)})
      `;
    }
    signedIn = null;
  });

  const as = async (key, { company = co, tokenVersion = 0 } = {}) => {
    signedIn = await signOfficeSession({ userId: U[key], companyId: company, tokenVersion });
  };

  it("lets in an office person with a valid cookie, and no one else", async () => {
    expect(await currentOfficeUser()).toBeNull();
    await as("boss");
    expect(await currentOfficeUser()).toMatchObject({ name: "Grace Wanjiru", role: "Admin", companyName: "Haulage" });

    await as("driver");
    expect(await currentOfficeUser()).toBeNull(); // drivers use the phone app
    await as("boss", { tokenVersion: 1 });
    expect(await currentOfficeUser()).toBeNull(); // signed before a password or role change
    await as("boss", { company: other });
    expect(await currentOfficeUser()).toBeNull(); // a cookie naming another company finds nobody
    signedIn = "not.a.token";
    expect(await currentOfficeUser()).toBeNull();
    expect(await verifyOfficeSession(signedIn)).toBeNull();
  });

  it("shows People to Admins only, and only their own company", async () => {
    await as("fleet");
    await expect(people.getPeople()).rejects.toThrow(/cannot do this/);
    await as("boss");
    const list = await people.getPeople();
    expect(list.people.map((p) => p.name)).toEqual(["Grace Wanjiru", "John Banda", "Peter Mwale"]);
  });

  it("adds an office person with a one-time password they must change", async () => {
    await as("boss");
    const out = await people.addPerson(null, form({ name: "Ann Otieno", email: "Ann@Example.test", role: "Accountant" }));
    expect(out).toMatchObject({ success: true });
    expect(out.password).toMatch(/^[A-Za-z0-9]{4}-[A-Za-z0-9]{4}-[A-Za-z0-9]{4}$/);
    const [ann] = await admin`SELECT email, role, must_change_password, password_hash FROM users WHERE name = 'Ann Otieno'`;
    expect(ann).toMatchObject({ email: "ann@example.test", role: "Accountant", must_change_password: true });
    expect(await bcrypt.compare(out.password, ann.password_hash)).toBe(true);

    expect((await people.addPerson(null, form({ name: "Copy Cat", email: "ann@example.test", role: "Accountant" }))).error).toMatch(/already has an account/);
    // An email is one person on the whole server, whichever company has it.
    expect((await people.addPerson(null, form({ name: "Copy Cat", email: "outsider@example.test", role: "Accountant" }))).error).toMatch(/already has an account/);
    expect((await people.addPerson(null, form({ name: "Drive Er", email: "d@example.test", role: "Driver" }))).error).toBeTruthy();
  });

  it("keeps the last active Admin", async () => {
    await as("boss");
    const demote = await people.savePerson(null, form({ id: U.boss, name: "Grace Wanjiru", role: "Fleet Manager", phone: "", status: "active" }));
    expect(demote.error).toMatch(/only active Admin/);
    const off = await people.savePerson(null, form({ id: U.boss, name: "Grace Wanjiru", role: "Admin", phone: "", status: "inactive" }));
    expect(off.error).toMatch(/only active Admin/);

    await people.savePerson(null, form({ id: U.fleet, name: "Peter Mwale", role: "Admin", phone: "", status: "active" }));
    const now = await people.savePerson(null, form({ id: U.boss, name: "Grace Wanjiru", role: "Fleet Manager", phone: "", status: "active" }));
    expect(now.success).toBe(true);
  });

  it("ends someone's phone sessions when their role changes", async () => {
    const PHONE = { platform: "android", model: "A15", appVersion: "0.3.0" };
    const signed = await auth.signInWithPassword({ email: "fleet@example.test", password: "correct horse battery", ...PHONE });
    expect(signed.ok).toBe(true);
    await as("boss");
    await people.savePerson(null, form({ id: U.fleet, name: "Peter Mwale", role: "Accountant", phone: "", status: "active" }));
    const [s] = await admin`SELECT revoked_at FROM mobile_sessions WHERE user_id = ${U.fleet}`;
    expect(s.revoked_at).not.toBeNull();
    const [u] = await admin`SELECT role, token_version FROM users WHERE id = ${U.fleet}`;
    expect(u).toMatchObject({ role: "Accountant", token_version: 1 });
    // The new role is what the next sign-in gets.
    const again = await auth.signInWithPassword({ email: "fleet@example.test", password: "correct horse battery", ...PHONE });
    expect(again.data.user.role).toBe("Accountant");
  });

  it("gives a PIN-only driver an email and a password when an Admin resets it", async () => {
    await admin`UPDATE users SET email = 'driver-1@drivers.qalifleet.invalid', password_hash = NULL WHERE id = ${U.driver}`;
    await as("boss");
    expect((await people.resetPassword(null, form({ id: U.driver, email: "" }))).error).toMatch(/Write the email/);
    const out = await people.resetPassword(null, form({ id: U.driver, email: "john@example.test" }));
    expect(out.success).toBe(true);
    const [john] = await admin`SELECT email, must_change_password, token_version FROM users WHERE id = ${U.driver}`;
    expect(john).toMatchObject({ email: "john@example.test", must_change_password: true, token_version: 1 });
    expect((await people.resetPassword(null, form({ id: U.boss }))).error).toMatch(/your own password/);
  });

  it("keeps to the company's limit on active people", async () => {
    await admin`UPDATE companies SET max_users = 3 WHERE id = ${co}`;
    await as("boss");
    expect((await people.addPerson(null, form({ name: "One More", email: "one@example.test", role: "Accountant" }))).error).toMatch(/may have 3 active people/);
    await people.savePerson(null, form({ id: U.driver, name: "John Banda", role: "Driver", phone: "", status: "inactive" }));
    expect((await people.addPerson(null, form({ name: "One More", email: "one@example.test", role: "Accountant" }))).success).toBe(true);
    // Bringing John back would go over.
    expect((await people.savePerson(null, form({ id: U.driver, name: "John Banda", role: "Driver", phone: "", status: "active" }))).error).toMatch(/may have 3/);
  });

  it("will not rename a driver here, where the phones would lose their records", async () => {
    await as("boss");
    const out = await people.savePerson(null, form({ id: U.driver, name: "Johnny Banda", role: "Driver", phone: "", status: "active" }));
    expect(out.error).toMatch(/renamed on Fleet setup/);
  });

  it("asks for passwords that are hard to guess", () => {
    expect(passwordProblem("short")).toMatch(/10 characters/);
    expect(passwordProblem("aaaaaaaaaaaa")).toMatch(/different characters/);
    expect(passwordProblem("mypassword123")).toMatch(/too easy/);
    expect(passwordProblem("grace-is-here-1", { email: "grace@x.test" })).toMatch(/your email/);
    expect(passwordProblem("Kilimanjaro-2026!")).toBeNull();
    expect(new Set(Array.from({ length: 50 }, oneTimePassword)).size).toBe(50);
  });
});

#!/usr/bin/env node
/**
 * The first company on this server, and its first admin. Run once, after
 * `npm run db:migrate`:
 *
 *   npm run setup -- --company "Qalibrated Systems Limited" \
 *                    --admin-name "Grace Wanjiru" --admin-email grace@example.com
 *
 * Prints a one-time password; the admin changes it at their first sign-in.
 * Everything else (people, vehicles, drivers, phones) is done on the office
 * pages. Add --password "..." to choose the password instead (12+ characters).
 * --max-users N limits how many active people the company may have.
 *
 * Runs as MIGRATION_DATABASE_URL, the owner of the tables.
 */
import { randomBytes, randomUUID } from "node:crypto";
import bcrypt from "bcryptjs";
import postgres from "postgres";

const args = process.argv.slice(2);
const flag = (name) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 ? args[i + 1] : undefined;
};

const url = process.env.MIGRATION_DATABASE_URL;
if (!url) {
  console.error("Set MIGRATION_DATABASE_URL. See .env.example.");
  process.exit(1);
}
const company = flag("company")?.trim();
const name = flag("admin-name")?.trim();
const email = flag("admin-email")?.trim().toLowerCase();
const chosen = flag("password");
const maxUsers = flag("max-users") ? Number(flag("max-users")) : null;

if (!company || !name || !email) {
  console.error('Usage: npm run setup -- --company "Name" --admin-name "Full Name" --admin-email you@example.com [--password "..."] [--max-users N]');
  process.exit(1);
}
if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
  console.error("That email address does not look right.");
  process.exit(1);
}
if (chosen != null && chosen.length < 12) {
  console.error("Choose a password of at least 12 characters, or leave --password out for a generated one.");
  process.exit(1);
}
if (maxUsers != null && !(Number.isInteger(maxUsers) && maxUsers > 0)) {
  console.error("--max-users is a whole number above 0.");
  process.exit(1);
}

const password = chosen ?? randomBytes(12).toString("base64url");
const slug = company.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 40) || "company";
const sql = postgres(url, { max: 1, onnotice: () => {} });

try {
  const [{ taken }] = await sql`SELECT email_taken(${email}) AS taken`;
  if (taken) throw new Error(`${email} already has an account on this server.`);
  const companyId = randomUUID();
  await sql.begin(async (tx) => {
    await tx`SELECT set_config('app.company_id', ${companyId}, true)`;
    await tx`INSERT INTO companies (id, name, slug, max_users) VALUES (${companyId}, ${company}, ${`${slug}-${companyId.slice(0, 6)}`}, ${maxUsers})`;
    await tx`
      INSERT INTO users (id, company_id, name, email, role, password_hash, must_change_password, created_by_name)
      VALUES (${randomUUID()}, ${companyId}, ${name}, ${email}, 'Admin', ${await bcrypt.hash(password, 10)}, ${chosen == null}, 'setup')
    `;
    await tx`SELECT audit_note('company_created', 'companies', ${companyId}, ${company}, NULL, NULL, ${companyId}::uuid, NULL)`;
  });
  console.log(`\n✓ ${company} is set up, with ${name} as Admin.\n`);
  console.log(`  Sign in at ${process.env.PUBLIC_URL || "the server address"}/login`);
  console.log(`  Email:    ${email}`);
  if (chosen == null) {
    console.log(`  Password: ${password}   (one time: they choose their own at first sign-in)`);
  }
  console.log("");
} catch (err) {
  console.error(`\n✗ ${err.message}`);
  process.exitCode = 1;
} finally {
  await sql.end();
}

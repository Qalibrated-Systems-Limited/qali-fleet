#!/usr/bin/env node
/**
 * Applies db/migrations/*.sql in name order, each once, in a transaction, and
 * grants the app role what it needs. Runs as the owner of the database:
 *
 *   MIGRATION_DATABASE_URL=postgres://qalifleet:...@host/qalifleet npm run db:migrate
 *
 * Safe to run again: applied files are recorded in schema_migrations.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import postgres from "postgres";

const url = process.env.MIGRATION_DATABASE_URL;
const appRole = process.env.DB_APP_ROLE || "qalifleet_app";
if (!url) {
  console.error("Set MIGRATION_DATABASE_URL (the database owner). See .env.example.");
  process.exit(1);
}
if (!/^[a-z_][a-z0-9_]*$/.test(appRole)) {
  console.error(`DB_APP_ROLE "${appRole}" is not a plain role name.`);
  process.exit(1);
}

const dir = path.join(path.dirname(fileURLToPath(import.meta.url)), "..", "db", "migrations");
const sql = postgres(url, { max: 1, onnotice: () => {} });

try {
  await sql`CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())`;
  const done = new Set((await sql`SELECT name FROM schema_migrations`).map((r) => r.name));
  const files = fs.readdirSync(dir).filter((f) => f.endsWith(".sql")).sort();
  let applied = 0;
  for (const file of files) {
    if (done.has(file)) continue;
    const text = fs.readFileSync(path.join(dir, file), "utf8");
    await sql.begin(async (tx) => {
      await tx.unsafe(text);
      await tx`INSERT INTO schema_migrations (name) VALUES (${file})`;
    });
    console.log(`  applied ${file}`);
    applied++;
  }

  const [{ exists }] = await sql`SELECT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = ${appRole}) AS exists`;
  if (!exists) {
    console.error(`\nThe role ${appRole} does not exist. Create it (see deploy/README.md) and run this again.`);
    process.exit(1);
  }
  const [{ bypass, superuser }] = await sql`SELECT rolbypassrls AS bypass, rolsuper AS superuser FROM pg_roles WHERE rolname = ${appRole}`;
  if (bypass || superuser) {
    console.error(`\n${appRole} is a superuser or bypasses row-level security. The app must connect as an ordinary role.`);
    process.exit(1);
  }
  await sql.unsafe(`
    GRANT USAGE ON SCHEMA public TO ${appRole};
    GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO ${appRole};
    REVOKE INSERT, UPDATE, DELETE ON audit_log FROM ${appRole};
    REVOKE ALL ON schema_migrations FROM ${appRole};
    GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO ${appRole};
    GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO ${appRole};
  `);
  console.log(applied ? `\n✓ ${applied} migration(s) applied; ${appRole} granted.` : `✓ Up to date; ${appRole} granted.`);
} catch (err) {
  console.error("\n✗ Migration failed:", err.message);
  process.exitCode = 1;
} finally {
  await sql.end();
}

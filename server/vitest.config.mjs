import { defineConfig } from "vitest/config";
import { fileURLToPath } from "node:url";
import fs from "node:fs";

/**
 * Tests read .env.test (if present) for DATABASE_URL and MIGRATION_DATABASE_URL.
 * Database tests SKIP when DATABASE_URL is unset.
 */
const fileEnv = {};
for (const name of [".env.test", ".env.test.local"]) {
  if (!fs.existsSync(name)) continue;
  for (const line of fs.readFileSync(name, "utf8").split("\n")) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
    if (m) fileEnv[m[1]] = m[2];
  }
}

export default defineConfig({
  resolve: { alias: { "@": fileURLToPath(new URL(".", import.meta.url)) } },
  test: {
    include: ["tests/**/*.test.{js,mjs,ts}"],
    env: { ...fileEnv, ...Object.fromEntries(Object.entries(process.env).filter(([k]) => k in fileEnv)) },
    // Database suites TRUNCATE; one at a time.
    fileParallelism: false,
    testTimeout: 30000,
  },
});

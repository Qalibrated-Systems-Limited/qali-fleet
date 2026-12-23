import { sql } from "drizzle-orm";
import { db } from "@/lib/server/db";
import pkg from "@/package.json";

export const dynamic = "force-dynamic";

/** For the load balancer and Docker: the server is up and reaches its database. */
export async function GET() {
  try {
    await db.execute(sql`SELECT 1`);
    return Response.json({ ok: true, service: "qalifleet", version: pkg.version });
  } catch {
    return Response.json({ ok: false, service: "qalifleet", error: "database unreachable" }, { status: 503 });
  }
}

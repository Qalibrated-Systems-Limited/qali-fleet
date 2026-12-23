import "server-only";
import { sql } from "drizzle-orm";
import { db, type Tx } from "./db";

export type AuditNote = {
  action: string;
  entityTable?: string | null;
  entityId?: string | null;
  summary?: string | null;
  /** Only needed outside a company transaction (a failed sign-in). */
  companyId?: string | null;
  actorId?: string | null;
};

async function requestMeta(): Promise<{ ip: string | null; ua: string | null }> {
  try {
    const { headers } = await import("next/headers");
    const h = await headers();
    const ip = (h.get("x-forwarded-for") || h.get("x-real-ip") || "").split(",")[0].trim() || null;
    return { ip, ua: h.get("user-agent") };
  } catch {
    return { ip: null, ua: null };
  }
}

/**
 * Writes to the audit log through audit_note(). Never throws: a failed audit
 * write must not stop the thing being audited; it is logged instead.
 */
export async function noteAudit(event: AuditNote, tx?: Tx): Promise<void> {
  try {
    const { ip, ua } = await requestMeta();
    const runner = tx ?? db;
    await runner.execute(sql`
      SELECT audit_note(
        ${event.action}, ${event.entityTable ?? null}, ${event.entityId ?? null}, ${event.summary ?? null},
        ${ip}, ${ua}, ${event.companyId ?? null}::uuid, ${event.actorId ?? null}
      )
    `);
  } catch (err) {
    console.error("[audit] could not record", event.action, err);
  }
}

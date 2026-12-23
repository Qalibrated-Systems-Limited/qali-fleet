import { randomUUID } from "node:crypto";

/** The response envelope the app reads: { success, data | error, meta }. */
const meta = () => ({ requestId: randomUUID(), timestamp: new Date().toISOString() });

export function okResponse(data: unknown, status = 200): Response {
  return Response.json({ success: true, data, meta: meta() }, { status });
}

export function errorResponse(code: string, message: string, status = 400, extra: Record<string, unknown> = {}): Response {
  return Response.json({ success: false, error: { code, message, ...extra }, meta: meta() }, { status });
}

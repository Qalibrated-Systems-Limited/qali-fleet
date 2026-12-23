import { hkdfSync } from "node:crypto";
import { SignJWT, jwtVerify } from "jose";

/**
 * The office sign-in cookie: a signed token naming the person, their company
 * and their token version. Pages and actions check it against the database on
 * every request (lib/server/tenant.ts), so a password change, a role change
 * or deactivation ends the session at once.
 *
 * Its key is derived from AUTH_SECRET under its own label, so it can never
 * be confused with a phone access token.
 */

export const OFFICE_COOKIE = "qf_office";
export const OFFICE_SESSION_HOURS = 12;
const ISSUER = "qalifleet-office";

let key: Uint8Array | null = null;
function officeKey(): Uint8Array {
  if (key) return key;
  const secret = process.env.AUTH_SECRET;
  if (!secret || secret.length < 32) throw new Error("AUTH_SECRET must be set, at least 32 characters. See .env.example.");
  key = new Uint8Array(hkdfSync("sha256", secret, "qalifleet", "office-session-v1", 32));
  return key;
}

export interface OfficeClaims {
  userId: string;
  companyId: string;
  tokenVersion: number;
}

export async function signOfficeSession(c: OfficeClaims): Promise<string> {
  return new SignJWT({ cid: c.companyId, tv: c.tokenVersion })
    .setProtectedHeader({ alg: "HS256" })
    .setSubject(c.userId)
    .setIssuer(ISSUER)
    .setIssuedAt()
    .setExpirationTime(`${OFFICE_SESSION_HOURS}h`)
    .sign(officeKey());
}

export async function verifyOfficeSession(token: string | undefined | null): Promise<OfficeClaims | null> {
  if (!token) return null;
  try {
    const { payload } = await jwtVerify(token, officeKey(), { issuer: ISSUER, algorithms: ["HS256"] });
    if (typeof payload.sub !== "string" || typeof payload.cid !== "string" || typeof payload.tv !== "number") return null;
    return { userId: payload.sub, companyId: payload.cid, tokenVersion: payload.tv };
  } catch {
    return null;
  }
}

export const secureCookies = () => (process.env.PUBLIC_URL ?? "").startsWith("https://");

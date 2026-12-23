import { randomBytes } from "node:crypto";

/** Why a password will not do, or null. */
export function passwordProblem(pw: string, who?: { email?: string; name?: string }): string | null {
  if (pw.length < 10) return "Use at least 10 characters.";
  if (pw.length > 200) return "That password is too long.";
  if (new Set(pw).size < 5) return "Use more different characters.";
  const lower = pw.toLowerCase();
  const local = who?.email?.split("@")[0]?.toLowerCase();
  if (local && local.length >= 3 && lower.includes(local)) return "Do not use your email in your password.";
  if (["password", "qalifleet", "1234567890", "qwertyuiop"].some((w) => lower.includes(w))) {
    return "That password is too easy to guess.";
  }
  return null;
}

/** A one-time password the person replaces at their first sign-in. */
export function oneTimePassword(): string {
  // No 0/O, 1/l/I: it is read out or copied by hand.
  const alphabet = "abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789";
  const bytes = randomBytes(12);
  let out = "";
  for (let i = 0; i < 12; i++) out += alphabet[bytes[i] % alphabet.length];
  return `${out.slice(0, 4)}-${out.slice(4, 8)}-${out.slice(8)}`;
}

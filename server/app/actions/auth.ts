"use server";

import bcrypt from "bcryptjs";
import { cookies, headers } from "next/headers";
import { redirect } from "next/navigation";
import { withSignInScope, withTenant } from "@/lib/server/db";
import { findUserForSignIn, getUser, noteSignIn, setPasswordHash } from "@/lib/server/repositories/users";
import { noteAudit } from "@/lib/server/audit";
import { OFFICE_COOKIE, OFFICE_SESSION_HOURS, secureCookies, signOfficeSession } from "@/lib/server/officeSession";
import { currentOfficeUser } from "@/lib/server/tenant";
import { takeToken } from "@/lib/mobile/rateLimit";
import { refused } from "@/lib/mobile/result";
import { passwordProblem } from "@/lib/passwords";

const s = (v: FormDataEntryValue | null) => (typeof v === "string" ? v : "");

/** A hash to compare against when there is no account, so both take as long. */
const NOBODY = bcrypt.hashSync("no account has this password", 10);

async function setOfficeCookie(c: { userId: string; companyId: string; tokenVersion: number }) {
  const jar = await cookies();
  jar.set(OFFICE_COOKIE, await signOfficeSession(c), {
    httpOnly: true,
    sameSite: "lax",
    secure: secureCookies(),
    path: "/",
    maxAge: OFFICE_SESSION_HOURS * 3600,
  });
}

export async function signIn(_prev: unknown, formData: FormData) {
  const email = s(formData.get("email")).trim().toLowerCase();
  const password = s(formData.get("password"));
  if (!email || !password) return { error: "Write your email and password.", email };

  const h = await headers();
  const ip = (h.get("x-forwarded-for") || h.get("x-real-ip") || "local").split(",")[0].trim();
  if (refused(takeToken(`office:sign-in:${ip}`, 10)) || refused(takeToken(`office:sign-in:${email}`, 10))) {
    return { error: "Too many attempts. Wait a minute and try again.", email };
  }

  const user = await withSignInScope(email, (tx) => findUserForSignIn(tx, email));
  const match = await bcrypt.compare(password, user?.passwordHash ?? NOBODY);
  const refuse = async (why: string) => {
    await noteAudit({
      action: "office_sign_in_failed",
      entityTable: "users",
      entityId: user?.id ?? null,
      summary: `${email} — ${why}`,
      companyId: user?.companyId ?? null,
      actorId: user?.id ?? null,
    });
    return { error: "Those details do not match.", email };
  };
  if (!user || !user.passwordHash) return refuse("no such account");
  if (!match) return refuse("wrong password");
  if (user.status !== "active") return refuse("account is not active");
  if (user.role === "Driver") return { error: "Drivers use the QaliFleet app on a phone, not these pages.", email };

  await withTenant(user.companyId, async (tx) => {
    await noteSignIn(tx, user.id);
    await noteAudit({ action: "office_sign_in", entityTable: "users", entityId: user.id, summary: email }, tx);
  }, user.id);
  await setOfficeCookie({ userId: user.id, companyId: user.companyId, tokenVersion: user.tokenVersion });
  redirect(user.mustChangePassword ? "/password" : "/");
}

export async function signOut() {
  const jar = await cookies();
  jar.delete(OFFICE_COOKIE);
  redirect("/login");
}

/** The signed-in person chooses a new password. Ends their other sessions. */
export async function changeOwnPassword(_prev: unknown, formData: FormData) {
  const me = await currentOfficeUser();
  if (!me) redirect("/login");
  const current = s(formData.get("current"));
  const next = s(formData.get("next"));
  if (next !== s(formData.get("confirm"))) return { error: "The two new passwords are not the same." };
  const problem = passwordProblem(next, me);
  if (problem) return { error: problem };

  const out = await withTenant(me.companyId, async (tx) => {
    const user = await getUser(tx, me.id);
    if (!user?.passwordHash || !(await bcrypt.compare(current, user.passwordHash))) {
      return { error: "Your current password is not right." };
    }
    if (await bcrypt.compare(next, user.passwordHash)) return { error: "Choose a password you have not used here." };
    await setPasswordHash(tx, me.id, await bcrypt.hash(next, 10), false);
    await noteAudit({ action: "password_changed", entityTable: "users", entityId: me.id, summary: "By themselves" }, tx);
    const after = await getUser(tx, me.id);
    return { tokenVersion: after!.tokenVersion };
  }, me.id);
  if ("error" in out) return out;
  await setOfficeCookie({ userId: me.id, companyId: me.companyId, tokenVersion: out.tokenVersion });
  redirect("/");
}

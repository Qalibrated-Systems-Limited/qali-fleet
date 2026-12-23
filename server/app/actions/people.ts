"use server";

import bcrypt from "bcryptjs";
import { randomUUID } from "node:crypto";
import { z } from "zod";
import { revalidatePath } from "next/cache";
import { withAuthorizedTenant } from "@/lib/server/tenant";
import type { Tx } from "@/lib/server/db";
import { userMessage } from "@/lib/server/errors";
import { noteAudit } from "@/lib/server/audit";
import * as users from "@/lib/server/repositories/users";
import { revokeUserSessions } from "@/lib/server/repositories/mobileAuth";
import { OFFICE_ROLES, ROLES, ROLE_NOTES } from "@/lib/roles";
import { oneTimePassword } from "@/lib/passwords";

/**
 * People: office staff who sign in on these pages, and drivers who sign in on
 * the phones. Admins only. Drivers are usually registered on Fleet setup,
 * which also puts them on the phones; they appear here too.
 */

const ADMIN = ["Admin"];
const PAGE = "/people";
const PLACEHOLDER_DOMAIN = "@drivers.qalifleet.invalid";
const s = (v: FormDataEntryValue | null) => (typeof v === "string" ? v : "");

export async function getPeople() {
  return withAuthorizedTenant(ADMIN, async (tx, { user }) => {
    const [list, company] = await Promise.all([users.listCompanyUsers(tx), users.getCompany(tx)]);
    return {
      me: user.id,
      company: company ? { name: company.name, maxUsers: company.maxUsers } : null,
      roles: ROLES.map((r) => ({ name: r, note: ROLE_NOTES[r] })),
      people: list.map((u) => ({
        id: u.id,
        name: u.name,
        email: u.email.endsWith(PLACEHOLDER_DOMAIN) ? "" : u.email,
        role: u.role,
        status: u.status,
        phone: u.phone,
        hasPassword: u.hasPassword,
        mustChangePassword: u.mustChangePassword,
        lastSignInAt: u.lastSignInAt,
      })),
    };
  });
}

/** Whether `id` is the last active Admin, who must stay one. */
async function lastAdmin(tx: Tx, id: string) {
  const list = await users.listCompanyUsers(tx);
  const admins = list.filter((u) => u.role === "Admin" && u.status === "active");
  return admins.length === 1 && admins[0].id === id;
}

const addSchema = z.object({
  name: z.string().trim().min(3, "Write their full name.").max(120),
  email: z.string().trim().toLowerCase().email("Check the email address."),
  role: z.enum(OFFICE_ROLES as unknown as [string, ...string[]], { message: "Choose a role." }),
  phone: z.string().trim().max(30).default(""),
});

/** Adds an office person with a one-time password, shown once. */
export async function addPerson(_prev: unknown, formData: FormData) {
  const parsed = addSchema.safeParse(Object.fromEntries(["name", "email", "role", "phone"].map((k) => [k, s(formData.get(k))])));
  if (!parsed.success) return { error: parsed.error.issues[0]?.message || "Check the form." };
  const d = parsed.data;
  try {
    const password = oneTimePassword();
    const out = await withAuthorizedTenant(ADMIN, async (tx, { user, companyId }) => {
      if (await users.emailTaken(tx, d.email)) return { error: "That email already has an account on this server." };
      const company = await users.getCompany(tx);
      if (company?.maxUsers && (await users.countActiveUsers(tx)) >= company.maxUsers) {
        return { error: `This company may have ${company.maxUsers} active people. Deactivate someone first.` };
      }
      const created = await users.createUser(tx, {
        id: randomUUID(),
        companyId,
        name: d.name,
        email: d.email,
        role: d.role,
        phone: d.phone,
        passwordHash: await bcrypt.hash(password, 10),
        mustChangePassword: true,
        actor: { id: user.id, name: user.name },
      });
      await noteAudit({ action: "person_added", entityTable: "users", entityId: created.id, summary: `${d.name} as ${d.role}` }, tx);
      return { success: true as const };
    });
    if ("error" in out) return out;
    revalidatePath(PAGE);
    return {
      success: true,
      message: `${d.name} can sign in with ${d.email} and the one-time password below. They choose their own at first sign-in.`,
      password,
    };
  } catch (error) {
    return { error: userMessage(error) };
  }
}

const editSchema = z.object({
  id: z.string().min(1),
  name: z.string().trim().min(3, "Write their full name.").max(120),
  role: z.enum(ROLES as unknown as [string, ...string[]], { message: "Choose a role." }),
  phone: z.string().trim().max(30).default(""),
  status: z.enum(["active", "inactive"]),
});

/**
 * Changes a person. Changing their role or making them inactive ends every
 * session they hold, on the web and on phones.
 */
export async function savePerson(_prev: unknown, formData: FormData) {
  const parsed = editSchema.safeParse(Object.fromEntries(["id", "name", "role", "phone", "status"].map((k) => [k, s(formData.get(k))])));
  if (!parsed.success) return { error: parsed.error.issues[0]?.message || "Check the form." };
  const d = parsed.data;
  try {
    const out = await withAuthorizedTenant(ADMIN, async (tx) => {
      const before = await users.getUser(tx, d.id);
      if (!before) return { error: "That person is not in this company." };
      if ((d.role !== "Admin" || d.status !== "active") && (await lastAdmin(tx, d.id))) {
        return { error: "This is the only active Admin. Make someone else Admin first." };
      }
      if (d.role !== "Driver" && before.role === "Driver" && !before.hasPassword) {
        return { error: "Give them an email and password first: use \"Reset password\" after saving their email." };
      }
      if (d.status === "active" && before.status === "inactive") {
        const company = await users.getCompany(tx);
        if (company?.maxUsers && (await users.countActiveUsers(tx)) >= company.maxUsers) {
          return { error: `This company may have ${company.maxUsers} active people. Deactivate someone first.` };
        }
      }
      // Drivers are known to the phones by name; renaming one here would orphan their records.
      if (before.role === "Driver" && d.name !== before.name) {
        return { error: "Drivers are renamed on Fleet setup, where the phones know them." };
      }
      await users.updateUser(tx, d.id, { name: d.name, role: d.role, phone: d.phone, status: d.status });
      if (d.status === "inactive" || d.role !== before.role) {
        await revokeUserSessions(tx, { userId: d.id, reason: d.status === "inactive" ? "deactivated" : "role changed" });
      }
      const what = [
        d.role !== before.role ? `role ${before.role} → ${d.role}` : null,
        d.status !== before.status ? d.status : null,
      ].filter(Boolean).join(", ");
      await noteAudit({ action: "person_changed", entityTable: "users", entityId: d.id, summary: `${d.name}${what ? `: ${what}` : ""}` }, tx);
      return { success: true as const };
    });
    if ("error" in out) return out;
    revalidatePath(PAGE);
    return { success: true, message: `${d.name} is saved.` };
  } catch (error) {
    return { error: userMessage(error) };
  }
}

/**
 * A new one-time password for someone who forgot theirs, or a driver who now
 * needs the office pages (give them an office role too). Their sessions end.
 */
export async function resetPassword(_prev: unknown, formData: FormData) {
  const id = s(formData.get("id"));
  const email = s(formData.get("email")).trim().toLowerCase();
  try {
    const password = oneTimePassword();
    const out = await withAuthorizedTenant(ADMIN, async (tx, { user }) => {
      const person = await users.getUser(tx, id);
      if (!person) return { error: "That person is not in this company." };
      if (person.id === user.id) return { error: "Change your own password on My password." };
      let address = person.email;
      if (person.email.endsWith(PLACEHOLDER_DOMAIN)) {
        if (!z.string().email().safeParse(email).success) return { error: "Write the email address they will sign in with." };
        if (await users.emailTaken(tx, email)) return { error: "That email already has an account on this server." };
        await users.updateUser(tx, id, { email });
        address = email;
      }
      await users.setPasswordHash(tx, id, await bcrypt.hash(password, 10), true);
      await revokeUserSessions(tx, { userId: id, reason: "password reset", method: "password" });
      await noteAudit({ action: "password_reset", entityTable: "users", entityId: id, summary: `${person.name}, by ${user.name}` }, tx);
      return { success: true as const, name: person.name, address };
    });
    if ("error" in out) return out;
    revalidatePath(PAGE);
    return {
      success: true,
      message: `${out.name} signs in with ${out.address} and the one-time password below, then chooses their own.`,
      password,
    };
  } catch (error) {
    return { error: userMessage(error) };
  }
}

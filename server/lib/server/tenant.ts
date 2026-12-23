import "server-only";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { withTenant, type Tx } from "./db";
import { getUser, getCompany } from "./repositories/users";
import { OFFICE_COOKIE, verifyOfficeSession } from "./officeSession";
import { roleAllowed } from "@/lib/roles";

/**
 * Who is signed in on the office pages, checked against the database: the
 * cookie must be valid, the person active, not a driver, and their token
 * version unchanged since they signed in.
 */
export interface OfficeUser {
  id: string;
  name: string;
  email: string;
  role: string;
  companyId: string;
  companyName: string;
  mustChangePassword: boolean;
}

export class NotAllowedError extends Error {}

export async function currentOfficeUser(): Promise<OfficeUser | null> {
  const jar = await cookies();
  const claims = await verifyOfficeSession(jar.get(OFFICE_COOKIE)?.value);
  if (!claims) return null;
  return withTenant(claims.companyId, async (tx) => {
    const [user, company] = await Promise.all([getUser(tx, claims.userId), getCompany(tx)]);
    if (!user || !company?.isActive) return null;
    if (user.status !== "active" || user.role === "Driver") return null;
    if (user.tokenVersion !== claims.tokenVersion) return null;
    return {
      id: user.id,
      name: user.name,
      email: user.email,
      role: user.role,
      companyId: company.id,
      companyName: company.name,
      mustChangePassword: user.mustChangePassword,
    };
  });
}

/** For pages: the person, or off to the sign-in page. */
export async function requireOffice(roles?: readonly string[]): Promise<OfficeUser> {
  const user = await currentOfficeUser();
  if (!user) redirect("/login");
  if (user.mustChangePassword) redirect("/password");
  if (roles && !roleAllowed(user.role, roles)) redirect("/");
  return user;
}

/**
 * For server actions: runs `fn` in the person's company, if their role is in
 * `roles`. Throws NotAllowedError (with a message for the reader) otherwise.
 */
export async function withAuthorizedTenant<T>(
  roles: readonly string[],
  fn: (tx: Tx, ctx: { user: OfficeUser; companyId: string }) => Promise<T>,
): Promise<T> {
  const user = await currentOfficeUser();
  if (!user) throw new NotAllowedError("Your sign-in has ended. Sign in again.");
  if (user.mustChangePassword) throw new NotAllowedError("Choose a new password first.");
  if (!roleAllowed(user.role, roles)) throw new NotAllowedError("Your role cannot do this.");
  return withTenant(user.companyId, (tx) => fn(tx, { user, companyId: user.companyId }), user.id);
}

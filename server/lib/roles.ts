/**
 * The roles on the QaliFleet server. The database checks the same list
 * (users_role_valid in db/migrations/0001_init.sql).
 */
export const ROLES = [
  "Admin",
  "Fleet Manager",
  "Operations Manager",
  "Managing Director",
  "Accountant",
  "Finance Manager",
  "Driver",
] as const;
export type Role = (typeof ROLES)[number];

/** Office roles: everyone but drivers. */
export const OFFICE_ROLES = ROLES.filter((r) => r !== "Driver");

export const ROLE_NOTES: Record<Role, string> = {
  Admin: "Everything, including people and roles",
  "Fleet Manager": "Vehicles, drivers, phones, approvals and cash",
  "Operations Manager": "Vehicles, drivers, phones, approvals and cash",
  "Managing Director": "Approves document renewals; sees everything",
  Accountant: "Confirms the cash drivers declare",
  "Finance Manager": "Confirms the cash drivers declare",
  Driver: "Uses the phone app only",
};

export const isRole = (r: unknown): r is Role => typeof r === "string" && (ROLES as readonly string[]).includes(r);

/** Whether `role` is in `allowed`. Admin is allowed everything. */
export function roleAllowed(role: string | null | undefined, allowed: readonly string[]): boolean {
  if (!role) return false;
  return role === "Admin" || allowed.includes(role);
}

"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { T } from "@/components/erp-ui";

const TABS = [
  { href: "/", label: "Overview" },
  { href: "/approvals", label: "Approvals" },
  { href: "/records", label: "Records" },
  { href: "/phones", label: "Phones & PINs", manage: true },
  { href: "/setup", label: "Fleet setup", manage: true },
  { href: "/people", label: "People", admin: true },
];

export default function OfficeNav({ canManage, isAdmin }) {
  const path = usePathname();
  return (
    <nav aria-label="QaliFleet" style={{ display: "flex", flexWrap: "wrap", gap: 0, margin: "0 0 22px", borderBottom: "1px solid var(--border)" }}>
      {TABS.filter((t) => (!t.manage || canManage) && (!t.admin || isAdmin)).map((t) => {
        const active = t.href === "/" ? path === "/" : path?.startsWith(t.href);
        return (
          <Link
            key={t.href}
            href={t.href}
            aria-current={active ? "page" : undefined}
            style={{
              padding: "9px 18px",
              fontSize: 13,
              textDecoration: "none",
              fontWeight: active ? 700 : 400,
              color: active ? "var(--foreground)" : "var(--muted-foreground)",
              borderBottom: active ? `2px solid ${T.gold}` : "2px solid transparent",
              marginBottom: -1,
            }}
          >
            {t.label}
          </Link>
        );
      })}
    </nav>
  );
}

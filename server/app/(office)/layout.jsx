import { requireOffice } from "@/lib/server/tenant";
import { canManageQaliFleet } from "@/lib/mobile/fleet";
import { Page } from "@/components/erp-ui";
import OfficeNav from "./OfficeNav";
import { signOut } from "@/app/actions/auth";

// Every office page needs a signed-in office person. Each page and action
// also checks its own roles (app/actions); the tabs only hide what a person
// cannot open.
export default async function OfficeLayout({ children }) {
  const me = await requireOffice();
  return (
    <>
      <header
        style={{
          background: "var(--erp-navy)",
          color: "#fff",
          padding: "12px clamp(16px, 2.4vw, 26px)",
          display: "flex",
          alignItems: "center",
          gap: 16,
          flexWrap: "wrap",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
          <span
            aria-hidden
            style={{
              width: 30,
              height: 30,
              borderRadius: 8,
              background: "var(--erp-gold)",
              color: "var(--erp-navy)",
              display: "grid",
              placeItems: "center",
              fontWeight: 900,
              fontSize: 15,
            }}
          >
            Q
          </span>
          <div>
            <div style={{ fontWeight: 800, fontSize: 16, lineHeight: 1.1 }}>QaliFleet</div>
            <div style={{ fontSize: 12, opacity: 0.75 }}>{me.companyName}</div>
          </div>
        </div>
        <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 14, fontSize: 13 }}>
          <a href="/password" style={{ color: "#fff", opacity: 0.85, textDecoration: "none" }} title="Change my password">
            {me.name} · {me.role}
          </a>
          <form action={signOut}>
            <button
              type="submit"
              style={{
                background: "transparent",
                color: "#fff",
                border: "1px solid rgba(255,255,255,0.35)",
                borderRadius: 6,
                padding: "5px 12px",
                fontSize: 12,
                cursor: "pointer",
              }}
            >
              Sign out
            </button>
          </form>
        </div>
      </header>
      <main style={{ padding: "clamp(16px, 2.4vw, 26px)" }}>
        <Page>
          <OfficeNav canManage={canManageQaliFleet(me.role)} isAdmin={me.role === "Admin"} />
          {children}
        </Page>
      </main>
    </>
  );
}

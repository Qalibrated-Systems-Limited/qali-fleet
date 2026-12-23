/** The frame of the sign-in and password pages. */
export default function AuthShell({ title, sub, children }) {
  return (
    <main style={{ minHeight: "100vh", display: "grid", placeItems: "center", padding: 20 }}>
      <div style={{ width: "100%", maxWidth: 400 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: 18, justifyContent: "center" }}>
          <span
            aria-hidden
            style={{
              width: 38,
              height: 38,
              borderRadius: 10,
              background: "var(--erp-navy)",
              color: "var(--erp-gold)",
              display: "grid",
              placeItems: "center",
              fontWeight: 900,
              fontSize: 19,
            }}
          >
            Q
          </span>
          <span style={{ fontSize: 22, fontWeight: 800 }}>QaliFleet</span>
        </div>
        <div style={{ background: "var(--card)", border: "1px solid var(--border)", borderRadius: 12, padding: 26 }}>
          <h1 style={{ fontSize: 18, margin: "0 0 4px" }}>{title}</h1>
          <p style={{ margin: "0 0 18px", color: "var(--muted-foreground)", fontSize: 13 }}>{sub}</p>
          {children}
        </div>
        <p style={{ textAlign: "center", fontSize: 12, color: "var(--muted-foreground)", marginTop: 14 }}>
          Drivers sign in on the QaliFleet app, not here.
        </p>
      </div>
    </main>
  );
}

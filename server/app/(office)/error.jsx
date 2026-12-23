"use client";

import { Alert, Btn } from "@/components/erp-ui";

// A page whose data could not be read: a refused role, an ended sign-in, the
// database down. The message is the one written for the reader.
export default function OfficeError({ error, reset }) {
  const ended = /sign in again/i.test(error?.message ?? "");
  return (
    <div style={{ display: "grid", gap: 14, maxWidth: 560 }}>
      <Alert type="error">{error?.message && !error.digest ? error.message : "This page could not be loaded."}</Alert>
      <div>
        {ended ? <Btn onClick={() => (window.location.href = "/login")}>Sign in</Btn> : <Btn onClick={() => reset()}>Try again</Btn>}
      </div>
    </div>
  );
}

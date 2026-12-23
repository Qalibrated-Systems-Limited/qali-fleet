"use client";

import { useActionState } from "react";
import { changeOwnPassword } from "@/app/actions/auth";
import { Alert, Btn, Input } from "@/components/erp-ui";

export default function PasswordForm({ canCancel }) {
  const [state, action, pending] = useActionState(changeOwnPassword, {});
  return (
    <form action={action} style={{ display: "grid", gap: 14 }}>
      {state?.error && <Alert type="error">{state.error}</Alert>}
      <Input label="Current password" name="current" type="password" autoComplete="current-password" required />
      <Input label="New password (10 or more characters)" name="next" type="password" autoComplete="new-password" required minLength={10} />
      <Input label="New password again" name="confirm" type="password" autoComplete="new-password" required minLength={10} />
      <div style={{ display: "flex", gap: 10 }}>
        <Btn type="submit" disabled={pending}>{pending ? "Saving…" : "Save my password"}</Btn>
        {canCancel && <a href="/" style={{ alignSelf: "center", fontSize: 13, color: "var(--muted-foreground)" }}>Cancel</a>}
      </div>
    </form>
  );
}

"use client";

import { useActionState } from "react";
import { signIn } from "@/app/actions/auth";
import { Alert, Btn, Input } from "@/components/erp-ui";

export default function LoginForm() {
  const [state, action, pending] = useActionState(signIn, {});
  return (
    <form action={action} style={{ display: "grid", gap: 14 }}>
      {state?.error && <Alert type="error">{state.error}</Alert>}
      <Input label="Email" name="email" type="email" autoComplete="username" required autoFocus defaultValue={state?.email ?? ""} />
      <Input label="Password" name="password" type="password" autoComplete="current-password" required />
      <Btn type="submit" disabled={pending}>{pending ? "Signing in…" : "Sign in"}</Btn>
    </form>
  );
}

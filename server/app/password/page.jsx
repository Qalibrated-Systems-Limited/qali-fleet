import { redirect } from "next/navigation";
import { currentOfficeUser } from "@/lib/server/tenant";
import AuthShell from "@/components/AuthShell";
import PasswordForm from "./PasswordForm";

export const dynamic = "force-dynamic";
export const metadata = { title: "My password | QaliFleet" };

export default async function PasswordPage() {
  const me = await currentOfficeUser();
  if (!me) redirect("/login");
  return (
    <AuthShell
      title={me.mustChangePassword ? "Choose your password" : "Change my password"}
      sub={
        me.mustChangePassword
          ? `Welcome, ${me.name}. Replace the one-time password you were given with your own.`
          : `${me.name}, ${me.email}. Your other sign-ins end when you change it.`
      }
    >
      <PasswordForm canCancel={!me.mustChangePassword} />
    </AuthShell>
  );
}

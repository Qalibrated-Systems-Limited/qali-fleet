import { redirect } from "next/navigation";
import { currentOfficeUser } from "@/lib/server/tenant";
import LoginForm from "./LoginForm";
import AuthShell from "@/components/AuthShell";

export const dynamic = "force-dynamic";
export const metadata = { title: "Sign in | QaliFleet" };

export default async function LoginPage() {
  if (await currentOfficeUser()) redirect("/");
  return (
    <AuthShell title="Sign in" sub="The QaliFleet office: approvals, records, phones and the fleet.">
      <LoginForm />
    </AuthShell>
  );
}

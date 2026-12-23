import { requireOffice } from "@/lib/server/tenant";
import { getQaliFleetApprovals } from "@/app/actions/fleet";
import ApprovalsBoard from "./ApprovalsBoard";

export const dynamic = "force-dynamic";

export default async function QaliFleetApprovalsPage() {
  await requireOffice();
  const data = await getQaliFleetApprovals();
  return <ApprovalsBoard {...data} />;
}

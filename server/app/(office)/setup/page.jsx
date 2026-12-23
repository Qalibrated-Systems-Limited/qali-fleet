import { requireOffice } from "@/lib/server/tenant";
import { QALIFLEET_MANAGE_ROLES } from "@/lib/mobile/fleet";
import { getQaliFleetSetup } from "@/app/actions/fleet";
import SetupBoard from "./SetupBoard";

export const dynamic = "force-dynamic";

export default async function QaliFleetSetupPage() {
  await requireOffice(QALIFLEET_MANAGE_ROLES);
  const data = await getQaliFleetSetup();
  return <SetupBoard {...data} />;
}

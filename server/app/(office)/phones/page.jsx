import { requireOffice } from "@/lib/server/tenant";
import { QALIFLEET_MANAGE_ROLES } from "@/lib/mobile/fleet";
import { getQaliFleetPhones } from "@/app/actions/fleet";
import PhonesBoard from "./PhonesBoard";

export const dynamic = "force-dynamic";

export default async function QaliFleetPhonesPage() {
  await requireOffice(QALIFLEET_MANAGE_ROLES);
  const data = await getQaliFleetPhones();
  return <PhonesBoard {...data} />;
}

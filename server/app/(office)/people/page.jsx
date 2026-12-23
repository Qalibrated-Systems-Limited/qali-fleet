import { requireOffice } from "@/lib/server/tenant";
import { getPeople } from "@/app/actions/people";
import PeopleBoard from "./PeopleBoard";

export const dynamic = "force-dynamic";
export const metadata = { title: "People | QaliFleet" };

export default async function PeoplePage() {
  await requireOffice(["Admin"]);
  return <PeopleBoard {...await getPeople()} />;
}

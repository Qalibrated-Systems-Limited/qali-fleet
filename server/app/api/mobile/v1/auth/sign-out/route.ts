import { withMobileTenant } from "@/lib/server/mobileTenant";
import { revokeFamily } from "@/lib/server/repositories/mobileAuth";
import { okResponse } from "@/lib/mobile/envelope";

export const dynamic = "force-dynamic";

/**
 * POST /api/mobile/v1/auth/sign-out   (Bearer)
 * Ends this session and every token rotated from it. The phone itself stays
 * registered: on a shared phone the next driver signs in with their PIN.
 */
export async function POST(request: Request) {
  return withMobileTenant(request, {}, async (tx, ctx) => {
    await revokeFamily(tx, { familyId: ctx.session.familyId, reason: "signed out" });
    return okResponse({ signedOut: true });
  });
}

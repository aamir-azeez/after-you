import { ApiError, boundedJson, isObject, unwrap } from "./protocol";
import { bearerDigest } from "./http";
import { isTester } from "./config";
import type { ServerVars } from "./flags";

/**
 * The testers' switches, for a player in CONFIG's revenuecat.tester_ids (the same list that waives the platform rule,
 * platform-gate.ts platformExempt). No code is typed; the phone shows the switches when GET /v2/capabilities says
 * `tester: true`.
 *
 * - Keepsakes all earned or fresh change nothing here: the phone shows its keepsakes all earned or fresh
 *   (game/services/tester_switches.gd). Real progress is never written.
 * - Full Journey off is stored on the tester's Player: while it is on, every Full Journey check answers
 *   "verified, not entitled" (entitlement.ts) and rooms copy no Full Journey boost for them (player.ts). Nothing
 *   in RevenueCat or the store changes, and the monthly grant keeps following the real purchase. The switch counts
 *   only for a listed tester, so taking the id away gives the real Full Journey back at once.
 */

/** PUT /v1/tester/full-journey-off with `{ schema_version: 1, off: boolean }`: sets the switch and answers where it stands. */
export async function routeTesterSwitch(request: Request, owner: string, env: Env & ServerVars): Promise<{ schema_version: 1; player_id: string; full_journey_off: boolean }> {
  if (request.method !== "PUT") throw new ApiError(405, "method_not_allowed");
  if (!isTester(env, owner)) throw new ApiError(403, "tester_only");
  const body = await boundedJson(request, 256);
  if (!isObject(body) || Object.keys(body).sort().join() !== "off,schema_version" || body.schema_version !== 1 || typeof body.off !== "boolean") throw new ApiError(400, "invalid_tester_request");
  const { full_journey_off } = unwrap(await env.PLAYERS.getByName(owner).setFullJourneyOff(owner, await bearerDigest(request), body.off));
  return { schema_version: 1, player_id: owner, full_journey_off };
}

/**
 * GET /v2/capabilities' part for a tester: `tester: true`, and `full_journey_off: true` while the Full Journey switch is on,
 * which the phone reads as "treat me as without Full Journey". Only a listed tester costs the one Player read; everyone else
 * gets the same bytes as before.
 */
export async function testerCapability(playerId: string, env: Env): Promise<{ tester?: true; full_journey_off?: true }> {
  if (!isTester(env, playerId)) return {};
  return { tester: true, ...((await env.PLAYERS.getByName(playerId).storedAccess(playerId) as { full_journey_off: boolean }).full_journey_off ? { full_journey_off: true as const } : {}) };
}

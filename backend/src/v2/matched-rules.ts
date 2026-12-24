import { everyAppAtLeast } from "../app-status";
import type { ServerVars } from "../flags";
import { BONKS, type ChapterAdapter } from "./chapter-types";

/** The first app that plays the rules where pips bonk (chapter-types.ts BONKS). */
export const BONK_APP_VERSION = "0.9.1";

/**
 * The one place the server picks the rules of the rooms it makes for people who chose no friend's room: every new duel
 * (kept on the duel, so both teams play the same) and every room the match queue makes. Nobody can say there which apps
 * will meet, so pips bonk only once CONFIG's min_client_version lets no older app play online on any channel; until then
 * undefined, the rules the level pins. What was made before keeps the rules it was made with.
 */
export function matchedRules(env: ServerVars, adapter: ChapterAdapter): number | undefined {
  return everyAppAtLeast(env, BONK_APP_VERSION) ? BONKS[adapter.simulation_version] : undefined;
}

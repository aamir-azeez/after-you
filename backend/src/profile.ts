import { ApiError, ID_PATTERN, randomToken } from "./protocol";
import { flags } from "./flags";
import { json, bearerDigest } from "./http";
import { DUEL_REQUEST_PREFIX, requestFriend } from "./friends-routes";
import { interactionBlocked } from "./safety";
import type { Look } from "./pollen/catalog";
import { outfitOf } from "./outfit";
import { shownName } from "./display-names";
import { shownUsername, usernamesOn } from "./usernames";
import { fruitsFor } from "./pollen/routes";
import { duelsAt } from "./duels/routes";
import { holder, seatOf } from "./duels/public";
import type { StatsView } from "./player-stats";
import { levelOf, xpForLevel } from "./pollen/player-level";

/**
 * GET /v1/profile/<ref> (PROFILES): one player's profile as the viewer may see it.
 *
 * `<ref>` is `me`, the id of a friend or of a friend request still open either way (a link on the viewer's own Player), a
 * player on a top 10 run who the row names (`board:<board>:<entry>:<slot 0|1>`, `profile_refs_version` 1; the
 * viewer's own slot reads as their own page), or a seat the viewer shares:
 * `duel:<board>:<duel>:<seat>` or `room:<room>:<role>` (host or guest, the other player's role). A seat is resolved here on the
 * server and the other player's id is never returned. There is no lookup by id alone, and every refusal (no link, not in the
 * duel or room, an empty seat, a block either way, the flag off for the route to fall through) is the same 404.
 *
 * Cost: the viewer's own friend check (1 Player call) or seat read (1 board or room call), one block check (2 SafetyProfile
 * reads, none for `me`) and one profileSource on the target's Player.
 *
 * Others see: name or username, level, time played, duels, win percent, Full Journey since (a month), best time per level,
 * favourite level, worn look and its record, and how their pip talks (once their app has said). The player alone also sees lifetime Pollen, lifetime Fruits (only where Fruits show),
 * games, solo games and the XP into their level. Money spent, purchases and partners are never in a profile.
 */
export const PROFILE_PREFIX = "/v1/profile/";
export type ProfileSource = {
  display_name: string | null; username: string | null; look: Look; stats: StatsView | null; /** The XP of the stats row, only while PLAYER_LEVELS is on (else absent). */ xp?: number;
  pollen_earned?: number; fruits_earned?: number; /** How their pip talks (member-personality.ts); absent while the server never heard. */ personality?: string;
};

/** PLAYER_LEVELS: the level and the XP into it from the stats row's XP; both null while the flag is off (no `xp`). */
function levelFields(xp: number | undefined): { level: number | null; xp_into_level: number | null } {
  if (xp === undefined) return { level: null, xp_into_level: null };
  const level = levelOf(xp);
  return { level, xp_into_level: xp - xpForLevel(level) };
}

const month = (ms: number | null): string | null => ms === null ? null : new Date(ms).toISOString().slice(0, 7);

/** What `source` shows to a viewer; `own` adds the figures only the player sees, `fruits` whether Fruits show to the viewer's app. */
export async function profileView(source: ProfileSource, own: boolean, fruits: boolean, names: { names: boolean; usernames: boolean }): Promise<Record<string, unknown>> {
  const stats = source.stats, { level, xp_into_level } = levelFields(source.xp);
  return {
    schema_version: 1, own,
    display_name: names.names ? shownName(source.display_name) : null, username: names.usernames ? shownUsername(source.username) : null,
    level, time_ticks: stats?.time_ticks ?? null, duels: stats?.duels ?? null,
    win_percent: stats && stats.duels > 0 ? Math.round(100 * stats.duel_wins / stats.duels) : null,
    full_journey_since: month(stats?.fj_since ?? null), best: stats?.best ?? {}, favourite_level: stats?.favourite_level ?? null,
    outfit: await outfitOf(source.look), record: source.look.record ?? null,
    ...(source.personality === undefined ? {} : { personality: source.personality }),
    ...(own ? { games: stats?.games ?? null, solo_games: stats?.solo_games ?? null, xp_into_level, pollen_earned: source.pollen_earned ?? 0,
      ...(fruits ? { fruits_earned: source.fruits_earned ?? 0 } : {}) } : {}),
  };
}

const notFound = () => new ApiError(404, "profile_not_found");
const BOARD_REF = /^board:([a-z0-9-]{1,48}@[1-9][0-9]{0,3}):([a-f0-9]{32}):([01])$/;
const DUEL_REF = /^duel:([a-z0-9-]{1,48}@[1-9][0-9]{0,3}):([a-f0-9]{32}):([0-3])$/, ROOM_REF = /^room:([A-Za-z0-9_-]{22}):(host|guest)$/;

/** The other player a ref names, for a viewer who is allowed to name them; `me` is the viewer. */
async function target(env: Env, viewer: string, ref: string): Promise<string> {
  if (ref === "me") return viewer;
  if (ID_PATTERN.test(ref)) {
    const edge = await env.PLAYERS.getByName(viewer).friendEdge(viewer, ref);
    // An accepted friend, or a request still open either way (the Friends list shows both with their username).
    if (!edge) throw notFound();
    return ref;
  }
  const entry = BOARD_REF.exec(ref);
  if (entry) {
    const id = await env.LEADERBOARD_BOARDS.getByName(entry[1]).profileMember(entry[2], Number(entry[3]));
    if (id === null) throw notFound();
    return id;
  }
  const duel = DUEL_REF.exec(ref);
  if (duel) {
    const [found] = await duelsAt(env, duel[1]).read([duel[2]], viewer);
    const id = found && seatOf(found, viewer) >= 0 ? holder(found, Number(duel[3])) : null;
    if (id === null || id === viewer) throw notFound();
    return id;
  }
  const room = ROOM_REF.exec(ref);
  if (room) {
    const members = await env.ROOMS_V2.getByName(room[1]).safetyMembers(viewer);
    const id = members.ok ? members.value[room[2] === "host" ? "host_id" : "guest_id"] : null;
    if (id === null || id === viewer) throw notFound();
    return id;
  }
  throw notFound();
}

const FRIEND_SUFFIX = "/friend";

/**
 * POST /v1/profile/<ref>/friend: the overview's Add friend for a player whose id the phone never holds (a top 10 player or a
 * room's other member). An ordinary friend request through requestFriend, hidden from the asker's own list until accepted
 * (DUEL_REQUEST_PREFIX), so the other id stays here. A duel seat asks through its own route (duels/public-routes.ts). Blocked, gone
 * and unreadable refs all answer the same 404; a refused request answers 409 friend_unavailable, a full list as it is.
 */
async function befriend(request: Request, path: string, viewer: string, env: Env): Promise<Response> {
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const ref = decodeURIComponent(path.slice(PROFILE_PREFIX.length, -FRIEND_SUFFIX.length));
  if (ref === "me" || DUEL_REF.test(ref)) throw notFound();
  const id = await target(env, viewer, ref);
  if (id === viewer || await interactionBlocked(env, viewer, id)) throw notFound();
  try { await requestFriend(env, viewer, await bearerDigest(request), id, DUEL_REQUEST_PREFIX + randomToken(13).slice(0, 17)); }
  catch (error) {
    if (error instanceof ApiError && error.status < 500 && !["invalid_auth", "friend_list_full"].includes(error.code)) throw new ApiError(409, "friend_unavailable");
    throw error;
  }
  return json({ schema_version: 1, sent: true });
}

/** The route after auth(); null (the path falls through as before) while PROFILES is off or for another path. */
export async function routeProfile(request: Request, path: string, viewer: string, env: Env): Promise<Response | null> {
  if (!flags.profiles(env) || !path.startsWith(PROFILE_PREFIX)) return null;
  if (path.endsWith(FRIEND_SUFFIX)) return await befriend(request, path, viewer, env);
  if (request.method !== "GET") throw new ApiError(405, "method_not_allowed");
  const ref = decodeURIComponent(path.slice(PROFILE_PREFIX.length)), id = await target(env, viewer, ref);
  if (id !== viewer && await interactionBlocked(env, viewer, id)) throw notFound();
  const source = await env.PLAYERS.getByName(id).profileSource(id, id === viewer);
  if (!source) throw notFound();
  return json(await profileView(source, id === viewer, fruitsFor(request, env), { names: flags.displayNames(env), usernames: usernamesOn(env) }));
}

/** `profiles_version: 1` on GET /v2/capabilities while PROFILES is on (the profile page and its entry points show only then), with `friend_report_version: 1`: POST /v1/safety/report takes room_family "friend" (safety-routes.ts). */
export function profilesCapability(_request: Request, env: Env): { profiles_version?: number; friend_report_version?: number; seat_report_version?: number; profile_refs_version?: number; profile_friend_version?: number } {
  return flags.profiles(env) ? { profiles_version: 1, friend_report_version: 1, seat_report_version: 1, profile_refs_version: 1, profile_friend_version: 1 } : {};
}

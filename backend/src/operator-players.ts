import { ApiError, ID_PATTERN, boundedJson, isObject } from "./protocol";
import { lookupUsername, usernameKey, usernameShaped } from "./usernames";

/**
 * Operator routes name a player by id or by username, so the owner can use what a friend code shows.
 * `<x>` in /operator/players/<x>/... and /operator/safety/players/<x>/... is a 22-character id (usernames top out at
 * 18, so the two never overlap) or a username, case-insensitive, with or without the friend code's "friend-" prefix.
 * The player is named in the path or body, never a query string, and request logs hold no path (log.ts takes codes only).
 */
export const OPERATOR_TARGET = "[A-Za-z0-9._-]{3,40}";
const PREFIX = /^friend-/i;

export type OperatorTarget = { kind: "id"; id: string } | { kind: "username"; key: string };

/** What `value` names, or null when it is neither an id nor a username shape. */
export function parseOperatorTarget(value: unknown): OperatorTarget | null {
  if (typeof value !== "string") return null;
  if (ID_PATTERN.test(value)) return { kind: "id", id: value };
  const bare = value.replace(PREFIX, "");
  if (ID_PATTERN.test(bare)) return { kind: "id", id: bare };
  return usernameShaped(bare) ? { kind: "username", key: usernameKey(bare) } : null;
}

/**
 * The player id `value` names. An id passes through with no request (the route's own Player call 404s a player nobody
 * made); a username costs one index request. 404 unknown_player when it names nobody.
 */
export async function resolveOperatorPlayer(env: Env, value: unknown): Promise<string> {
  const target = parseOperatorTarget(value);
  if (!target) throw new ApiError(404, "unknown_player");
  if (target.kind === "id") return target.id;
  const found = await lookupUsername(env, target.key);
  if (!found) throw new ApiError(404, "unknown_player");
  return found.id;
}

export type ResolveReply = { schema_version: 1; player_id: string; username: string | null };

/**
 * POST /operator/players/resolve {schema_version: 1, player: "<id, username or friend-code>"}, after requireOperator.
 * A username answers its id (one index request) with the username in lowercase, as matched. An id answers the player's
 * current username as shown, or null for none (one Player request); 404 unknown_player for a player nobody made.
 * Null when the path is another one.
 */
export async function routeOperatorResolve(request: Request, path: string, env: Env): Promise<ResolveReply | null> {
  if (path !== "/operator/players/resolve") return null;
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const body = await boundedJson(request, 1024);
  if (!isObject(body) || body.schema_version !== 1 || Object.keys(body).length !== 2 || typeof body.player !== "string") throw new ApiError(400, "invalid_resolve");
  const target = parseOperatorTarget(body.player);
  if (!target) throw new ApiError(404, "unknown_player");
  if (target.kind === "username") return { schema_version: 1, player_id: await resolveOperatorPlayer(env, body.player), username: target.key };
  const known = await env.PLAYERS.getByName(target.id).operatorUsername(target.id);
  if (!known.ok) throw new ApiError(404, "unknown_player");
  return { schema_version: 1, player_id: target.id, username: known.value.username };
}

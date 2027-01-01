import { ApiError, ID_PATTERN, boundedJson, isObject, unwrap, type Outcome } from "./protocol";
import { bearerDigest } from "./http";
import { flags, type ServerVars } from "./flags";
import { ROOM_INBOX_CONCURRENCY, pooled } from "./room-inbox";
import { syncMemberName, syncMemberNameIfKnown } from "./leaderboards/members";
import { resolveFriendAlias } from "./friend-aliases";
import { blockedName, nameFilterReady, noteFilterUnavailable } from "./name-filter";
import { shopOn } from "./pollen/features";
import { OPERATOR_TARGET, resolveOperatorPlayer } from "./operator-players";
import { lookupUsername, usernameIndex, usernameShaped, usernamesOn } from "./usernames";
import { itemsFor } from "./pollen/routes";
import { queueName } from "./queue/rules";

export { blockedName };

/**
 * Display names: an optional name a player picks for friends and room partners.
 *
 * - The name lives in optional keys on the Player identity JSON (DisplayNameFields), never in `social`.
 * - PUT /v1/profile/name sets or clears it (auth plus one Player call). Nothing fans out on a change.
 * - GET /v1/friends carries names from calls the list already makes; accepted friends only.
 * - v2 rooms keep a copy per member in `member_names`, written inside the join, create and turn calls
 *   while the flag is on, and served as `partner_name` on full room reads, turn replies and the inbox.
 * - Every served name is checked again against the rules and the block list, so a list update hides
 *   an older name without a migration.
 * - Clients ask with DISPLAY_NAMES_HEADER; without it, or with the flag off, every reply is unchanged.
 */
export const DISPLAY_NAMES_HEADER = "X-AfterYou-Display-Names";
export const DISPLAY_NAMES_VERSION = 1;
export const DISPLAY_NAME_PATH = "/v1/profile/name";
export const MAX_DISPLAY_NAME_LENGTH = 18;
/** Non-null changes allowed in any rolling DISPLAY_NAME_WINDOW_MS. Clearing to anonymous is never counted. */
export const MAX_DISPLAY_NAME_CHANGES = 5;
export const DISPLAY_NAME_WINDOW_MS = 24 * 3_600_000;
/** How far ahead of the server's clock a revision may be (phones send milliseconds since 1970). */
export const MAX_REVISION_AHEAD_MS = 24 * 3_600_000;
/** How long an operator clear refuses new names. */
export const DISPLAY_NAME_LOCK_MS = 7 * 24 * 3_600_000;
/** Rooms one operator clear reaches: the admission bound for room links (room-limit.ts MAX_INDEXED_ROOM_LINKS). */
export const MAX_CLEARED_ROOMS = 500;

// ---- Rules ----

export type CleanedName = { ok: true; name: string } | { ok: false; code: "invalid_display_name" | "display_name_refused" | "name_filter_unavailable" };
/** Letters, non-enclosing marks, numbers, space separators and . ' - _ ! ? (ASCII apostrophe and U+2019). Everything else is refused. */
const ALLOWED = /^[\p{L}\p{Mn}\p{Mc}\p{N}\p{Zs}.'\-_!?\u2019]$/u;
/** Marks that draw nothing: variation selectors, the grapheme joiner, Khmer inherent vowels and Mongolian selectors. */
const INVISIBLE_MARKS = /[\u034F\u17B4\u17B5\u180B-\u180F\uFE00-\uFE0F\u{E0100}-\u{E01EF}]/u;
/** A mark at the start would sit on the text before the name on screen. */
const LEADING_MARK = /^\p{M}/u;
const MARK_RUN = /\p{M}{3,}/u;
/** Longest raw input looked at; anything longer could never clean to 18 code points of allowed text plus spacing. */
const MAX_RAW_UNITS = 256;

/**
 * The server's name rules. NFC first, then every code point must be allowed (so control, format,
 * separator, private-use, unassigned and surrogate code points are refused before any trimming),
 * then runs of spaces become one ASCII space, the ends are trimmed, the length is 1 to 18 code
 * points, no more than two combining marks stand in a row, and the block list has no match.
 */
export function cleanDisplayName(input: unknown): CleanedName {
  const name = formedName(input);
  if (name === null) return { ok: false, code: "invalid_display_name" };
  if (!nameFilterReady()) { noteFilterUnavailable(); return { ok: false, code: "name_filter_unavailable" }; }
  return blockedName(name) ? { ok: false, code: "display_name_refused" } : { ok: true, name };
}

/** Every rule except the block list: the cleaned name, or null. */
function formedName(input: unknown): string | null {
  if (typeof input !== "string" || input.length > MAX_RAW_UNITS) return null;
  const composed = input.normalize("NFC");
  for (const point of composed) if (!ALLOWED.test(point)) return null;
  const name = composed.replace(/\p{Zs}+/gu, " ").trim();
  const length = [...name].length;
  if (length < 1 || length > MAX_DISPLAY_NAME_LENGTH || MARK_RUN.test(name) || BLANK_LETTERS.test(name) || INVISIBLE_MARKS.test(name) || LEADING_MARK.test(name) || !VISIBLE.test(name)) return null;
  return name;
}

/** Letters that draw nothing (Hangul fillers, the blank Braille cell), so a name of them looks empty. */
const BLANK_LETTERS = /[\u115F\u1160\u3164\uFFA0\u2800]/u;
/** A name needs at least one letter or digit, so marks or punctuation alone never make one. */
const VISIBLE = /[\p{L}\p{N}]/u;

/** A stored name as it may be served: unchanged when it still passes every rule, otherwise null. */
export function shownName(value: unknown): string | null {
  return typeof value === "string" && formedName(value) === value && !blockedName(value) ? value : null;
}

// ---- Identity storage (Player) ----

/**
 * Optional keys on the Player identity JSON. `display_name_changes` holds the times of non-null sets inside the window.
 * `display_name_sets` counts names set while the shop was on, up to 2, for the name change price (pollen/name-price.ts).
 */
export type DisplayNameFields = { display_name?: string; display_name_changes?: number[]; display_name_rev?: number; display_name_locked_until?: number; display_name_sets?: number; name_hidden?: true; hidden_names?: string[]; name_judged?: { name: string; from: number } };
export const DISPLAY_NAME_KEYS = ["display_name", "display_name_changes", "display_name_rev", "display_name_locked_until", "display_name_sets", "name_hidden", "hidden_names", "name_judged"] as const;

/**
 * `name_hidden`: two different players reported this player's name (safety.ts, HIDE_NAME_REPORTERS). The stored name and
 * username stay as they are but nobody else is served them (others see "A player") until an operator restores them
 * (restore-name) or clears them (clear-name), or the player picks a different name, which is a new name to judge.
 * The player's own reads are unchanged.
 * `name_judged`: the name reports now judge (lowercase) and the time from which they count toward it, so older reports,
 * made on another name or before a restore, never do. Absent for a name set before this key: every report counts.
 * `hidden_names`: names left while hidden (lowercase, newest last, at most MAX_HIDDEN_NAMES). Taking one back hides it again.
 */
export const HIDE_NAME_REPORTERS = 2;
export const MAX_HIDDEN_NAMES = 20;
type NameFields = DisplayNameFields & { username?: string };
/** The lowercase names a player goes by: the username, and the display name when it differs. */
const nameKeys = (fields: NameFields): string[] => [...new Set([fields.username, fields.display_name].filter(name => name !== undefined).map(name => name.toLowerCase()))];
/** The name other players see, lowercase: the display name, or the username without one. */
const seenName = (fields: NameFields): string | undefined => (fields.display_name ?? fields.username)?.toLowerCase();
/**
 * After any change of name or username, with the fields as they were `before`: hides a name that was hidden earlier, and
 * starts judging from `now` when the name others see changes. A change of the other name leaves its reports counting.
 */
export function judgeName(before: NameFields, fields: NameFields, now: number): void {
  const left = nameKeys(before), held = nameKeys(fields), seen = seenName(fields);
  // Recorded once per hide, at its first change: a name taken while the other one still holds the hide was never reported.
  if (before.name_hidden === true && !left.some(key => fields.hidden_names?.includes(key))) fields.hidden_names = [...(fields.hidden_names ?? []), ...left].slice(-MAX_HIDDEN_NAMES);
  if (held.some(key => fields.hidden_names?.includes(key))) fields.name_hidden = true; else delete fields.name_hidden;
  if (seen !== undefined && seen !== seenName(before) && fields.name_judged?.name !== seen) fields.name_judged = { name: seen, from: now };
}
/** Marks the name hidden when it was reported by enough players at `reportedAt` and that is about this name. False when it is not hidden. */
export function hideNameFields(fields: NameFields, reportedAt: number): boolean {
  if (fields.name_hidden === true) return true;
  const held = nameKeys(fields), judged = fields.name_judged;
  if (held.length === 0 || judged !== undefined && held.includes(judged.name) && reportedAt < judged.from) return false;
  fields.name_hidden = true;
  return true;
}
/** The operator restore: the name shows again, and only reports from `now` on count. False when it was not hidden. */
export function restoreNameFields(fields: NameFields, now: number): boolean {
  if (fields.name_hidden !== true) return false;
  const held = nameKeys(fields), kept = (fields.hidden_names ?? []).filter(key => !held.includes(key));
  delete fields.name_hidden;
  if (kept.length > 0) fields.hidden_names = kept; else delete fields.hidden_names;
  const seen = seenName(fields);
  if (seen !== undefined) fields.name_judged = { name: seen, from: now };
  return true;
}
/** The display name other players may be served: none while the name is hidden. */
export const publicName = (fields: Pick<DisplayNameFields, "display_name" | "name_hidden">): string | undefined => fields.name_hidden === true ? undefined : fields.display_name;
/** The username other players may be served: none while the name is hidden. */
export const publicUsername = (fields: Pick<DisplayNameFields, "name_hidden"> & { username?: string }): string | undefined => fields.name_hidden === true ? undefined : fields.username;
export type DisplayNameState = { schema_version: 1; display_name: string | null; revision: number };
export type DisplayNameOutcome = Outcome<DisplayNameState> | { ok: true; value: DisplayNameState; cleared_rooms: string[] } | { ok: false; status: 429; code: "display_name_limited"; retry_after_seconds: number };

const safeTime = (value: unknown): value is number => typeof value === "number" && Number.isSafeInteger(value) && value >= 0;
/** The snapshot check for the optional keys that are present. */
export function validDisplayNameFields(value: Record<string, unknown>): boolean {
  // Shape only, not the name rules: a later change to the rules must never stop an export or a
  // restore of a name stored under the old ones. Serving checks every rule again (shownName).
  if (Object.hasOwn(value, "display_name") && !storableName(value.display_name)) return false;
  if (Object.hasOwn(value, "display_name_changes")) {
    const changes = value.display_name_changes;
    if (!Array.isArray(changes) || changes.length > MAX_DISPLAY_NAME_CHANGES || !changes.every(safeTime)) return false;
  }
  if (Object.hasOwn(value, "display_name_rev") && !(safeTime(value.display_name_rev) && value.display_name_rev >= 1)) return false;
  if (Object.hasOwn(value, "display_name_sets") && !(value.display_name_sets === 1 || value.display_name_sets === 2)) return false;
  if (Object.hasOwn(value, "name_hidden") && value.name_hidden !== true) return false;
  if (Object.hasOwn(value, "hidden_names") && !(Array.isArray(value.hidden_names) && value.hidden_names.length <= MAX_HIDDEN_NAMES && value.hidden_names.every(judgeable))) return false;
  if (Object.hasOwn(value, "name_judged") && !(isObject(value.name_judged) && Object.keys(value.name_judged).length === 2 && judgeable(value.name_judged.name) && safeTime(value.name_judged.from))) return false;
  return !Object.hasOwn(value, "display_name_locked_until") || safeTime(value.display_name_locked_until);
}
/** A lowercase name as nameKeys makes it (a few letters grow when lowercased). */
const judgeable = (value: unknown): boolean => typeof value === "string" && value.length >= 1 && value.length <= 4 * MAX_DISPLAY_NAME_LENGTH;
/** A stored name's shape: 1 to 18 code points with no control, format, surrogate, private-use or unassigned ones. */
function storableName(value: unknown): boolean {
  if (typeof value !== "string") return false;
  const length = [...value].length;
  return length >= 1 && length <= MAX_DISPLAY_NAME_LENGTH && !/[\p{Cc}\p{Cf}\p{Cs}\p{Co}\p{Cn}]/u.test(value);
}
export const hasDisplayNameFields = (value: Record<string, unknown>): boolean => DISPLAY_NAME_KEYS.some(key => Object.hasOwn(value, key));

function state(fields: DisplayNameFields): DisplayNameState {
  return { schema_version: 1, display_name: shownName(fields.display_name), revision: fields.display_name_rev ?? 0 };
}

/**
 * Applies one PUT to the identity's fields in place; `changed` says whether they need writing.
 * Order: an old revision answers the current state; the same name only moves the revision (so a
 * later retry of an older revision cannot win); a lock or the rolling limit refuses a non-null name
 * and changes nothing; null (anonymous) always clears. `judge` false: the caller changes another name too and runs
 * judgeName itself (player.ts claimUsername).
 */
export function applyDisplayName(fields: DisplayNameFields, name: string | null, revision: number, now: number, judge = true): { outcome: DisplayNameOutcome; changed: boolean } {
  if (name !== null && shownName(name) !== name) return { outcome: { ok: false, status: 400, code: "invalid_display_name" }, changed: false };
  // Phones send milliseconds since 1970; one far in the future would make every later change stale.
  if (!Number.isSafeInteger(revision) || revision < 1 || revision > now + MAX_REVISION_AHEAD_MS) return { outcome: { ok: false, status: 400, code: "invalid_display_name" }, changed: false };
  if (revision <= (fields.display_name_rev ?? 0)) return { outcome: { ok: true, value: state(fields) }, changed: false };
  const before = { ...fields };
  if (name !== null && name !== (fields.display_name ?? null)) {
    if ((fields.display_name_locked_until ?? 0) > now) return { outcome: { ok: false, status: 403, code: "display_name_locked" }, changed: false };
    const recent = (fields.display_name_changes ?? []).filter(at => at > now - DISPLAY_NAME_WINDOW_MS);
    if (recent.length >= MAX_DISPLAY_NAME_CHANGES) {
      const retry = Math.max(1, Math.ceil((Math.min(...recent) + DISPLAY_NAME_WINDOW_MS - now) / 1000));
      return { outcome: { ok: false, status: 429, code: "display_name_limited", retry_after_seconds: retry }, changed: false };
    }
    fields.display_name = name;
    fields.display_name_changes = [...recent, now];
  } else if (name === null) delete fields.display_name;
  if (judge && fields.display_name !== before.display_name) judgeName(before, fields, now);
  fields.display_name_rev = revision;
  if ((fields.display_name_locked_until ?? Infinity) <= now) delete fields.display_name_locked_until;
  return { outcome: { ok: true, value: state(fields) }, changed: true };
}

/** The operator clear: no name, and new names refused until at least now + DISPLAY_NAME_LOCK_MS. The caller then runs judgeName. */
export function clearDisplayNameFields(fields: DisplayNameFields, now: number): void {
  delete fields.display_name;
  fields.display_name_locked_until = Math.max(fields.display_name_locked_until ?? 0, now + DISPLAY_NAME_LOCK_MS);
}

// ---- Room copy (RoomV2) ----

/**
 * One row per member who had a name when they last joined, created the room or took a turn
 * while the flag was on. Created by the first such write, dropped by the full room erase, left out
 * of operator snapshots and cleared by a restore.
 */
export const MEMBER_NAMES = {
  name: "member_names",
  schema: "CREATE TABLE member_names (player_id TEXT PRIMARY KEY, display_name TEXT NOT NULL)"
} as const;
/**
 * Whether the table exists, looked up once per room instance, so a room without names reads no
 * more rows than before. A write or drop forgets the answer instead of setting it, so a
 * transaction that rolls back can never leave it wrong.
 */
const memberTables = new WeakMap<DurableObjectStorage, boolean>();
function present(storage: DurableObjectStorage): boolean {
  let known = memberTables.get(storage);
  if (known === undefined) {
    known = storage.sql.exec("SELECT 1 AS found FROM sqlite_master WHERE type='table' AND name='member_names'").toArray().length > 0;
    memberTables.set(storage, known);
  }
  return known;
}

/**
 * The member's current name, passed into a write the room already makes: undefined writes nothing
 * (the flag is off), null deletes the row, a name upserts it only when it differs. The caller owns
 * the transaction.
 */
export function recordMemberName(storage: DurableObjectStorage, player: string, name: string | null | undefined): void {
  if (name === undefined || !ID_PATTERN.test(player)) return;
  const kept = shownName(name);
  if (kept === null) { eraseMemberName(storage, player); return; }
  if (present(storage) && storage.sql.exec<{ display_name: string }>("SELECT display_name FROM member_names WHERE player_id=?", player).toArray()[0]?.display_name === kept) return;
  storage.sql.exec(MEMBER_NAMES.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  storage.sql.exec("INSERT OR REPLACE INTO member_names VALUES (?,?)", player, kept);
  memberTables.delete(storage);
}

/** The stored name of `player` as it may be served, or null. A room without the table reads nothing. */
export function memberName(storage: DurableObjectStorage, player: string | null): string | null {
  if (player === null || !present(storage)) return null;
  return shownName(storage.sql.exec<{ display_name: string }>("SELECT display_name FROM member_names WHERE player_id=?", player).toArray()[0]?.display_name);
}

/** Deletes one member's row (leaving a finished room, a null name, an operator clear); true when a row went. */
export function eraseMemberName(storage: DurableObjectStorage, player: string): boolean {
  if (!present(storage)) return false;
  return storage.sql.exec("DELETE FROM member_names WHERE player_id=?", player).rowsWritten > 0;
}

/** For the full room erase and a snapshot restore. */
export function clearMemberNames(storage: DurableObjectStorage): void {
  storage.sql.exec("DROP TABLE IF EXISTS member_names");
  memberTables.delete(storage);
}

/** The table as sqlite_master lists it, so snapshot schema checks can let it pass. */
export function isMemberNamesTable(row: { name: string; sql: string }): boolean {
  return row.name === MEMBER_NAMES.name && row.sql === MEMBER_NAMES.schema;
}

/**
 * How each member's pip talks (member-personality.ts) sits in this table too, one row a seat: a key no player id can take
 * (ids have no "~"), so no name read or erase finds it, and no new table, which the live version's operator snapshot would refuse.
 */
export function memberWord(storage: DurableObjectStorage, key: `~${string}`): string | null {
  if (!present(storage)) return null;
  return storage.sql.exec<{ display_name: string }>("SELECT display_name FROM member_names WHERE player_id=?", key).toArray()[0]?.display_name ?? null;
}
/** Writes only a changed word; the caller owns the transaction. */
export function recordMemberWord(storage: DurableObjectStorage, key: `~${string}`, word: string): void {
  if (memberWord(storage, key) === word) return;
  storage.sql.exec(MEMBER_NAMES.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  storage.sql.exec("INSERT OR REPLACE INTO member_names VALUES (?,?)", key, word);
  memberTables.delete(storage);
}
export function eraseMemberWord(storage: DurableObjectStorage, key: `~${string}`): void {
  if (present(storage)) storage.sql.exec("DELETE FROM member_names WHERE player_id=?", key);
}

/** The inbox projection field: present only when the partner has a stored name. */
export function partnerNameField(storage: DurableObjectStorage, partner: string | null): { partner_name?: string } {
  const name = memberName(storage, partner);
  return name === null ? {} : { partner_name: name };
}

// ---- Routes ----

export function displayNamesWanted(request: Request): boolean { return request.headers.get(DISPLAY_NAMES_HEADER) === "1"; }
/** Names are served only to clients that ask while the flag is on. */
export function displayNamesShown(request: Request, env: ServerVars): boolean { return flags.displayNames(env) && displayNamesWanted(request); }
/** The capability field for GET /v2/capabilities: empty unless the flag is on and the client asked. */
export function displayNamesCapability(request: Request, env: ServerVars): { display_names_version?: number } {
  return displayNamesShown(request, env) ? { display_names_version: DISPLAY_NAMES_VERSION } : {};
}
/** Routes outside a room id that write the caller's name into a room (create and join), so auth() reads it with the device check. */
export function namesRoomRoute(request: Request, path: string, env: ServerVars): boolean {
  return request.method === "POST" && (path === "/v2/rooms" || path === "/v2/rooms/join") && flags.displayNames(env);
}

/**
 * The PUT body: exactly schema_version 1, display_name (string or null) and revision (safe integer >= 1),
 * and optionally pollen_price: the name change price the phone showed beside Save (a client that knows
 * the shop sends it), or name_tags: the name tags it showed, from a client that pays with one. Any other shape is 400 invalid_display_name.
 */
function parseRequest(input: unknown): { name: string | null; revision: number; shown?: number; tags?: number } {
  const priced = isObject(input) && Object.hasOwn(input, "pollen_price");
  const tagged = isObject(input) && Object.hasOwn(input, "name_tags");
  if (!isObject(input) || Object.keys(input).length !== 3 + Number(priced) + Number(tagged) || priced && tagged ||
    tagged && !(typeof input.name_tags === "number" && Number.isSafeInteger(input.name_tags) && input.name_tags >= 0) || input.schema_version !== 1 || !Object.hasOwn(input, "display_name") ||
    (input.display_name !== null && typeof input.display_name !== "string") || typeof input.revision !== "number" || !Number.isSafeInteger(input.revision) || input.revision < 1 ||
    priced && !(typeof input.pollen_price === "number" && Number.isSafeInteger(input.pollen_price) && input.pollen_price >= 0)) {
    throw new ApiError(400, "invalid_display_name");
  }
  return { name: input.display_name as string | null, revision: input.revision, ...(priced ? { shown: input.pollen_price as number } : {}), ...(tagged ? { tags: input.name_tags as number } : {}) };
}

/** PUT /v1/profile/name, after auth(). The flag is checked before the body or the Player is read. */
export async function routeDisplayName(request: Request, playerId: string, env: Env): Promise<DisplayNameState> {
  if (!flags.displayNames(env)) throw new ApiError(503, "display_names_disabled");
  if (request.method !== "PUT") throw new ApiError(405, "method_not_allowed");
  const { name, revision, shown, tags } = parseRequest(await boundedJson(request, 1024));
  const items = itemsFor(request, env);
  if (tags !== undefined && !items) throw new ApiError(409, "name_change_price");
  let cleaned: string | null = null;
  if (name !== null) {
    const result = cleanDisplayName(name);
    if (!result.ok) throw new ApiError(result.code === "display_name_refused" ? 422 : result.code === "name_filter_unavailable" ? 503 : 400, result.code);
    cleaned = result.name;
  }
  // While the shop is on, a change may cost Pollen (pollen/name-price.ts); the Player charges it with the change.
  const pricing = shopOn(env) ? { shown } : undefined;
  const outcome = await env.PLAYERS.getByName(playerId).setDisplayName(playerId, await bearerDigest(request), cleaned, revision, pricing,
    // An app with items that showed none (it had not read its wallet yet) showed 0: it is told, never renamed for Pollen or free.
    items ? tags ?? 0 : undefined);
  if (!outcome.ok && "retry_after_seconds" in outcome) throw new ApiError(429, outcome.code, { retry_after_seconds: outcome.retry_after_seconds });
  // Going anonymous takes the name out of the player's rooms now, not at their next turn there.
  // It happens at most once per named set, so the 5-a-day limit bounds it. Best effort: a room
  // missed here drops the name at the player's next turn in it.
  if (outcome.ok && "cleared_rooms" in outcome && Array.isArray(outcome.cleared_rooms)) await clearRooms(env, playerId, outcome.cleared_rooms);
  const answer = unwrap(outcome);
  // Boards that show this player's name take the new one (leaderboards/members.ts); best effort, like the rooms.
  if (flags.leaderboards(env)) await syncMemberName(env, playerId).catch(() => undefined);
  return { schema_version: answer.schema_version, display_name: answer.display_name, revision: answer.revision };
}

/**
 * Deletes the player's row in each room, four at a time, and the copy a friend queue match card holds (1 queue
 * request, best effort); true for each room reached.
 */
async function clearRooms(env: Env, player: string, rooms: readonly string[]): Promise<boolean[]> {
  try { await env.MATCH_QUEUE.getByName(queueName("friend")).unname(player); } catch { /* the card goes with its match */ }
  return pooled(rooms, ROOM_INBOX_CONCURRENCY, async roomId => {
    try { await env.ROOMS_V2.getByName(roomId).clearMemberName(player); return true; } catch { return false; }
  });
}

// ---- Friend link page (public, read-only) ----

/** The one page that may read a name: the friend link page on the owner's site. */
export const FRIEND_LINK_ORIGIN = "https://aamirazeez.com";
/** Seconds a browser, and this worker's edge cache, may keep an answer. */
export const FRIEND_LINK_MAX_AGE = 300;
const FRIEND_LINK_PATH = /^\/v1\/friend-link\/([A-Za-z0-9._-]{1,32})\/name$/;
const FRIEND_LINK_HEADERS = Object.freeze({
  "Cache-Control": `public, max-age=${FRIEND_LINK_MAX_AGE}`, "Access-Control-Allow-Origin": FRIEND_LINK_ORIGIN, "Vary": "Origin",
  "X-Content-Type-Options": "nosniff", "Content-Type": "application/json; charset=utf-8"
});

/** The friend id, short name or username in a GET /v1/friend-link/<code>/name path, or null for any other path. */
export function friendLinkCode(path: string): string | null {
  return FRIEND_LINK_PATH.exec(path)?.[1] ?? null;
}

function friendLinkAnswer(name: string | null): Response {
  return new Response(JSON.stringify({ schema_version: 1, display_name: name }), { status: 200, headers: FRIEND_LINK_HEADERS });
}

/**
 * GET /v1/friend-link/<friend id or short name>/name, for the friend link page's headline. It
 * answers only a chosen display name, or null. An unknown code, a deleted or never-made identity, an
 * anonymous player, a removed name and the flag off all answer the same null, so the page cannot tell
 * them apart. A short name resolves through CONFIG's friend aliases as an Add friend does, and while usernames are
 * on a username through the index (one read) with its holder's Player confirming it. At most one Player read, which
 * stores nothing for an id nobody created; answers are kept for FRIEND_LINK_MAX_AGE.
 */
export async function routeFriendLinkName(request: Request, code: string, env: Env): Promise<Response> {
  if (!flags.displayNames(env)) return friendLinkAnswer(null);
  const alias = ID_PATTERN.test(code) ? code : resolveFriendAlias(env, code);
  const named = alias === null && usernamesOn(env) && usernameShaped(code);
  if (alias === null && !named) return friendLinkAnswer(null);
  // Keyed by the resolved id, so a short name and its long code share one entry; a username by its lowercase form.
  const key = new Request(`${new URL(request.url).origin}/__friend-link-name/${alias ?? "u." + code.toLowerCase()}`);
  const cache = typeof caches === "undefined" ? null : caches.default;
  const kept = cache ? await cache.match(key).catch(() => undefined) : undefined;
  if (kept) return new Response(kept.body, { status: 200, headers: FRIEND_LINK_HEADERS });
  const found = alias !== null ? { id: alias, key: undefined } : await lookupUsername(env, code);
  const answer = friendLinkAnswer(found === null ? null : shownName(await env.PLAYERS.getByName(found.id).publicDisplayName(found.id, found.key)));
  if (cache) await cache.put(key, answer.clone()).catch(() => undefined);
  return answer;
}

const OPERATOR_PATH = new RegExp(`^/operator/safety/players/(${OPERATOR_TARGET})/(clear-name|restore-name)$`);
/**
 * POST /operator/safety/players/<id>/clear-name, after requireOperator: clears the name and the
 * username (retired in the index, so nobody takes it again), locks new names and usernames for
 * DISPLAY_NAME_LOCK_MS and deletes the player's row in each of their v2 rooms (at most
 * MAX_CLEARED_ROOMS, four at a time). Every step can run again, so a failed or repeated call is safe
 * to resend; a repeat extends the lock from the time of the repeat. Null when the path is another one.
 *
 * POST /operator/safety/players/<id>/restore-name: shows a hidden name again (hideName), with the name and username
 * as they were. Rooms take the name back at the player's next turn or join; boards at once. A name that is not
 * hidden answers `restored: false` and changes nothing.
 */
export async function routeDisplayNameOperator(request: Request, path: string, env: Env): Promise<{ schema_version: 1; cleared: true; rooms: number } | { schema_version: 1; restored: boolean } | null> {
  const match = OPERATOR_PATH.exec(path);
  if (!match) return null;
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const input = await boundedJson(request, 1024);
  if (!isObject(input) || Object.keys(input).length !== 1 || input.schema_version !== 1) throw new ApiError(400, "invalid_safety_request");
  const player = await resolveOperatorPlayer(env, match[1]);
  if (match[2] === "restore-name") {
    const { restored } = unwrap(await env.PLAYERS.getByName(player).restoreName(player));
    if (restored && !await syncMemberNameIfKnown(env, player).then(() => true, () => false)) throw new ApiError(503, "display_name_clear_incomplete");
    return { schema_version: 1, restored };
  }
  const { rooms, username } = unwrap(await env.PLAYERS.getByName(player).operatorClearDisplayName(player));
  // A cleared username is retired in the index: nobody may take it again (usernames.ts).
  const retired = username === null ? true : await usernameIndex(env, username).retire(username, player, Date.now()).then(() => true, () => false);
  const reached = await clearRooms(env, player, rooms);
  // Boards drop the name too, whatever the leaderboards flag says; a failure asks for the repeat this route allows.
  // A player on no board and in no public duel has nothing to clear there, so only a read happens and nothing is stored.
  const boards = await syncMemberNameIfKnown(env, player).then(() => true, () => false);
  if (reached.some(done => !done) || !boards || !retired) throw new ApiError(503, "display_name_clear_incomplete");
  return { schema_version: 1, cleared: true, rooms: rooms.length };
}

/**
 * Hides a player's name from everyone else (name_hidden), once HIDE_NAME_REPORTERS different players reported it
 * (safety.ts), the last of them at `reportedAt`: the Player says no when its name is newer than that. It marks itself and
 * lists its v2 rooms, which drop their copy of the name, and boards drop it too. Safe to run again (a failed room or
 * board step is redone by the next new report; a `repeated` one stops at the Player when the name was hidden already):
 * 1 Player request, then one per room and at most one board read. Best effort for the report that triggered it, which is
 * already stored.
 */
export async function hideName(env: Env, player: string, reportedAt: number, repeated: boolean): Promise<void> {
  const { rooms, hidden, marked } = unwrap(await env.PLAYERS.getByName(player).hideName(player, reportedAt));
  if (!hidden || repeated && !marked) return;
  await clearRooms(env, player, rooms);
  await syncMemberNameIfKnown(env, player);
}

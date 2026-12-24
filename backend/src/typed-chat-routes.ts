import { ApiError, IDEMPOTENCY_PATTERN, boundedJson, canonicalJson, digest, object, text, unwrap } from "./protocol";
import { bearerDigest, json } from "./http";
import { flags, type ServerVars } from "./flags";
import { cleanChatText, contactKind, strictHit } from "./chat-filter";
import { blockedName, nameFilterReady, noteFilterUnavailable } from "./name-filter";
import { checkRequired, moderate, type Moderated } from "./chat-check";
import { parsePlace, type Tier } from "./v2/typed-chat";
import { roomLinkVersion } from "./room-links";
import { OPERATOR_TARGET, resolveOperatorPlayer } from "./operator-players";
import { CHAT_REASONS, CHAT_UPHELD_MIN_DAYS, SAFETY_REPORT_REASONS, type ChatReason, type ChatRefusal, type SafetyReport, type SusKind } from "./safety";

/**
 * Typed chat's routes, all behind TYPED_CHAT_ENABLED (404 while it is off). DESIGN: claude-20261011/typed-chat/DESIGN.md.
 *
 * - GET /v1/chat: the player's own status (SafetyProfile.chatStatus). POST /v1/chat/age {schema_version, birth_year}: the one
 *   age answer; only "under 13" is kept (a year that allows an age of 12 is under 13), never the year.
 * - POST /v2/rooms/<id>/chat {schema_version, client_id, text, place?}: a message, checked in this order:
 *   1. text cleaned (chat-filter.ts cleanChatText), 1 to 120 code points;
 *   2. one SafetyProfile request: answered age, no restriction, the send budgets, and the word filter's answer, which strikes;
 *   3. the meaning check (chat-check.ts) when it can run and the room is not known here as friends (or friends are checked too);
 *   4. one room request: blocks, the same client id answered as stored, the tier's rules (v2/room.ts typedChatPost).
 *   A contact hit or an unsafe answer strikes (one more SafetyProfile request), as toward a friend or a stranger by the
 *   room's own answer. Refusals carry `details.restricted`
 *   ({until, reason}) when a restriction is why.
 * - POST /v2/rooms/<id>/chat/ready: the caller's seat reads typed chat (v2/typed-chat.ts), answered with every message they may see.
 * - POST /v2/rooms/<id>/chat/report {schema_version, idempotency_key, message_id, reason}: hidden for the reporter at once,
 *   a report with the server's copy of the text (90 days, as every report), and a count toward the author's restriction.
 *   The receipt is the usual one (GET /v1/safety/reports/<key>).
 * - Reads: a phone that sends TYPED_CHAT_HEADER with the last message id it holds ("0" for none) gets `typed_chat` beside
 *   every room read and turn reply, and the small unchanged poll reply carries only newer messages.
 * Nothing here logs text, ids or room codes (log.ts, request-log.ts).
 */
export const TYPED_CHAT_HEADER = "X-AfterYou-Typed-Chat";
const ROOM_CHAT = /^\/v2\/rooms\/([a-zA-Z0-9_-]{22})\/chat(?:\/(ready|report))?$/;
/** Report reasons a chat report may give: every current one but a name's. */
export const CHAT_REPORT_REASONS: readonly string[] = SAFETY_REPORT_REASONS.filter(reason => reason !== "bad_name" && reason !== "impersonation");
/** Under 13 when this year's birthday may still make them 12. */
export function under13For(birthYear: number, now = new Date()): boolean { return birthYear > now.getUTCFullYear() - 14; }

/** GET /v2/capabilities' part: `typed_chat_version: 1` for a phone that sends the header while the flag is on. */
export function typedChatCapability(request: Request, env: ServerVars): { typed_chat_version?: 1 } {
  return flags.typedChat(env) && request.headers.get(TYPED_CHAT_HEADER) !== null ? { typed_chat_version: 1 } : {};
}
/** The last message id a phone holds, from the header, while the flag is on: what a room read answers beside the room. */
export function typedChatSince(request: Request, env: ServerVars): number | undefined {
  const value = request.headers.get(TYPED_CHAT_HEADER);
  if (value === null || !flags.typedChat(env)) return undefined;
  return /^(0|[1-9]\d{0,14})$/.test(value) ? Number(value) : 0;
}

const exactKeys = (input: Record<string, unknown>, keys: string[], optional: string[] = []) => {
  const allowed = [...keys, ...optional.filter(key => input[key] !== undefined)];
  if (Object.keys(input).length !== allowed.length || !allowed.every(key => Object.hasOwn(input, key)) || input.schema_version !== 1) throw new ApiError(400, "invalid_chat_request");
};
function refused(refusal: ChatRefusal): never {
  throw new ApiError(refusal.status, refusal.code, refusal.restricted ? { restricted: refusal.restricted } : undefined);
}
/** Rooms this isolate last saw judged, so a friends room skips the meaning check unless friends are checked too. */
const tiers = new Map<string, Tier>();
function noteTier(room: string, tier: Tier): void { tiers.delete(room); tiers.set(room, tier); if (tiers.size > 512) tiers.delete(tiers.keys().next().value!); }

/** GET /v1/chat and POST /v1/chat/age, or null for another path. */
export async function routeChatAccount(request: Request, path: string, owner: string, env: Env): Promise<unknown | null> {
  if (path !== "/v1/chat" && path !== "/v1/chat/age") return null;
  if (!flags.typedChat(env)) throw new ApiError(404, "not_found");
  const profile = env.SAFETY_PROFILES.getByName(owner);
  if (path === "/v1/chat") {
    if (request.method !== "GET") throw new ApiError(405, "method_not_allowed");
    return await profile.chatStatus(owner);
  }
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const input = object(await boundedJson(request, 256)); exactKeys(input, ["schema_version", "birth_year"]);
  const year = input.birth_year, now = new Date();
  if (typeof year !== "number" || !Number.isInteger(year) || year < 1900 || year > now.getUTCFullYear()) throw new ApiError(400, "invalid_birth_year");
  return unwrap(await profile.chatAge(owner, under13For(year, now)));
}

/** The typed chat routes under a room, or null for another path. */
export async function routeRoomChat(request: Request, path: string, owner: string, env: Env, safetyToken?: string): Promise<Response | null> {
  const match = ROOM_CHAT.exec(path);
  if (!match) return null;
  if (!flags.typedChat(env)) throw new ApiError(404, "not_found");
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const [, roomId, action] = match, room = env.ROOMS_V2.getByName(roomId), profile = env.SAFETY_PROFILES.getByName(owner);
  if (action === "ready") {
    const status = await profile.chatStatus(owner);
    return json(unwrap(await room.typedChatReady(owner, status.age_set ? !status.strangers : null, safetyToken)));
  }
  if (action === "report") return json(await reportMessage(request, roomId, owner, env, safetyToken));
  const input = object(await boundedJson(request, 2048)); exactKeys(input, ["schema_version", "client_id", "text"], ["place"]);
  const clientId = text(input.client_id, IDEMPOTENCY_PATTERN), said = cleanChatText(input.text), place = parsePlace(input.place);
  if (said === null) throw new ApiError(400, "invalid_chat_text");
  // No word list loaded: refuse before any state changes, so the player can simply retry. Quick chat never gets here.
  if (!nameFilterReady()) { noteFilterUnavailable(); throw new ApiError(503, "name_filter_unavailable"); }
  const now = Date.now();
  const gate = await profile.chatSend(owner, clientId, blockedName(said), now);
  if (!gate.ok) refused(gate);
  const strict = strictHit(said);
  // Every message is checked (friends and strangers), except one the strict filter already refuses to a stranger, so
  // refused messages cannot spend the allowance; an under-13 sender's is always checked (their tier here may be stale).
  const friends = tiers.get(roomId) === "friends";
  const check = async (): Promise<Moderated> => await moderate(env, said, gate.under13, Date.now());
  const precheck = strict === null || friends || gate.under13;
  let moderated: Moderated = precheck ? await check() : { verdict: "unchecked", meaning: false };
  for (let attempt = 0; ; attempt++) {
    // Only an answer for the suspicion record needs the room, which knows whether this is a friend.
    const unsafe = moderated.verdict === "unsafe";
    if (unsafe && !moderated.meaning) refused(await profile.chatHit(owner, clientId));
    // Fail closed: no verdict from any layer holds the message (the phone shows its retry toast); quick chat still works.
    // A message not checked up front (strict hit to a stranger) is refused by the room first, or sent back here for its check.
    if (moderated.verdict === "unchecked" && checkRequired(env, gate.under13) && (precheck || attempt > 0)) throw new ApiError(503, "chat_check_unavailable");
    const sent = await room.typedChatPost(owner, { client_id: clientId, text: said, ...(place ? { place } : {}) }, { under13: gate.under13, strict, checked: moderated.verdict !== "unchecked", checkWanted: !precheck && attempt === 0 && checkRequired(env, gate.under13), unsafe }, safetyToken);
    if (!sent.ok && sent.code === "chat_check_needed" && attempt === 0) { moderated = await check(); continue; }
    const { target_under13: target, stranger: toStranger } = sent as { target_under13?: boolean; stranger?: boolean }, stranger = toStranger !== false;
    if (!sent.ok && sent.code === "chat_unsafe") refused(await profile.chatHit(owner, clientId, { kind: "meaning", stranger, under13: false }));
    if (!sent.ok && sent.code === "chat_filtered_contact") refused(await profile.chatHit(owner, clientId, { kind: contactKind(said) as SusKind, stranger, under13: target === true }));
    const value = unwrap(sent);
    noteTier(roomId, value.tier);
    return json({ schema_version: 1, message: value.message, tier: value.tier });
  }
}

/** POST /v2/rooms/<id>/chat/report. */
async function reportMessage(request: Request, roomId: string, owner: string, env: Env, safetyToken?: string) {
  const input = object(await boundedJson(request, 1024)); exactKeys(input, ["schema_version", "idempotency_key", "message_id", "reason"]);
  const key = text(input.idempotency_key, IDEMPOTENCY_PATTERN), messageId = input.message_id, reason = input.reason as SafetyReport["reason"];
  if (typeof messageId !== "number" || !Number.isSafeInteger(messageId) || messageId < 1 || !CHAT_REPORT_REASONS.includes(reason)) throw new ApiError(400, "invalid_chat_request");
  const inbox = env.SAFETY_INBOX.getByName("moderation-v1");
  const hash = await digest(canonicalJson({ operation: "chat_report", reporter_id: owner, schema_version: 1, idempotency_key: key, room_id: roomId, message_id: messageId, reason }));
  const previous = await inbox.reportReceipt(owner, key);
  if (previous.ok) {
    if (previous.value.request_hash !== hash) throw new ApiError(409, "idempotency_key_reused");
    return previous.value;
  }
  const hidden = unwrap(await env.ROOMS_V2.getByName(roomId).typedChatReport(owner, messageId, safetyToken));
  const now = Date.now();
  const report: SafetyReport = { schema_version: 1, idempotency_key: key, room_family: "relay", room_id: roomId, reason, photo: null, chat: { message_id: messageId, text: hidden.text, at: hidden.at },
    reporter_id: owner, target_id: hidden.author, request_hash: hash, report_id: await digest(owner + ":" + key), created_at: now, resolved_at: null };
  const receipt = unwrap(await inbox.submit(report, await bearerDigest(request)));
  // The author's count keeps a short hash of the reporter, never their id.
  await env.SAFETY_PROFILES.getByName(hidden.author).chatReported(hidden.author, (await digest("chat-reporter:" + owner)).slice(0, 16), now);
  return receipt;
}

/**
 * Operator (after requireOperator): POST /operator/safety/chat/<player>/(age-reset|lift|restrict) and the uphold of a
 * chat report (/operator/safety/reports/<hash>/uphold, which restricts the author at least CHAT_UPHELD_MIN_DAYS and
 * resolves the report). Null for another path.
 */
export async function routeChatOperator(request: Request, path: string, env: Env): Promise<unknown | null> {
  // The suspicion record (safety.ts SusState): GET the list, or one player's record by id or username.
  const record = new RegExp(`^/operator/safety/players/(${OPERATOR_TARGET})/chat-record$`).exec(path);
  if (path === "/operator/safety/players/suspicious" || record) {
    if (request.method !== "GET") throw new ApiError(405, "method_not_allowed");
    if (record) { const id = await resolveOperatorPlayer(env, record[1]); return await env.SAFETY_PROFILES.getByName(id).chatRecord(id); }
    const listed = await env.SAFETY_INBOX.getByName("moderation-v1").listSuspects();
    const players = await Promise.all(listed.map(async ({ player_id, marked_at }) => {
      const [view, name] = await Promise.all([env.SAFETY_PROFILES.getByName(player_id).chatRecord(player_id), env.PLAYERS.getByName(player_id).operatorUsername(player_id)]);
      return { username: name.ok ? name.value.username : null, marked_at, counts: view.counts, last_at: view.last_at, restricted: view.restricted ?? null, strikes: view.strikes };
    }));
    return { schema_version: 1, players };
  }
  const player = /^\/operator\/safety\/chat\/([A-Za-z0-9_-]{22})\/(age-reset|lift|restrict)$/.exec(path);
  const uphold = /^\/operator\/safety\/reports\/([a-f0-9]{64})\/uphold$/.exec(path);
  if (!player && !uphold) return null;
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const input = object(await boundedJson(request, 256));
  if (uphold) {
    exactKeys(input, ["schema_version"]);
    const inbox = env.SAFETY_INBOX.getByName("moderation-v1"), report = unwrap(await inbox.getReport(uphold[1]));
    if (!report.chat) throw new ApiError(409, "not_a_chat_report");
    const status = await env.SAFETY_PROFILES.getByName(report.target_id).chatRestrict(report.target_id, "report_upheld", CHAT_UPHELD_MIN_DAYS);
    unwrap(await inbox.resolveReport(report.report_id));
    return { schema_version: 1, upheld: true, restricted: status.restricted ?? null };
  }
  const [, id, action] = player!, profile = env.SAFETY_PROFILES.getByName(id);
  if (action === "restrict") {
    exactKeys(input, ["schema_version", "days", "reason"]);
    const days = input.days;
    if (typeof days !== "number" || !Number.isInteger(days) || days < 1 || days > 365 || !CHAT_REASONS.includes(input.reason as ChatReason)) throw new ApiError(400, "invalid_chat_request");
    return await profile.chatRestrict(id, input.reason as ChatReason, days);
  }
  exactKeys(input, ["schema_version"]);
  if (action === "lift") return await profile.chatLift(id);
  const status = await profile.chatAgeReset(id);
  // Every room the player is in forgets their seat level, so one that read as 13 or over shows strangers' messages
  // only after a new answer (a rare support action: one call per room).
  const rooms = (await env.PLAYERS.getByName(id).listRooms()).filter(link => roomLinkVersion(link) === 2);
  await Promise.all(rooms.map(link => env.ROOMS_V2.getByName(link.room_id).typedChatForget(id)));
  return status;
}

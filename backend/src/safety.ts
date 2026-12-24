import { DurableObject } from "cloudflare:workers";
import { ApiError, HASH_PATTERN, IDEMPOTENCY_PATTERN, ID_PATTERN, canonicalJson, digest, equalHash, fail, object, ok, text, type Outcome } from "./protocol";
import { KNOWN_TERMS_VERSIONS, TERMS_VERSION, termsCovered } from "./public-policy";
import { ERASURE_SCHEMA, checkedErasure, erasureReceipt, readErasure, requestProviderErasure, writeErasure, type ErasureJob } from "./account-erasure";
import { isAlarmMetadataTable } from "./notification-storage";
import { answerWhileBlank, openLazyStorage } from "./lazy-storage";
import { LEGACY_STAGE_COUNT, MAX_ROOM_STAGES } from "./v2/chapter-types";
import { STAGE_TURN_PATTERN, stageDigit } from "./v2/room-stage";
import { logWarning } from "./log";
import { HIDE_NAME_REPORTERS, hideName } from "./display-names";
import { MemoryBudget } from "./limits";
import { whileUntrusted } from "./safety-pause";

export const SAFETY_REPORT_REASONS = ["sexual_content", "child_safety", "harassment", "hate", "privacy", "bad_name", "spam", "other", "impersonation"] as const;
/** "impersonation" is no longer offered (the game sends "spam" now) but stays readable: stored reports and older phones still carry it. */
export const REPORT_TTL = 90 * 86400000;
/**
 * The report inbox's guards (SafetyInbox.submit), all on the one existing table, so older code reads it as before:
 * - REPORT_INBOX_ROWS rows at most, the most listReports and a snapshot carry. A report that needs room pushes out
 *   the oldest resolved one; only open reports can fill the inbox.
 * - Reports other than child_safety stop at OPEN_REPORT_CAP open ones, so child safety reports always keep the rest.
 * - REPORTS_PER_REPORTER a day per reporter (as before). Other than child_safety: REPORTS_PER_TARGET open ones a day
 *   naming one player and REPORTS_PER_ROOM naming one room; past them the answer is report_rate_limited.
 * - A bad_name report counts toward hiding the name: when HIDE_NAME_REPORTERS different reporters (never the erased one)
 *   have an open bad_name report on one player's current name, that name is hidden from everyone else (display-names.ts hideName).
 * - The same report again while one is open (reporter, player, room and photo, for the same reason or already as
 *   child_safety) is received without a second row: the phone gets its receipt and the open one is reviewed. A repeated
 *   bad_name report moves the open one to now, since the player may have taken another bad name in between.
 */
/**
 * An identity deletion's provider step (RevenueCat) and its cleanup each get ERASURE_FAST_ATTEMPTS tries with a doubling
 * delay, then one a day with no limit (the counters stay at ERASURE_FAST_ATTEMPTS, the most older code accepts), and each
 * failed daily try logs that the deletion is stalled. An explicit retry from the phone still starts the fast tries again.
 */
export const ERASURE_FAST_ATTEMPTS = 8;
export const ERASURE_STALLED_RETRY_MS = 86_400_000;
/**
 * A completed deletion's receipt (owner id, device hash, Player object id: all pseudonymous) lets the deleting phone's
 * retries and acknowledgement still pass. The phone acknowledges at once, which removes it; a phone that never comes
 * back has it removed by the alarm ERASURE_RECEIPT_DAYS after the deletion was asked for, and never sooner than
 * ERASURE_RECEIPT_MIN_DAYS after it completed. An acknowledgement after that is a harmless repeat (acknowledgeDeletion).
 */
export const ERASURE_RECEIPT_DAYS = 30;
export const ERASURE_RECEIPT_MIN_DAYS = 7;
const DAY_MS = 86_400_000;
/** When a completed receipt's alarm may remove it. */
export function erasureReceiptExpiry(job: ErasureJob, completedAt = job.created_at): number {
  return Math.max(job.created_at + ERASURE_RECEIPT_DAYS * DAY_MS, completedAt + ERASURE_RECEIPT_MIN_DAYS * DAY_MS);
}
export const REPORT_INBOX_ROWS = 1000;
export const OPEN_REPORT_CAP = 900;
export const REPORTS_PER_REPORTER = 10;
export const REPORTS_PER_TARGET = 5;
/** Rooms are pairs, so this is per partner too: no lower than REPORTS_PER_TARGET, so one victim's distinct reports are held by neither first. */
export const REPORTS_PER_ROOM = 5;
/** The reporter id a deleted identity's reports keep: a valid id that no player has, never the target. */
export const ERASED_REPORTER = "erased_reporter".padEnd(22, "_");
const OPEN = "json_extract(data,'$.resolved_at') IS NULL";
const CHILD = "json_extract(data,'$.reason')='child_safety'";
const PROFILE_SCHEMA = "CREATE TABLE safety_profile (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)";
const INBOX_SCHEMA = "CREATE TABLE safety_reports (report_id TEXT PRIMARY KEY, reporter_id TEXT NOT NULL, created_at INTEGER NOT NULL, data TEXT NOT NULL)";
/** The operator's list of suspicious players (SafetyProfile chat.sus.suspicious): ids only, kept with the player's strike history. */
const SUSPECT_SCHEMA = "CREATE TABLE safety_suspects (player_id TEXT PRIMARY KEY, marked_at INTEGER NOT NULL)";
/** Typed chat's one daily counter of Cloudflare Llama Guard checks (UTC day), so the backup can leave half the day's allowance to under-13 players. */
const BUDGET_SCHEMA = "CREATE TABLE safety_check_budget (day TEXT PRIMARY KEY, used INTEGER NOT NULL)";
const INBOX_SCHEMAS = [INBOX_SCHEMA, SUSPECT_SCHEMA, BUDGET_SCHEMA];
/** Workers Free: 10,000 neurons a day. A check is assumed to cost its upper bound, 22 (chat-check.ts). */
export const CHECK_DAILY_NEURONS = 10_000, CHECK_NEURONS = 22;
function knownSchema(storage: DurableObjectStorage, schemas: string[]): void {
  const found = storage.sql.exec<{ name: string; sql: string }>("SELECT name,sql FROM sqlite_master WHERE sql IS NOT NULL AND name!='_cf_KV' ORDER BY name").toArray().filter(row => !isAlarmMetadataTable(row)).map(row => row.sql).sort();
  if (JSON.stringify(found) !== JSON.stringify([...schemas].sort()) || [...storage.kv.list({ limit: 1 })].length) throw new ApiError(409, "unsupported_safety_storage");
}
type Profile = { schema_version: 1; owner: string; accepted_at: string | null; terms_version: string | null; blocks: string[]; chat?: ChatState };
/**
 * Typed chat (typed-chat-routes.ts), the profile's optional `chat` key, made by the age answer, a strike or an operator.
 * `under13`: the one age answer (null before it, or after support reset it); never the birth year. `hits`: filter-hit
 * times of the last day, `reports`: a short hash of each player who reported this one's chat in the last week, each kept
 * only while it can still count. A profile holding this key is unreadable to older servers (the rollback floor).
 */
export type ChatReason = "filter" | "reports" | "report_upheld" | "safety";
export const CHAT_REASONS: readonly ChatReason[] = ["filter", "reports", "report_upheld", "safety"];
/**
 * The suspicion record, in the same `chat` state (so it lives as long as the strike history, which has no end): one entry
 * for each refused try to share contact info (kind, time, whether the target was a stranger and whether they were under
 * 13), the last SUS_KEEP of them, and a running count by kind. Never the message text and never the target's id.
 * `suspicious` marks the player (also in the inbox's index, for the operator's list).
 */
export type SusKind = "phone" | "link" | "email" | "handle" | "app" | "meaning" | "other";
export const SUS_KINDS: readonly SusKind[] = ["phone", "link", "email", "handle", "app", "meaning", "other"];
export type SusAttempt = { kind: SusKind; at: number; stranger: boolean; under13: boolean };
export type SusState = { counts: Partial<Record<SusKind, number>>; recent: SusAttempt[]; suspicious?: true };
export const SUS_KEEP = 20;
/** Two attempts toward strangers within this window, or any toward an under-13 player, restrict chat and mark the player. */
export const SUS_STRANGER_ATTEMPTS = 2;
export const SUS_WINDOW_MS = 7 * 86_400_000;
export type SusView = { schema_version: 1; suspicious: boolean; counts: Partial<Record<SusKind, number>>; last_at: number | null; recent: SusAttempt[]; restricted?: ChatRestriction; strikes: number };
export type ChatState = { under13: boolean | null; strikes: number; restricted_until: number | null; reason: ChatReason | null; hits: number[]; reports: { by: string; at: number }[];
  /** Support reset the age answer (chatAgeReset): the phone forgets its kept answer and asks again. */
  reset?: true; sus?: SusState };
export type ChatRestriction = { until: number; reason: ChatReason };
export type ChatStatus = { schema_version: 1; age_set: boolean; strangers: boolean; restricted?: ChatRestriction; age_reset?: true };
/** A refusal, with the restriction when that is why (the route puts it in the error's details). */
export type ChatRefusal = { ok: false; status: number; code: string; restricted?: ChatRestriction };
/** Filter hits that restrict, within CHAT_HIT_WINDOW_MS; different chat reporters that restrict, within CHAT_REPORT_WINDOW_MS. */
export const CHAT_HITS_TO_RESTRICT = 3;
export const CHAT_HIT_WINDOW_MS = 86_400_000;
export const CHAT_REPORTERS_TO_RESTRICT = 2;
export const CHAT_REPORT_WINDOW_MS = 7 * 86_400_000;
/** Restriction lengths in days by strikes before it: 1, 3, 7, then 30 for every later one. An upheld report is at least 7. */
export const CHAT_STRIKE_DAYS: readonly number[] = [1, 3, 7, 30];
export const CHAT_UPHELD_MIN_DAYS = 7;
/** Typed messages a player may send: 5 in 15 s, 20 a minute, 300 a day (memory only, as limits.ts MemoryBudget). */
export const CHAT_BUDGETS: readonly [number, number][] = [[5, 15_000], [20, 60_000], [300, 86_400_000]];
const freshChat = (under13: boolean | null): ChatState => ({ under13, strikes: 0, restricted_until: null, reason: null, hits: [], reports: [] });
function checkedChat(input: unknown): ChatState {
  const v = object(input); exact(v, ["under13", "strikes", "restricted_until", "reason", "hits", "reports", ...(Object.hasOwn(v, "reset") ? ["reset"] : []), ...(Object.hasOwn(v, "sus") ? ["sus"] : [])]);
  if (Object.hasOwn(v, "reset") && !(v.reset === true && v.under13 === null)) throw new ApiError(409, "unsupported_safety_state");
  const time = (t: unknown) => typeof t === "number" && Number.isSafeInteger(t) && t > 0;
  if (!(v.under13 === null || typeof v.under13 === "boolean") || !(typeof v.strikes === "number" && Number.isInteger(v.strikes) && v.strikes >= 0 && v.strikes <= 10_000) ||
    !(v.restricted_until === null ? v.reason === null : time(v.restricted_until) && CHAT_REASONS.includes(v.reason as ChatReason)) ||
    !Array.isArray(v.hits) || v.hits.length > CHAT_HITS_TO_RESTRICT || !v.hits.every(time) ||
    !Array.isArray(v.reports) || v.reports.length > 8 || !v.reports.every(r => isObjectWith(r, ["by", "at"]) && typeof r.by === "string" && /^[a-f0-9]{16}$/.test(r.by) && time(r.at))) throw new ApiError(409, "unsupported_safety_state");
  if (Object.hasOwn(v, "sus")) checkedSus(v.sus);
  return v as ChatState;
}
function checkedSus(input: unknown): void {
  const v = object(input); exact(v, ["counts", "recent", ...(Object.hasOwn(v, "suspicious") ? ["suspicious"] : [])]);
  const counts = object(v.counts), time = (t: unknown) => typeof t === "number" && Number.isSafeInteger(t) && t > 0;
  if ((Object.hasOwn(v, "suspicious") && v.suspicious !== true) || !Object.keys(counts).every(k => SUS_KINDS.includes(k as SusKind) && Number.isSafeInteger(counts[k]) && (counts[k] as number) > 0) ||
    !Array.isArray(v.recent) || v.recent.length > SUS_KEEP || !v.recent.every(a => isObjectWith(a, ["kind", "at", "stranger", "under13"]) && SUS_KINDS.includes(a.kind as SusKind) && time(a.at) && typeof a.stranger === "boolean" && typeof a.under13 === "boolean")) throw new ApiError(409, "unsupported_safety_state");
}
const isObjectWith = (v: unknown, keys: string[]): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v) && Object.keys(v).length === keys.length && keys.every(key => Object.hasOwn(v, key));
/**
 * One more refused try to share contact: counted by kind, the last SUS_KEEP kept. Any try toward an under-13 player, or
 * SUS_STRANGER_ATTEMPTS toward strangers within SUS_WINDOW_MS, restricts chat now (reason "safety", unless already
 * restricted) and marks the player. True when the player is marked.
 */
function noteAttempt(chat: ChatState, attempt: { kind: SusKind; stranger: boolean; under13: boolean }, now: number): boolean {
  const sus = chat.sus ??= { counts: {}, recent: [] };
  sus.counts[attempt.kind] = (sus.counts[attempt.kind] ?? 0) + 1;
  sus.recent = [...sus.recent, { ...attempt, at: now }].slice(-SUS_KEEP);
  const strangers = sus.recent.filter(a => a.stranger && now - a.at < SUS_WINDOW_MS).length;
  if (attempt.under13 || strangers >= SUS_STRANGER_ATTEMPTS) {
    sus.suspicious = true;
    if (!restrictionOf(chat, now)) restrict(chat, now, "safety");
  }
  return sus.suspicious === true;
}
const restrictionOf = (chat: ChatState | undefined, now: number): ChatRestriction | undefined =>
  chat && chat.restricted_until !== null && chat.reason !== null && chat.restricted_until > now ? { until: chat.restricted_until, reason: chat.reason } : undefined;
/** A new restriction: one more strike, and the end moves out (never in). Hits start again. */
function restrict(chat: ChatState, now: number, reason: ChatReason, minDays = 0): void {
  const days = Math.max(CHAT_STRIKE_DAYS[Math.min(chat.strikes, CHAT_STRIKE_DAYS.length - 1)], minDays);
  chat.strikes += 1;
  chat.restricted_until = Math.max(chat.restricted_until ?? 0, now + days * 86_400_000);
  chat.reason = reason;
  chat.hits = [];
}
/**
 * `room_family` "duel": a report on a player in a public duel's seat (duels/public-routes.ts), made only by that
 * route; `room_id` is the duel id's first 22 characters and `duel` names the duel and the seat, with no photo.
 * `room_family` "friend": a report on a friend (or one of the last 30 days) made outside a room; `room_id` is that player's id, no photo.
 */
export type ReportBody = { schema_version: 1; idempotency_key: string; room_family: "legacy" | "relay" | "duel" | "friend"; room_id: string; reason: typeof SAFETY_REPORT_REASONS[number]; photo: { turn_id: string; photo_revision: number; sha256: string } | null;
  duel?: { board: string; duel_id: string; seat: number };
  /** A typed chat report (typed-chat-routes.ts, a relay room with no photo): the message and the server's copy of its text, for review. */
  chat?: ChatReportCopy };
export type ChatReportCopy = { message_id: number; text: string; at: number };
function checkedChatCopy(v: unknown): void {
  if (!isObjectWith(v, ["message_id", "text", "at"]) || typeof v.message_id !== "number" || !Number.isSafeInteger(v.message_id) || v.message_id < 1 ||
    typeof v.text !== "string" || v.text.length < 1 || v.text.length > 512 || typeof v.at !== "number" || !Number.isSafeInteger(v.at) || v.at <= 0) throw new ApiError(409, "unsupported_safety_state");
}
export type SafetyReport = ReportBody & { reporter_id: string; target_id: string; request_hash: string; report_id: string; created_at: number; resolved_at: number | null };
export type ReportReceipt = { schema_version: 1; report_id: string; request_hash: string; received: true };
const exact = (v: Record<string, unknown>, keys: string[]) => { if (Object.keys(v).length !== keys.length || Object.keys(v).some(key => !keys.includes(key))) throw new ApiError(400, "invalid_safety_request"); };
const iso = (v: unknown) => typeof v === "string" && Number.isFinite(Date.parse(v)) && new Date(v).toISOString() === v;
/** A photo names its turn; the stage digit must lie in the room's chapter (stages comes from the room, the published 2 by default). */
export function parseReport(input: unknown, stages = LEGACY_STAGE_COUNT): ReportBody {
  const v = object(input), duel = v.room_family === "duel";
  exact(v, ["schema_version", "idempotency_key", "room_family", "room_id", "reason", "photo", ...(duel ? ["duel"] : [])]);
  if (v.schema_version !== 1 || !["legacy", "relay", "duel", "friend"].includes(String(v.room_family)) || !SAFETY_REPORT_REASONS.includes(v.reason as ReportBody["reason"])) throw new ApiError(400, "invalid_safety_request");
  text(v.idempotency_key, IDEMPOTENCY_PATTERN); text(v.room_id, ID_PATTERN);
  if (duel) {
    const target = object(v.duel); exact(target, ["board", "duel_id", "seat"]);
    text(target.board, /^[a-z0-9-]{1,48}@[1-9][0-9]{0,3}$/); text(target.duel_id, /^[a-f0-9]{32}$/);
    if (v.photo !== null || target.duel_id !== `${v.room_id}${String(target.duel_id).slice(22)}` || !(typeof target.seat === "number" && Number.isInteger(target.seat) && target.seat >= 0 && target.seat <= 3)) throw new ApiError(400, "invalid_safety_request");
  }
  if (v.photo !== null) {
    const photo = object(v.photo); exact(photo, ["turn_id", "photo_revision", "sha256"]);
    text(photo.turn_id, STAGE_TURN_PATTERN); if (stageDigit(photo.turn_id as string) >= stages) throw new ApiError(400, "invalid_field");
    text(photo.sha256, HASH_PATTERN);
    if (v.room_family !== "relay" || typeof photo.photo_revision !== "number" || !Number.isSafeInteger(photo.photo_revision) || photo.photo_revision < 1) throw new ApiError(400, "invalid_safety_request");
  }
  return v as ReportBody;
}
function checkedProfile(input: unknown, owner: string): Profile {
  const v = object(input); exact(v, ["schema_version", "owner", "accepted_at", "terms_version", "blocks", ...(Object.hasOwn(v, "chat") ? ["chat"] : [])]);
  if (Object.hasOwn(v, "chat")) checkedChat(v.chat);
  if (v.schema_version !== 1 || v.owner !== owner || !ID_PATTERN.test(owner) ||
    !(v.accepted_at === null && v.terms_version === null || iso(v.accepted_at) && KNOWN_TERMS_VERSIONS.includes(v.terms_version as string)) ||
    !Array.isArray(v.blocks) || v.blocks.length > 128 || v.blocks.some(x => typeof x !== "string" || !ID_PATTERN.test(x) || x === owner) || new Set(v.blocks).size !== v.blocks.length) throw new ApiError(409, "unsupported_safety_state");
  return v as Profile;
}
function checkedReport(input: unknown): SafetyReport {
  const v = object(input), duel = Object.hasOwn(v, "duel"), chat = Object.hasOwn(v, "chat");
  exact(v, ["schema_version", "idempotency_key", "room_family", "room_id", "reason", "photo", "reporter_id", "target_id", "request_hash", "report_id", "created_at", "resolved_at", ...(duel ? ["duel"] : []), ...(chat ? ["chat"] : [])]);
  if (chat) { checkedChatCopy(v.chat); if (v.room_family !== "relay" || v.photo !== null) throw new ApiError(409, "unsupported_safety_state"); }
  parseReport({ schema_version: v.schema_version, idempotency_key: v.idempotency_key, room_family: v.room_family, room_id: v.room_id, reason: v.reason, photo: v.photo, ...(duel ? { duel: v.duel } : {}) }, MAX_ROOM_STAGES);
  text(v.reporter_id, ID_PATTERN); text(v.target_id, ID_PATTERN); text(v.request_hash, HASH_PATTERN); text(v.report_id, HASH_PATTERN);
  if (v.reporter_id === v.target_id || typeof v.created_at !== "number" || !Number.isSafeInteger(v.created_at) || v.created_at <= 0 ||
    !(v.resolved_at === null || typeof v.resolved_at === "number" && Number.isSafeInteger(v.resolved_at) && v.resolved_at >= v.created_at)) throw new ApiError(409, "unsupported_safety_state");
  return v as SafetyReport;
}
const receipt = (row: SafetyReport): ReportReceipt => ({ schema_version: 1, report_id: row.report_id, request_hash: row.request_hash, received: true });

/** Safety state is separate from immutable gameplay archives, never ephemeral. */
export class SafetyProfile extends DurableObject<Env> {
  private erasureBusy = false;
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    openLazyStorage(this, this.ctx.storage, "safety_profile", () => {
      this.ctx.storage.sql.exec(PROFILE_SCHEMA.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS ")); this.ctx.storage.sql.exec(ERASURE_SCHEMA.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
    });
  }
  private read(owner: string): Profile {
    knownSchema(this.ctx.storage, [PROFILE_SCHEMA, ERASURE_SCHEMA]);
    text(owner, ID_PATTERN);
    const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM safety_profile WHERE id=1").toArray()[0];
    return row ? checkedProfile(JSON.parse(row.data), owner) : { schema_version: 1, owner, terms_version: null, accepted_at: null, blocks: [] };
  }
  private write(state: Profile): void { this.ctx.storage.sql.exec("INSERT OR REPLACE INTO safety_profile VALUES (1,?)", JSON.stringify(state)); }
  /**
   * `current`: the rules asked about (public-policy.ts termsVersionFor; photos need only TERMS_VERSION, public duels
   * termsVersion). An acceptance of older rules than those reads as not accepted, with no time: phones take a time
   * only beside `accepted: true` (game/services/safety_client.gd valid_terms).
   */
  terms(owner: string, current: string = TERMS_VERSION) {
    const p = this.read(owner), accepted = termsCovered(p.terms_version, current);
    return { schema_version: 1, terms_version: current, accepted, accepted_at: accepted ? p.accepted_at : null };
  }
  blocks(owner: string) { return { schema_version: 1, blocked_players: [...this.read(owner).blocks] }; }
  /** What a public duel post or join checks of a player, in one request: the rules `current` accepted, and their blocks. */
  publicGate(owner: string, current: string): { accepted: boolean; blocked_players: string[] } {
    const p = this.read(owner);
    return { accepted: termsCovered(p.terms_version, current), blocked_players: [...p.blocks] };
  }
  hasBlocked(owner: string, peer: string): boolean { return this.read(owner).blocks.includes(peer); }
  /** Typed chat's send budgets (CHAT_BUDGETS), memory only; and the client ids already struck, so a retried hit strikes once. */
  private readonly chatBudgets = CHAT_BUDGETS.map(([limit, windowMs]) => new MemoryBudget(limit, windowMs));
  private readonly chatStruck = new Set<string>();
  private chatWrite(p: Profile, chat: ChatState): void { p.chat = chat; this.write(p); }
  private chatStatusOf(p: Profile, now: number): ChatStatus {
    const restricted = restrictionOf(p.chat, now);
    return { schema_version: 1, age_set: typeof p.chat?.under13 === "boolean", strangers: p.chat?.under13 === false, ...(restricted ? { restricted } : {}), ...(p.chat?.reset ? { age_reset: true as const } : {}) };
  }
  /** GET /v1/chat: the player's own typed chat status. */
  chatStatus(owner: string, now = Date.now()): ChatStatus { return this.chatStatusOf(this.read(owner), now); }
  /**
   * POST /v1/chat/age: the one age answer. A second answer changes nothing and answers the status as it stands, so a
   * retry after a lost reply is safe and nothing can be changed by answering again; support resets it (chatAgeReset).
   */
  chatAge(owner: string, under13: boolean, now = Date.now()): Outcome<ChatStatus> {
    if (readErasure(this.ctx.storage)) return fail(409, "identity_deletion_pending");
    const p = this.read(owner);
    if (typeof p.chat?.under13 !== "boolean") { const { reset: _, ...chat } = p.chat ?? freshChat(null); this.chatWrite(p, { ...chat, under13 }); }
    return ok(this.chatStatusOf(p, now));
  }
  /**
   * The gate before a typed message (typed-chat-routes.ts), in one request: answered age, no restriction, the send
   * budgets. `hit`: the word filter refused this message, which counts as a filter hit here (once per `clientId`).
   */
  async chatSend(owner: string, clientId: string, hit: boolean, now = Date.now()): Promise<{ ok: true; under13: boolean } | ChatRefusal> {
    if (readErasure(this.ctx.storage)) return fail(409, "identity_deletion_pending") as ChatRefusal;
    const p = this.read(owner), chat = p.chat;
    if (!chat || typeof chat.under13 !== "boolean") return { ok: false, status: 403, code: "chat_age_required" };
    const restricted = restrictionOf(chat, now);
    if (restricted) return { ok: false, status: 403, code: "chat_restricted", restricted };
    if (!this.chatBudgets.every(budget => budget.take(now))) return { ok: false, status: 429, code: "chat_rate_limited" };
    if (hit) return await this.chatHit(owner, clientId, undefined, now);
    return { ok: true, under13: chat.under13 };
  }
  /** A filter hit after the gate (the contact filter or the meaning check): one strike toward a restriction. */
  async chatHit(owner: string, clientId: string, attempt?: { kind: SusKind; stranger: boolean; under13: boolean }, now = Date.now()): Promise<ChatRefusal> {
    const p = this.read(owner), chat = p.chat ?? freshChat(null);
    let suspect = false;
    if (!this.chatStruck.has(clientId)) {
      if (this.chatStruck.size >= 64) this.chatStruck.clear();
      this.chatStruck.add(clientId);
      chat.hits = [...chat.hits.filter(at => now - at < CHAT_HIT_WINDOW_MS), now].slice(-CHAT_HITS_TO_RESTRICT);
      if (chat.hits.length >= CHAT_HITS_TO_RESTRICT) restrict(chat, now, "filter");
      if (attempt) suspect = noteAttempt(chat, attempt, now);
      this.chatWrite(p, chat);
    }
    if (suspect) await this.indexSuspect(owner);
    const restricted = restrictionOf(chat, now);
    return { ok: false, status: 422, code: "chat_filtered", ...(restricted ? { restricted } : {}) };
  }
  /** A refused message that was no strike by itself (a long number) but tried to share contact: only the record (one row write, once per `clientId`). */
  async chatAttempt(owner: string, clientId: string, attempt: { kind: SusKind; stranger: boolean; under13: boolean }, now = Date.now()): Promise<void> {
    if (this.chatStruck.has(clientId)) return;
    if (this.chatStruck.size >= 64) this.chatStruck.clear();
    this.chatStruck.add(clientId);
    const p = this.read(owner), chat = p.chat ?? freshChat(null), suspect = noteAttempt(chat, attempt, now);
    this.chatWrite(p, chat);
    if (suspect) await this.indexSuspect(owner);
  }
  /** The inbox's list of suspicious players (one row, once); a failure here only delays the operator's list until their next attempt. */
  private async indexSuspect(owner: string): Promise<void> {
    try { await this.env.SAFETY_INBOX.getByName("moderation-v1").markSuspect(owner); } catch { /* the record itself is kept */ }
  }
  /** Operator: this player's suspicion record, as kept (no text, no target ids). */
  chatRecord(owner: string, now = Date.now()): SusView {
    const p = this.read(owner), sus = p.chat?.sus, restricted = restrictionOf(p.chat, now);
    return { schema_version: 1, suspicious: sus?.suspicious === true, counts: sus?.counts ?? {}, last_at: sus?.recent.at(-1)?.at ?? null, recent: sus?.recent ?? [], ...(restricted ? { restricted } : {}), strikes: p.chat?.strikes ?? 0 };
  }
  /** A chat report on this player by `reporterKey` (a short hash): CHAT_REPORTERS_TO_RESTRICT different ones in a week restrict. */
  chatReported(owner: string, reporterKey: string, now = Date.now()): void {
    if (!/^[a-f0-9]{16}$/.test(reporterKey)) return;
    const p = this.read(owner), chat = p.chat ?? freshChat(null);
    const recent = chat.reports.filter(r => now - r.at < CHAT_REPORT_WINDOW_MS);
    if (recent.some(r => r.by === reporterKey)) return;
    chat.reports = [...recent, { by: reporterKey, at: now }].slice(-8);
    if (chat.reports.length >= CHAT_REPORTERS_TO_RESTRICT && !restrictionOf(chat, now)) { restrict(chat, now, "reports"); chat.reports = []; }
    this.chatWrite(p, chat);
  }
  /** Operator: an upheld report or a set restriction (`days` at least), and lifting one. */
  chatRestrict(owner: string, reason: ChatReason, days: number, now = Date.now()): ChatStatus {
    const p = this.read(owner), chat = p.chat ?? freshChat(null);
    restrict(chat, now, reason, days);
    this.chatWrite(p, chat);
    return this.chatStatusOf(p, now);
  }
  chatLift(owner: string, now = Date.now()): ChatStatus {
    const p = this.read(owner);
    if (p.chat && p.chat.restricted_until !== null) this.chatWrite(p, { ...p.chat, restricted_until: null, reason: null, hits: [] });
    return this.chatStatusOf(p, now);
  }
  /**
   * Support: the age answer is asked again (a wrong tap). Strikes and restrictions stay; the status says age_reset until
   * the next answer, so the phone drops the answer it kept for a new identity. The rooms forget the player's seat level
   * separately (typed-chat-routes.ts routeChatOperator).
   */
  chatAgeReset(owner: string, now = Date.now()): ChatStatus {
    const p = this.read(owner);
    if (p.chat?.reset !== true) this.chatWrite(p, { ...(p.chat ?? freshChat(null)), under13: null, reset: true });
    return this.chatStatusOf(p, now);
  }
  /** `current`: the rules this phone is shown, which the Worker chose from its flags (public-policy.ts termsVersionFor). */
  async accept(owner: string, deviceHash: string, version: string, current: string = TERMS_VERSION): Promise<Outcome<ReturnType<SafetyProfile["terms"]>>> {
    if (version !== current || !KNOWN_TERMS_VERSIONS.includes(current)) return fail(409, "unsupported_terms_version");
    if (!await this.env.PLAYERS.getByName(owner).authorize(deviceHash)) return fail(401, "invalid_auth");
    if (readErasure(this.ctx.storage)) return fail(409, "identity_deletion_pending");
    const p = this.read(owner);
    if (!termsCovered(p.terms_version, current)) { p.terms_version = current; p.accepted_at = new Date().toISOString(); this.write(p); }
    return ok(this.terms(owner, current));
  }
  async setBlock(owner: string, deviceHash: string, peer: string, blocked: boolean): Promise<Outcome<{ schema_version: 1; blocked: boolean; player_id: string }>> {
    text(peer, ID_PATTERN); if (owner === peer) return fail(400, "invalid_block_target");
    if (!await this.env.PLAYERS.getByName(owner).authorize(deviceHash)) return fail(401, "invalid_auth");
    if (blocked) { const added = await this.addBlock(owner, peer); return added.ok ? ok({ schema_version: 1, blocked, player_id: peer }) : added; }
    if (readErasure(this.ctx.storage)) return fail(409, "identity_deletion_pending");
    const p = this.read(owner);
    if (p.blocks.includes(peer)) { p.blocks = p.blocks.filter(id => id !== peer); this.write(p); }
    return ok({ schema_version: 1, blocked, player_id: peer });
  }
  /** The one way a block is added: stored only while neither player trusts what it remembers (safety-pause.ts). */
  private async addBlock(owner: string, peer: string): Promise<Outcome<true>> {
    const refusal = (): Outcome<never> | null => readErasure(this.ctx.storage) ? fail(409, "identity_deletion_pending")
      : this.read(owner).blocks.length >= 128 && !this.read(owner).blocks.includes(peer) ? fail(409, "block_list_full") : null;
    const before = refusal(); if (before) return before;
    const added = await whileUntrusted<true>(this.env, [owner, peer], () => {
      const refused = refusal(); if (refused) return refused;
      const p = this.read(owner);
      if (!p.blocks.includes(peer)) { p.blocks = [...p.blocks, peer].sort(); this.write(p); }
      return ok(true);
    });
    if (added.ok) await this.revokeFriendRoomEvents(owner, peer);
    return added;
  }
  async operatorBlock(owner: string, peer: string): Promise<Outcome<{ schema_version: 1; blocked: true; player_id: string }>> {
    text(peer, ID_PATTERN); if (peer === owner) return fail(400, "invalid_block_target");
    if (!await this.env.PLAYERS.getByName(owner).safetyIdentityActive(owner)) return fail(409, "reporter_unavailable");
    const added = await this.addBlock(owner, peer);
    return added.ok ? ok({ schema_version: 1, blocked: true, player_id: peer }) : added;
  }
  private async revokeFriendRoomEvents(owner: string, peer: string): Promise<void> {
    await Promise.all([this.env.FRIEND_ROOM_EVENTS.getByName(owner).revoke(peer), this.env.FRIEND_ROOM_EVENTS.getByName(peer).revoke(owner)].map(operation => operation.catch(() => undefined)));
  }
  eraseOwner(owner: string): void { this.read(owner); const job = readErasure(this.ctx.storage); if (job && job.owner !== owner) throw new ApiError(409, "invalid_erasure_owner"); this.ctx.storage.sql.exec("DELETE FROM safety_profile"); }
  /** A receipt kept by an older server has no expiry alarm yet; the deleting phone's retry that meets it gives it one. */
  async deletionReceipt(owner: string, deviceHash: string): Promise<boolean> {
    if (!erasureReceipt(this.ctx.storage, owner, deviceHash)) return false;
    await this.expireReceipt(readErasure(this.ctx.storage)!, false);
    return true;
  }
  async acknowledgeDeletion(owner: string, deviceHash: string): Promise<Outcome<{ schema_version: 1; acknowledged: true }>> {
    text(owner, ID_PATTERN); text(deviceHash, HASH_PATTERN);
    // A deletion of more than 60 rooms answers 200 while the Player's alarm is
    // still erasing (room-links.ts deleteLinkedIdentity). Its acknowledgement
    // waits until erasure finishes, so the receipt is cleared only after it exists.
    if (!readErasure(this.ctx.storage) && await this.env.PLAYERS.getByName(owner).deletingWith(owner, deviceHash)) return fail(409, "deletion_not_ready");
    return this.ctx.storage.transaction(async () => {
      knownSchema(this.ctx.storage, [PROFILE_SCHEMA, ERASURE_SCHEMA]);
      const job = readErasure(this.ctx.storage);
      // Absence is a harmless repeat after a lost acknowledgement. This endpoint
      // cannot authenticate an account or authorize any other operation.
      // After a deletion of more than 60 rooms the client already had its 200
      // and only retries this acknowledgement, so that device's retry is the
      // explicit retry that resumes a held job, as a DELETE retry does. The
      // answer stays the same.
      if (job && job.state !== "complete" && job.owner === owner && equalHash(job.device_hash, deviceHash) && (job.state === "pending" ? job.attempts >= 8 : job.cleanup_attempts >= 8)) {
        if (job.state === "pending") job.attempts = 0; else job.cleanup_attempts = 0;
        job.next_at = Date.now() + 60000; writeErasure(this.ctx.storage, job); await this.ctx.storage.setAlarm(job.next_at);
      }
      if (job && !erasureReceipt(this.ctx.storage, owner, deviceHash)) return fail(401, "invalid_auth");
      if (job) {
        if (this.ctx.storage.sql.exec("SELECT id FROM safety_profile").toArray().length) return fail(409, "deletion_not_ready");
        this.ctx.storage.sql.exec("DELETE FROM safety_erasure"); await this.ctx.storage.deleteAlarm();
      }
      return ok({ schema_version: 1, acknowledged: true });
    });
  }
  async ensureErasure(owner: string, deviceHash: string, playerObjectId: string): Promise<boolean> {
    text(owner, ID_PATTERN); text(deviceHash, HASH_PATTERN); text(playerObjectId, HASH_PATTERN);
    let job = readErasure(this.ctx.storage);
    if (job && (job.owner !== owner || !equalHash(job.device_hash, deviceHash) || job.player_object_id !== playerObjectId)) return false;
    if (job?.state === "complete") { await this.expireReceipt(job, false); return true; }
    const target = this.env.PLAYERS.get(this.env.PLAYERS.idFromString(playerObjectId));
    if (!await target.deletionInProgress(owner) || !await target.authorize(deviceHash, true)) return false;
    job = readErasure(this.ctx.storage);
    if (job && (job.owner !== owner || !equalHash(job.device_hash, deviceHash) || job.player_object_id !== playerObjectId)) return false;
    if (job?.state === "complete") return true;
    if (!job) {
      job = { schema_version: 1, owner, device_hash: deviceHash, player_object_id: playerObjectId, state: "pending", created_at: Date.now(), attempts: 0, cleanup_attempts: 0, next_at: Date.now() + 60000 };
      await this.ctx.storage.transaction(async () => { writeErasure(this.ctx.storage, job!); await this.ctx.storage.setAlarm(job!.next_at!); });
    } else if (job.state === "pending" && job.attempts >= 8) {
      // An explicit authenticated retry may resume a held job; no silent loop.
      job.attempts = 0; job.next_at = Date.now() + 60000; writeErasure(this.ctx.storage, job); await this.ctx.storage.setAlarm(job.next_at);
    } else if (job.state === "accepted" && job.cleanup_attempts >= 8) {
      job.cleanup_attempts = 0; job.next_at = Date.now() + 60000; writeErasure(this.ctx.storage, job); await this.ctx.storage.setAlarm(job.next_at);
    }
    await this.processErasure(false);
    const after = readErasure(this.ctx.storage); return !!after && after.state !== "pending";
  }
  async markErasureComplete(owner: string): Promise<void> {
    const job = readErasure(this.ctx.storage); if (!job || job.owner !== owner || job.state === "pending") throw new ApiError(409, "erasure_not_accepted");
    if (job.state !== "complete") {
      job.state = "complete"; job.next_at = null;
      await this.ctx.storage.transaction(async () => { writeErasure(this.ctx.storage, job); await this.ctx.storage.setAlarm(erasureReceiptExpiry(job, Date.now())); });
    }
  }
  async alarm(): Promise<void> { await this.processErasure(true); }
  private async processErasure(finishAccount: boolean): Promise<void> {
    if (this.erasureBusy) return;
    const job = readErasure(this.ctx.storage); if (!job) { await this.ctx.storage.deleteAlarm(); return; }
    if (job.state === "complete") { await this.expireReceipt(job, finishAccount); return; }
    if (finishAccount && job.next_at !== null && job.next_at > Date.now()) { await this.ctx.storage.setAlarm(job.next_at); return; }
    this.erasureBusy = true;
    try {
      if (job.state === "pending") {
        const stalled = job.attempts >= ERASURE_FAST_ATTEMPTS;
        if (!stalled) job.attempts++;
        job.next_at = Date.now() + (stalled ? ERASURE_STALLED_RETRY_MS : Math.min(86400000, 60000 * 2 ** (job.attempts - 1)));
        // Reserve the retry before outbound I/O. Provider DELETE is idempotent.
        await this.ctx.storage.transaction(async () => { writeErasure(this.ctx.storage, job); await this.ctx.storage.setAlarm(job.next_at!); });
        const accepted = await requestProviderErasure(job.owner, this.env);
        const current = readErasure(this.ctx.storage);
        if (!current || current.state !== "pending" || current.owner !== job.owner || !equalHash(current.device_hash, job.device_hash)) return;
        if (!accepted) { if (job.attempts >= ERASURE_FAST_ATTEMPTS) logWarning("erasure_provider_stalled", { attempts: job.attempts, daily: stalled }); return; }
        current.state = "accepted"; current.next_at = Date.now() + 60000; writeErasure(this.ctx.storage, current); await this.ctx.storage.setAlarm(current.next_at);
      }
      if (finishAccount) {
        const current = readErasure(this.ctx.storage)!;
        // Reserve cleanup retry too: provider acceptance does not imply that
        // room, transfer, safety or local provider-state cleanup succeeded.
        const stalled = current.cleanup_attempts >= ERASURE_FAST_ATTEMPTS;
        if (!stalled) current.cleanup_attempts++;
        current.next_at = Date.now() + (stalled ? ERASURE_STALLED_RETRY_MS : Math.min(86400000, 60000 * 2 ** (current.cleanup_attempts - 1)));
        await this.ctx.storage.transaction(async () => { writeErasure(this.ctx.storage, current); await this.ctx.storage.setAlarm(current.next_at!); });
        try { await this.env.PLAYERS.get(this.env.PLAYERS.idFromString(current.player_object_id)).finalizeErasure(current.owner, current.device_hash); } catch { /* Reserved retry owns transient cleanup failures. */ }
        if (readErasure(this.ctx.storage)?.state === "accepted" && current.cleanup_attempts >= ERASURE_FAST_ATTEMPTS) logWarning("erasure_cleanup_stalled", { attempts: current.cleanup_attempts, daily: stalled });
      }
    } finally { this.erasureBusy = false; }
  }
  /**
   * A completed receipt: the alarm removes it once erasureReceiptExpiry has passed (the completion time is not stored, so a
   * receipt whose alarm comes sooner is kept to the later of the two bounds a fresh look can know), else sets that alarm.
   * Another path (an older receipt with no alarm, met on a retry) only sets it.
   */
  private async expireReceipt(job: ErasureJob, alarm: boolean): Promise<void> {
    const due = erasureReceiptExpiry(job);
    if (alarm && Date.now() >= due) {
      await this.ctx.storage.transaction(async () => {
        const current = readErasure(this.ctx.storage);
        if (current?.state === "complete" && current.owner === job.owner && equalHash(current.device_hash, job.device_hash)) this.ctx.storage.sql.exec("DELETE FROM safety_erasure");
        await this.ctx.storage.deleteAlarm();
      });
      return;
    }
    if (alarm) await this.ctx.storage.setAlarm(due);
    // A receipt with no alarm yet (an older server's) is met by its phone's retry: it is kept at least ERASURE_RECEIPT_MIN_DAYS from now.
    else if (await this.ctx.storage.getAlarm() === null) await this.ctx.storage.setAlarm(Math.max(due, Date.now() + ERASURE_RECEIPT_MIN_DAYS * DAY_MS));
  }
  async exportSnapshot(owner: string): Promise<string> {
    const alarm = await this.ctx.storage.getAlarm(); knownSchema(this.ctx.storage, [PROFILE_SCHEMA, ERASURE_SCHEMA]);
    const erasure = readErasure(this.ctx.storage);
    // A completed receipt's only alarm is its expiry, which a restore sets again.
    if (erasure && erasure.owner !== owner || alarm !== null && alarm !== erasure?.next_at && erasure?.state !== "complete") throw new ApiError(409, "unsupported_safety_alarm");
    const checked = this.read(owner);
    const profile = this.ctx.storage.sql.exec("SELECT id FROM safety_profile").toArray().length ? checked : null;
    const payload = { format: "after-you-safety-profile", schema_version: 1, owner, profile, erasure };
    return canonicalJson({ payload, checksum: await digest(canonicalJson(payload)) });
  }
  async restoreSnapshot(owner: string, archive: string, targetPlayerObjectId?: string): Promise<Outcome<{ restored: true }>> {
    try {
      if (archive.length > 32768) throw new ApiError(400, "invalid_safety_archive");
      const envelope = object(JSON.parse(archive)); exact(envelope, ["payload", "checksum"]);
      const p = object(envelope.payload); exact(p, ["format", "schema_version", "owner", "profile", "erasure"]);
      if (p.format !== "after-you-safety-profile" || p.schema_version !== 1 || p.owner !== owner || envelope.checksum !== await digest(canonicalJson(p))) throw new ApiError(409, "invalid_safety_archive");
      text(owner, ID_PATTERN);
      const profile = p.profile === null ? null : checkedProfile(p.profile, owner);
      const erasure = p.erasure === null ? null : checkedErasure(p.erasure);
      if (erasure && erasure.owner !== owner) throw new ApiError(409, "invalid_safety_archive");
      if (erasure?.state === "complete" && profile !== null) throw new ApiError(409, "invalid_safety_archive");
      // Portable restore selects the destination Player explicitly; never send
      // a restored deletion job to an archived source object's physical ID.
      if (erasure) erasure.player_object_id = text(targetPlayerObjectId ?? this.env.PLAYERS.idFromName(owner).toString(), HASH_PATTERN);
      const restore = () => this.ctx.storage.transaction(async (): Promise<Outcome<{ restored: true }>> => {
        knownSchema(this.ctx.storage, [PROFILE_SCHEMA, ERASURE_SCHEMA]);
        if (this.ctx.storage.sql.exec("SELECT id FROM safety_profile").toArray().length || readErasure(this.ctx.storage) || await this.ctx.storage.getAlarm() !== null) return fail(409, "restore_target_not_empty");
        if (profile) this.write(profile);
        if (erasure) {
          // A job past its fast tries is on its daily retry, so it gets its alarm too.
          if (erasure.next_at !== null && erasure.state !== "complete") {
            erasure.next_at = Math.max(Date.now() + 1000, erasure.next_at); await this.ctx.storage.setAlarm(erasure.next_at);
          } else if (erasure.state === "complete") await this.ctx.storage.setAlarm(Math.max(Date.now() + 1000, erasureReceiptExpiry(erasure)));
          writeErasure(this.ctx.storage, erasure);
        }
        return ok({ restored: true });
      });
      // Restored blocks are new blocks to everything that remembered these pairs as unblocked.
      return await (profile?.blocks.length ? whileUntrusted(this.env, [owner, ...profile.blocks], restore) : restore());
    } catch { return fail(409, "invalid_safety_archive"); }
  }
}

// A SafetyProfile nobody wrote answers the deletion checks as an empty one, and stores nothing.
answerWhileBlank(SafetyProfile, {
  // Block checks name any player id (friend routes check blocks before any link): one nobody wrote has no blocks and stays blank.
  hasBlocked: owner => { text(owner, ID_PATTERN); return false; },
  blocks: owner => { text(owner, ID_PATTERN); return { schema_version: 1, blocked_players: [] }; },
  // Nobody wrote it, so nobody accepted any rules here.
  publicGate: owner => { text(owner, ID_PATTERN); return { accepted: false, blocked_players: [] }; },
  deletionReceipt: async () => false,
  // As a profile with empty tables answers: an erasure still running holds the acknowledgement (a blank profile is now usual,
  // since the block checks above no longer create one).
  acknowledgeDeletion: async function (this: unknown, owner: string, deviceHash: string) {
    text(owner, ID_PATTERN); text(deviceHash, HASH_PATTERN);
    if (await (this as { env: Env }).env.PLAYERS.getByName(owner).deletingWith(owner, deviceHash)) return fail(409, "deletion_not_ready");
    return ok({ schema_version: 1 as const, acknowledged: true as const });
  }
});

/** Only report submission/review uses the bounded inbox; gameplay never does. */
export class SafetyInbox extends DurableObject<Env> {
  /** Whether the full inbox was already logged since the last report that fit (memory only). */
  private fullLogged = false;
  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.ctx.storage.sql.exec(INBOX_SCHEMA.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
    this.ctx.storage.sql.exec(SUSPECT_SCHEMA.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
    this.ctx.storage.sql.exec(BUDGET_SCHEMA.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  }
  /**
   * Binding only (typed-chat check): counts one Llama Guard check today. `backup` (a 13 or over message after OpenAI
   * failed) is allowed only while more than half the day's neurons are left; an under-13 check always counts. One row write.
   */
  takeCheck(backup: boolean, now = Date.now()): boolean {
    knownSchema(this.ctx.storage, INBOX_SCHEMAS);
    const day = new Date(now).toISOString().slice(0, 10);
    const used = this.ctx.storage.sql.exec<{ used: number }>("SELECT used FROM safety_check_budget WHERE day=?", day).toArray()[0]?.used ?? 0;
    if (backup && (used + 1) * CHECK_NEURONS > CHECK_DAILY_NEURONS / 2) return false;
    this.ctx.storage.sql.exec("INSERT INTO safety_check_budget VALUES (?,1) ON CONFLICT(day) DO UPDATE SET used=used+1", day);
    this.ctx.storage.sql.exec("DELETE FROM safety_check_budget WHERE day<?", day);
    return true;
  }
  /** Binding only: lists a player as suspicious (one row write, only the first time). */
  markSuspect(owner: string): void {
    text(owner, ID_PATTERN); knownSchema(this.ctx.storage, INBOX_SCHEMAS);
    this.ctx.storage.sql.exec("INSERT OR IGNORE INTO safety_suspects VALUES (?,?)", owner, Date.now());
  }
  /** Binding only (operator): the suspicious players, newest first, at most 100. */
  listSuspects(): { player_id: string; marked_at: number }[] {
    knownSchema(this.ctx.storage, INBOX_SCHEMAS);
    return this.ctx.storage.sql.exec<{ player_id: string; marked_at: number }>("SELECT player_id,marked_at FROM safety_suspects ORDER BY marked_at DESC LIMIT 100").toArray();
  }
  private prune(): void { knownSchema(this.ctx.storage, INBOX_SCHEMAS); this.ctx.storage.sql.exec("DELETE FROM safety_reports WHERE created_at<=?", Date.now() - REPORT_TTL); }
  private async schedule(): Promise<void> {
    const row = this.ctx.storage.sql.exec<{ earliest: number | null }>("SELECT MIN(created_at) AS earliest FROM safety_reports").one();
    if (row.earliest === null) await this.ctx.storage.deleteAlarm(); else await this.ctx.storage.setAlarm(row.earliest + REPORT_TTL);
  }
  async alarm(): Promise<void> { this.prune(); await this.schedule(); }
  async submit(report: SafetyReport, deviceHash: string): Promise<Outcome<ReportReceipt>> {
    checkedReport(report);
    text(deviceHash, HASH_PATTERN);
    if (!await this.env.PLAYERS.getByName(report.reporter_id).authorize(deviceHash)) return fail(401, "invalid_auth");
    let inserted = false, repeated = false;
    const result = await this.ctx.storage.transaction(async () => {
      this.prune();
      const old = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM safety_reports WHERE report_id=?", report.report_id).toArray()[0];
      if (old) { const existing = checkedReport(JSON.parse(old.data)); return equalHash(existing.request_hash, report.request_hash) ? ok(receipt(existing)) : fail(409, "idempotency_key_reused"); }
      const day = Date.now() - 86400000, count = (sql: string, ...args: unknown[]) => this.ctx.storage.sql.exec<{ n: number }>(sql, ...args).one().n;
      if (count("SELECT COUNT(*) AS n FROM safety_reports WHERE reporter_id=? AND created_at>?", report.reporter_id, day) >= REPORTS_PER_REPORTER) return fail(429, "report_rate_limited");
      const child = report.reason === "child_safety";
      // The same report again (an open one from this reporter on the same player, room and photo, for the same reason or
      // already as child safety) is received without a second row: its receipt answers, and the open one is reviewed.
      const same = this.ctx.storage.sql.exec<{ report_id: string; reason: string }>(`SELECT report_id, json_extract(data,'$.reason') AS reason FROM safety_reports WHERE reporter_id=? AND json_extract(data,'$.target_id')=? AND json_extract(data,'$.room_id')=? AND ${OPEN} AND IFNULL(json_extract(data,'$.photo.turn_id'),'')=? AND IFNULL(json_extract(data,'$.photo.sha256'),'')=? AND IFNULL(json_extract(data,'$.chat.message_id'),0)=? AND (json_extract(data,'$.reason')=? OR ${CHILD})`,
        report.reporter_id, report.target_id, report.room_id, report.photo?.turn_id ?? "", report.photo?.sha256 ?? "", report.chat?.message_id ?? 0, report.reason).toArray();
      if (same.length > 0) {
        const named = same.find(row => row.reason === "bad_name");
        if (named) {
          this.ctx.storage.sql.exec("UPDATE safety_reports SET created_at=?, data=json_set(data,'$.created_at',?) WHERE report_id=? AND created_at<?", report.created_at, report.created_at, named.report_id, report.created_at);
          repeated = true;
          await this.schedule();
        }
        return ok(receipt(report));
      }
      if (!child) {
        if (count(`SELECT COUNT(*) AS n FROM safety_reports WHERE json_extract(data,'$.target_id')=? AND created_at>? AND ${OPEN} AND NOT ${CHILD}`, report.target_id, day) >= REPORTS_PER_TARGET ||
          count(`SELECT COUNT(*) AS n FROM safety_reports WHERE json_extract(data,'$.room_id')=? AND created_at>? AND ${OPEN} AND NOT ${CHILD}`, report.room_id, day) >= REPORTS_PER_ROOM) return fail(429, "report_rate_limited");
        if (count(`SELECT COUNT(*) AS n FROM safety_reports WHERE ${OPEN} AND NOT ${CHILD}`) >= OPEN_REPORT_CAP) return this.full(child);
      }
      if (count("SELECT COUNT(*) AS n FROM safety_reports") >= REPORT_INBOX_ROWS) {
        const resolved = this.ctx.storage.sql.exec<{ report_id: string }>(`SELECT report_id FROM safety_reports WHERE NOT ${OPEN} ORDER BY created_at,report_id LIMIT 1`).toArray()[0]?.report_id;
        if (resolved === undefined) return this.full(child);
        this.ctx.storage.sql.exec("DELETE FROM safety_reports WHERE report_id=?", resolved);
      }
      this.ctx.storage.sql.exec("INSERT INTO safety_reports VALUES (?,?,?,?)", report.report_id, report.reporter_id, report.created_at, JSON.stringify(report));
      this.fullLogged = false;
      inserted = true;
      await this.schedule();
      return ok(receipt(report));
    });
    // Only a report that was stored counts, or a repeated bad_name one; any other repeat makes no further requests.
    if (result.ok && (inserted && report.reason === "bad_name" || repeated)) await this.hideNameIfReported(report.target_id, repeated);

    if (result.ok && !await this.env.PLAYERS.getByName(report.reporter_id).authorize(deviceHash)) {
      // Erasure may have run after the first authorization returned but before
      // this object's insert resumed. Close that ordering before acknowledging.
      // Credential rotation alone must not retract the same owner's existing
      // report; an inactive/deleted identity must leave no late report behind.
      if (!await this.env.PLAYERS.getByName(report.reporter_id).safetyIdentityActive(report.reporter_id)) {
        this.ctx.storage.sql.exec("DELETE FROM safety_reports WHERE report_id=? AND reporter_id=? AND json_extract(data,'$.request_hash')=?", report.report_id, report.reporter_id, report.request_hash);
        await this.schedule();
      }
      return fail(401, "invalid_auth");
    }
    return result;
  }
  /**
   * Hides the player's name once HIDE_NAME_REPORTERS different players have an open bad_name report on it. The Player
   * compares its name's age with the time by which that many had made theirs, counted from the newest. Best effort: the
   * report is stored. Counted here, not grouped in SQL, which would read more rows.
   */
  private async hideNameIfReported(target: string, repeated: boolean): Promise<void> {
    try {
      const newest = new Map<string, number>();
      for (const row of this.ctx.storage.sql.exec<{ reporter_id: string; created_at: number }>("SELECT reporter_id, created_at FROM safety_reports WHERE json_extract(data,'$.target_id')=? AND json_extract(data,'$.reason')='bad_name' AND reporter_id!=? AND "+OPEN, target, ERASED_REPORTER)) newest.set(row.reporter_id, Math.max(newest.get(row.reporter_id) ?? 0, row.created_at));
      const enough = [...newest.values()].sort((a, b) => b - a)[HIDE_NAME_REPORTERS - 1];
      if (enough !== undefined) await hideName(this.env, target, enough, repeated);
    } catch (error) { logWarning("name_hide_failed", { error: String(error) }); }
  }
  async reportReceipt(owner: string, key: string): Promise<Outcome<ReportReceipt>> {
    const id = await digest(owner + ":" + key); this.prune();
    const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM safety_reports WHERE report_id=? AND reporter_id=?", id, owner).toArray()[0];
    return row ? ok(receipt(checkedReport(JSON.parse(row.data)))) : fail(404, "report_not_found");
  }
  /** The inbox has no room for this report: logged once until one fits again. */
  private full(child: boolean): Outcome<never> {
    if (!this.fullLogged) { logWarning("report_inbox_full", { child_safety: child }); this.fullLogged = true; }
    return fail(503, "report_inbox_full");
  }
  /**
   * Account erasure: the player's reports stay until their own 90 days end, so a report is still reviewed, but they
   * no longer name the player (ERASED_REPORTER). Nothing is stored about who made them.
   */
  async eraseReporter(owner: string): Promise<Outcome<{ erased: true }>> {
    try {
      text(owner, ID_PATTERN); knownSchema(this.ctx.storage, INBOX_SCHEMAS);
      this.ctx.storage.sql.exec("DELETE FROM safety_suspects WHERE player_id=?", owner);
      if (owner !== ERASED_REPORTER) this.ctx.storage.sql.exec("UPDATE safety_reports SET reporter_id=?, data=json_set(data,'$.reporter_id',?) WHERE reporter_id=?", ERASED_REPORTER, ERASED_REPORTER, owner);
      return ok({ erased: true });
    }
    catch (error) { if (error instanceof ApiError) return fail(error.status, error.code); throw error; }
  }
  /** Binding only (operator): removes one report now, open or resolved. */
  async purgeReport(id: string): Promise<Outcome<{ schema_version: 1; purged: number }>> {
    text(id, HASH_PATTERN); this.prune();
    const purged = this.ctx.storage.sql.exec("DELETE FROM safety_reports WHERE report_id=?", id).rowsWritten;
    await this.schedule(); return ok({ schema_version: 1, purged });
  }
  /** Binding only (operator): removes every report resolved at least `days` days ago (0 for all resolved ones). */
  async purgeResolved(days: number): Promise<Outcome<{ schema_version: 1; purged: number }>> {
    if (!Number.isSafeInteger(days) || days < 0 || days > 90) return fail(400, "invalid_safety_request");
    this.prune();
    const purged = this.ctx.storage.sql.exec(`DELETE FROM safety_reports WHERE NOT ${OPEN} AND json_extract(data,'$.resolved_at')<=?`, Date.now() - days * 86400000).rowsWritten;
    await this.schedule(); return ok({ schema_version: 1, purged });
  }
  // Binding-only operator tools; no public route exposes report contents.
  getReport(id: string): Outcome<SafetyReport> {
    this.prune(); const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM safety_reports WHERE report_id=?", text(id, HASH_PATTERN)).toArray()[0];
    return row ? ok(checkedReport(JSON.parse(row.data))) : fail(404, "report_not_found");
  }
  listReports(): SafetyReport[] { this.prune(); return this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM safety_reports ORDER BY created_at,report_id LIMIT 1001").toArray().map(row => checkedReport(JSON.parse(row.data))); }
  resolveReport(id: string): Outcome<{ resolved: true }> {
    const row = this.ctx.storage.sql.exec<{ data: string }>("SELECT data FROM safety_reports WHERE report_id=?", text(id, HASH_PATTERN)).toArray()[0];
    if (!row) return fail(404, "report_not_found");
    const report = checkedReport(JSON.parse(row.data)); report.resolved_at ??= Date.now(); this.ctx.storage.sql.exec("UPDATE safety_reports SET data=? WHERE report_id=?", JSON.stringify(report), id); return ok({ resolved: true });
  }
  async exportSnapshot(): Promise<string> {
    const alarm = await this.ctx.storage.getAlarm(); knownSchema(this.ctx.storage, INBOX_SCHEMAS);
    const earliest = this.ctx.storage.sql.exec<{ t: number | null }>("SELECT MIN(created_at) AS t FROM safety_reports").one().t;
    if (alarm !== null && (earliest === null || alarm !== earliest + REPORT_TTL)) throw new ApiError(409, "unsupported_safety_alarm");
    const payload = { format: "after-you-safety-inbox", schema_version: 1, reports: this.listReports() };
    return canonicalJson({ payload, checksum: await digest(canonicalJson(payload)) });
  }
  async restoreSnapshot(archive: string): Promise<Outcome<{ restored: true }>> {
    try {
      if (archive.length > 2097152) throw new ApiError(400, "invalid_safety_archive");
      const envelope = object(JSON.parse(archive)); exact(envelope, ["payload", "checksum"]);
      const p = object(envelope.payload); exact(p, ["format", "schema_version", "reports"]);
      if (p.format !== "after-you-safety-inbox" || p.schema_version !== 1 || !Array.isArray(p.reports) || p.reports.length > 1000 || envelope.checksum !== await digest(canonicalJson(p))) throw new ApiError(409, "invalid_safety_archive");
      const reports = p.reports.map(checkedReport); if (new Set(reports.map(r => r.report_id)).size !== reports.length) throw new ApiError(409, "invalid_safety_archive");
      for (const r of reports) {
        const { reporter_id, target_id: _target, request_hash, report_id, created_at: _created, resolved_at: _resolved, ...body } = r;
        // A deleted reporter's report no longer carries the id its hashes were made from.
        if (reporter_id === ERASED_REPORTER) continue;
        if (report_id !== await digest(reporter_id + ":" + body.idempotency_key) || request_hash !== await digest(canonicalJson({ operation: "safety_report", reporter_id, ...body }))) throw new ApiError(409, "invalid_safety_archive");
      }
      return await this.ctx.storage.transaction(async () => {
        knownSchema(this.ctx.storage, INBOX_SCHEMAS);
        if (this.ctx.storage.sql.exec("SELECT report_id FROM safety_reports LIMIT 1").toArray().length || await this.ctx.storage.getAlarm() !== null) return fail(409, "restore_target_not_empty");
        for (const report of reports) this.ctx.storage.sql.exec("INSERT INTO safety_reports VALUES (?,?,?,?)", report.report_id, report.reporter_id, report.created_at, JSON.stringify(report));
        this.prune(); await this.schedule(); return ok({ restored: true });
      });
    } catch { return fail(409, "invalid_safety_archive"); }
  }
}

export async function interactionBlocked(env: Env, a: string, b: string | null): Promise<boolean> {
  if (!b) return false;
  const [ab, ba] = await Promise.all([env.SAFETY_PROFILES.getByName(a).hasBlocked(a, b), env.SAFETY_PROFILES.getByName(b).hasBlocked(b, a)]);
  return ab || ba;
}

/**
 * interactionBlocked for one caller's many rooms: a pair is hidden if either
 * member blocked the other. The caller's own block list is read once and each
 * distinct partner is asked once, so N rooms with P partners cost 1 + P reads
 * instead of 2 per room. A room the caller is not in, or an own list that
 * cannot be read, falls back to interactionBlocked for that pair.
 */
export function partnerBlocks(env: Env, playerId: string): (host: string, guest: string | null) => Promise<boolean> {
  let own: Promise<Set<string> | null> | null = null;
  const checks = new Map<string, Promise<boolean>>();
  return (host, guest) => {
    if (!guest) return Promise.resolve(false);
    const partner = host === playerId ? guest : guest === playerId ? host : null;
    const key = partner ?? [host, guest].sort().join(":");
    let check = checks.get(key);
    if (!check) {
      own ??= Promise.resolve().then(() => env.SAFETY_PROFILES.getByName(playerId).blocks(playerId)).then(value => new Set(value.blocked_players), () => null);
      check = own.then(list => partner === null || list === null ? interactionBlocked(env, host, guest)
        : list.has(partner) || env.SAFETY_PROFILES.getByName(partner).hasBlocked(partner, playerId));
      checks.set(key, check);
    }
    return check;
  };
}

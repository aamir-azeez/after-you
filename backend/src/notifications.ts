import { digest, isObject, readBounded } from "./protocol";
import { flags, type ServerVars } from "./flags";
import { errorCode, logWarning, upstreamCode } from "./log";

export type NotificationEnvironment = ServerVars;
export type TurnHint = { schema_version: "1"; event_id: string; kind: "turn_ready"; room_id: string; room_family: "legacy" | "relay"; revision: string };
export type FriendRoomHint = { schema_version: "1"; event_id: string; kind: "friend_room_available"; host_id: string; room_id: string; room_family: "legacy" | "relay"; publication_epoch: string };
/**
 * A partner's redo request, or the partner's answer to this player's own request (redo_accepted: they play their
 * turn again; redo_declined: they kept it). Same six keys as TurnHint; revision is the room revision it was queued at.
 * event_id: "redo_" and the request id; an answer adds its kind's word ("redo_accepted_<id>").
 */
export type RedoKind = "redo_requested" | "redo_accepted" | "redo_declined";
export type RedoHint = { schema_version: "1"; event_id: string; kind: RedoKind; room_id: string; room_family: "legacy" | "relay"; revision: string };
export type RoomHint = TurnHint | RedoHint;
/**
 * A monthly grant instalment the Player's alarm paid (pollen/grant-alarm.ts). `amount`: the Pollen it paid
 * (a catch-up's total); `event_id`: "pollen_" and 32 hex of the SHA-256 of the newest instalment's ledger key,
 * so it is opaque and the same for a repeat of the same payment. No room and no player data.
 */
export type PollenHint = { schema_version: "1"; event_id: string; kind: "pollen_monthly"; amount: string };
/**
 * A match the queue just made for this player (queue/routes.ts). `event_id`: "match_" and the match's id, so a repeat for the
 * same match is the same event; `target_id`: the duel (32 hex) or room (22 characters) it made. No names and no player data.
 */
export type MatchHint = { schema_version: "1"; event_id: string; kind: "match_found"; mode: "duel" | "friend"; target_id: string };
/**
 * A duel's teammate gave up and the duel is over for their pair (duels/routes.ts giveUpRoute). `event_id`: "gaveup_" and the
 * duel's id (32 hex), so a retried give-up is the same event; `duel_id`: the duel. No names and no player data: the alert says
 * "Your teammate gave up this duel." and the open game names them from its own name resolver.
 */
export type GaveUpHint = { schema_version: "1"; event_id: string; kind: "duel_partner_gave_up"; duel_id: string };
/**
 * The other player of a public Play with a friend room (the match queue's, public-match-rules.ts) closed it or erased their
 * account, so the room is gone. `event_id`: "left_" and the room's id (22 characters), so a retried close is the same event;
 * `room_id`: the room. No names and no player data: the alert says "Your match left this room."
 */
export type MatchLeftHint = { schema_version: "1"; event_id: string; kind: "match_partner_left"; room_id: string };
/**
 * A social event for one player: a friend request waiting, the answer "yes" to the player's own request, a duel team invite,
 * or a duel result. It names no player, room or duel, so a phone learns nothing it could not already read after signing in; the
 * open game reads its own lists. `event_id`: the kind's short word, "_" and 32 hex of the SHA-256 of what makes the event
 * (the request, the duel, the inviter and the hour), so a repeat of the same event is the same event.
 */
export const SOCIAL_KINDS = ["friend_request", "friend_accepted", "duel_invite", "duel_result"] as const;
export type SocialKind = typeof SOCIAL_KINDS[number];
export type SocialHint = { schema_version: "1"; event_id: string; kind: SocialKind };
const SOCIAL_WORD: Record<SocialKind, string> = { friend_request: "freq", friend_accepted: "facc", duel_invite: "dinv", duel_result: "dres" };
export type PushHint = RoomHint | FriendRoomHint | PollenHint | MatchHint | GaveUpHint | MatchLeftHint | SocialHint;
/** "rejected": FCM refused this message for this token in a way a retry cannot fix. The token is kept. */
export type SendResult = { status: "sent" | "cancelled" | "invalid_token" | "rejected" | "retry" | "unconfigured"; retry_after_ms?: number };
export const BINDING_PATTERN = /^[A-Za-z0-9_-]{22}$/;
export const MAX_REGISTRATIONS = 4;
export const NOTIFICATION_TTL_MS = 7 * 86_400_000;
export const REGISTRATION_TTL_MS = 30 * 86_400_000;
export const MAX_DELIVERY_ATTEMPTS = 8;
export function validNotificationToken(value: unknown): value is string { return typeof value === "string" && /^[\x21-\x7e]{16,4096}$/.test(value); }
export function validHint(value: unknown): value is TurnHint {
  if (!isObject(value) || Object.keys(value).length !== 6) return false;
  return value.schema_version === "1" && typeof value.event_id === "string" && /^[A-Za-z0-9_-]{16,128}$/.test(value.event_id) &&
    value.kind === "turn_ready" && typeof value.room_id === "string" && /^[A-Za-z0-9_-]{22}$/.test(value.room_id) &&
    (value.room_family === "legacy" || value.room_family === "relay") && typeof value.revision === "string" && /^[1-9][0-9]{0,15}$/.test(value.revision) && Number.isSafeInteger(Number(value.revision));
}
export function makeHint(family: "legacy" | "relay", roomId: string, revision: number): TurnHint {
  return { schema_version: "1", event_id: `${family}_${roomId}_${revision}`, kind: "turn_ready", room_id: roomId, room_family: family, revision: String(revision) };
}
export function makeRedoHint(family: "legacy" | "relay", roomId: string, revision: number, requestId: string, kind: RedoKind = "redo_requested"): RedoHint {
  return { schema_version: "1", event_id: redoEventId(kind, requestId), kind, room_id: roomId, room_family: family, revision: String(revision) };
}
/** "redo_<id>" for a request, "redo_accepted_<id>" and "redo_declined_<id>" for its answers. */
export const redoEventId = (kind: RedoKind, requestId: string): string => kind === "redo_requested" ? `redo_${requestId}` : `${kind}_${requestId}`;
const REDO_EVENT: Record<RedoKind, RegExp> = { redo_requested: /^redo_[a-f0-9]{64}$/, redo_accepted: /^redo_accepted_[a-f0-9]{64}$/, redo_declined: /^redo_declined_[a-f0-9]{64}$/ };
export function validRedoHint(value: unknown): value is RedoHint {
  if (!isObject(value) || Object.keys(value).length !== 6) return false;
  const kind = value.kind;
  return value.schema_version === "1" && (kind === "redo_requested" || kind === "redo_accepted" || kind === "redo_declined") &&
    typeof value.event_id === "string" && REDO_EVENT[kind].test(value.event_id) && typeof value.room_id === "string" && /^[A-Za-z0-9_-]{22}$/.test(value.room_id) &&
    (value.room_family === "legacy" || value.room_family === "relay") && typeof value.revision === "string" && /^[1-9][0-9]{0,15}$/.test(value.revision) && Number.isSafeInteger(Number(value.revision));
}
export function validRoomHint(value: unknown): value is RoomHint { return validHint(value) || validRedoHint(value); }
export function makeFriendRoomHint(hostId: string, room: { api_version: 1 | 2; room_id: string }, epoch: number, eventId: string): FriendRoomHint {
  return { schema_version: "1", event_id: eventId, kind: "friend_room_available", host_id: hostId, room_id: room.room_id,
    room_family: room.api_version === 1 ? "legacy" : "relay", publication_epoch: String(epoch) };
}
export function validFriendRoomHint(value: unknown): value is FriendRoomHint {
  if (!isObject(value) || Object.keys(value).length !== 7) return false;
  return value.schema_version === "1" && typeof value.event_id === "string" && /^[A-Za-z0-9_-]{22}_[1-9][0-9]{0,15}$/.test(value.event_id) &&
    value.kind === "friend_room_available" && typeof value.host_id === "string" && /^[A-Za-z0-9_-]{22}$/.test(value.host_id) &&
    typeof value.room_id === "string" && /^[A-Za-z0-9_-]{22}$/.test(value.room_id) && (value.room_family === "legacy" || value.room_family === "relay") &&
    typeof value.publication_epoch === "string" && /^[1-9][0-9]{0,15}$/.test(value.publication_epoch) && Number.isSafeInteger(Number(value.publication_epoch));
}
export const MAX_POLLEN_PUSH = 9_999_999;
export function validPollenHint(value: unknown): value is PollenHint {
  if (!isObject(value) || Object.keys(value).length !== 4) return false;
  return value.schema_version === "1" && typeof value.event_id === "string" && /^pollen_[a-f0-9]{32}$/.test(value.event_id) &&
    value.kind === "pollen_monthly" && typeof value.amount === "string" && /^[1-9][0-9]{0,6}$/.test(value.amount);
}
/** The push for what one alarm settle paid: `key`, the newest line's ledger key; `amount`, the total. Null when there is nothing to tell. */
export async function makePollenHint(key: string, amount: number): Promise<PollenHint | null> {
  if (!Number.isSafeInteger(amount) || amount < 1 || amount > MAX_POLLEN_PUSH) return null;
  return { schema_version: "1", event_id: `pollen_${(await digest(key)).slice(0, 32)}`, kind: "pollen_monthly", amount: String(amount) };
}
export function validMatchHint(value: unknown): value is MatchHint {
  if (!isObject(value) || Object.keys(value).length !== 5) return false;
  return value.schema_version === "1" && typeof value.event_id === "string" && /^match_[a-f0-9]{32}$/.test(value.event_id) &&
    value.kind === "match_found" && (value.mode === "duel" || value.mode === "friend") && typeof value.target_id === "string" &&
    (value.mode === "duel" ? /^[a-f0-9]{32}$/ : /^[A-Za-z0-9_-]{22}$/).test(value.target_id);
}
export function makeMatchHint(matchId: string, mode: "duel" | "friend", targetId: string): MatchHint {
  return { schema_version: "1", event_id: `match_${matchId}`, kind: "match_found", mode, target_id: targetId };
}
export function validGaveUpHint(value: unknown): value is GaveUpHint {
  if (!isObject(value) || Object.keys(value).length !== 4) return false;
  return value.schema_version === "1" && value.kind === "duel_partner_gave_up" && typeof value.duel_id === "string" && /^[a-f0-9]{32}$/.test(value.duel_id) &&
    value.event_id === `gaveup_${value.duel_id}`;
}
export function makeGaveUpHint(duelId: string): GaveUpHint {
  return { schema_version: "1", event_id: `gaveup_${duelId}`, kind: "duel_partner_gave_up", duel_id: duelId };
}
export function validMatchLeftHint(value: unknown): value is MatchLeftHint {
  if (!isObject(value) || Object.keys(value).length !== 4) return false;
  return value.schema_version === "1" && value.kind === "match_partner_left" && typeof value.room_id === "string" && /^[A-Za-z0-9_-]{22}$/.test(value.room_id) &&
    value.event_id === `left_${value.room_id}`;
}
export function makeMatchLeftHint(roomId: string): MatchLeftHint {
  return { schema_version: "1", event_id: `left_${roomId}`, kind: "match_partner_left", room_id: roomId };
}
export function validSocialHint(value: unknown): value is SocialHint {
  if (!isObject(value) || Object.keys(value).length !== 3) return false;
  const kind = SOCIAL_KINDS.find(item => item === value.kind);
  return value.schema_version === "1" && kind !== undefined && typeof value.event_id === "string" && new RegExp(`^${SOCIAL_WORD[kind]}_[a-f0-9]{32}$`).test(value.event_id);
}
/** `key`: what makes this event this event (a request id, a duel id, the inviter and hour); only its digest is sent. */
export async function makeSocialHint(kind: SocialKind, key: string): Promise<SocialHint> {
  return { schema_version: "1", event_id: `${SOCIAL_WORD[kind]}_${(await digest(`${kind}:${key}`)).slice(0, 32)}`, kind };
}
export const isSocialKind = (kind: PushHint["kind"]): kind is SocialKind => SOCIAL_KINDS.some(item => item === kind);
/** Thousands always grouped with a comma, whatever the phone's language: the same rule as the apps (4,500). */
export function pollenAmount(amount: string): string { return amount.replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
/**
 * "1" on a registration POST when the app's player opted into friend and duel alerts (SocialHint). Its own header, so an app
 * that never asked (0.9.0 and older) gets turns only, and an older server ignores it.
 */
export const FRIEND_ALERTS_HEADER = "X-AfterYou-Friend-Alerts";
export const friendAlertsOptedIn = (request: Request): boolean => request.headers.get(FRIEND_ALERTS_HEADER) === "1";
/** Sent only by the iOS app, on a registration POST. Absent means Android, whose row is unchanged. */
export const PLATFORM_HEADER = "X-AfterYou-Platform";
/** The iOS app's enabled push categories. iOS shows an alert without running app code, so the server filters. */
export const PUSH_CATEGORIES_HEADER = "X-AfterYou-Push-Categories";
export const PUSH_CATEGORIES = ["turns,hosting", "turns", "hosting", "none"] as const;
export type IosRegistration = { platform: "ios"; categories: typeof PUSH_CATEGORIES[number] };
/** null: an Android (or older) client. "invalid": a platform header other than an iOS one with a known category list. */
export function registrationPlatform(request: Request): IosRegistration | null | "invalid" {
  const platform = request.headers.get(PLATFORM_HEADER);
  if (platform === null) return null;
  const categories = PUSH_CATEGORIES.find(value => value === request.headers.get(PUSH_CATEGORIES_HEADER));
  return platform === "ios" && categories ? { platform: "ios", categories } : "invalid";
}
export function validIosRegistration(value: Record<string, unknown>): boolean {
  return value.platform === "ios" && PUSH_CATEGORIES.some(item => item === value.categories);
}
/**
 * With the flag on, an iOS row gets only the kinds its app has on: turns (turn, redo, the monthly Pollen and
 * a found match, which ride the main notification setting) and hosting.
 */
export function pushCategoryAllowed(env: NotificationEnvironment, registration: { platform?: unknown; categories?: unknown }, kind: PushHint["kind"]): boolean {
  if (!flags.iosPush(env) || registration.platform !== "ios") return true;
  const categories = typeof registration.categories === "string" ? registration.categories.split(",") : [];
  return categories.includes(kind === "friend_room_available" ? "hosting" : "turns");
}
/** The same words as Android's NotificationDelivery and the iOS plugin's local notification. No player data. */
export const PUSH_TITLES: Record<PushHint["kind"], string> = {
  turn_ready: "Your friend left a turn", redo_requested: "Your friend asked for a redo", redo_accepted: "Your friend is playing their turn again", redo_declined: "Your friend kept their turn", friend_room_available: "Friend rooms", pollen_monthly: "Your monthly Pollen is here", match_found: "Match found!", duel_partner_gave_up: "Your teammate gave up this duel.", match_partner_left: "Your match left this room.",
  friend_request: "You have a new friend request.", friend_accepted: "Your friend request was accepted.", duel_invite: "A friend asked you to team up for duels.", duel_result: "Your duel result is ready."
};
export const PUSH_BODY = "Open After You to see your shared moment.";
/** The monthly Pollen push's body, as the apps word it. */
export const pollenPushBody = (amount: string) => `+${pollenAmount(amount)} Pollen from Full Journey`;
/** The found-match push's body, read after its title: "Match found! Your duel is ready." */
export const matchPushBody = (mode: "duel" | "friend") => mode === "duel" ? "Your duel is ready." : "Your room is ready.";
/** An APNs alert for an iOS token. The hint stays in `data`, which FCM delivers as the custom keys the plugin
 * validates for tap routing. No content-available: the plugin would then post a second, local notification. */
export async function apnsAlert(hint: PushHint, nowMs = Date.now()): Promise<Record<string, unknown>> {
  // The plugin's own grouping key, so a newer alert for the same room and kind replaces the older one; one key for every monthly Pollen alert.
  const pollen = hint.kind === "pollen_monthly", match = hint.kind === "match_found", gaveUp = hint.kind === "duel_partner_gave_up" || hint.kind === "match_partner_left", social = hint.kind === "friend_request" || hint.kind === "friend_accepted" || hint.kind === "duel_invite" || hint.kind === "duel_result";
  // A social alert is one per kind: a newer friend request replaces the older one on the phone.
  const collapse = await digest(pollen || social ? hint.kind : match || gaveUp ? hint.event_id : `${(hint as RoomHint | FriendRoomHint).room_family}:${(hint as RoomHint | FriendRoomHint).room_id}:${hint.kind}`);
  const body = pollen ? pollenPushBody(hint.amount) : match ? matchPushBody(hint.mode) : gaveUp || social ? "" : PUSH_BODY;
  return {
    headers: { "apns-push-type": "alert", "apns-priority": "10", "apns-expiration": String(Math.floor(nowMs / 1000) + NOTIFICATION_TTL_MS / 1000), "apns-collapse-id": collapse },
    payload: { aps: { alert: { title: PUSH_TITLES[hint.kind], body }, sound: "default", "thread-id": pollen ? "after_you_pollen" : `after_you_update:${collapse}` } }
  };
}
type Account = { project_id: string; client_email: string; private_key: string };
function account(env: NotificationEnvironment): Account | null {
  if (!flags.notifications(env) || !env.FCM_SERVICE_ACCOUNT_JSON || env.FCM_SERVICE_ACCOUNT_JSON.length > 16_384) return null;
  try {
    const value: unknown = JSON.parse(env.FCM_SERVICE_ACCOUNT_JSON);
    if (!isObject(value) || typeof value.project_id !== "string" || !/^[a-z][a-z0-9-]{4,61}[a-z0-9]$/.test(value.project_id) ||
      typeof value.client_email !== "string" || !/^[a-zA-Z0-9._-]+@[a-zA-Z0-9.-]+\.iam\.gserviceaccount\.com$/.test(value.client_email) ||
      typeof value.private_key !== "string" || !/^-----BEGIN PRIVATE KEY-----\n[A-Za-z0-9+/=\r\n]+-----END PRIVATE KEY-----\n?$/.test(value.private_key)) return null;
    return { project_id: value.project_id, client_email: value.client_email, private_key: value.private_key };
  } catch { return null; }
}
export function notificationsConfigured(env: NotificationEnvironment): boolean { return account(env) !== null; }
function base64url(bytes: Uint8Array): string { let raw = ""; for (const byte of bytes) raw += String.fromCharCode(byte); return btoa(raw).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_"); }
function encoded(value: unknown): string { return base64url(new TextEncoder().encode(JSON.stringify(value))); }
/** Responses are bounded before decoding; never return upstream text to callers. */
async function boundedResponse(response: Response): Promise<unknown> {
  if (!response.body) return null;
  const bytes = await readBounded(response.body, 16_384); if (!bytes) return null;
  try { return JSON.parse(new TextDecoder("utf-8", { fatal: true, ignoreBOM: true }).decode(bytes)); } catch { return null; }
}
function retryAfter(response: Response): number {
  const raw = response.headers.get("Retry-After"); if (!raw) return 60_000;
  const parsed = /^\d{1,8}$/.test(raw) ? Number(raw) * 1000 : Date.parse(raw) - Date.now();
  return Number.isFinite(parsed) ? Math.max(60_000, Math.min(86_400_000, parsed)) : 60_000;
}
const FCM_ERROR = "type.googleapis.com/google.firebase.fcm.v1.FcmError", BAD_REQUEST = "type.googleapis.com/google.rpc.BadRequest";
/**
 * The one place that decides what an FCM error means for a token, from FCM's structured
 * error details only (never the HTTP status alone, never message text):
 * - 404 UNREGISTERED: the token is gone ("invalid_token", the caller erases it).
 * - 403 SENDER_ID_MISMATCH, or 400 INVALID_ARGUMENT whose BadRequest names `message.token`:
 *   this token can never take this message ("rejected", the token is kept).
 * Everything else, such as a 400 about our own payload, an IAM or API-access 403, quota,
 * outages and unknown answers, stays "retry". Every failure is logged without the token.
 */
export function fcmFailure(httpStatus: number, error: Record<string, unknown> | null): SendResult {
  const details = Array.isArray(error?.details) ? error.details.filter(isObject) : [];
  const fcmCode = details.find(item => item["@type"] === FCM_ERROR)?.errorCode;
  const tokenField = details.some(item => item["@type"] === BAD_REQUEST && Array.isArray(item.fieldViolations) &&
    item.fieldViolations.some(violation => isObject(violation) && violation.field === "message.token"));
  const result: SendResult =
    httpStatus === 404 && fcmCode === "UNREGISTERED" ? { status: "invalid_token" } :
    httpStatus === 403 && fcmCode === "SENDER_ID_MISMATCH" ? { status: "rejected" } :
    httpStatus === 400 && fcmCode === "INVALID_ARGUMENT" && tokenField ? { status: "rejected" } :
    { status: "retry" };
  logWarning("push_send_failed", { outcome: result.status, http_status: httpStatus, status: upstreamCode(error?.status), fcm_error: upstreamCode(fcmCode), token_field: tokenField });
  return result;
}
/**
 * One OAuth access token per service account, shared by every Player in this isolate until a minute
 * before it expires. Only the string is shared: an exchange in flight belongs to one sender, because a
 * promise begun by another object's request may never settle once that request ends.
 */
let sharedAccess: { account: string; value: string; expires: number } | null = null;
/** Tests only: forget the shared token so the next send exchanges again. */
export function forgetFcmAccess(): void { sharedAccess = null; }
const accountKey = (config: Account) => JSON.stringify([config.project_id, config.client_email, config.private_key]);
/** No caller can choose a URL. */
export class FcmSender {
  private exchanging: { account: string; token: Promise<string | null> } | null = null;
  constructor(private readonly env: NotificationEnvironment) {}
  private accessToken(config: Account): Promise<string | null> {
    const account = accountKey(config);
    if (sharedAccess?.account === account && sharedAccess.expires > Date.now() + 60_000) return Promise.resolve(sharedAccess.value);
    // Phones of one delivery run in parallel; they share one exchange.
    if (this.exchanging?.account !== account) {
      const token = this.exchange(config, account).finally(() => { if (this.exchanging?.token === token) this.exchanging = null; });
      this.exchanging = { account, token };
    }
    return this.exchanging.token;
  }
  private async exchange(config: Account, account: string): Promise<string | null> {
    const raw = atob(config.private_key.replace(/-----[^-]+-----|\s/g, "")), bytes = Uint8Array.from(raw, char => char.charCodeAt(0));
    const key = await crypto.subtle.importKey("pkcs8", bytes, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
    const now = Math.floor(Date.now() / 1000), body = `${encoded({ alg: "RS256", typ: "JWT" })}.${encoded({ iss: config.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600 })}`;
    const jwt = `${body}.${base64url(new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(body))))}`;
    const response = await fetch("https://oauth2.googleapis.com/token", { method: "POST", redirect: "manual", signal: AbortSignal.timeout(5000),
      headers: { "Content-Type": "application/x-www-form-urlencoded" }, body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }) });
    const result = await boundedResponse(response);
    if (!response.ok || !isObject(result) || typeof result.access_token !== "string" || !/^[\x21-\x7e]{16,4096}$/.test(result.access_token) || typeof result.expires_in !== "number" || result.expires_in < 60 || result.expires_in > 3600) return null;
    sharedAccess = { account, value: result.access_token, expires: Date.now() + result.expires_in * 1000 }; return result.access_token;
  }
  async send(token: string, epoch: string, hint: PushHint, stillCurrent: () => boolean | Promise<boolean> = () => true, platform: "android" | "ios" = "android"): Promise<SendResult> {
    const config = account(this.env); if (!config) return { status: "unconfigured" };
    if (!validNotificationToken(token) || !BINDING_PATTERN.test(epoch) || !(validRoomHint(hint) || validFriendRoomHint(hint) || validPollenHint(hint) || validMatchHint(hint) || validGaveUpHint(hint) || validMatchLeftHint(hint) || validSocialHint(hint))) { logWarning("push_send_failed", { outcome: "retry", reason: "invalid_input" }); return { status: "retry" }; }
    try {
      const access = await this.accessToken(config); if (!access) { logWarning("push_send_failed", { outcome: "retry", reason: "oauth_unavailable" }); return { status: "retry" }; }
      // OAuth may yield long enough for recovery, deletion or token replacement.
      if (!await stillCurrent()) return { status: "cancelled" };
      const message = { token, data: { ...hint, binding_epoch: epoch }, android: { priority: "HIGH", ttl: "604800s", restricted_package_name: "com.aamirazeez.afteryou" } };
      const apns = platform === "ios" && flags.iosPush(this.env) ? await apnsAlert(hint) : null;
      const response = await fetch(`https://fcm.googleapis.com/v1/projects/${config.project_id}/messages:send`, { method: "POST", redirect: "manual", signal: AbortSignal.timeout(5000),
        headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
        body: JSON.stringify({ message: apns ? { ...message, apns } : message }) });
      const value = await boundedResponse(response);
      if (response.ok && isObject(value) && typeof value.name === "string" && value.name.startsWith(`projects/${config.project_id}/messages/`) && value.name.length <= 512) return { status: "sent" };
      if (response.status === 401 && sharedAccess?.value === access) sharedAccess = null;
      const result = fcmFailure(response.status, isObject(value) && isObject(value.error) ? value.error : null);
      return result.status === "retry" ? { status: "retry", retry_after_ms: retryAfter(response) } : result;
    } catch (error) { logWarning("push_send_failed", { outcome: "retry", reason: errorCode(error) }); return { status: "retry" }; }
  }
}

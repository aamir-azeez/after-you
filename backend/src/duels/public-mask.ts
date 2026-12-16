/**
 * Strangers in a public duel's room never see each other's ids (PLAN 1). Inside the server every room reply keeps the
 * real ids, since the duel, the boards and the turn hooks all need them; a public duel's room only adds
 * `duel_masks` beside them: the stand-in for each member and the id it stands for. On the way out to a phone the
 * Worker swaps every copy of the other member's id for its stand-in and drops the masks and the partner's room name
 * (maskedResponse). A reply without masks is passed through untouched, unread past a substring check.
 *
 * Scope: an object holding `duel_masks`, or holding a direct child that does (a turn reply's `room`), is masked as a
 * whole, so a beside field next to the room (partner_name) goes too. Nothing outside that object changes, so a list
 * of rooms masks each entry by its own room. The partner's name stays only when the masks say the partner shows it to
 * strangers (`host_shown` / `guest_shown`), which is what a stranger may see of them (duels/public-routes.ts labelOf).
 */
/**
 * `host_shown` / `guest_shown`: that member chose to show their name to players they don't know (a queue room,
 * v2/public-room.ts), so the other member's phone keeps `partner_name` beside the room; without it the name goes.
 */
export type DuelMasks = { host: string; guest: string; host_id: string; guest_id: string | null; host_shown?: true; guest_shown?: true };
const MARK = "\"duel_masks\"";

const isRecord = (value: unknown): value is Record<string, unknown> => typeof value === "object" && value !== null && !Array.isArray(value);

function validMasks(value: unknown): value is DuelMasks {
  return isRecord(value) && typeof value.host === "string" && typeof value.guest === "string" && typeof value.host_id === "string" && (value.guest_id === null || typeof value.guest_id === "string");
}

/** The masks this object holds, or a direct child holds. */
function masksOf(value: Record<string, unknown>): DuelMasks | null {
  if (validMasks(value.duel_masks)) return value.duel_masks;
  for (const child of Object.values(value)) if (isRecord(child) && validMasks(child.duel_masks)) return child.duel_masks;
  return null;
}

/** Every string equal to an id in `swap` becomes its stand-in; masks go, and partner names unless `named`. */
function swapAll(value: unknown, swap: ReadonlyMap<string, string>, named: boolean): unknown {
  if (typeof value === "string") return swap.get(value) ?? value;
  if (Array.isArray(value)) return value.map(item => swapAll(item, swap, named));
  if (!isRecord(value)) return value;
  const out: Record<string, unknown> = {};
  for (const [key, item] of Object.entries(value)) {
    if (key === "duel_masks" || (key === "partner_name" && !named)) continue;
    out[key] = swapAll(item, swap, named);
  }
  return out;
}

/** Whether `viewer`'s partner in these masks shows their name to strangers. */
function partnerShown(masks: DuelMasks, viewer: string): boolean {
  if (viewer === masks.host_id) return masks.guest_shown === true;
  return masks.guest_id !== null && viewer === masks.guest_id && masks.host_shown === true;
}

/** The value as `viewer`'s phone may see it. */
export function maskPublicRooms(value: unknown, viewer: string): unknown {
  if (Array.isArray(value)) return value.map(item => maskPublicRooms(item, viewer));
  if (!isRecord(value)) return value;
  const masks = masksOf(value);
  if (masks) {
    const swap = new Map<string, string>();
    if (masks.host_id !== viewer) swap.set(masks.host_id, masks.host);
    if (masks.guest_id !== null && masks.guest_id !== viewer) swap.set(masks.guest_id, masks.guest);
    return swapAll(value, swap, partnerShown(masks, viewer));
  }
  const out: Record<string, unknown> = {};
  for (const [key, item] of Object.entries(value)) out[key] = maskPublicRooms(item, viewer);
  return out;
}

/** One room reply as `viewer`'s phone may see it, for the room to write itself (v2/turn-wire.ts); one without masks is returned as it is, unwalked. */
export function maskedReply(value: Record<string, unknown>, viewer: string): Record<string, unknown> {
  return masksOf(value) ? maskPublicRooms(value, viewer) as Record<string, unknown> : value;
}
/** Replies the room already masked and wrote (v2/turn-wire.ts replyResponse): maskedResponse passes them on unread. */
const prepared = new WeakSet<Response>();
export function preparedReply(response: Response): Response { prepared.add(response); return response; }

/** A JSON reply as `viewer`'s phone may see it; any other reply, or one with no public room in it, unchanged. */
export async function maskedResponse(response: Response, viewer: string): Promise<Response> {
  if (prepared.has(response) || !(response.headers.get("Content-Type") ?? "").includes("application/json")) return response;
  const text = await response.text();
  const body = text.includes(MARK) ? JSON.stringify(maskPublicRooms(JSON.parse(text), viewer)) : text;
  return new Response(body, { status: response.status, statusText: response.statusText, headers: response.headers });
}

/** A phone's redo body names players by what it was shown: their stand-ins become the ids again (v2/room.ts redo). */
export function unmaskRedo(value: unknown, masks: DuelMasks | null): unknown {
  if (!masks || !isRecord(value) || !isRecord(value.source)) return value;
  const back = new Map<string, string>([[masks.host, masks.host_id], ...(masks.guest_id ? [[masks.guest, masks.guest_id] as [string, string]] : [])]);
  const source = Object.fromEntries(Object.entries(value.source).map(([key, item]) => [key, typeof item === "string" ? back.get(item) ?? item : item]));
  return { ...value, source };
}

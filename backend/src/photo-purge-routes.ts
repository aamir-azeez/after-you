/**
 * Operator-only count and purge of stored photos and photo transfers, under /operator/photos/.
 *
 * The router reaches this only while CONFIG lists PHOTO_PURGE_ENABLED; otherwise the path falls through to player
 * authentication as before. Every request first passes requireOperator (a player credential never passes).
 *
 * Photos live in two places only: each RoomV2's `photos`, `photo_operations` and `photo_delivery` rows, and the
 * PhotoTransfer objects (one per account, listed by the budget object's reservations). Durable Objects cannot be listed
 * from the Worker, so a driver supplies room object ids in bounded batches (the Story drain's shape). Every call is
 * stateless and idempotent, so a stopped run is resumed by running it again.
 *   rooms-count   room object ids -> each room's photo rows and bytes. Read-only.
 *   rooms-purge   room object ids -> each room retires its live photos as its owner's removal (v2/photo-purge.ts).
 *   transfers-count {offset, limit} -> what each reserved transfer holds. Read-only.
 *   transfers-purge {limit}         -> drops those transfers' entries and receipts and frees their reservations.
 * Replies hold counts and object ids only: never a player id, a room code or a photo.
 */
import { ApiError, boundedJson, object } from "./protocol";
import { requireOperator } from "./operator-auth";
import type { ServerVars } from "./flags";
import { noPhotos, type PhotoCensus } from "./v2/photo-purge";

export const PHOTO_PURGE_PREFIX = "/operator/photos/";
/** Rooms per call: one Durable Object request each, well inside the Free plan's 50 subrequests. */
export const MAX_PURGE_ROOMS = 20;
/** Transfers per call: each is one request from the budget object and one back. */
export const MAX_PURGE_TRANSFERS = 20;
const OBJECT_ID = /^[a-f0-9]{64}$/;

function body(value: unknown, keys: string[]): Record<string, unknown> {
  const input = object(value);
  if (input.schema_version !== 1 || Object.keys(input).length !== keys.length || keys.some(key => !Object.hasOwn(input, key))) throw new ApiError(400, "invalid_photo_purge_request");
  return input;
}
function number(value: unknown, min: number, max: number): number {
  if (typeof value !== "number" || !Number.isInteger(value) || value < min || value > max) throw new ApiError(400, "invalid_photo_purge_request");
  return value;
}
function roomIds(value: unknown): string[] {
  if (!Array.isArray(value) || value.length < 1 || value.length > MAX_PURGE_ROOMS || value.some(item => typeof item !== "string" || !OBJECT_ID.test(item)) || new Set(value).size !== value.length) throw new ApiError(400, "invalid_photo_purge_request");
  return value as string[];
}

export function addCensus(total: PhotoCensus, room: PhotoCensus): void { for (const key of Object.keys(total) as (keyof PhotoCensus)[]) total[key] += room[key]; }

export async function routePhotoPurge(request: Request, path: string, env: Env & ServerVars): Promise<unknown> {
  await requireOperator(request, env);
  const action = path.slice(PHOTO_PURGE_PREFIX.length);
  if (!["rooms-count", "rooms-purge", "transfers-count", "transfers-purge"].includes(action)) throw new ApiError(404, "not_found");
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const raw = await boundedJson(request, 4096);
  const budget = env.PHOTO_TRANSFER_BUDGET.getByName("photo-transfer-budget-v1");
  if (action === "transfers-count") {
    const input = body(raw, ["schema_version", "offset", "limit"]);
    return { schema_version: 1, ...await budget.census(number(input.offset, 0, 1_000_000), number(input.limit, 1, MAX_PURGE_TRANSFERS)) };
  }
  if (action === "transfers-purge") return { schema_version: 1, ...await budget.purge(number(body(raw, ["schema_version", "limit"]).limit, 1, MAX_PURGE_TRANSFERS)) };
  const objects = roomIds(body(raw, ["schema_version", "rooms"]).rooms), rooms = [], totals = noPhotos();
  let retired = 0, failed = 0, unreadable = 0;
  for (const objectId of objects) {
    const room = env.ROOMS_V2.get(env.ROOMS_V2.idFromString(objectId));
    try {
      if (action === "rooms-count") { const census = await room.photoPurgeCensus(); addCensus(totals, census); rooms.push({ object_id: objectId, ...census }); }
      else { const done = await room.photoPurge(); retired += done.retired; failed += done.failed; rooms.push({ object_id: objectId, ...done }); }
    } catch { unreadable++; rooms.push({ object_id: objectId, error: "unreadable" }); }
  }
  return action === "rooms-count" ? { schema_version: 1, rooms, totals, unreadable } : { schema_version: 1, rooms, retired, failed, unreadable };
}

import { canonicalJson, digest } from "../protocol";
import { mutatePhoto, type ParsedPhotoMutation, type PhotoState } from "./photos";

/**
 * Photo retirement for one room. Each live photo goes through mutatePhoto as its owner's own photo_delete, so the
 * room ends exactly as if the owner had removed it: the pixels and the delivery row go, a tombstone row and a delete
 * receipt stay (the snapshot check needs both), and every read answers as for an owner-deleted photo. Idempotent:
 * a retired row has no sha256, so a second run finds nothing; the key is fixed per turn and revision, so two runs
 * racing across the digest await replay the same receipt.
 */
export type PhotoCensus = { photos: number; live: number; with_pixels: number; payload_bytes: number; stored_bytes: number; receipts: number; delivery_rows: number };
export type PhotoRetirement = { retired: number; failed: number; failures: string[] };
type Members = { room_id: string; host_id: string; guest_id: string | null };

export const noPhotos = (): PhotoCensus => ({ photos: 0, live: 0, with_pixels: 0, payload_bytes: 0, stored_bytes: 0, receipts: 0, delivery_rows: 0 });

/** Read-only. `live` photos have a sha256 (pixels or, once both members acknowledged, only metadata); `with_pixels` still hold the JPEG. */
export function photoCensus(storage: DurableObjectStorage): PhotoCensus {
  const photos = storage.sql.exec<{ n: number; live: number; px: number; bytes: number; stored: number }>(
    `SELECT COUNT(*) AS n, COALESCE(SUM(json_extract(data,'$.sha256') IS NOT NULL),0) AS live, COALESCE(SUM(json_extract(data,'$.jpeg_base64') IS NOT NULL),0) AS px,
     COALESCE(SUM(LENGTH(json_extract(data,'$.jpeg_base64'))),0) AS bytes, COALESCE(SUM(LENGTH(CAST(data AS BLOB))),0) AS stored FROM photos`).one();
  const count = (table: string) => storage.sql.exec<{ n: number }>(`SELECT COUNT(*) AS n FROM ${table}`).one().n;
  const delivery = storage.sql.exec("SELECT name FROM sqlite_master WHERE type='table' AND name='photo_delivery'").toArray().length ? count("photo_delivery") : 0;
  return { photos: photos.n, live: photos.live, with_pixels: photos.px, payload_bytes: photos.bytes, stored_bytes: photos.stored, receipts: count("photo_operations"), delivery_rows: delivery };
}

export function hasLivePhotos(storage: DurableObjectStorage): boolean {
  return storage.sql.exec("SELECT 1 FROM photos WHERE json_extract(data,'$.sha256') IS NOT NULL LIMIT 1").toArray().length > 0;
}

export async function retirePhotos(storage: DurableObjectStorage, room: Members): Promise<PhotoRetirement> {
  const result: PhotoRetirement = { retired: 0, failed: 0, failures: [] };
  const rows = storage.sql.exec<{ data: string }>("SELECT data FROM photos WHERE json_extract(data,'$.sha256') IS NOT NULL").toArray();
  for (const row of rows) {
    const state = JSON.parse(row.data) as PhotoState;
    const key = `retired-${state.turn_id}-${state.photo_revision}`;
    const body = { operation: "photo_delete" as const, turn_id: state.turn_id, idempotency_key: key, recording_hash: state.recording_hash, expected_photo_revision: state.photo_revision, expected_photo_hash: state.sha256 };
    const input: ParsedPhotoMutation = { operation: "photo_delete", turn_id: state.turn_id, key, recording_hash: state.recording_hash, expected_revision: state.photo_revision,
      expected_hash: state.sha256, image: null, request_hash: await digest(canonicalJson(body)) };
    const outcome = storage.transactionSync(() => mutatePhoto(storage, room, state.owner_player_id, input, false));
    if (outcome.ok) result.retired++; else { result.failed++; result.failures.push(outcome.code); }
  }
  return result;
}

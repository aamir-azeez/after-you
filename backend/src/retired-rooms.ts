import { errorCode, logWarning } from "./log";
import { roomLinkVersion, type RoomLink } from "./room-links";
import { pooled, ROOM_INBOX_CONCURRENCY } from "./room-inbox";

/**
 * Rooms on a level version that is no longer offered (v2/chapters.ts versionOffered) are removed lazily, by whichever
 * list read first sees one (room-inbox.ts retiredAnswer), never by a sweep. For each: one RoomV2 erase (tombstone
 * "retired", which also pushes the partner's index) and one Player removeRoom, so about 3 Durable Object requests and a
 * handful of row writes once per room, then nothing: the link is gone, so no later read touches it. The partner's link
 * goes when their own list reads the tombstone. A failed erase keeps the link, so the next read tries again.
 */
export async function retireRooms(env: Env, playerId: string, links: readonly RoomLink[]): Promise<void> {
  const rooms = links.filter(link => roomLinkVersion(link) === 2);
  if (!rooms.length) return;
  const player = env.PLAYERS.getByName(playerId);
  await pooled(rooms, ROOM_INBOX_CONCURRENCY, async link => {
    try {
      const erased = await env.ROOMS_V2.getByName(link.room_id).eraseForPlayer(playerId, false, true);
      // 404: the room is already gone for this player (the partner retired it first), so only the link remains.
      if (erased.ok || erased.status === 404) await player.removeRoom(link.room_id, 2);
      else logWarning("room_retire_failed", { status: erased.status });
    } catch (error) { logWarning("room_retire_failed", { reason: errorCode(error) }); }
  });
}

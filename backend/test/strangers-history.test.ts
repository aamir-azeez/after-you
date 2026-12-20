import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { decodeBlob } from "../src/blob-codec";
import { recordDuelLink } from "../src/duels/room-link";
import { recordPublicRoom } from "../src/v2/public-room";
import type { HistoryView } from "../src/v2/history-room";
import type { RoomSnapshotV2 } from "../src/v2/room";
import { CHAINS, fork, play } from "./history-chains";
import { HISTORY, call, relayPair, type Account } from "./history-http";

/**
 * Every game's replays reach the Together list, strangers' rooms included (owner, 2026-12-20): a room's own members read its
 * attempt history whether or not they are friends; anyone else, and the other duel team, never do; and nothing in the bytes or
 * the lists names the other player by id (strangers-mask-guard.test.ts scans every route's text, but cannot read the deflated download, so this file decodes it).
 */
afterEach(async () => { await reset(); });
const chain = CHAINS[0];
const MASKS = ["m".repeat(22), "n".repeat(22)];
type Kind = "queue" | "duel";
type Room = { host: Account; guest: Account; room: RoomSnapshotV2; path: string };
const code = async (response: Response) => `${response.status} ${response.status === 200 ? "ok" : (await response.json<{ error: { code: string } }>()).error.code}`;

/** A finished-attempt room of two strangers, made the way the queue (public Play with a friend) or a public duel team makes one. */
async function strangers(kind: Kind, masks = MASKS): Promise<Room> {
  const { host, guest, room } = await relayPair(), stub = env.ROOMS_V2.getByName(room.room_id);
  // A duel room refuses assisted turns, so its link is written once the attempt is played (before the first read builds the chain).
  const mark = () => runInDurableObject(stub, async (_instance, ctx) => {
    if (kind === "queue") recordPublicRoom(ctx.storage, masks);
    else recordDuelLink(ctx.storage, { schema_version: 1, duel_id: "d".repeat(32), board: "relay-isles@3", kind: "friend", side: 0, members: [host.player_id, guest.player_id], public: true, masks });
  });
  if (kind === "queue") await mark();
  await fork(stub, await play(stub, room, chain, 0, undefined, { host: host.player_id, guest: guest.player_id }), 0, host.player_id);
  if (kind === "duel") await mark();
  return { host, guest, room, path: `/v2/rooms/${room.room_id}/history` };
}
const read = async (path: string, who: Account) => call(path, "GET", who, undefined, {}, HISTORY);

describe("a strangers' room's members keep its replays", () => {
  for (const kind of ["queue", "duel"] as Kind[]) {
    it(`serves ${kind} room history to both members, with no id of the other`, async () => {
      const r = await strangers(kind);
      const views: HistoryView[] = [];
      for (const [who, other] of [[r.host, r.guest], [r.guest, r.host]] as [Account, Account][]) {
        const listed = await read(r.path, who), text = await listed.text();
        expect(listed.status, text).toBe(200);
        expect(text).not.toContain(other.player_id);
        const view = JSON.parse(text) as HistoryView;
        expect(view.attempts).toHaveLength(1);
        views.push(view);
        const download = await read(r.path + "/0", who);
        expect(download.status).toBe(200);
        const bytes = (await decodeBlob(new Uint8Array(await download.arrayBuffer()), view.attempts[0].byte_length))!;
        const blob = new TextDecoder().decode(bytes);
        expect(blob).not.toContain(other.player_id);
        expect(blob).not.toContain(who.player_id);
        expect(JSON.parse(blob)).toMatchObject({ format: "after-you.attempt", room_id: r.room.room_id });
      }
      // One chain for both phones, so each can ask the other for what it lacks.
      expect(views[0].attempts[0].digest).toBe(views[1].attempts[0].digest);
      expect(views[0].attempts[0].link).toBe(views[1].attempts[0].link);
      // A phone sees its own id and the other member's stand-in.
      expect(views[0].room).toMatchObject({ host_id: r.host.player_id, guest_id: MASKS[1] });
      expect(views[1].room).toMatchObject({ host_id: MASKS[0], guest_id: r.guest.player_id });
      // Acknowledging and asking work as in a friend room.
      const link = views[0].attempts[0].link;
      const acked = await call(r.path + "/0/ack", "POST", r.host, { schema_version: 1, link }, {}, HISTORY);
      expect(acked.status).toBe(200);
      expect((await read(r.path, r.guest).then(response => response.json<HistoryView>())).attempts[0]).toMatchObject({ partner_acked: true });
    });
  }

  it("refuses a player who is not in the room, and the other duel team's players", async () => {
    const team = await strangers("duel"), other = await strangers("duel", ["p".repeat(22), "q".repeat(22)]);
    const outsider = (await relayPair()).host;
    for (const who of [outsider, other.host, other.guest]) {
      expect(await code(await read(team.path, who)), "list").toBe("404 room_not_found");
      expect(await code(await read(team.path + "/0", who)), "download").toBe("404 room_not_found");
      expect(await code(await call(team.path + "/0/ack", "POST", who, { schema_version: 1, link: "0".repeat(64) }, {}, HISTORY)), "ack").toBe("404 room_not_found");
      expect(await code(await call(team.path + "/0/want", "POST", who, { schema_version: 1 }, {}, HISTORY)), "want").toBe("404 room_not_found");
    }
    expect(await code(await read(team.path, team.host))).toBe("200 ok");
  });

  it("keeps the whole-room replay transfer off, whose archive holds both real ids", async () => {
    const r = await strangers("queue"), base = `/v2/rooms/${r.room.room_id}/replay-transfer`;
    expect(await code(await call(base, "GET", r.host, undefined, {}, HISTORY))).toBe("409 public_duel_history_off");
  });

  it("friends' queue rooms and ordinary rooms are unchanged", async () => {
    const { host, guest, room } = await relayPair(), stub = env.ROOMS_V2.getByName(room.room_id);
    await runInDurableObject(stub, async (_instance, ctx) => { recordPublicRoom(ctx.storage, MASKS, { known: true }); });
    await fork(stub, await play(stub, room, chain, 0, undefined, { host: host.player_id, guest: guest.player_id }), 0, host.player_id);
    const text = await (await read(`/v2/rooms/${room.room_id}/history`, host)).text();
    expect(text).toContain(guest.player_id);
  });
});

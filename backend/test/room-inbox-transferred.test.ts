import { env } from "cloudflare:workers";
import { reset } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { encode } from "jpeg-js";
import worker from "../src/index";
import { RELAY_KEY, RELAY_STAGES } from "./relay-chain";
import { JOIN_VERSIONS } from "./relay-chain-key";
import { withConfig } from "./config";
import type { MutationV2, RoomSnapshotV2 } from "../src/v2/room";
import type { RoomInboxEntry } from "../src/room-inbox";
import { TERMS_VERSION } from "../src/public-policy";
import { allowPhotos } from "./photo-consent";

type Account = { player_id: string; device_token: string; recovery_code: string };
const key = () => crypto.randomUUID();
let requestNo = 0;
async function call(path: string, method = "GET", account?: Account, body?: unknown, headers: Record<string, string> = {}): Promise<Response> {
  const configured: Env = withConfig({ ...env, RELAY_PHOTOS_ENABLED: "true" });
  return worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.18.7." + (++requestNo % 250), ...headers,
    ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) }, body: body === undefined ? undefined : JSON.stringify(body) }), configured);
}
async function account(): Promise<Account> { const response = await call("/v1/identity", "POST", undefined, {}); expect(response.status).toBe(201); return response.json<Account>(); }
async function submit(room: RoomSnapshotV2, owner: Account, recording: unknown, checkpoint?: unknown): Promise<MutationV2> {
  const body = { base_revision: room.revision, branch: room.branch, idempotency_key: key(), recording, ...(checkpoint ? { checkpoint } : {}) };
  const response = await call(`/v2/rooms/${room.room_id}/turns`, "POST", owner, body); expect(response.status).toBe(200); return response.json<MutationV2>();
}
async function inbox(player: Account): Promise<RoomInboxEntry[]> {
  const response = await call("/v1/room-inbox", "GET", player, undefined, { "X-AfterYou-Room-Inbox": "2" }); expect(response.status).toBe(200);
  return (await response.json<{ rooms: RoomInboxEntry[] }>()).rooms;
}
afterEach(async () => { await reset(); });

const owner = (recording: Record<string, any>, host: Account, guest: Account) => recording.player_slot === "p0" ? host : guest;
async function finishedRoom() {
  const host = await account(), guest = await account();
  const created = await (await call("/v2/rooms", "POST", host, { ...RELAY_KEY, idempotency_key: key() })).json<RoomSnapshotV2>();
  const room = await (await call("/v2/rooms/join", "POST", guest, { invite_code: created.invite_code, supported_simulation_versions: JOIN_VERSIONS })).json<RoomSnapshotV2>();
  let state = room;
  for (const stage of RELAY_STAGES) {
    state = (await submit(state, owner(stage.a, host, guest), stage.a)).room;
    state = (await submit(state, owner(stage.b, host, guest), stage.b, stage.checkpoint)).room;
  }
  const d = { room: state };
  expect(d.room).toMatchObject({ active_role: "complete" });
  return { host, guest, room };
}
async function saveReplay(roomId: string, player: Account) {
  const offered = await (await call(`/v2/rooms/${roomId}/replay-transfer`, "GET", player)).json<{ manifest: { epoch: number; archive_hash: string } }>();
  const ack = await call(`/v2/rooms/${roomId}/replay-transfer/ack`, "POST", player, { schema_version: 1, epoch: offered.manifest.epoch, archive_hash: offered.manifest.archive_hash });
  expect(ack.status).toBe(200);
}

describe("a finished room whose replay both players saved", () => {
  it("stays in both inboxes as the finished chapter after the server compacts it", async () => {
    const { host, guest, room } = await finishedRoom();
    const finished = { room_id: room.room_id, family: "relay", api_version: 2, chapter: { id: RELAY_KEY.level_id, version: RELAY_KEY.level_version }, status: "completed" };
    for (const player of [host, guest]) expect(await inbox(player)).toEqual([expect.objectContaining(finished)]);
    // Each phone downloads the complete replay and acknowledges it, as on leaving the finished room.
    for (const player of [host, guest]) await saveReplay(room.room_id, player);
    // A 0.6.0 read (no finished-room header) gets campaign_client_required instead; this is a 0.6.1+ read.
    expect((await call(`/v2/rooms/${room.room_id}`, "GET", host, undefined, { "X-AfterYou-Finished-Room": "2" })).status).toBe(410);
    for (const player of [host, guest]) {
      const rooms = await inbox(player);
      expect(rooms).toEqual([expect.objectContaining({ ...finished, membership: { host_id: host.player_id, guest_id: guest.player_id, you_are_host: player === host } })]);
      expect(rooms[0].activity_at).toEqual(expect.any(String));
    }
  });
  it("still hands each player the other's turn photo after the server compacts the room", async () => {
    const { host, guest, room } = await finishedRoom();
    const bytes = new Uint8Array(encode({ data: new Uint8Array(8 * 8 * 4).fill(90), width: 8, height: 8 }, 45).data);
    const jpeg_base64 = btoa(String.fromCharCode(...bytes));
    const sha256 = [...new Uint8Array(await crypto.subtle.digest("SHA-256", bytes))].map(v => v.toString(16).padStart(2, "0")).join("");
    // The guest's own turn photo (the closing turn of stage one); the guest's phone saved it on upload and acknowledged it.
    const turn = "t0-0-b", recording_hash = RELAY_STAGES[0].b.recording_hash, ack = { recording_hash, photo_revision: 1, sha256 };
    const stub = env.ROOMS_V2.getByName(room.room_id);
    // Terms are always enforced now, in the room as well as at the router.
    expect((await call("/v1/safety/terms", "POST", guest, { schema_version: 1, terms_version: TERMS_VERSION })).status).toBe(200);
    await allowPhotos(host.player_id, guest.player_id);
    const uploaded = await stub.updatePhoto(guest.player_id, turn, { idempotency_key: key(), recording_hash, expected_photo_revision: 0, expected_photo_hash: null, jpeg_base64, sha256 });
    expect(uploaded.ok).toBe(true);
    expect((await call(`/v2/rooms/${room.room_id}/photos/${turn}/ack`, "POST", guest, ack)).status).toBe(200);
    for (const player of [host, guest]) await saveReplay(room.room_id, player);
    // The host never fetched it before the replay moved to the phones; it is still there.
    const delivery = await call(`/v2/rooms/${room.room_id}/photos/${turn}/delivery`, "GET", host);
    expect(delivery.status).toBe(200);
    expect(await delivery.json()).toMatchObject({ available: true, acked_player_ids: [guest.player_id], photo: { sha256 } });
    const photo = await call(`/v2/rooms/${room.room_id}/photos/${turn}`, "GET", host);
    expect(photo.status).toBe(200); expect(await photo.json()).toMatchObject({ jpeg_base64 });
    const delivered = await call(`/v2/rooms/${room.room_id}/photos/${turn}/ack`, "POST", host, ack);
    expect(delivered.status).toBe(200); expect(await delivered.json()).toMatchObject({ acked: true, removed_reason: "delivered" });
  });
  it("answers 0.6.0's last-room read with campaign_client_required", async () => {
    const { host, guest, room } = await finishedRoom();
    for (const player of [host, guest]) await saveReplay(room.room_id, player);
    const read = async (header?: string) => {
      const configured: Env = withConfig({ ...env, RELAY_PHOTOS_ENABLED: "true" });
      const response = await worker.fetch(new Request(`https://after-you.test/v2/rooms/${room.room_id}`, { headers: { "CF-Connecting-IP": "198.18.8." + (++requestNo % 250),
        "X-Player-Id": host.player_id, Authorization: "Bearer " + host.device_token, ...(header ? { "X-AfterYou-Finished-Room": header } : {}) } }), configured);
      return { status: response.status, code: (await response.json<{ error?: { code: string } }>()).error?.code };
    };
    expect(await read()).toEqual({ status: 409, code: "campaign_client_required" });
    expect(await read("2")).toEqual({ status: 410, code: "replay_transferred" });
    const stranger = await account();
    const configured: Env = withConfig({ ...env, RELAY_PHOTOS_ENABLED: "true" });
    const outsider = await worker.fetch(new Request(`https://after-you.test/v2/rooms/${room.room_id}`, { headers: { "CF-Connecting-IP": "198.18.8.1", "X-Player-Id": stranger.player_id, Authorization: "Bearer " + stranger.device_token } }), configured);
    expect(outsider.status).not.toBe(409);
  });
});

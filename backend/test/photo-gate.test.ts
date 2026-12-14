import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { encode } from "jpeg-js";
import worker from "../src/index";
import { withConfig } from "./config";
import { acceptTerms } from "./terms";
import { allowPhotos } from "./photo-consent";
import { JOIN_VERSIONS, RELAY_KEY, RELAY_STAGES } from "./relay-chain";
import { recordDuelLink } from "../src/duels/room-link";
import type { Outcome } from "../src/protocol";

const firstA = RELAY_STAGES[0].a;
const HOST = "H".repeat(22), GUEST = "G".repeat(22), INVITE = "A1".repeat(10);
const key = () => crypto.randomUUID();
function value<T>(result: Outcome<T>): T { if (!result.ok) throw new Error(result.code); return result.value; }
async function body() {
  const bytes = new Uint8Array(encode({ width: 8, height: 8, data: new Uint8Array(8 * 8 * 4).fill(120) }, 45).data);
  const sha256 = [...new Uint8Array(await crypto.subtle.digest("SHA-256", bytes))].map(v => v.toString(16).padStart(2, "0")).join("");
  return { idempotency_key: key(), recording_hash: firstA.recording_hash, expected_photo_revision: 0, expected_photo_hash: null, jpeg_base64: btoa(String.fromCharCode(...bytes)), sha256 };
}
/** A room with a host turn, both members' safety terms and Player identities, and no photo consent yet. */
async function setup(consent: { on?: boolean; friends?: boolean } | null = {}) {
  const room = env.ROOMS_V2.get(env.ROOMS_V2.newUniqueId());
  await acceptTerms(HOST, GUEST);
  if (consent) await allowPhotos(HOST, GUEST, consent); else await allowPhotos(HOST, GUEST, { on: false, friends: false });
  value(await room.initialize("r".repeat(22), HOST, INVITE, RELAY_KEY)); const state = value(await room.join(GUEST, INVITE, JOIN_VERSIONS));
  value(await room.commit(HOST, { base_revision: state.revision, branch: 0, idempotency_key: key(), recording: firstA }));
  return room;
}
const turn = "t0-0-a";
afterEach(async () => { await reset(); });

describe("photos only between friends who both have Photos on", () => {
  it("allows an upload and both reads in a private room of friends", async () => {
    const room = await setup(), upload = await body();
    expect(value(await room.photoGate(GUEST))).toEqual({ schema_version: 1, allowed: true });
    expect(value(await room.updatePhoto(HOST, turn, upload)).photo?.sha256).toBe(upload.sha256);
    expect(value(await room.photo(GUEST, turn)).jpeg_base64).toBe(upload.jpeg_base64);
    expect(value(await room.photoDelivery(GUEST, turn)).available).toBe(true);
    expect(JSON.stringify(value(await room.photo(GUEST, turn)))).not.toContain("hidden_for");
  });
  it("refuses an upload with photos_off when either player has Photos off, which is the default", async () => {
    const upload = await body();
    for (const consent of [{ on: false, friends: true }, { on: true, friends: false }]) {
      await reset();
      const room = await setup(consent);
      expect(value(await room.photoGate(HOST)).allowed).toBe(false);
      expect(await room.updatePhoto(HOST, turn, { ...upload, idempotency_key: key() })).toMatchObject({ ok: false, status: 403, code: "photos_off" });
    }
    await reset();
    const room = await setup(); // both on, then the guest's switch goes off
    await env.PLAYERS.getByName(GUEST).photosSetting(GUEST, "c".repeat(64), false);
    expect(value(await room.photoGate(HOST)).allowed).toBe(false);
  });
  it("refuses an upload and a read in a public room (the match queue's marker) and a public duel room", async () => {
    const room = await setup(), upload = await body();
    value(await room.updatePhoto(HOST, turn, upload));
    await runInDurableObject(room, async (_, ctx) => {
      ctx.storage.sql.exec("CREATE TABLE public_room (id INTEGER PRIMARY KEY, data TEXT NOT NULL)");
      ctx.storage.sql.exec("INSERT INTO public_room VALUES (1,?)", JSON.stringify(["m".repeat(22), "n".repeat(22)]));
    });
    expect(await room.photo(GUEST, turn)).toMatchObject({ ok: false, status: 403, code: "photos_off" });
    expect(await room.photoDelivery(GUEST, turn)).toMatchObject({ ok: false, code: "photos_off" });
    expect(value(await room.photoGate(HOST)).allowed).toBe(false);
    expect(await room.updatePhoto(HOST, turn, { ...await body(), expected_photo_revision: 1, expected_photo_hash: upload.sha256 })).toMatchObject({ ok: false, code: "photos_off" });
    expect(value(await room.photo(HOST, turn)).photo?.sha256).toBe(upload.sha256); // the owner still reads and deletes their own
  });
  it("lets friends in a duel share photos and refuses a public duel's room", async () => {
    const duel = { schema_version: 1 as const, duel_id: "d".repeat(32), board: "first-steps@1", kind: "friend" as const, side: 0 as const, members: [HOST, GUEST] };
    const room = await setup(); await runInDurableObject(room, async (_, ctx) => recordDuelLink(ctx.storage, duel));
    expect(value(await room.photoGate(HOST)).allowed).toBe(true);
    const open = await setup(); await runInDurableObject(open, async (_, ctx) => recordDuelLink(ctx.storage, { ...duel, public: true }));
    expect(value(await open.photoGate(HOST)).allowed).toBe(false);
  });
  it("hides a photo from the other player once they stop being friends, while its owner keeps it", async () => {
    const room = await setup(), upload = await body();
    value(await room.updatePhoto(HOST, turn, upload));
    expect(value(await room.photo(GUEST, turn)).photo).not.toBeNull();
    await allowPhotos(HOST, GUEST, { on: true, friends: false });
    expect(await room.photo(GUEST, turn)).toMatchObject({ ok: false, status: 403, code: "photos_off" });
    expect(await room.photoDelivery(GUEST, turn)).toMatchObject({ ok: false, code: "photos_off" });
    expect(value(await room.photo(HOST, turn)).photo?.sha256).toBe(upload.sha256);
  });
  it("hides a reported photo from its reporter only, and a new upload shows again", async () => {
    const room = await setup(), upload = await body();
    const photo = value(await room.updatePhoto(HOST, turn, upload)).photo!;
    expect(value(await room.hidePhoto(GUEST, turn, photo.photo_revision, photo.sha256!))).toEqual({ hidden: true });
    expect(await room.photo(GUEST, turn)).toMatchObject({ ok: false, code: "photo_hidden" });
    expect(value(await room.photo(HOST, turn)).photo?.sha256).toBe(upload.sha256);
    expect(value(await room.photoDelivery(GUEST, turn, undefined, true)).photo?.sha256).toBe(upload.sha256); // a report may still look at it
    expect(value(await room.hidePhoto(HOST, turn, photo.photo_revision, photo.sha256!))).toEqual({ hidden: false });
  });
});

describe("the Photos setting and the gate route", () => {
  it("keeps the switch per player, off until set, and answers the gate through the router", async () => {
    const call = (path: string, method: string, account?: { player_id: string; device_token: string }, payload?: unknown) => worker.fetch(new Request("https://after-you.test" + path, { method, headers: { "Content-Type": "application/json", "CF-Connecting-IP": "203.0.113." + (++calls % 250), ...(account ? { "X-Player-Id": account.player_id, Authorization: "Bearer " + account.device_token } : {}) }, body: payload === undefined ? undefined : JSON.stringify(payload) }), withConfig({ ...env, RELAY_PHOTOS_ENABLED: "true" }));
    let calls = 0;
    const make = async () => (await call("/v1/identity", "POST", undefined, {})).json<{ player_id: string; device_token: string }>();
    const a = await make(), b = await make();
    expect(await (await call("/v1/profile/photos", "GET", a)).json()).toEqual({ schema_version: 1, on: false });
    expect(await (await call("/v1/profile/photos", "PUT", a, { schema_version: 1, on: true })).json()).toEqual({ schema_version: 1, on: true });
    expect(await (await call("/v1/profile/photos", "GET", b)).json()).toEqual({ schema_version: 1, on: false });
    expect((await call("/v1/profile/photos", "PUT", a, { schema_version: 1, on: "yes" })).status).toBe(400);
    expect((await call("/v1/profile/photos", "GET")).status).toBe(401);
    expect((await (await call("/v2/capabilities", "GET", a)).json<{ photos_setting_version: number }>()).photos_setting_version).toBe(1);
    const created = await (await call("/v2/rooms", "POST", a, { idempotency_key: key(), ...RELAY_KEY })).json<{ room_id: string; invite_code: string }>();
    await call("/v2/rooms/join", "POST", b, { invite_code: created.invite_code, supported_simulation_versions: JOIN_VERSIONS });
    await call("/v1/profile/photos", "PUT", b, { schema_version: 1, on: true });
    const gate = (flag: string) => worker.fetch(new Request(`https://after-you.test/v2/rooms/${created.room_id}/photo-gate`, { headers: { "CF-Connecting-IP": "203.0.113.250", "X-Player-Id": a.player_id, Authorization: "Bearer " + a.device_token } }), withConfig({ ...env, RELAY_PHOTOS_ENABLED: flag }));
    expect(await (await gate("true")).json()).toEqual({ schema_version: 1, allowed: false }); // not friends
    expect(await (await gate("false")).json()).toEqual({ schema_version: 1, allowed: false });
    await allowPhotos(a.player_id, b.player_id);
    expect(await (await gate("true")).json()).toEqual({ schema_version: 1, allowed: true });
    expect(await (await gate("false")).json()).toEqual({ schema_version: 1, allowed: false }); // switched off by the server
  });
});

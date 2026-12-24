import { env } from "cloudflare:workers";
import { reset, runInDurableObject } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import worker from "../src/index";
import { canonicalJson, digest, type Outcome } from "../src/protocol";
import { validDisplayNameFields } from "../src/display-names";
import { SAFETY_REPORT_REASONS, type ReportBody, type SafetyReport } from "../src/safety";

// Bad name reports: two different reporters hide a name from everyone else until an operator restores or clears it.
const DEVICE = "d".repeat(64);
const OPERATOR = "o".repeat(43);
let serial = 0;
const value = <T>(result: Outcome<T>): T => { if (!result.ok) throw new Error(result.code); return result.value; };
const id = (prefix: string) => (prefix + (++serial).toString(36)).padEnd(22, "x").slice(0, 22);
async function player(): Promise<string> {
  const owner = id("ply"); value(await env.PLAYERS.getByName(owner).create(owner, DEVICE, "e".repeat(64))); return owner;
}
async function named(name: string): Promise<string> {
  const owner = await player(); value(await env.PLAYERS.getByName(owner).setDisplayName(owner, DEVICE, name, 1)); return owner;
}
async function report(reporter: string, target: string, reason: ReportBody["reason"] = "bad_name", room = id("room")): Promise<SafetyReport> {
  const key = crypto.randomUUID();
  const body: ReportBody = { schema_version: 1, idempotency_key: key, room_family: "relay", room_id: room, reason, photo: null };
  return { ...body, reporter_id: reporter, target_id: target, request_hash: await digest(canonicalJson({ operation: "safety_report", reporter_id: reporter, ...body })),
    report_id: await digest(reporter + ":" + key), created_at: Date.now(), resolved_at: null };
}
const inbox = () => env.SAFETY_INBOX.getByName("moderation-v1");
const send = async (reporter: string, target: string, reason: ReportBody["reason"] = "bad_name", room?: string) => value(await inbox().submit(await report(reporter, target, reason, room), DEVICE));
/** Until the clock has moved on, so what comes next is later than everything before it. */
const later = async () => { const from = Date.now(); while (Date.now() <= from) await scheduler.wait(1); };
let revision = 1;
const rename = async (target: string, name: string | null) => { await later(); value(await env.PLAYERS.getByName(target).setDisplayName(target, DEVICE, name, ++revision)); };
const username = async (target: string, name: string) => { await later(); value(await env.PLAYERS.getByName(target).claimUsername(target, DEVICE, name, undefined, false)); };
const hide = async (target: string) => { await send(await player(), target); await send(await player(), target); expect(await shownTo(target)).toBeNull(); };
const shownTo = (target: string) => env.PLAYERS.getByName(target).publicDisplayName(target);
async function operator(path: string) {
  return worker.fetch(new Request("https://reports.test/operator/safety/" + path, { method: "POST", headers: { "Content-Type": "application/json", "CF-Connecting-IP": "198.22.9." + (++serial % 250), Authorization: "Bearer " + OPERATOR }, body: JSON.stringify({ schema_version: 1 }) }), { ...env, SAFETY_OPERATOR_TOKEN: OPERATOR } as Env);
}
const identityOf = (owner: string) => runInDurableObject(env.PLAYERS.getByName(owner), async (_, state) => JSON.parse(state.storage.sql.exec<{ data: string }>("SELECT data FROM identity WHERE id=1").one().data) as Record<string, unknown>);
afterEach(async () => { await reset(); });

describe("bad name reports", () => {
  it("takes the two new reasons", async () => {
    expect(SAFETY_REPORT_REASONS).toContain("bad_name");
    expect(SAFETY_REPORT_REASONS).toContain("spam");
    expect(SAFETY_REPORT_REASONS).toContain("impersonation");
    const target = await named("Maya");
    expect((await send(await player(), target, "spam")).received).toBe(true);
    expect((await send(await player(), target, "impersonation")).received).toBe(true);
    expect((await send(await player(), target, "bad_name")).received).toBe(true);
  });

  it("hides the name from everyone else after two different reporters, not before", async () => {
    const target = await named("Maya");
    expect(await shownTo(target)).toBe("Maya");
    const first = await player();
    await send(first, target);
    expect(await shownTo(target)).toBe("Maya");
    // The same reporter again, from another room, is still one reporter.
    await send(first, target);
    expect(await shownTo(target)).toBe("Maya");
    await send(await player(), target);
    expect(await shownTo(target)).toBeNull();
    // The player's own view keeps the name.
    expect((await env.PLAYERS.getByName(target).authorizeNamed(DEVICE)).display_name).toBeNull();
    expect((await env.PLAYERS.getByName(target).profileSource(target, true))?.display_name).toBe("Maya");
    expect((await env.PLAYERS.getByName(target).profileSource(target, false))?.display_name).toBeNull();
    expect((await env.PLAYERS.getByName(target).matchFacts(target, []))?.display_name).toBeNull();
    expect((await env.PLAYERS.getByName(target).leaderboardStanding())?.display_name).toBeNull();
  });

  it("counts only bad_name reports, and never the erased reporter", async () => {
    const target = await named("Maya");
    await send(await player(), target, "spam");
    await send(await player(), target, "harassment");
    await send(await player(), target, "bad_name");
    expect(await shownTo(target)).toBe("Maya");
    await runInDurableObject(inbox(), async (_, ctx) => {
      const row = await report("erased_reporter".padEnd(22, "_"), target);
      ctx.storage.sql.exec("INSERT INTO safety_reports VALUES (?,?,?,?)", row.report_id, row.reporter_id, row.created_at, JSON.stringify(row));
    });
    await send(await player(), target, "bad_name");
    expect(await shownTo(target)).toBeNull();
  });

  it("is shown again by the operator's restore, and a different name starts clean", async () => {
    const target = await named("Maya");
    await send(await player(), target); await send(await player(), target);
    expect(await shownTo(target)).toBeNull();
    expect((await operator(`players/${"z".repeat(22)}/restore-name`)).status).toBe(404);
    const restored = await operator(`players/${target}/restore-name`);
    expect(restored.status).toBe(200);
    expect(await restored.json()).toEqual({ schema_version: 1, restored: true });
    expect(await shownTo(target)).toBe("Maya");
    expect(await (await operator(`players/${target}/restore-name`)).json()).toEqual({ schema_version: 1, restored: false });
    // A hide, then a new name: the new name is its own.
    await send(await player(), target); await send(await player(), target);
    expect(await shownTo(target)).toBeNull();
    value(await env.PLAYERS.getByName(target).setDisplayName(target, DEVICE, "Maya Rose", 2));
    expect(await shownTo(target)).toBe("Maya Rose");
    expect(await identityOf(target)).not.toHaveProperty("name_hidden");
  });

  it("judge one name: reports on an old name never count toward the next, which needs two of its own", async () => {
    const target = await named("Maya"), first = await player(), room = id("room");
    await send(first, target, "bad_name", room); await send(await player(), target);
    expect(await shownTo(target)).toBeNull();
    await rename(target, "Maya Rose");
    await send(await player(), target);
    expect(await shownTo(target)).toBe("Maya Rose");
    // An earlier reporter in the same room judges the new name too, though their first report is still open: no second row.
    await send(first, target, "bad_name", room);
    expect(await shownTo(target)).toBeNull();
    expect((await inbox().listReports()).filter(row => row.reporter_id === first)).toHaveLength(1);
  });

  it("start again after the operator's restore, on the same name", async () => {
    const target = await named("Maya");
    await hide(target);
    await later();
    expect(await (await operator(`players/${target}/restore-name`)).json()).toEqual({ schema_version: 1, restored: true });
    await send(await player(), target);
    expect(await shownTo(target)).toBe("Maya");
    await send(await player(), target);
    expect(await shownTo(target)).toBeNull();
  });

  it("keep a hidden name hidden when the player takes it back, in other capitals too, and refuse it as a username", async () => {
    const target = await named("Maya");
    await hide(target);
    await rename(target, "maya");
    expect(await shownTo(target)).toBeNull();
    await rename(target, null); await rename(target, "Maya");
    expect(await shownTo(target)).toBeNull();
    await rename(target, "Robin");
    expect(await shownTo(target)).toBe("Robin");
    // As a username it is refused, so nobody pays for a name that would hide them.
    await expect(username(target, "MAYA")).rejects.toThrow("username_refused");
    expect(await shownTo(target)).toBe("Robin");
    await rename(target, "Maya");
    expect(await shownTo(target)).toBeNull();
    // Restored, it is a good name from then on.
    expect((await operator(`players/${target}/restore-name`)).status).toBe(200);
    await username(target, "Robin"); await username(target, "Maya");
    expect(await shownTo(target)).toBe("Maya");
    expect(validDisplayNameFields(await identityOf(target))).toBe(true);
  });

  it("one report still counts after the player went anonymous and came back with the same name", async () => {
    const target = await named("Maya");
    await send(await player(), target);
    await rename(target, null); await rename(target, "Maya");
    await send(await player(), target);
    expect(await shownTo(target)).toBeNull();
  });

  it("is dropped by the operator's clear, and a player with no name has nothing to hide", async () => {
    const target = await named("Maya");
    await send(await player(), target); await send(await player(), target);
    expect((await operator(`players/${target}/clear-name`)).status).toBe(200);
    expect(await identityOf(target)).not.toHaveProperty("name_hidden");
    const anonymous = await player();
    await send(await player(), anonymous); await send(await player(), anonymous);
    expect(await identityOf(anonymous)).not.toHaveProperty("name_hidden");
  });
});

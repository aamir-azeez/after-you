import { env } from "cloudflare:workers";
import { reset } from "cloudflare:test";
import { afterEach, expect, it } from "vitest";
import worker from "../src/index";
import { canonicalJson, digest, randomToken } from "../src/protocol";
import { chapter } from "../src/v2/chapters";
import { advertisedCampaigns, campaignCreatable, exactCampaignDefinition, retainedCampaign } from "../src/v2/campaign-registry";
import bundle from "../../game/content/campaigns/a-place-for-two-v1.json";
import fixture from "./fixtures/campaign-control-v2.json";
import { withConfig } from "./config";

afterEach(async () => { await reset(); });
const wanted = { campaign_id: bundle.definition.campaign_id, campaign_version: bundle.definition.campaign_version,
  definition_hash: bundle.definition.definition_hash };
function enabled(overrides: Record<string, string> = {}): Env {
  return withConfig({ ...env, CAMPAIGN_CREATION_ENABLED: "true", CAMPAIGN_MUTATIONS_ENABLED: "true", ...overrides });
}

it("validates the shared story hash and the chapter pins against the kept chapter adapters", async () => {
  const { content_hash, ...body } = bundle.story;
  expect(await digest(canonicalJson(body))).toBe(content_hash);
  expect(content_hash).toBe("015ace9140afb2d67c9acd47506a8108dd838e98278a9ac479166290e45fef16");
  const pinned = fixture.definition, kept = await exactCampaignDefinition(pinned, fixture.active_view.campaign_key);
  expect(kept.chapters.map(pin => pin.level_id)).toEqual(["high-and-low", "rolling-home"]);
  for (const pin of kept.chapters) {
    const adapter = chapter(pin);
    expect(adapter.supported_simulation_versions).toContain(pin.simulation_version);
    expect(pin.premium).toBe(adapter.premium);
  }
  // The shipped Story definition pins chapter versions that no longer exist on the server.
  await expect(exactCampaignDefinition(bundle.definition, wanted)).rejects.toMatchObject({ code: "unsupported_campaign_chapter" });
  expect(retainedCampaign(wanted)).toEqual(bundle.definition);
  expect(advertisedCampaigns(enabled())).toEqual([]);
  const changed = retainedCampaign(wanted)!;
  changed.chapters[0].simulation_version = 99;
  expect(retainedCampaign(wanted)).toEqual(bundle.definition);
});

it("keeps retention available while production cannot advertise or admit Story", () => {
  expect(campaignCreatable(wanted,enabled())).toBe(false);
  expect(campaignCreatable(wanted,enabled({ CAMPAIGN_CREATION_ENABLED:"false", CAMPAIGN_MUTATIONS_ENABLED:"false" }))).toBe(false);
  expect(retainedCampaign(wanted)).toEqual(bundle.definition);
});

it("hides Story capabilities and refuses creation despite enabled environment flags", async () => {
  const owner = randomToken(16), token = randomToken(), configured = enabled();
  expect((await env.PLAYERS.getByName(owner).create(owner,await digest(token),"b".repeat(64))).ok).toBe(true);
  const headers = { "X-Player-Id":owner, Authorization:"Bearer "+token, "X-AfterYou-Campaign-Schema":"2", "Content-Type":"application/json" };
  expect(retainedCampaign(fixture.active_view.campaign_key)).toBeUndefined();
  const cap = await worker.fetch(new Request("https://campaign.test/v2/capabilities",{ headers }),configured);
  expect(cap.status).toBe(200);
  const capabilities = await cap.json<Record<string, unknown>>();
  expect(capabilities).toMatchObject({ mutations_enabled:true, campaign_creation_enabled:false, campaign_mutations_enabled:false, campaign_definitions:[] });
  expect(capabilities).not.toHaveProperty("campaign_control_version");
  expect(capabilities).not.toHaveProperty("campaign_redo_version");
  const attempt = await worker.fetch(new Request("https://campaign.test/v2/campaigns",{ method:"POST", headers,
    body:JSON.stringify({ schema_version:1, idempotency_key:"unregistered-campaign-create", campaign_key:fixture.active_view.campaign_key }) }),configured);
  expect(attempt.status).toBe(503);
  expect(await attempt.json()).toMatchObject({ error:{ code:"campaign_unavailable" } });
  expect(await env.PLAYERS.getByName(owner).listRooms()).toEqual([]);
  const paused = await worker.fetch(new Request("https://campaign.test/v2/capabilities",{ headers }),enabled({ CAMPAIGN_CREATION_ENABLED:"false" }));
  expect(await paused.json()).toMatchObject({ campaign_creation_enabled:false, campaign_definitions:[] });
});

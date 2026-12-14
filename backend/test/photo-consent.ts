import { env } from "cloudflare:workers";
import { runInDurableObject } from "cloudflare:test";

/** Rooms take photos only between friends who both switched Photos on (src/v2/photo-gate.ts): this makes two existing identities so, in their own Player storage. */
export async function allowPhotos(a: string, b: string, options: { on?: boolean; friends?: boolean } = {}): Promise<void> {
  for (const [owner, peer] of [[a, b], [b, a]]) {
    // An identity made by hand (a room test with no account) gets a synthetic one first.
    if (!await env.PLAYERS.getByName(owner).authorize("c".repeat(64))) {
      const made = await env.PLAYERS.getByName(owner).create(owner, "c".repeat(64), "d".repeat(64));
      if (!made.ok && made.code !== "identity_exists") throw new Error(made.code);
    }
    await runInDurableObject(env.PLAYERS.getByName(owner), async (_, ctx) => {
      const identity = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM identity WHERE id=1").one().data);
      if (options.on !== false) identity.photos = true; else delete identity.photos;
      const social = identity.social ?? { schema_version: 1, links: [], shared_room: null, next_refresh_at: 0 };
      social.links = social.links.filter((link: { player_id: string }) => link.player_id !== peer);
      if (options.friends !== false) social.links.push({ player_id: peer, request_id: "q".repeat(22), requested_by: owner, accepted: true, created_at: Date.now() });
      identity.social = social;
      ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
    });
  }
}

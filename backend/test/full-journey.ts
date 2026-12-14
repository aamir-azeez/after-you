import { env } from "cloudflare:workers";
import { runInDurableObject } from "cloudflare:test";

/** Gives a synthetic account Full Journey through a stored tester grant (src/tester-grant.ts), for a test that hosts a paid chapter (v2/chapters.ts paid()). */
export async function grantFullJourney(account: { player_id: string }): Promise<void> {
  await runInDurableObject(env.PLAYERS.getByName(account.player_id), async (_instance, ctx) => {
    const identity = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM identity WHERE id=1").one().data) as Record<string, unknown>;
    identity.tester_grant = { schema_version: 1, granted_at: new Date().toISOString() };
    ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity));
  });
}

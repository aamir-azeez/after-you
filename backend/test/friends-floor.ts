import { env } from "cloudflare:workers";
import { runInDurableObject } from "cloudflare:test";

/**
 * Opens a player's 30 s friends list floor, as the next poll would find it: the floor the Player keeps in memory and
 * the one an older server stored on the identity row.
 */
export async function openFriendsFloor(playerId: string): Promise<void> {
  await runInDurableObject(env.PLAYERS.getByName(playerId), (instance, ctx) => {
    (instance as unknown as { friendsRefreshAt: number }).friendsRefreshAt = 0;
    const identity = JSON.parse(ctx.storage.sql.exec<{ data: string }>("SELECT data FROM identity WHERE id=1").one().data);
    if (identity.social?.next_refresh_at) { identity.social.next_refresh_at = 0; ctx.storage.sql.exec("UPDATE identity SET data=? WHERE id=1", JSON.stringify(identity)); }
  });
}

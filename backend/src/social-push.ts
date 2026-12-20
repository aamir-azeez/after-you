import { makeSocialHint, notificationsConfigured, type SocialKind } from "./notifications";

/**
 * One push to `player` for a social event (notifications.ts SocialHint). The callers have already checked blocks in both
 * directions (`allowed`, `friends`), so nobody who blocked the sender is told. One Player request, only with notifications
 * configured; best effort, never fails the request that caused it.
 */
export async function tellSocial(env: Env, player: string, kind: SocialKind, key: string): Promise<void> {
  if (!notificationsConfigured(env)) return;
  try { await env.PLAYERS.getByName(player).deliverSocialNotification(player, await makeSocialHint(kind, key)); } catch { /* the lists are the authority */ }
}

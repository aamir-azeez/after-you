/**
 * Notes who played a match together, for the profile Report (friend-former.ts recent_partners): one request per player to
 * their own FriendRoomEvents object, carrying all their new partners at once. A failed write never fails the match.
 * `newcomers` are partners of everyone in `others` (default: of each other), so a join into a held duel names each side to the other.
 */
export async function noteMatch(env: Env, newcomers: readonly string[], others: readonly string[] = newcomers): Promise<void> {
  const fresh = new Set(newcomers), old = new Set(others);
  await Promise.all([...new Set([...fresh, ...old])].map(id => {
    const peers = new Set<string>();
    if (fresh.has(id)) for (const other of old) peers.add(other);
    if (old.has(id)) for (const other of fresh) peers.add(other);
    peers.delete(id);
    return peers.size ? Promise.resolve(env.FRIEND_ROOM_EVENTS.getByName(id).notePartners([...peers])).catch(() => undefined) : undefined;
  }));
}

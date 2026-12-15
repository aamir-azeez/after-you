/**
 * Who meets whom (queue/match-queue.ts claim), pure: no storage, no clock beyond the scores handed in. An anchor (a fresh
 * entry) takes the best group that fills the mode's seats: every entry in it shares at least one level with all the
 * others, no player is in two entries, and no pair in it is avoided (a block). An entry's score is its time waited plus
 * the Full Journey bonus and the small online bonus; a pair met in the last week costs the group a day. The best group is the one with the highest
 * total, ties going to the older entry ids, so the longest waiters meet first.
 */
export type Candidate = { entry_id: string; players: readonly string[]; boards: readonly string[]; score: number };
export type PairCost = (a: readonly string[], b: readonly string[]) => number;
export type PairBlocked = (a: readonly string[], b: readonly string[]) => boolean;

const overlaps = (a: readonly string[], b: readonly string[]) => a.some(value => b.includes(value));
const disjoint = (a: readonly string[], b: readonly string[]) => !overlaps(a, b);
const order = (a: { entry_id: string; total: number }, b: { entry_id: string; total: number }) => b.total - a.total || (a.entry_id < b.entry_id ? -1 : a.entry_id > b.entry_id ? 1 : 0);

/** The levels every entry of `group` shares, sorted. */
export function sharedBoards(group: readonly Pick<Candidate, "boards">[]): string[] {
  const [first, ...rest] = group;
  return first ? [...first.boards].filter(board => rest.every(entry => entry.boards.includes(board))).sort() : [];
}

/** The level a match plays: a pick from the shared levels seeded by its id, so a retry picks the same. */
export function pickBoard(shared: readonly string[], matchId: string): string | null {
  if (!shared.length) return null;
  return shared[Number.parseInt(matchId.slice(0, 8), 16) % shared.length] ?? shared[0];
}

/**
 * The best group for `anchor` out of `pool` filling `seats`, the anchor first, or null when none fits. At most `keep`
 * candidates (the best after the anchor's own pair costs) are combined, so a group of four looks at a few hundred sets.
 */
export function bestGroup(anchor: Candidate, pool: readonly Candidate[], seats: number, cost: PairCost, blocked: PairBlocked, keep: number): Candidate[] | null {
  const need = seats - anchor.players.length;
  if (need <= 0) return null;
  const options = pool
    .filter(other => other.entry_id !== anchor.entry_id && other.players.length <= need && overlaps(anchor.boards, other.boards)
      && disjoint(anchor.players, other.players) && !blocked(anchor.players, other.players))
    .map(other => ({ other, entry_id: other.entry_id, total: other.score - cost(anchor.players, other.players) }))
    .sort(order).slice(0, keep);
  let best: { picked: Candidate[]; total: number; ids: string } | null = null;
  const walk = (from: number, picked: Candidate[], players: number, total: number, shared: readonly string[]) => {
    if (players === need) {
      const ids = picked.map(each => each.entry_id).join(",");
      if (!best || total > best.total || (total === best.total && ids < best.ids)) best = { picked: [...picked], total, ids };
      return;
    }
    for (let index = from; index < options.length; index++) {
      const { other, total: own } = options[index];
      if (players + other.players.length > need) continue;
      const narrowed = shared.filter(board => other.boards.includes(board));
      if (!narrowed.length || picked.some(each => !disjoint(each.players, other.players) || blocked(each.players, other.players))) continue;
      const among = picked.reduce((sum, each) => sum + cost(each.players, other.players), 0);
      picked.push(other);
      walk(index + 1, picked, players + other.players.length, total + own - among, narrowed);
      picked.pop();
    }
  };
  walk(0, [], 0, anchor.score, anchor.boards);
  const found = best as { picked: Candidate[] } | null;
  return found ? [anchor, ...found.picked] : null;
}

/**
 * Four seats as two sides of two. An entry of two is a side, kept in the order it queued. Solos fill the rest in join order
 * 1, 2, 3, 4 as {1, 3} and {2, 4}, each side seated with its later joiner first (3 and 4: the ones most likely online as the
 * match is made, so the first pip of their pair's room). The side holding the newest join is seated first, so the player whose
 * join completed the match is seat 0 and the duel's `starter`.
 */
export function duelSeats(group: readonly { players: readonly string[]; joined_at: number; entry_id: string }[]): string[] | null {
  const byJoin = (a: { joined_at: number; entry_id: string }, b: { joined_at: number; entry_id: string }) => a.joined_at - b.joined_at || (a.entry_id < b.entry_id ? -1 : 1);
  const sides: { players: string[]; at: number; id: string }[] = group.filter(entry => entry.players.length === 2).map(entry => ({ players: [...entry.players], at: entry.joined_at, id: entry.entry_id }));
  const solos = group.filter(entry => entry.players.length === 1).sort(byJoin);
  // The open spots take solos by join order: the first and third are one team, the second and fourth the other.
  const open = 2 - sides.length;
  for (let team = 0; team < open; team++) {
    const picked = solos.filter((_, index) => index % open === team);
    if (picked.length !== 2) return null;
    sides.push({ players: [picked[1].players[0], picked[0].players[0]], at: picked[1].joined_at, id: picked[1].entry_id });
  }
  if (sides.length !== 2 || !sides.every(side => side.players.length === 2)) return null;
  sides.sort((a, b) => b.at - a.at || (a.id < b.id ? -1 : 1));
  return sides.flatMap(side => side.players);
}

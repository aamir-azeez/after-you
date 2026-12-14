import { env } from "cloudflare:workers";
import { expect } from "vitest";
import { CHAPTERS } from "../src/v2/chapters";
import { knownKey, type Duel } from "../src/duels/model";
import { newPublicDuel } from "../src/duels/public";

/**
 * A public duel the way the match queue makes one (queue/routes.ts): `players` seated in order, two to a side, on `board`
 * with a pointer on each player's Member row. `acquainted`: the first two are a party, so they know each other's ids.
 */
export async function madePublicDuel(players: string[], board: string, acquainted = players.length >= 2): Promise<Duel> {
  const chapter = CHAPTERS.find(row => `${row.adapter.key.level_id}@${row.adapter.key.level_version}` === board)!.adapter;
  const now = Date.now();
  const duelId = [...crypto.getRandomValues(new Uint8Array(16))].map(byte => byte.toString(16).padStart(2, "0")).join("");
  const duel = newPublicDuel({ duel_id: duelId, board, chapter: { ...chapter.key }, steps: chapter.stages.length, players, labels: players.map(() => null),
    known: acquainted ? [knownKey(players[0], players[1])] : [] }, now);
  expect(await env.LEADERBOARD_BOARDS.getByName(board).duelCreate(duel)).not.toBeNull();
  for (const id of players) await env.LEADERBOARD_MEMBERS.getByName(id).addPublicRef(id, { duel_id: duelId, board, at: now, public: true }, now);
  return duel;
}

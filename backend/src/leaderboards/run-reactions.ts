import { HASH_PATTERN, isObject } from "../protocol";
import { nestedProof } from "../v2/checkpoint-chain";
import { endReactionsList, parseEndReaction, type Face } from "../v2/end-reactions";
import { parseRunReactions, runReactionsView, type RunReaction } from "../v2/run-reactions";
import type { CheckpointV2 } from "../v2/protocol";

/**
 * Both players' reactions on a leaderboard replay: the faces tapped during each turn and the one picked at its end,
 * by recording hash (the replay body already names those), holding only preset ids and ticks.
 *
 * - Taking: the room copies them from its own run_reactions and end_reactions rows when it hands over a finished
 *   run, so a phone sends nothing for this and no request is added.
 * - Keeping: the board holds them in the run's entry row (board.ts), and in one more row for Our run.
 * - Serving: the replay answer carries `reactions` when the run has any.
 */
export type BoardReactions = { schema_version: 1; tracks: Record<string, RunReaction[]>; faces: Record<string, Face> };
/** The most reactions one run keeps, and the most characters they take as JSON; later turns' are left out. */
export const MAX_BOARD_REACTIONS = 200;
export const MAX_BOARD_REACTION_CHARS = 8 * 1024;

/** The room's reactions for the turns `checkpoint` nests (a finished run's final one), or undefined when there are none. */
export function roomReactions(storage: DurableObjectStorage, checkpoint: CheckpointV2): BoardReactions | undefined {
  const tracks = runReactionsView(storage).tracks, faces = endReactionsList(storage).faces;
  const hashes: string[] = [];
  for (let current = checkpoint, proof = nestedProof(current); proof; current = proof.previous, proof = nestedProof(current)) hashes.unshift(...proof.turns.map(turn => turn.recording_hash));
  return withinBounds(hashes.map(hash => [hash, tracks[hash], faces[hash]]));
}

/** `value` as a board may keep and serve it: checked again and held to the bounds, or undefined. */
export function keptReactions(value: unknown): BoardReactions | undefined {
  if (!isObject(value) || value.schema_version !== 1 || !isObject(value.tracks) || !isObject(value.faces)) return undefined;
  const { tracks, faces } = value;
  try {
    return withinBounds([...new Set([...Object.keys(tracks), ...Object.keys(faces)])].filter(hash => HASH_PATTERN.test(hash))
      .map(hash => [hash, parseRunReactions({ run_reactions: tracks[hash] }), parseEndReaction({ end_reaction: faces[hash] })]));
  } catch { return undefined; }
}

function withinBounds(turns: [string, RunReaction[] | undefined, Face | undefined][]): BoardReactions | undefined {
  const kept: BoardReactions = { schema_version: 1, tracks: {}, faces: {} };
  let count = 0, chars = JSON.stringify(kept).length;
  for (const [hash, track, face] of turns) {
    const added = (track?.length ?? 0) + (face ? 1 : 0);
    // A little over what the two keys take, so the whole never passes the bound.
    const size = (track ? JSON.stringify(track).length + 70 : 0) + (face ? face.length + 72 : 0);
    if (!added || count + added > MAX_BOARD_REACTIONS || chars + size > MAX_BOARD_REACTION_CHARS) continue;
    count += added;
    chars += size;
    if (track) kept.tracks[hash] = track;
    if (face) kept.faces[hash] = face;
  }
  return count ? kept : undefined;
}

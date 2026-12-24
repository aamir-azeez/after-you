import { shownName } from "../display-names";
import { pooled } from "../room-inbox";
import { boardKeys } from "./boards";
import type { MemberState } from "./member";
import { storeView } from "./view-cache";
import { forgetDuelParty } from "../duels/erase";
import { publicDuelsOn, relabelPlayer } from "../duels/public-routes";
import { dropRunCopies } from "../duels/their-run-sweep";
import { errorCode, logWarning } from "../log";

/**
 * A player's name on the boards that hold a run of theirs. A pair's names show
 * when both players have one (board.ts shownNames).
 */
const BOARD_CONCURRENCY = 4;

/**
 * Applies the player's current shown name to the boards their LeaderboardMember lists,
 * under a new revision. Returns their settings.
 * Requests: 1 (Member) + 1 (Player, on a board or in public duels) + 1 per board listed.
 */
export async function syncMemberName(env: Env, playerId: string): Promise<MemberState> {
  const state = await env.LEADERBOARD_MEMBERS.getByName(playerId).touch();
  if (state.erased) return state;
  // The same name labels the player to strangers in public duels (duels/public-routes.ts): their seats take the new label.
  const publicDuels = publicDuelsOn(env);
  if (!state.boards.length && !publicDuels) return state;
  const name = shownName(await env.PLAYERS.getByName(playerId).publicDisplayName(playerId));
  if (publicDuels) await relabelPlayer(env, playerId, name, Date.now()).catch(error => logWarning("public_label_sync_failed", { code: errorCode(error) }));
  await pooled(state.boards, BOARD_CONCURRENCY, async board => {
    const answer = await env.LEADERBOARD_BOARDS.getByName(board).setMember(board, playerId, name, state.revision);
    if (answer.changed) await storeView(answer.view);
  });
  return state;
}

/** Whether a member record ever changed: a blank one is on no board. */
function known(state: MemberState): boolean { return !state.erased && (state.revision > 0 || state.boards.length > 0); }

/**
 * syncMemberName only for a player whose member record ever changed. A blank
 * member is on no board and in no duel, so there is nothing to tell; it costs one
 * read and stores nothing, so a later deletion while leaderboards are off
 * still leaves no erased mark.
 */
export async function syncMemberNameIfKnown(env: Env, playerId: string): Promise<void> {
  if (known(await env.LEADERBOARD_MEMBERS.getByName(playerId).read())) await syncMemberName(env, playerId);
}

/** forgetLeaderboardPlayer only for a player whose member record ever changed; anyone else costs one read and stores nothing. */
export async function forgetLeaderboardPlayerIfKnown(env: Env, playerId: string, deviceHash: string): Promise<void> {
  if (known(await env.LEADERBOARD_MEMBERS.getByName(playerId).read())) await forgetLeaderboardPlayer(env, playerId, deviceHash);
}

/**
 * Account erasure: the player's settings keep only an erased mark with the asking credential's hash (so an
 * account check already under way cannot add them back), then every board
 * forgets them: their waiting runs go, their ranked runs keep only the pair's
 * time, with no replay, their rewards there go. Every board, not only the listed ones, since
 * a run still waiting for its account check is on no list yet. Duels go the same way: their
 * party first (duels/erase.ts), then each board ends their open duels and drops their ids.
 * Requests: 1 (Member) + 1 per board (12 today), plus the party's (at most 11), plus one per room
 * holding a friend duel run copy of theirs and one per board with any (duels/their-run-sweep.ts).
 */
export async function forgetLeaderboardPlayer(env: Env, playerId: string, deviceHash: string): Promise<void> {
  await forgetDuelParty(env, playerId);
  await env.LEADERBOARD_MEMBERS.getByName(playerId).forget(deviceHash);
  await pooled([...boardKeys()], BOARD_CONCURRENCY, async board => {
    const answer = await env.LEADERBOARD_BOARDS.getByName(board).forget(board, playerId);
    if (answer.changed) await storeView(answer.view);
    // A room or board that does not answer now keeps its row for the hourly sweep; the erasure goes on.
    try { await dropRunCopies(env, board, answer.copies); } catch (error) { logWarning("duel_run_copy_erase_deferred", { code: errorCode(error) }); }
  });
}

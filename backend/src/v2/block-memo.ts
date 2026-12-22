/** A backstop only: a block ends every memo of its pair by itself (safety-pause.ts). */
export const UNBLOCKED_MEMO_MS = 10 * 60_000;
/**
 * How long after the Player handed it out a safety token still counts. A request reads it when its device is checked and
 * may reach the room much later (a slow body, a chat message being moderated), after a block; past this the room checks.
 */
export const SAFETY_TOKEN_MS = 5_000;
/** A token as a request carries it: the player's value and when it was handed out. */
export const carriedToken = (value: string): string => `${value}.${Date.now()}`;
const valueOf = (carried: string): string => carried.slice(0, carried.lastIndexOf("."));
/** The value of a carried token fresh enough to skip a check for, or undefined. */
export function freshToken(carried: string | undefined): string | undefined {
  if (!carried?.includes(".")) return undefined;
  return Math.abs(Date.now() - Number(carried.slice(carried.lastIndexOf(".") + 1))) <= SAFETY_TOKEN_MS ? valueOf(carried) : undefined;
}
/** Whether two tokens the same player's requests carried hold one value: no block involved them in between. */
export const sameToken = (a: string | undefined, b: string | undefined): boolean => a !== undefined && b !== undefined && a.includes(".") && valueOf(a) === valueOf(b);

/**
 * One room's memory that its two players are not blocking each other, so the check before a room
 * request does not ask both SafetyProfiles each time.
 *
 * It keeps, per player, the safety token that player's request carried when the check last passed
 * (Player.safetyToken, read by auth() in the same call that checks the device). Before a block is
 * stored both players stop handing out tokens, and after it they start with a new random one (safety-pause.ts),
 * so every later request by either player is checked afresh. A blocked result forgets
 * everything, so a blocked pair is never remembered.
 */
export class UnblockedPairMemo {
  private pair: string | null = null;
  private until = 0;
  private readonly tokens = new Map<string, string>();
  async blocked(requester: string, token: string, a: string, b: string | null, check: () => Promise<boolean>): Promise<boolean> {
    if (!b) return check();
    const pair = a < b ? `${a}:${b}` : `${b}:${a}`;
    if (this.pair === pair && this.tokens.get(requester) === token && Date.now() < this.until) return false;
    const blocked = await check();
    if (blocked) { this.pair = null; this.tokens.clear(); return true; }
    if (this.pair !== pair || Date.now() >= this.until) { this.pair = pair; this.tokens.clear(); this.until = Date.now() + UNBLOCKED_MEMO_MS; }
    this.tokens.set(requester, token);
    return false;
  }
}

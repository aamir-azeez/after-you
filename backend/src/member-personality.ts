import { eraseMemberWord, memberWord, recordMemberWord } from "./display-names";

/**
 * How a member's pip talks in their room (game services/personality.gd). The phone says its player's own in this header on
 * the room requests it already makes; create, join and a turn keep it, and a phone that sends it gets `partner_personality`
 * beside its room reads and turn replies. An older app sends nothing, so it stores nothing and its replies are unchanged.
 * The player's profile shows it too: the room reads, turns and wallet reads that carry it keep it beside the player's look
 * (pollen/wardrobe.ts keepTalk) while PROFILES is on.
 */
export const PERSONALITY_HEADER = "X-AfterYou-Personality";
const PERSONALITIES: readonly string[] = ["cheery", "curious", "calm", "grumbly"];
export type Seat = "host" | "guest";
export const listedPersonality = (value: unknown): value is string => typeof value === "string" && PERSONALITIES.includes(value);

/** The header as sent, or undefined from a phone that sends none. */
export function personalityOf(request: Request): string | undefined { return request.headers.get(PERSONALITY_HEADER) ?? undefined; }
/** Keeps a listed value, inside a write the room already makes; anything else, or nothing, leaves what was there. */
export function recordPersonality(storage: DurableObjectStorage, seat: Seat, value: string | undefined): void {
  if (listedPersonality(value)) recordMemberWord(storage, `~${seat}`, value);
}
/** What a reply carries about the other seat; nothing while they have never said. */
export function partnerPersonalityField(storage: DurableObjectStorage, seat: Seat): { partner_personality?: string } {
  const value = memberWord(storage, `~${seat}`);
  return listedPersonality(value) ? { partner_personality: value } : {};
}
/** A member leaving a finished room takes theirs, as their name and look go. */
export function erasePersonality(storage: DurableObjectStorage, seat: Seat): void { eraseMemberWord(storage, `~${seat}`); }

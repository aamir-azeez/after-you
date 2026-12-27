import type { ServerVars } from "../flags";
import { backItemsOn } from "../pollen/features";
import { isObject } from "../protocol";
import { ABILITY_KEY } from "./protocol-physical-recording";
import { seatReaders } from "./seat-readers";

/**
 * Which rooms take the second set of abilities (Squirter, Fishing rod, Yo-yo; game/services/ability_catalog.gd BACK_ITEMS).
 * An app that cannot read an ability's code refuses its partner's whole turn, so its room would be stuck. A phone that reads
 * them always sends ABILITY_SET_HEADER "2" to rooms; while BACK_ITEMS is on its create or join notes its seat. A room whose host and guest both did takes them for good: a read or turn reply that asked says `ability_set: 2`
 * beside the room, which is when a phone wears one there. Every other room refuses such a turn (422 ability_not_allowed), and
 * the phone plays its turns without the item. Turning the flag off only stops new rooms. The next set takes the next number.
 */
export const ABILITY_SET_HEADER = "X-AfterYou-Ability-Set";
export const BACK_ITEMS_SET = 2;
/** The codes the second set added; every lower one is 0.9.0's or a build of Throw. */
export const FIRST_BACK_ITEM_CODE = 6;

const SEATS = seatReaders("ability_readers");
export const noteAbilityReader = SEATS.note;
export const noteAbilitySeat = SEATS.noteOnce;
export const abilityRoom = SEATS.both;

export function abilitySetAsked(request: Request): boolean { return request.headers.get(ABILITY_SET_HEADER) === String(BACK_ITEMS_SET); }
/** Whether this create or join notes its seat as a reader. */
export function abilityReader(request: Request, env: ServerVars): boolean { return abilitySetAsked(request) && backItemsOn(env); }
/** Whether a recording names an ability an older app cannot read. */
export function wearsBackItem(recording: object): boolean {
  const worn = (recording as Record<string, unknown>)[ABILITY_KEY];
  return isObject(worn) && Number(worn.code) >= FIRST_BACK_ITEM_CODE;
}

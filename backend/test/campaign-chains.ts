import { houseForTwoV2, rollingHomeV2 } from "../src/v2/protocol-cooperative";
import { conservatoryV2, firstStepsV2, longWayHomeV3 } from "../src/v2/protocol-journey";
import { RELAY_STAGES } from "./relay-chain";
import { openStages } from "./open-chain";
import { CHAINS } from "./history-chains";
import { JOIN_VERSIONS } from "./relay-chain-key";

import weight_of_a_friend_a from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-a.json";
import weight_of_a_friend_c from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-c.json";
import weight_of_a_friend_checkpoint from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-checkpoint.json";
import bring_it_home_a from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-a.json";
import bring_it_home_c from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-c.json";
import bring_it_home_checkpoint from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-checkpoint.json";

import steps_a_little_lift_a from "../../game/tests/fixtures/journey/first-steps-v2-a-little-lift-a.json";
import steps_a_little_lift_c from "../../game/tests/fixtures/journey/first-steps-v2-a-little-lift-c.json";
import steps_a_little_lift_checkpoint from "../../game/tests/fixtures/journey/first-steps-v2-a-little-lift-checkpoint.json";
import steps_a_place_to_grow_a from "../../game/tests/fixtures/journey/first-steps-v2-a-place-to-grow-a.json";
import steps_a_place_to_grow_c from "../../game/tests/fixtures/journey/first-steps-v2-a-place-to-grow-c.json";
import steps_a_place_to_grow_checkpoint from "../../game/tests/fixtures/journey/first-steps-v2-a-place-to-grow-checkpoint.json";
import house_open_the_house_a from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-a.json";
import house_open_the_house_c from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-c.json";
import house_open_the_house_checkpoint from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-checkpoint.json";
import house_the_room_below_a from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-a.json";
import house_the_room_below_c from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-c.json";
import house_the_room_below_checkpoint from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-checkpoint.json";
import cons_a_light_above_a from "../../game/tests/fixtures/journey/conservatory-v2-a-light-above-a.json";
import cons_a_light_above_c from "../../game/tests/fixtures/journey/conservatory-v2-a-light-above-c.json";
import cons_a_light_above_checkpoint from "../../game/tests/fixtures/journey/conservatory-v2-a-light-above-checkpoint.json";
import cons_the_way_light_returns_a from "../../game/tests/fixtures/journey/conservatory-v2-the-way-light-returns-a.json";
import cons_the_way_light_returns_c from "../../game/tests/fixtures/journey/conservatory-v2-the-way-light-returns-c.json";
import cons_the_way_light_returns_checkpoint from "../../game/tests/fixtures/journey/conservatory-v2-the-way-light-returns-checkpoint.json";
import home_the_path_you_leave_a from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-a.json";
import home_the_path_you_leave_c from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-c.json";
import home_the_path_you_leave_checkpoint from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-checkpoint.json";
import home_a_place_beside_you_a from "../../game/tests/fixtures/journey/long-way-home-v3-a-place-beside-you-a.json";
import home_a_place_beside_you_c from "../../game/tests/fixtures/journey/long-way-home-v3-a-place-beside-you-c.json";
import home_a_place_beside_you_checkpoint from "../../game/tests/fixtures/journey/long-way-home-v3-a-place-beside-you-checkpoint.json";

/** High and Low@2 played through (two stages of two open turns), the chapter the Story fixtures pin first: the host opens each stage, the guest closes it. */
const highStages = CHAINS.find(chain => chain.name === "high-and-low")!.stages, stages = highStages;
export { JOIN_VERSIONS };
export const highA = stages[0].a, highB = stages[0].b, highMiddle = stages[0].checkpoint;
export const lowA = stages[1].a, lowB = stages[1].b, highFinal = stages[1].checkpoint;
/** The four turns in order as [owner, recording, closing checkpoint or null]. */
export function highTurns<T>(host: T, guest: T): readonly (readonly [T, typeof highA, typeof highMiddle | null])[] {
  return [[host, highA, null], [guest, highB, highMiddle], [host, lowA, null], [guest, lowB, highFinal]];
}

/** Rolling Home@2 played through the same way, the second chapter the Story fixtures pin. */
const rolling = await openStages(rollingHomeV2.initial(), [[weight_of_a_friend_a, weight_of_a_friend_c, weight_of_a_friend_checkpoint], [bring_it_home_a, bring_it_home_c, bring_it_home_checkpoint]]);
export const rollingA = rolling[0].a, rollingB = rolling[0].b, rollingMiddle = rolling[0].checkpoint;
export const homeA = rolling[1].a, homeB = rolling[1].b, homeFinal = rolling[1].checkpoint;
export function rollingTurns<T>(host: T, guest: T): readonly (readonly [T, typeof rollingA, typeof rollingMiddle | null])[] {
  return [[host, rollingA, null], [guest, rollingB, rollingMiddle], [host, homeA, null], [guest, homeB, homeFinal]];
}

/** The seven kept chapters a Story can pin, in play order, each played through as two stages of two open turns: [first-steps@2, relay-isles@3, high-and-low@2, rolling-home@2, a-house-for-two@2, conservatory@2, long-way-home@3]. */
export const STORY_PROOFS = [
  await openStages(firstStepsV2.initial(), [[steps_a_little_lift_a, steps_a_little_lift_c, steps_a_little_lift_checkpoint], [steps_a_place_to_grow_a, steps_a_place_to_grow_c, steps_a_place_to_grow_checkpoint]]),
  RELAY_STAGES,
  highStages,
  rolling,
  await openStages(houseForTwoV2.initial(), [[house_open_the_house_a, house_open_the_house_c, house_open_the_house_checkpoint], [house_the_room_below_a, house_the_room_below_c, house_the_room_below_checkpoint]]),
  await openStages(conservatoryV2.initial(), [[cons_a_light_above_a, cons_a_light_above_c, cons_a_light_above_checkpoint], [cons_the_way_light_returns_a, cons_the_way_light_returns_c, cons_the_way_light_returns_checkpoint]]),
  await openStages(longWayHomeV3.initial(), [[home_the_path_you_leave_a, home_the_path_you_leave_c, home_the_path_you_leave_checkpoint], [home_a_place_beside_you_a, home_a_place_beside_you_c, home_a_place_beside_you_checkpoint]])
] as const;

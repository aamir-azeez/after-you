import { houseForTwoV2, rollingHomeV2 } from "../src/v2/protocol-cooperative";
import { longWayHomeV3 } from "../src/v2/protocol-journey";
import { openStages } from "./open-chain";

import weight_of_a_friend_a from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-a.json";
import weight_of_a_friend_c from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-c.json";
import weight_of_a_friend_checkpoint from "../../game/tests/fixtures/cooperative/rolling-home-v2-weight-of-a-friend-checkpoint.json";
import bring_it_home_a from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-a.json";
import bring_it_home_c from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-c.json";
import bring_it_home_checkpoint from "../../game/tests/fixtures/cooperative/rolling-home-v2-bring-it-home-checkpoint.json";

import house_open_the_house_a from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-a.json";
import house_open_the_house_c from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-c.json";
import house_open_the_house_checkpoint from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-open-the-house-checkpoint.json";
import house_the_room_below_a from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-a.json";
import house_the_room_below_c from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-c.json";
import house_the_room_below_checkpoint from "../../game/tests/fixtures/cooperative/a-house-for-two-v2-the-room-below-checkpoint.json";
import home_the_path_you_leave_a from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-a.json";
import home_the_path_you_leave_c from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-c.json";
import home_the_path_you_leave_checkpoint from "../../game/tests/fixtures/journey/long-way-home-v3-the-path-you-leave-checkpoint.json";
import home_a_place_beside_you_a from "../../game/tests/fixtures/journey/long-way-home-v3-a-place-beside-you-a.json";
import home_a_place_beside_you_c from "../../game/tests/fixtures/journey/long-way-home-v3-a-place-beside-you-c.json";
import home_a_place_beside_you_checkpoint from "../../game/tests/fixtures/journey/long-way-home-v3-a-place-beside-you-checkpoint.json";

/** Real proof chains for the paid chapters, each played through as two stages of two open turns, for tests that post a first turn to them. */
export const ROLLING_HOME_PROOFS = await openStages(rollingHomeV2.initial(), [[weight_of_a_friend_a, weight_of_a_friend_c, weight_of_a_friend_checkpoint], [bring_it_home_a, bring_it_home_c, bring_it_home_checkpoint]]);
export const HOUSE_PROOFS = await openStages(houseForTwoV2.initial(), [[house_open_the_house_a, house_open_the_house_c, house_open_the_house_checkpoint], [house_the_room_below_a, house_the_room_below_c, house_the_room_below_checkpoint]]);
export const LONG_WAY_HOME_PROOFS = await openStages(longWayHomeV3.initial(), [[home_the_path_you_leave_a, home_the_path_you_leave_c, home_the_path_you_leave_checkpoint], [home_a_place_beside_you_a, home_a_place_beside_you_c, home_a_place_beside_you_checkpoint]]);

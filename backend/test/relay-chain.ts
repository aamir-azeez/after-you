import { relayIslesV3 } from "../src/v2/protocol-journey";
import { openStages, type Json, type OpenStage } from "./open-chain";
import relayA from "../../game/tests/fixtures/journey/relay-isles-v3-relay-a.json";
import relayC from "../../game/tests/fixtures/journey/relay-isles-v3-relay-c.json";
import relayEnd from "../../game/tests/fixtures/journey/relay-isles-v3-relay-checkpoint.json";
import gardenA from "../../game/tests/fixtures/journey/relay-isles-v3-garden-a.json";
import gardenC from "../../game/tests/fixtures/journey/relay-isles-v3-garden-c.json";
import gardenEnd from "../../game/tests/fixtures/journey/relay-isles-v3-final-checkpoint.json";

/**
 * The test chapter: Relay Isles@3, the simplest kept chapter (two stages, free, no controls). Tests that only need a room
 * name it by RELAY_KEY (its creation flag is on in every test env, test/config.ts withConfig); tests that play turns take
 * RELAY_STAGES: each stage as two turns (`a` and the closing `b`) and the flat checkpoint that closes it (test/open-chain.ts).
 */
export const RELAY_KEY = { ...relayIslesV3.key };
export { JOIN_VERSIONS, RELAY_FLAG } from "./relay-chain-key";
export type { Json };
export type RelayStage = OpenStage;
export const RELAY_STAGES: readonly RelayStage[] = await openStages(relayIslesV3.initial(), [[relayA, relayC, relayEnd], [gardenA, gardenC, gardenEnd]]);

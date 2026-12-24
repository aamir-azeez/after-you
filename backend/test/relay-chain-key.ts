/** The flag that makes the test chapter (Relay Isles@3, test/relay-chain.ts) creatable; kept apart so test/config.ts needs no chapter code. */
export const RELAY_FLAG = "RELAY_ISLES_V3_CHAPTER_ENABLED";
/** The rules every kept chapter pins (18 to 21) and the let go marker (22, open-turns.ts LET_GO_JOIN); a phone lists them in supported_simulation_versions when it joins a room. */
export const JOIN_VERSIONS = [18, 19, 20, 21, 22];

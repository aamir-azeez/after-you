import { compareVersions, serverConfig, type GatedKey, type Version } from "./config";

/**
 * The server flags: one accessor per flag, all read from CONFIG's `features` list (config.ts).
 *
 * A flag is on exactly when CONFIG lists its name; absent, unknown and malformed all read off. Every flag here is a
 * switch the owner may really use: a kill switch for cost, abuse or an outside service, or a part not launched yet.
 * Behaviour that must stay on is code, not a flag (RETIRED_FLAGS).
 */
export const FLAG_VARS = Object.freeze({
  /** Turn, redo and friend-room push notifications. */
  notifications: "NOTIFICATIONS_ENABLED",
  /** APNs alerts for iOS registrations. Off sends every token the data-only message. */
  iosPush: "IOS_PUSH_ENABLED",
  /** Friend room events (hosting alerts and their inbox). */
  friendRoomEvents: "FRIEND_ROOM_EVENTS_ENABLED",
  /** Relay photo uploads. */
  relayPhotos: "RELAY_PHOTOS_ENABLED",
  /** Account photo transfer uploads. */
  photoTransfer: "PHOTO_TRANSFER_ENABLED",
  /** Photos are retired (photo-purge.ts): uploads and transfers stay closed, every photo and transfer reads as removed (a room retires its own on its next photo read), and the operator-only count and purge routes under /operator/photos/ open. */
  photoPurge: "PHOTO_PURGE_ENABLED",
  /** The Play plus App Store hosting check in place of the Play-only one. */
  appStoreEntitlements: "APP_STORE_ENTITLEMENTS_ENABLED",
  /** The live socket (GET /v1/live), its capability and the hints room and friend changes send to it. */
  liveConnection: "LIVE_CONNECTION_ENABLED",
  /** Friends lists of up to 50 (friends.ts friendCap) in place of 20. Off, no list grows past 20; one already longer keeps its links. Flip it only once every supported app reads a 50-row list (game/services/friends_client.gd MAX_FRIENDS); older apps refuse a page of more than 20. Turning it on makes this version a rollback floor: older servers reject stored lists over 20. Hosting alerts stay capped at 20 (MAX_FRIEND_SUBSCRIPTIONS in friend-room-event-storage.ts) until their own change. */
  friendCap50: "FRIEND_CAP_50",
  /** Play Games sign-in as a way back to a friend identity (link, unlink, restore) and its capability. */
  playGames: "PLAY_GAMES_ENABLED",
  /** Game Center identity verification for the same link, unlink and restore routes. */
  gameCenter: "GAME_CENTER_ENABLED",
  /** Display names: PUT /v1/profile/name, names on friends pages and room reads, writes into rooms and the capability (display-names.ts). */
  displayNames: "DISPLAY_NAMES_ENABLED",
  /** Usernames (usernames.ts): picking a unique name, friend-<name> codes, names on every friends row and the capability. Needs DISPLAY_NAMES_ENABLED: off without it. */
  usernames: "USERNAMES_ENABLED",
  /** Player stats (player-stats.ts): the Player's stats row, written by the turn, clear and duel credits that already run, with no extra Player request. Off, nothing is written or read. Set only through FEATURES. */
  playerStats: "PLAYER_STATS",
  /** Player levels (pollen/player-level.ts): XP counted in the stats row, `xp` on receipts, the rules on the wallet read, and the level gates on ability buys and level unlocks. Needs PLAYER_STATS (the XP lives in its row): off without it. Off, behaviour is as before. */
  playerLevels: "PLAYER_LEVELS",
  /** Profiles (profile.ts): GET /v1/profile/<ref>, a player's stats, best times and look as the rules let the viewer see them. Off, the route answers 404. Reads the stats row, so it shows stats only while PLAYER_STATS is on. Set only through FEATURES. */
  profiles: "PROFILES",
  /** Pollen earned from accepted turns and first clears, the wallet routes and the turn reply field (pollen/). */
  pollenEarn: "POLLEN_EARN",
  /** Stage pay (POLLEN-RULES.md "Stage pay", PROPOSED): a completed stage pays both members once, from the closing turn's frozen facts, in place of paying the first and closing turns; repeat duel wins over a pair taper. Off, turns pay as before. Needs POLLEN_EARN. */
  stagePollen: "STAGE_POLLEN",
  /** Solo repeat XP (player-stats.ts noteSolo, POLLEN-RULES.md "Solo repeat XP", PROPOSED): a solo finish of a chapter already cleared pays a quarter of a first clear's XP, up to a daily cap, and its receipt says why it paid less. Needs PLAYER_LEVELS. Off, a repeat pays nothing. Flip it with min app 0.9.0 (older apps send no finish id). */
  soloRepeatXp: "SOLO_REPEAT_XP",
  /** The wardrobe (pollen/wardrobe.ts, pollen/earned.ts): owned and earned items and the look on the wallet read, wearing and taking off, and the replay job delivering board rewards. Every Hard is recorded while earning is on. Needs POLLEN_EARN. */
  pollenWardrobe: "POLLEN_WARDROBE",
  /** The shop (pollen/spend.ts): buying, prices and the catalogue on the wallet read, and the name change price. Needs POLLEN_WARDROBE. */
  pollenShop: "POLLEN_SHOP",
  /** Looks in rooms (pollen/room-looks.ts): each member's look and each turn's look, served to phones that send X-AfterYou-Looks, and each pair's looks on public leaderboard rows (leaderboards/run-looks.ts). */
  pollenLooks: "POLLEN_LOOKS",
  /** Item blooms (pollen/item-blooms.ts): the second roll on a free-chapter bank turn may drop a shop item. Needs POLLEN_SHOP. */
  pollenItemBlooms: "POLLEN_ITEM_BLOOMS",
  /** The Full Journey monthly grant (pollen/grant.ts): instalments on the wallet read and the PollenClaims check. Needs POLLEN_EARN. */
  pollenGrant: "POLLEN_GRANT",
  /** The monthly grant's own alarm (pollen/grant-alarm.ts): each live subscriber's Player wakes on the instalment's date, pays it as the wallet read would and sends the monthly Pollen push. Needs POLLEN_GRANT. */
  pollenGrantAlarm: "POLLEN_GRANT_ALARM",
  /** Pollen bundle refunds (pollen/bundle-settle.ts): the wallet read's daily check that takes back a refunded bundle, kept on after bundles stop selling. Needs POLLEN_SHOP. Set only through FEATURES. */
  pollenRefunds: "POLLEN_REFUNDS",
  /** Pollen bundles on Google Play (pollen/bundle-settle.ts): the bundle claim route, the wallet read's `bundles` part and the capability. Needs POLLEN_REFUNDS, so bundles never sell without refunds being taken back. Set only through FEATURES. */
  pollenBundles: "POLLEN_BUNDLES",
  /** Pollen bundles on the App Store (pollen/bundle-settle.ts): the same claim route, wallet read part and its own capability for iPhone, once the App Store's four products are in bundles.json. Needs POLLEN_REFUNDS, not POLLEN_BUNDLES, so each store switches on and off by itself. Set only through FEATURES. */
  pollenBundlesAppStore: "POLLEN_BUNDLES_APP_STORE",
  /** Fruits, the rarer second currency (pollen/fruits.ts): the wallet read's Fruits part, Orchard prices, turning Fruits into Pollen, Sunshine, achievements, the grant's Fruits and its capability. Fruit packs also need that store's bundle flag. Needs POLLEN_SHOP. Off, nothing Fruit is written or shown. Gated, older apps see none of it (features.ts). */
  fruits: "FRUITS",
  /** Opening a level with Fruits (pollen/level-unlocks.ts): the spend route's kind "level", the priced levels and the ones paid for on the wallet read's Fruits part. Off, nothing level is shown or charged, and a priced level stays a Full Journey one on the phone. Needs FRUITS. */
  levelUnlocks: "LEVEL_UNLOCKS",
  /** Abilities (pollen/abilities.ts): the spend route's kind "ability" (buy and upgrade) and the wallet read's `abilities` part. Off, nothing ability is shown or charged. Needs POLLEN_SHOP; a step priced in Fruits also needs FRUITS. */
  abilities: "ABILITIES_ENABLED",
  /** Duel energy (pollen/energy.ts): 1 energy to start or join a duel, the meter on the wallet read and the start and join replies, the Fruit refill and the duels capability field. Needs DUELS. Gate it (config.ts feature_min_version) to the first app that shows the meter, or raise every minimum to it in the same CONFIG edit. */
  energy: "ENERGY",
  /** Face cosmetics (pollen/reaction-loadout.ts, v2/face-packs.ts): single reaction faces, resting faces and the reaction slots shown and sold, the loadout on the wardrobe read and equip, and face_packs_version 2 for phones that ask. Needs POLLEN_WARDROBE. Off, nothing face is written or shown and every reply is as before. Gated, older apps get the replies of off. */
  faceSingles: "FACE_SINGLES",
  /** Online writes need a platform account (platform-gate.ts): a write from a player with no Play Games or Game Center link answers 403 platform_required, and phones that ask learn it from the platform capability. Needs PLAY_GAMES_ENABLED and GAME_CENTER_ENABLED, or players on the other phone can never link. Gated: read only through gatedOn, for the first app that shows the sign-in ask; requests that name no app stay ungated until the gate moves to `features`. */
  requirePlatform: "REQUIRE_PLATFORM",
  /** Leaderboards (leaderboards/): board reads, posting finished together runs, reports and the replay check routes. */
  leaderboards: "LEADERBOARDS",
  /** Leaderboard posts need platform accounts (leaderboards/platform-rule.ts): a finished together run enters its board only when both players have a Play Games or Game Center link, and phones learn it from the leaderboards capability. Needs LEADERBOARDS. Keep it off while Game Center is off, or iPhone pairs can never post. */
  leaderboardRequirePlatform: "LEADERBOARD_REQUIRE_PLATFORM",
  /** Duels (duels/): parties, friend challenges, ghost races, the duel premium and win bonus, and their capability. Needs LEADERBOARDS: duels live in the boards. */
  duels: "DUELS",
  /** Duel run checks (duels/model.ts awaitsCheck): friend duel runs, and ghost race runs faster than Our run, wait for the board's replay check before the duel is decided. Off (the owner's choice, 2026-11-02), every duel is decided as its runs finish and a run still waiting counts as passed. Needs DUELS. */
  duelRunChecks: "DUEL_RUN_CHECKS",
  /** Chapter times on Google Play Games and Game Center leaderboards (phone side, game/services/platform_games/platform_boards.gd): the platform capability says so with platform_boards_version, and phones post and show the platform boards. Needs LEADERBOARDS and PLAY_GAMES_ENABLED or GAME_CENTER_ENABLED. No server work beside the capability field. */
  platformBoards: "PLATFORM_BOARDS",
  /** The race ghost (duels/routes.ts duelsCapability): `race_ghost_version` on the duels capability, so phones play the raced board run as a see-through pip beside each turn of a ghost race. Every race started from a board run keeps that run's replay_hash whether this is on or off, so a race started before the flip plays too. Needs DUELS. */
  raceGhost: "RACE_GHOST",
  /** Public duels (duels/public.ts), the duels the match queue makes with players you don't know: their switch and safety routes, the held duel extra in their rooms, the community rules version they need, and their capability. The queue needs it on. Needs DUELS. */
  publicDuels: "PUBLIC_DUELS",
  /** The Duels match queue (queue/): joining, reading and leaving /v1/queue/duel, matches made into full public duels, and `queue_duels` on the capability for phones that send X-AfterYou-Queue. Needs DUELS. Needs the MatchQueue class deployed (wrangler migration match-queue-v1). */
  matchQueueDuels: "MATCH_QUEUE_DUELS",
  /** The public Play with a friend match queue (queue/): /v1/queue/friend, matches made into masked rooms of two, and `queue_friends` on the capability for phones that send X-AfterYou-Queue. Needs the MatchQueue class deployed (wrangler migration match-queue-v1). */
  matchQueueFriends: "MATCH_QUEUE_FRIENDS",
  /** Compressed rooms (v2/row-codec.ts, v2/turn-wire.ts): standalone rooms write their room, turn and pair rows deflated, and phones that ask are told they may send deflated turns and read deflated room replies. Rooms read both row forms whatever this says, so before its first flip the Worker may roll back as before; the first flip is a rollback floor, since older code cannot read a deflated row. */
  compressedRooms: "COMPRESSED_ROOMS",
  /** Packed recordings (v2/packed-rooms.ts, v2/recording-codec.ts): phones that ask are told they may record packed, and a room both members create or join that way takes packed turns for good. Rooms read and check both forms whatever this says, so before its first flip the Worker may roll back as before; the first flip is a rollback floor, since older code refuses a packed turn and cannot check a checkpoint that nests one. */
  packedRecordings: "PACKED_RECORDINGS",
  /** Quick chat (v2/quick-chat.ts, v2/chat-rooms.ts): phones that ask are told `chat_version: 1`, a room both members create or join that way takes the "chat" record key and an end-of-turn line for good, and a read or turn reply that asked says `chat_room: true`. Off, no new room becomes a chat room and a chat room takes no line. */
  chatEnabled: "CHAT_ENABLED",
  /** Typed chat (typed-chat-routes.ts, v2/typed-chat.ts, chat-filter.ts): the age answer, chat status, sending, reading beside a room read, chat reports and restrictions. Off, every typed chat route answers 404 and reads carry nothing. The first flip is a rollback floor: older servers refuse a safety profile or report holding the chat keys. */
  typedChat: "TYPED_CHAT_ENABLED",
  /** The meaning check on typed chat (chat-check.ts, Cloudflare Workers AI Llama Guard), on every message (friends and strangers) after the word filters. Needs TYPED_CHAT_ENABLED and the AI binding; off or failing, the word filters stand alone. */
  typedChatAi: "TYPED_CHAT_AI",
  /** OpenAI's moderation endpoint (chat-check.ts) as the backup for messages from players 13 and over when our own check is used up or failing. Needs TYPED_CHAT_ENABLED and the OPENAI_MODERATION_KEY secret; either missing, that layer is off. */
  typedChatOpenai: "TYPED_CHAT_OPENAI",
  /** Pauses the replay time limit on finished rooms (v2/replay-expiry.ts), which is on unless CONFIG lists this: replays no phone saved go REPLAY_KEEP_MS (a year) after the room finished. */
  replayExpiryPaused: "REPLAY_EXPIRY_PAUSED",
  /** Creating Long Way Home@3 rooms (long-way-home@3, open controls), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  longWayHomeV3Chapter: "LONG_WAY_HOME_V3_CHAPTER_ENABLED",
  /** Creating Turn of the Tide@3 rooms (turn-of-the-tide@3, open controls), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  turnOfTheTideV3Chapter: "TURN_OF_THE_TIDE_V3_CHAPTER_ENABLED",
  /** Creating Conservatory@2 rooms (conservatory@2, open controls), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  conservatoryV2Chapter: "CONSERVATORY_V2_CHAPTER_ENABLED",
  /** Creating High and Low@2 rooms (high-and-low@2, open turns), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  highAndLowV2Chapter: "HIGH_AND_LOW_V2_CHAPTER_ENABLED",
  /** Creating The Wishing Well@2 rooms (the-wishing-well@2, open turns), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  theWishingWellV2Chapter: "THE_WISHING_WELL_V2_CHAPTER_ENABLED",
  /** Creating First Steps@2 rooms (first-steps@2, open turns on the journey rules), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  firstStepsV2Chapter: "FIRST_STEPS_V2_CHAPTER_ENABLED",
  /** Creating Rolling Home@2 rooms (rolling-home@2, open turns with the shared ball), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  rollingHomeV2Chapter: "ROLLING_HOME_V2_CHAPTER_ENABLED",
  /** Creating A House for Two@2 rooms (a-house-for-two@2, open turns with the shared ball), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  houseForTwoV2Chapter: "A_HOUSE_FOR_TWO_V2_CHAPTER_ENABLED",
  /** Creating The Falls rooms (the-falls@1), read through the CHAPTERS table in v2/chapters.ts. */
  theFallsChapter: "THE_FALLS_CHAPTER_ENABLED",
  /** Creating Fog Marsh rooms (fog-marsh@1), read through the CHAPTERS table in v2/chapters.ts. */
  fogMarshChapter: "FOG_MARSH_CHAPTER_ENABLED",
  /** Creating Relay Isles@3 rooms (relay-isles@3, open turns on the journey rules), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  relayIslesV3Chapter: "RELAY_ISLES_V3_CHAPTER_ENABLED",
  /** Creating Sleeping Lighthouse@3 rooms (sleeping-lighthouse@3, open turns with light pieces on the journey rules), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  sleepingLighthouseV3Chapter: "SLEEPING_LIGHTHOUSE_V3_CHAPTER_ENABLED",
  /** Creating High and Low@3 rooms (high-and-low@3, crossings that let go), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  highAndLowV3Chapter: "HIGH_AND_LOW_V3_CHAPTER_ENABLED",
  /** Creating Conservatory@3 rooms (conservatory@3, crossings that let go), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  conservatoryV3Chapter: "CONSERVATORY_V3_CHAPTER_ENABLED",
  /** Creating Long Way Home@4 rooms (long-way-home@4, crossings that let go), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  longWayHomeV4Chapter: "LONG_WAY_HOME_V4_CHAPTER_ENABLED",
  /** Creating First Steps@3 rooms (first-steps@3, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  firstStepsV3Chapter: "FIRST_STEPS_V3_CHAPTER_ENABLED",
  /** Creating Relay Isles@4 rooms (relay-isles@4, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  relayIslesV4Chapter: "RELAY_ISLES_V4_CHAPTER_ENABLED",
  /** Creating Rolling Home@3 rooms (rolling-home@3, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  rollingHomeV3Chapter: "ROLLING_HOME_V3_CHAPTER_ENABLED",
  /** Creating A House for Two@3 rooms (a-house-for-two@3, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  houseForTwoV3Chapter: "A_HOUSE_FOR_TWO_V3_CHAPTER_ENABLED",
  /** Creating The Wishing Well@3 rooms (the-wishing-well@3, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  wishingWellV3Chapter: "THE_WISHING_WELL_V3_CHAPTER_ENABLED",
  /** Creating The Sleeping Lighthouse@4 rooms (sleeping-lighthouse@4, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  sleepingLighthouseV4Chapter: "SLEEPING_LIGHTHOUSE_V4_CHAPTER_ENABLED",
  /** Creating Turn of the Tide@4 rooms (turn-of-the-tide@4, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  turnOfTheTideV4Chapter: "TURN_OF_THE_TIDE_V4_CHAPTER_ENABLED",
  /** Creating The Falls@2 rooms (the-falls@2, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  theFallsV2Chapter: "THE_FALLS_V2_CHAPTER_ENABLED",
  /** Creating Fog Marsh@2 rooms (fog-marsh@2, pips that bonk into each other), read through the CHAPTERS table in v2/chapters.ts. Unreleased until the owner says. */
  fogMarshV2Chapter: "FOG_MARSH_V2_CHAPTER_ENABLED",
  /** Internal balancing events (balance-events.ts): points written to the BALANCE Analytics Engine dataset, never read by the game. Off writes nothing. */
  balanceEvents: "BALANCE_EVENTS",
} as const);

/**
 * Flags whose behaviour is now always on, retired 2026-10-29 while every one was on live. Their names are never
 * reused, and CONFIG must not list them (the deploy runners refuse it; the Worker ignores unknown names).
 */
export const RETIRED_FLAGS = Object.freeze(["PRESENCE_ENABLED", "SAFETY_ENFORCEMENT_ENABLED", "REVENUECAT_DELETION_ENABLED", "V2_ROOMS_ENABLED",
  "FIRST_STEPS_ENABLED", "COOP_CHAPTERS_ENABLED", "HOUSE_CHAPTER_ENABLED", "JOURNEY_CHAPTERS_ENABLED", "WISHING_WELL_CHAPTER_ENABLED",
  "LONG_WAY_HOME_V2_CHAPTER_ENABLED", "TURN_OF_THE_TIDE_CHAPTER_ENABLED", "LIGHTHOUSE_V2_CHAPTER_ENABLED", "TURN_OF_THE_TIDE_V2_CHAPTER_ENABLED",
  "PRESET_REACTIONS_ENABLED", "PHOTO_DELIVERY_ENABLED", "REPLAY_TRANSFER_ENABLED", "HISTORY_OFFLOAD_ENABLED", "UPDATE_GATE_ENABLED",
  "LEGACY_TRANSFERRED_ROOM_UNBLOCK", "FINISHED_ROOM_LEAVE_ENABLED", "ROOM_INDEX_ENABLED", "TURN_TRIES_ENABLED", "END_REACTIONS_ENABLED",
  "IN_RUN_REACTIONS_ENABLED", "HARD_MODE_ENABLED", "TESTER_ACCESS_ENABLED", "IOS_WAITLIST_ENABLED"] as const);

export type FlagName = keyof typeof FLAG_VARS;
export type FlagVar = typeof FLAG_VARS[FlagName];
export const FLAG_NAMES: ReadonlySet<string> = new Set(Object.values(FLAG_VARS));

/**
 * Every var and secret the worker reads, all optional, so Env, a test's partial object and a narrow config are all
 * assignable to it without a cast. Public fixed values are APP in config.ts; everything else that is not secret is CONFIG.
 */
export type ServerVars = {
  /** The JSON object config.ts parses: flags, minimum app versions, friend aliases, RevenueCat ids. */
  CONFIG?: string;
  /** Secret. The Pollen root key: HKDF in pollen/keys.ts derives the bloom keys from it; at least 32 characters. */
  POLLEN_SECRET?: string;
  /** Secret. RevenueCat's v2 secret API key. */
  REVENUECAT_SECRET_KEY?: string;
  /** Secret. Firebase service account JSON, parsed in notifications.ts. */
  FCM_SERVICE_ACCOUNT_JSON?: string;
  /** Secret. The Play Games web client's OAuth client secret. */
  PLAY_GAMES_CLIENT_SECRET?: string;
  /** Secret. An OpenAI API key for the moderation endpoint only (chat-check.ts); missing, the OpenAI layer is off. */
  OPENAI_MODERATION_KEY?: string;
  /** Secret. The operator credential for every /operator/ route. */
  SAFETY_OPERATOR_TOKEN?: string;
  /** The Workers AI binding (wrangler.jsonc "ai"): the Llama Guard meaning check on typed chat (chat-check.ts). Absent, the check is off. */
  AI?: { run(model: string, input: Record<string, unknown>): Promise<unknown> };
};

/** The one flag rule: CONFIG lists the flag. */
export function flagOn(env: ServerVars, name: FlagVar): boolean { return serverConfig(env).features.has(name); }

/**
 * Who a gated part (config.ts GATED_KEYS) is worked out for: a request's app by its version (app-status.ts clientReach),
 * null for a request naming none, or LEDGER for the server's own bookkeeping where no app sees the answer (the grant
 * alarm, refund checks, board rewards, duel results, a partner's clear), which follows the part wherever it is on for any app.
 */
export const LEDGER = "ledger";
export type Reach = Version | null | typeof LEDGER;

/**
 * The one gate rule. A part CONFIG's `feature_min_version` names is on for apps at that version or newer and for
 * LEDGER, and off for older apps, requests naming no app and a malformed gate. A gated flag is read only here, never
 * through `flags`; a part not gated is on as `features` says (the release list: always on).
 */
export function gatedOn(env: ServerVars, key: GatedKey, reach: Reach): boolean {
  const config = serverConfig(env), gates = config.feature_min_version;
  if (!gates.has(key)) return key === "cosmetics_released" || config.features.has(key);
  const minimum = gates.get(key) ?? null;
  if (minimum === null) return false;
  return reach === LEDGER || (reach !== null && compareVersions(reach, minimum) >= 0);
}
/** Whether a gated part has a gate (it is on for some apps only). */
export function gated(env: ServerVars, key: GatedKey): boolean { return serverConfig(env).feature_min_version.has(key); }

/** One accessor per flag: `flags.notifications(env)`. */
export const flags: { readonly [K in FlagName]: (env: ServerVars) => boolean } = Object.freeze(Object.fromEntries(
  (Object.entries(FLAG_VARS) as [FlagName, FlagVar][]).map(([name, variable]) => [name, (env: ServerVars) => flagOn(env, variable)])
) as { [K in FlagName]: (env: ServerVars) => boolean });

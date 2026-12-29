import { MAX_INDEXED_ROOM_LINKS } from "./room-limit";

/** Fixed application schemas. Archive SQL is descriptive and is never executed. */
export type ObjectKind = "Player" | "Room";
export type TableDefinition = {
  name: string; schema: string; columns: string[]; maxRows: number;
  select: string; insert: string;
};
export const TABLES: Record<ObjectKind, readonly TableDefinition[]> = {
  Player: [
    { name: "identity", schema: "CREATE TABLE identity (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", columns: ["rowid", "id", "data"], maxRows: 1,
      select: "SELECT CAST(rowid AS TEXT) AS rowid, id, data FROM identity ORDER BY identity.rowid LIMIT 2", insert: "INSERT INTO identity (rowid,id,data) VALUES (CAST(? AS INTEGER),?,?)" },
    { name: "rooms", schema: "CREATE TABLE rooms (room_id TEXT PRIMARY KEY, data TEXT NOT NULL)", columns: ["rowid", "room_id", "data"], maxRows: MAX_INDEXED_ROOM_LINKS,
      select: `SELECT CAST(rowid AS TEXT) AS rowid, room_id, data FROM rooms ORDER BY rooms.rowid LIMIT ${MAX_INDEXED_ROOM_LINKS + 1}`, insert: "INSERT INTO rooms (rowid,room_id,data) VALUES (CAST(? AS INTEGER),?,?)" },
    { name: "creations", schema: "CREATE TABLE creations (request_key TEXT PRIMARY KEY, data TEXT NOT NULL)", columns: ["rowid", "request_key", "data"], maxRows: 128,
      select: "SELECT CAST(rowid AS TEXT) AS rowid, request_key, data FROM creations ORDER BY creations.rowid LIMIT 129", insert: "INSERT INTO creations (rowid,request_key,data) VALUES (CAST(? AS INTEGER),?,?)" }
  ],
  Room: [
    { name: "room", schema: "CREATE TABLE room (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", columns: ["rowid", "id", "data"], maxRows: 1,
      select: "SELECT CAST(rowid AS TEXT) AS rowid, id, data FROM room ORDER BY room.rowid LIMIT 2", insert: "INSERT INTO room (rowid,id,data) VALUES (CAST(? AS INTEGER),?,?)" },
    { name: "operations", schema: "CREATE TABLE operations (request_key TEXT PRIMARY KEY, request_hash TEXT NOT NULL, revision INTEGER NOT NULL)", columns: ["rowid", "request_key", "request_hash", "revision"], maxRows: 256,
      select: "SELECT CAST(rowid AS TEXT) AS rowid, request_key, request_hash, revision FROM operations ORDER BY operations.rowid LIMIT 257", insert: "INSERT INTO operations (rowid,request_key,request_hash,revision) VALUES (CAST(? AS INTEGER),?,?,?)" },
    { name: "archive", schema: "CREATE TABLE archive (attempt INTEGER PRIMARY KEY, data TEXT NOT NULL)", columns: ["rowid", "attempt", "data"], maxRows: 88,
      select: "SELECT CAST(rowid AS TEXT) AS rowid, attempt, data FROM archive ORDER BY archive.rowid LIMIT 89", insert: "INSERT INTO archive (rowid,attempt,data) VALUES (CAST(? AS INTEGER),?,?)" }
  ]
};

export function initializeSchema(storage: DurableObjectStorage, kind: ObjectKind): void {
  for (const table of TABLES[kind]) storage.sql.exec(table.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
}

/**
 * Tables an object creates on first use, never in initializeSchema, so an object that never uses
 * them stores nothing more than before. Each has a fixed schema and a row bound its writer keeps.
 */
export type LazyTable = { name: string; schema: string; maxRows: number };
/** Player: the Pollen wallet (pollen/wallet.ts). Turn claims older than the prune window go before a new one lands. */
export const POLLEN_WALLET_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "pollen_wallet", schema: "CREATE TABLE pollen_wallet (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", maxRows: 1 },
  // 6 kept weeks x (36 bank turns + 100 paying after-bank turns), plus first clears of every chapter twice.
  { name: "pollen_claims", schema: "CREATE TABLE pollen_claims (claim_key TEXT PRIMARY KEY, kind TEXT NOT NULL, amount INTEGER NOT NULL, created_at INTEGER NOT NULL, data TEXT NOT NULL) WITHOUT ROWID", maxRows: 1024 }
]);
/**
 * Player: the wardrobe (pollen/wardrobe.ts), made by the first purchase or look, never by a wallet.
 * - pollen_items: one row per owned item or reaction pack, never removed (bounded by the catalogue).
 * - pollen_ops: the newest spend and equip receipts by idempotency key; the oldest go (pollen/wardrobe.ts saveOp).
 * - pollen_look: the look the player wears and the revision it came from.
 */
export const POLLEN_SHOP_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "pollen_items", schema: "CREATE TABLE pollen_items (item_id TEXT PRIMARY KEY, kind TEXT NOT NULL, source TEXT NOT NULL, acquired_at INTEGER NOT NULL) WITHOUT ROWID", maxRows: 512 },
  { name: "pollen_ops", schema: "CREATE TABLE pollen_ops (op_key TEXT PRIMARY KEY, request_hash TEXT NOT NULL, created_at INTEGER NOT NULL, data TEXT NOT NULL) WITHOUT ROWID", maxRows: 320 },
  { name: "pollen_look", schema: "CREATE TABLE pollen_look (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", maxRows: 1 }
]);
/**
 * Player: the Full Journey monthly grant (pollen/grant-settle.ts), made by the first read that finds a
 * subscription to watch, never for a player who never subscribed. One row: the loyalty count, the
 * anchor and the subscriptions it knows. Its instalments are ledger rows in pollen_claims.
 */
export const POLLEN_GRANT_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "pollen_grant", schema: "CREATE TABLE pollen_grant (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", maxRows: 1 }
]);
/**
 * Player: earned items (pollen/earned.ts), made by the first one, never for a player who earned none.
 * One row per source: each leaderboard that gave the player something, and Every Hard.
 */
export const POLLEN_EARNED_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "pollen_earned", schema: "CREATE TABLE pollen_earned (source TEXT PRIMARY KEY, items TEXT NOT NULL, seq INTEGER NOT NULL, earned_at INTEGER NOT NULL) WITHOUT ROWID", maxRows: 64 }
]);
/**
 * Player: Pollen bundles (pollen/bundle-settle.ts), made by the first bundle check, never for a player who
 * never bought one. One row: when RevenueCat was last read for refunds. The bundles themselves are ledger rows.
 */
export const POLLEN_BUNDLE_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "pollen_bundle_check", schema: "CREATE TABLE pollen_bundle_check (id INTEGER PRIMARY KEY CHECK(id=1), checked_at INTEGER NOT NULL)", maxRows: 1 }
]);
/**
 * Player: the purse (pollen/currency.ts), made by its first write, never for a player Fruits never touched, so a Player
 * with FRUITS off stores nothing new. One row per kind: "fruits" (balance and lifetime earned; Fruits stay out of the
 * wallet row, which older code checks key by key), "sunshine" (bank turns left), "converted" (Fruits turned into Pollen
 * that no refund took back yet), the achievement counters ("count:…") and the one-time achievement check ("swept").
 */
export const POLLEN_PURSE_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "currency_purse", schema: "CREATE TABLE currency_purse (kind TEXT PRIMARY KEY, balance INTEGER NOT NULL, earned INTEGER NOT NULL) WITHOUT ROWID", maxRows: 32 }
]);
/**
 * Player: the player's stats (player-stats.ts), one row of JSON under 4 KB, written by the credits that already run (PLAYER_STATS).
 * It repeats nothing the wallet or the purse hold (lifetime Pollen, Fruits and money spent are read from them).
 */
export const PLAYER_STATS_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "player_stats", schema: "CREATE TABLE player_stats (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", maxRows: 1 }
]);
/** Player: the pauses it is in while a block that involves it is being stored (safety-pause.ts). Dropped when the last one ends; never exported. */
export const SAFETY_PAUSE_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "safety_pause", schema: "CREATE TABLE safety_pause (id TEXT PRIMARY KEY, until INTEGER NOT NULL)", maxRows: 128 }
]);
/** Every Pollen table a Player may hold, and the stats row: account erasure drops them all, and snapshots refuse a Player that has any (the stats are the only copy). */
/** When each kind of social push last went to this player (social-push.ts takeSocialPush). Operational: made by the first one, not in snapshots. */
export const SOCIAL_PUSH_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "social_push_log", schema: "CREATE TABLE social_push_log (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", maxRows: 1 }
]);
export const POLLEN_PLAYER_TABLES: readonly LazyTable[] = Object.freeze([...POLLEN_WALLET_TABLES, ...POLLEN_SHOP_TABLES, ...POLLEN_GRANT_TABLES, ...POLLEN_EARNED_TABLES, ...POLLEN_BUNDLE_TABLES, ...POLLEN_PURSE_TABLES, ...PLAYER_STATS_TABLES]);
/** RoomV2: frozen Pollen facts per accepted turn and each member's Full Journey end (pollen/turn-facts.ts). */
export const POLLEN_ROOM_TABLES: readonly LazyTable[] = Object.freeze([
  // One row per accepted turn, as the turns table (MAX_TURNS); the oldest go first past it.
  { name: "pollen_turn_facts", schema: "CREATE TABLE pollen_turn_facts (recording_hash TEXT PRIMARY KEY, player_id TEXT NOT NULL, accepted_at INTEGER NOT NULL, data TEXT NOT NULL) WITHOUT ROWID", maxRows: 128 },
  { name: "pollen_members", schema: "CREATE TABLE pollen_members (player_id TEXT PRIMARY KEY, fj_until INTEGER NOT NULL) WITHOUT ROWID", maxRows: 2 }
]);
/**
 * RoomV2: looks (pollen/room-looks.ts), made by the first look that is not the default.
 * - member_looks: each member's look as their Player last reported it on create, join or a turn.
 * - turn_looks: the look a turn was played in, keyed by its recording hash; one row per accepted
 *   turn at most, so the room's own turns bound (128) bounds it, and only for a look that is not the default.
 */
export const LOOKS_ROOM_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "member_looks", schema: "CREATE TABLE member_looks (player_id TEXT PRIMARY KEY, look TEXT NOT NULL) WITHOUT ROWID", maxRows: 2 },
  { name: "turn_looks", schema: "CREATE TABLE turn_looks (recording_hash TEXT PRIMARY KEY, player_id TEXT NOT NULL, look TEXT NOT NULL) WITHOUT ROWID", maxRows: 128 }
]);
/**
 * RoomV2: the duel this room plays for (duels/room-link.ts), one row written when a duel's room is
 * made, never for any other room; and in a friend duel's room, the other pair's copy of its finished
 * run (duels/their-run.ts), one row until both of them have it or its keep is over.
 */
export const DUEL_ROOM_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "duel_link", schema: "CREATE TABLE duel_link (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", maxRows: 1 },
  { name: "duel_their_run", schema: "CREATE TABLE duel_their_run (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL, body BLOB)", maxRows: 1 }
]);
/**
 * RoomV2: a room the match queue made for two players who may be strangers (v2/public-room.ts), one row
 * written in the transaction that creates the room: the stand-ins each phone sees for the other member.
 */
export const PUBLIC_ROOM_TABLES: readonly LazyTable[] = Object.freeze([
  { name: "public_room", schema: "CREATE TABLE public_room (id INTEGER PRIMARY KEY CHECK(id=1), data TEXT NOT NULL)", maxRows: 1 }
]);
/**
 * Which of the room's two lazy link tables exist (duel_link, public_room), read once from one sqlite_master query for both
 * (duels/room-link.ts, v2/public-room.ts), so a room's wake pays for one lookup however many of them it asks about.
 * Every write or drop of either forgets it.
 */
const lazyPresent = new WeakMap<DurableObjectStorage, ReadonlySet<string>>();
export function linkTablePresent(storage: DurableObjectStorage, name: string): boolean {
  let names = lazyPresent.get(storage);
  if (!names) {
    names = new Set(storage.sql.exec<{ name: string }>("SELECT name FROM sqlite_master WHERE type='table' AND name IN (?,?)", DUEL_ROOM_TABLES[0].name, PUBLIC_ROOM_TABLES[0].name).toArray().map(row => row.name));
    lazyPresent.set(storage, names);
  }
  return names.has(name);
}
export function forgetLinkTables(storage: DurableObjectStorage): void { lazyPresent.delete(storage); }
/** The other pair's copy alone (duels/their-run.ts). */
export const DUEL_RUN_TABLES: readonly LazyTable[] = Object.freeze([DUEL_ROOM_TABLES[1]]);
/** Whether a sqlite_master row is one of `tables` in its exact form. */
export function isLazyTable(tables: readonly LazyTable[], row: { name: string; sql: string }): boolean {
  return tables.some(table => table.name === row.name && table.schema === row.sql);
}

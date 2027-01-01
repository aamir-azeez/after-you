import { ApiError, HASH_PATTERN, text } from "../protocol";
import { parseLine } from "./quick-chat";

/**
 * The face a player picked at the end of a run, sent with that turn. Presentation
 * only: never part of a recording, its hash, a checkpoint, a receipt or replay
 * bytes. (The preset pair reactions in reactions.ts are a different feature.)
 *
 * The table is created by the first turn that carries a face, inside that turn's
 * transaction, so every other room's storage is unchanged. It is keyed by turn id
 * and keeps the recording hash and the player, so offload stubs, replay transfer
 * and forks leave it alone, leaving a finished room erases the leaver's rows, and
 * the full room erase drops it. Operator snapshots leave it out and a restore
 * clears it, as with turn_tries.
 *
 * Faces come in three kinds. The everyday faces (BASE_FACES) are everyone's. The pack faces
 * (PACK_FACES) came in reaction packs and now also sell one at a time; the single faces
 * (SINGLE_FACES) sell one at a time only (pollen/catalog.json items in the "reaction" slot). Only a
 * player who owns a face may send it (v2/face-packs.ts checks a turn against the owned faces its
 * Player call brings). A phone is sent only the faces its FACE_PACKS_HEADER version draws:
 * version 2 every face, version 1 the pack faces with each single face as its everyday face
 * (SINGLE_FALLBACK), and a phone without the header every face as an everyday face (PACK_FALLBACK
 * too), so an older build still shows a face where it would otherwise drop a whole run reaction track.
 */
export const BASE_FACES = ["happy", "squeeze", "surprised", "sad", "annoyed", "angry", "sleepy", "knocked_out", "heart"] as const;
export const PACK_FACES = ["heart_eyes", "proud", "wink", "wow", "crying", "dizzy"] as const;
/** The faces sold one at a time only (game content/cosmetics/faces.gd), in shop order. */
export const SINGLE_FACES = ["aww", "shy", "huh", "please", "touched", "lucky", "giggle", "curious", "nervous", "drowsy", "gasp", "peekaboo", "yay", "smitten", "starry", "flower"] as const;
export const FACES = [...BASE_FACES, ...PACK_FACES, ...SINGLE_FACES] as const;
export type BaseFace = typeof BASE_FACES[number];
export type PackFace = typeof PACK_FACES[number];
export type SingleFace = typeof SINGLE_FACES[number];
export type Face = typeof FACES[number];
/** The everyday face a phone without FACE_PACKS_HEADER is shown for each pack face. */
export const PACK_FALLBACK: Readonly<Record<PackFace, BaseFace>> = { heart_eyes: "heart", proud: "happy", wink: "happy", wow: "surprised", crying: "sad", dizzy: "knocked_out" };
/** The everyday face a phone below FACE_SINGLES_VERSION is shown for each single face. */
export const SINGLE_FALLBACK: Readonly<Record<SingleFace, BaseFace>> = { aww: "heart", shy: "happy", huh: "surprised", please: "sad", touched: "sad", lucky: "happy",
  giggle: "happy", curious: "surprised", nervous: "surprised", drowsy: "sleepy", gasp: "surprised", peekaboo: "squeeze", yay: "happy", smitten: "heart", starry: "happy", flower: "happy" };
/**
 * Sent by phones that draw pack faces ("1") or every face ("2"), beside END_REACTIONS_HEADER and RUN_REACTIONS_HEADER;
 * GET /v2/capabilities then answers face_packs_version, the version this server serves that phone (v2/face-packs.ts).
 * Version 1 stays exactly as shipped apps read it: they check for 1.
 */
export const FACE_PACKS_HEADER = "X-AfterYou-Face-Packs";
export const FACE_PACKS_VERSION = 1;
export const FACE_SINGLES_VERSION = 2;
/** What a phone draws: 0 everyday faces only, 1 pack faces too, 2 every face. */
export type FaceVersion = 0 | 1 | 2;
/** The version a phone asks for, 0 without the header. */
export function facePacksVersion(request: Request): FaceVersion {
  const asked = request.headers.get(FACE_PACKS_HEADER);
  return asked === "2" ? 2 : asked === "1" ? 1 : 0;
}
export function facePacksWanted(request: Request): boolean { return facePacksVersion(request) > 0; }
export function isPackFace(face: string): face is PackFace { return (PACK_FACES as readonly string[]).includes(face); }
export function isSingleFace(face: string): face is SingleFace { return (SINGLE_FACES as readonly string[]).includes(face); }
export function isBaseFace(face: string): face is BaseFace { return (BASE_FACES as readonly string[]).includes(face); }
/** The face as a phone drawing `version` should see it. */
export function shownFace(face: Face, version: FaceVersion): Face {
  if (version >= FACE_SINGLES_VERSION) return face;
  if (isSingleFace(face)) return SINGLE_FALLBACK[face];
  return version >= FACE_PACKS_VERSION || !isPackFace(face) ? face : PACK_FALLBACK[face];
}

const schemaFor = (faces: readonly string[]) =>
  `CREATE TABLE end_reactions (turn_id TEXT PRIMARY KEY, recording_hash TEXT NOT NULL, player_id TEXT NOT NULL, face TEXT NOT NULL CHECK(face IN (${faces.map(face => `'${face}'`).join(",")})))`;
/** Today's table: no face list, faces are checked in code (parseEndReaction), so a new face never rebuilds it again. */
export const END_REACTIONS = { name: "end_reactions", schema: "CREATE TABLE end_reactions (turn_id TEXT PRIMARY KEY, recording_hash TEXT NOT NULL, player_id TEXT NOT NULL, face TEXT NOT NULL)" } as const;
/**
 * The tables rooms made before: everyday faces only, then everyday and pack faces. A room is still made with the
 * narrowest one that holds its faces, so older code can read it (a rollback): everyday faces keep the first, a pack
 * face the second, and only a single face takes today's. A face the table's list lacks rebuilds it once, inside that
 * turn's transaction (recordEndReaction), copying at most MAX_ROWS rows. Snapshot checks accept all three (isEndReactionsTable).
 */
export const LEGACY_SCHEMAS: readonly string[] = [schemaFor(BASE_FACES), schemaFor([...BASE_FACES, ...PACK_FACES])];
/** The schemas from narrowest to widest. */
/**
 * The table of a room that holds a quick chat line (v2/quick-chat.ts): one more nullable column, and the face nullable
 * too, so a turn may carry a line alone. Only a turn with a line makes or widens a table to it; every other room keeps
 * the schema it had, and older rows copy across with no line.
 */
export const END_REACTIONS_LINE = { name: "end_reactions", schema: "CREATE TABLE end_reactions (turn_id TEXT PRIMARY KEY, recording_hash TEXT NOT NULL, player_id TEXT NOT NULL, face TEXT, line TEXT)" } as const;
const LINE_RANK = 3;
const SCHEMAS: readonly string[] = [...LEGACY_SCHEMAS, END_REACTIONS.schema, END_REACTIONS_LINE.schema];
/** The narrowest schema that holds `face` (and a line, which needs the last). */
const rank = (face: Face | undefined, line: string | undefined): number => line !== undefined ? LINE_RANK : isSingleFace(face as Face) ? 2 : isPackFace(face as string) ? 1 : 0;
/** A room holds at most 128 turns (room.ts MAX_TURNS); one more row proves the bound. */
const MAX_ROWS = 129;
/** Sent on GET /v2/capabilities, a room read and a turn by clients that send and read faces. */
export const END_REACTIONS_HEADER = "X-AfterYou-End-Reactions";
/** What a room read or a turn reply carries for such a client: every face by recording hash, and the friend's latest. */
export type EndReactionsView = { schema_version: 1; faces: Record<string, Face>; partner?: Face; partner_line?: string };
/** The list Replays reads (GET .../end-reactions). */
export type EndReactionsList = { schema_version: 1; faces: Record<string, Face> };

export function endReactionsWanted(request: Request): boolean { return request.headers.get(END_REACTIONS_HEADER) === "1"; }

/** The optional field a turn body may carry, for the exact-key check. */
export function endReactionField(body: Record<string, unknown>): string[] { return body.end_reaction === undefined ? [] : ["end_reaction"]; }

/** A sent face, or undefined when the body has none. */
export function parseEndReaction(body: Record<string, unknown>): Face | undefined {
  if (body.end_reaction === undefined) return undefined;
  if (typeof body.end_reaction !== "string" || !(FACES as readonly string[]).includes(body.end_reaction)) throw new ApiError(400, "invalid_end_reaction");
  return body.end_reaction as Face;
}

/** The optional end-of-turn line a turn body may carry, for the exact-key check. */
export function endLineField(body: Record<string, unknown>): string[] { return body.end_line === undefined ? [] : ["end_line"]; }
/**
 * A sent line ("id" or "id:step", v2/quick-chat.ts parseLine), or undefined when the body has none. A value the table
 * does not allow is dropped, never a reason to lose the turn (the line is only a greeting beside the face).
 */
export function parseEndLine(body: Record<string, unknown>): string | undefined {
  return parseLine(body.end_line) === null ? undefined : body.end_line as string;
}

/**
 * Whether the table exists, looked up once per room instance: every inbox
 * projection asks for the friend's face, so a room without faces must read no
 * more rows than before. A write or drop forgets the answer instead of setting
 * it, so a transaction that rolls back can never leave it wrong.
 */
const tables = new WeakMap<DurableObjectStorage, { line: boolean } | false>();
function look(storage: DurableObjectStorage): { line: boolean } | false {
  let known = tables.get(storage);
  if (known === undefined) {
    const row = storage.sql.exec<{ sql: string }>("SELECT sql FROM sqlite_master WHERE type='table' AND name='end_reactions'").toArray()[0];
    known = row ? { line: row.sql === END_REACTIONS_LINE.schema } : false;
    tables.set(storage, known);
  }
  return known;
}
function present(storage: DurableObjectStorage): boolean { return look(storage) !== false; }

/** The caller owns the transaction that inserted the turn row. */
export function recordEndReaction(storage: DurableObjectStorage, turnId: string, recordingHash: string, player: string, face: Face | undefined, line?: string): void {
  if (face === undefined && line === undefined) return;
  // A room keeps the narrowest table that holds its faces, the one older code reads; a wider face upgrades it once.
  const wanted = rank(face, line);
  storage.sql.exec(SCHEMAS[wanted].replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
  if (wanted > 0) upgradeTable(storage, wanted);
  tables.delete(storage);
  const known = look(storage);
  if (known && known.line) storage.sql.exec("INSERT INTO end_reactions (turn_id,recording_hash,player_id,face,line) VALUES (?,?,?,?,?)", turnId, text(recordingHash, HASH_PATTERN), player, face ?? null, line ?? null);
  else storage.sql.exec("INSERT INTO end_reactions VALUES (?,?,?,?)", turnId, text(recordingHash, HASH_PATTERN), player, face as Face);
  tables.delete(storage);
}

/** The face and line kept under `from` again under `to`, the same turn on a new branch (room.ts copyTurns). The caller owns the transaction. */
export function copyEndReaction(storage: DurableObjectStorage, from: string, to: string): void {
  const known = look(storage); if (!known) return;
  const kept = `recording_hash,player_id,face${known.line ? ",line" : ""}`;
  storage.sql.exec(`INSERT INTO end_reactions (turn_id,${kept}) SELECT ?,${kept} FROM end_reactions WHERE turn_id=?`, to, from);
}

/** Rebuilds a narrower table with SCHEMAS[wanted], every row kept in order; a table as wide or wider stays. The caller owns the transaction. */
function upgradeTable(storage: DurableObjectStorage, wanted: number): void {
  const row = storage.sql.exec<{ sql: string }>("SELECT sql FROM sqlite_master WHERE type='table' AND name='end_reactions'").toArray()[0];
  if (!row) return;
  const held = SCHEMAS.indexOf(row.sql);
  if (held < 0) throw new Error("end_reactions_schema_unknown");
  if (held >= wanted) return;
  // Copied aside and back rather than renamed: a rename would rewrite the stored CREATE text, which
  // the exact schema checks above and in snapshot.ts compare.
  // Only a table without the line column is ever widened (held < wanted), so the four columns are all it has.
  storage.sql.exec("CREATE TABLE end_reactions_copy AS SELECT turn_id,recording_hash,player_id,face FROM end_reactions ORDER BY rowid");
  storage.sql.exec("DROP TABLE end_reactions");
  storage.sql.exec(SCHEMAS[wanted]);
  storage.sql.exec("INSERT INTO end_reactions (turn_id,recording_hash,player_id,face) SELECT turn_id,recording_hash,player_id,face FROM end_reactions_copy ORDER BY rowid");
  storage.sql.exec("DROP TABLE end_reactions_copy");
}

/** Every face the room holds, by recording hash, as a phone drawing `packs` (a FaceVersion) sees them. A room without the table reads none. */
export function endReactionsList(storage: DurableObjectStorage, packs: FaceVersion = FACE_SINGLES_VERSION): EndReactionsList {
  const faces: Record<string, Face> = {};
  if (present(storage)) {
    for (const row of storage.sql.exec<{ recording_hash: string; face: Face }>("SELECT recording_hash,face FROM end_reactions WHERE face IS NOT NULL ORDER BY rowid LIMIT ?", MAX_ROWS)) faces[row.recording_hash] = shownFace(row.face, packs);
  }
  return { schema_version: 1, faces };
}

/** The face and the quick chat line on `partner`'s latest accepted turn, each when that turn carried one. */
export function partnerEnd(storage: DurableObjectStorage, partner: string | null): { face?: Face; line?: string } {
  const known = partner === null ? false : look(storage);
  if (partner === null || !known) return {};
  const row = storage.sql.exec<{ face: Face | null; line: string | null }>(`SELECT e.face AS face, ${known.line ? "e.line" : "NULL"} AS line FROM end_reactions e WHERE e.player_id=? AND e.turn_id=(SELECT turn_id FROM turns WHERE player_id=? ORDER BY accepted_revision DESC LIMIT 1)`, partner, partner).toArray()[0];
  return { ...(row?.face ? { face: row.face } : {}), ...(row?.line ? { line: row.line } : {}) };
}
/** The face on `partner`'s latest accepted turn, when that turn carried one. */
export function partnerFace(storage: DurableObjectStorage, partner: string | null): Face | undefined { return partnerEnd(storage, partner).face; }

/**
 * A room read's or turn reply's view for `player`, whose partner is the other member (pack faces as endReactionsList shows
 * them). `chat`: the phone sent CHAT_HEADER, so the partner's line comes beside the face (`partner_line`); other shapes are unchanged.
 */
export function endReactionsView(storage: DurableObjectStorage, partner: string | null, packs: FaceVersion = FACE_SINGLES_VERSION, chat = false): EndReactionsView {
  const { face, line } = partnerEnd(storage, partner);
  return { ...endReactionsList(storage, packs), ...(face === undefined ? {} : { partner: shownFace(face, packs) }), ...(chat && line !== undefined ? { partner_line: line } : {}) };
}

/** Leaving a finished room: the leaver's faces go with their photos. The caller owns the transaction. */
export function eraseEndReactionsOf(storage: DurableObjectStorage, player: string): void {
  if (present(storage)) storage.sql.exec("DELETE FROM end_reactions WHERE player_id=?", player);
}

/** For the full room erase and a snapshot restore. */
export function clearEndReactions(storage: DurableObjectStorage): void {
  storage.sql.exec("DROP TABLE IF EXISTS end_reactions");
  tables.delete(storage);
}

/** The table as sqlite_master lists it, so snapshot schema checks can let it pass. */
export function isEndReactionsTable(row: { name: string; sql: string }): boolean {
  return row.name === END_REACTIONS.name && SCHEMAS.includes(row.sql);
}

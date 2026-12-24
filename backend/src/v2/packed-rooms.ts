import { flags, type ServerVars } from "../flags";
import { seatReaders } from "./seat-readers";

/**
 * Which rooms take packed recordings (v2/recording-codec.ts). A phone that reads them sends PACKED_HEADER; while
 * PACKED_RECORDINGS is on it is told `packed_recordings_version: 1`, and its create or join notes its seat as a
 * reader. A room whose host and guest both did is packed for good: it takes packed turns, and a read or turn reply
 * that asked says `packed_recordings: true` beside the room, which is when the phone records packed. Every other
 * room refuses a packed turn (422 packed_recording_not_allowed), so a member on an older app always reads its
 * partner's turns. Both forms of a turn are always taken in a packed room, and turning the flag off only stops new
 * rooms from becoming packed. The seats hold no player id.
 */
export const PACKED_HEADER = "X-AfterYou-Packed-Recordings";
const PACKED_SEATS = seatReaders("packed_readers");

export function packedAsked(request: Request): boolean { return request.headers.get(PACKED_HEADER) === "1"; }
/** Whether this create or join notes its seat as a reader. */
export function packedReader(request: Request, env: ServerVars): boolean { return packedAsked(request) && flags.packedRecordings(env); }
export function packedCapability(request: Request, env: ServerVars): { packed_recordings_version?: 1 } {
  return packedReader(request, env) ? { packed_recordings_version: 1 } : {};
}

export const noteReader = PACKED_SEATS.note;
export const packedRoom = PACKED_SEATS.both;

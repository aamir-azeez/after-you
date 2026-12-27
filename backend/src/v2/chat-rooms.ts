import { flags, type ServerVars } from "../flags";
import { seatReaders } from "./seat-readers";

/**
 * Which rooms take quick chat (v2/quick-chat.ts). A phone that shows lines sends CHAT_HEADER; while CHAT_ENABLED is on it
 * is told `chat_version: 1`, and its create or join notes its seat as a reader. A room whose host and guest both did is
 * a chat room for good: it takes the "chat" record key and an end-of-turn line, and a read or turn reply that asked says
 * `chat_room: true` beside the room. Every other room refuses a recording with the key (422 chat_not_allowed), so a member
 * on an older app never meets a key it cannot read. With the flag off a chat room says nothing of it and drops the
 * end-of-turn line, but still takes a turn whose recording already holds the key.
 */
export const CHAT_HEADER = "X-AfterYou-Chat";
const CHAT_SEATS = seatReaders("chat_readers");

export function chatAsked(request: Request): boolean { return request.headers.get(CHAT_HEADER) === "1"; }
/** Whether this create or join notes its seat as a reader. */
export function chatReader(request: Request, env: ServerVars): boolean { return chatAsked(request) && flags.chatEnabled(env); }
export function chatCapability(request: Request, env: ServerVars): { chat_version?: 1 } {
  return chatReader(request, env) ? { chat_version: 1 } : {};
}

export const noteChatReader = CHAT_SEATS.note;
export const noteChatSeat = CHAT_SEATS.noteOnce;
export const chatRoom = CHAT_SEATS.both;

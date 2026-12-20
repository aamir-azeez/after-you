import { describe, expect, it } from "vitest";
import { FRIEND_REQUEST_TTL_MS, MAX_INCOMING_REQUESTS, pendingRequestCount, type FriendLink } from "../src/friends";

const ME = "m".repeat(22), NOW = 1_800_000_000_000;
const peer = (index: number) => String.fromCharCode(97 + index).repeat(22);
const link = (index: number, patch: Partial<FriendLink>): FriendLink => ({ player_id: peer(index), request_id: "q".repeat(22), requested_by: peer(index), accepted: false, created_at: NOW - 1000, ...patch });

describe("pendingRequestCount", () => {
  it("counts only live requests other players sent", () => {
    const links = [link(0, {}), link(1, {}), link(2, { accepted: true }), link(3, { requested_by: ME }), link(4, { created_at: NOW - FRIEND_REQUEST_TTL_MS - 1 })];
    expect(pendingRequestCount(links, ME, NOW)).toBe(2);
    expect(pendingRequestCount([], ME, NOW)).toBe(0);
  });
  it("never passes the incoming cap", () => {
    const links = Array.from({ length: MAX_INCOMING_REQUESTS + 4 }, (_, index) => link(index, {}));
    expect(pendingRequestCount(links, ME, NOW)).toBe(MAX_INCOMING_REQUESTS);
  });
});

import { describe, expect, it } from "vitest";
import { requestLogLine, routeTemplate, shouldLog } from "../src/request-log";

const ID = "AbCdEfGhIjKlMnOpQrStUv"; // 22 chars
const HEX = "a".repeat(64);
describe("routeTemplate", () => {
  const cases: Array<[string, string]> = [
    [`/operator/players/${ID}/grant`, "/operator/players/:x/grant"],
    [`/operator/safety/reports/${HEX}/resolve`, "/operator/safety/reports/:x/resolve"],
    [`/v1/friends/${ID}`, "/v1/friends/:x"],
    [`/v1/friends/${ID}/join`, "/v1/friends/:x/join"],
    [`/v1/friend-link/SomeUser.name_1/name`, "/v1/friend-link/:x/name"],
    [`/v1/rooms/${ID}/turns`, "/v1/rooms/:x/turns"],
    [`/v2/rooms/${ID}`, "/v2/rooms/:x"],
    [`/v2/rooms/${ID}/history/12`, "/v2/rooms/:x/history/:x"],
    [`/v2/rooms/${ID}/photos/t3-0-a/delivery`, "/v2/rooms/:x/photos/:x/delivery"],
    [`/v2/rooms/${ID}/replay-transfer/manifest/ABCDEFGHIJKLMNOP`, "/v2/rooms/:x/replay-transfer/manifest/:x"],
    [`/v2/rooms/${ID}/replay-transfer/operations/ABCDEFGHIJKLMNOP`, "/v2/rooms/:x/replay-transfer/operations/:x"],
    ["/v1/pollen/turn-claims", "/v1/pollen/turn-claims"],
    ["/v1/pollen/clear-claims", "/v1/pollen/clear-claims"],
    [`/v1/queue/friend/ROOM1234`, "/v1/queue/friend/:x"],
    [`/v1/safety/blocks/${ID}`, "/v1/safety/blocks/:x"],
    [`/v1/leaderboards/turn-of-the-tide`, "/v1/leaderboards/:x"],
    ["/operator/players/lord-verity/grant", "/operator/players/:x/grant"],
    ["/operator/players/friend-Lord-Verity/grant", "/operator/players/:x/grant"],
    ["/operator/players/resolve", "/operator/players/:x"],
    ["/operator/safety/players/friends/clear-name", "/operator/safety/players/:x/clear-name"],
    ["/operator/safety/players/lord-verity/chat-record", "/operator/safety/players/:x/chat-record"],
    ["/operator/safety/players/suspicious", "/operator/safety/players/:x"],
    ["/operator/safety/players/lord-verity/public-unpause", "/operator/safety/players/:x/public-unpause"],
    ["/v1/profile/lord-verity", "/v1/profile/:x"],
    ["/v1/profile/name", "/v1/profile/:x"],
    ["/v1/profile/friend-lord-verity/friend", "/v1/profile/:x/friend"],
    ["/health", "/health"],
    ["/", "other"],
    ["/wp-admin/login", "other"],
    [`/v9/${ID}`, "other"],
  ];
  for (const [path, want] of cases) it(path, () => { expect(routeTemplate(path)).toBe(want); });
  it("never lets an id survive, even under static-looking prefixes", () => {
    for (const secret of [ID, HEX, "ROOM1234", "SomeUser.name_1", "t3-0-a", "ABCDEFGHIJKLMNOP", "turn-of-the-tide"]) {
      for (const path of [`/v1/friends/${secret}`, `/v2/rooms/${secret}/turns`, `/operator/players/${secret}/grant`, `/v1/duels/public/${secret}`]) {
        expect(routeTemplate(path)).not.toContain(secret);
      }
    }
  });
  it("never lets a username or friend code survive, even one spelling a static word", () => {
    for (const name of ["lord-verity", "friend-lord-verity", "Friend-Lord-Verity", "name", "username", "queue", "resolve", "friends", "grant", "me"]) {
      for (const path of [`/operator/players/${name}/grant`, `/operator/safety/players/${name}/clear-name`, `/operator/safety/players/${name}/public-unpause`, `/v1/profile/${name}`, `/v1/profile/${name}/friend`, `/v1/friend-link/${name}/name`]) {
        expect(routeTemplate(path).split("/")[path.split("/").indexOf(name)], path).toBe(":x");
      }
    }
  });
  it("builds a line with only m, p, s, c, ms", () => {
    expect(requestLogLine("post", `/v1/rooms/${ID}/turns`, 401, "invalid_auth", 7)).toEqual({ m: "POST", p: "/v1/rooms/:x/turns", s: 401, c: "invalid_auth", ms: 7 });
    expect(requestLogLine("GET", "/health", 200, undefined, 1)).toEqual({ m: "GET", p: "/health", s: 200, ms: 1 });
  });
  it("logs every error and about 5% of successes", () => {
    for (const status of [400, 401, 404, 429, 500, 503]) expect(shouldLog(status, 0.99)).toBe(true);
    for (const status of [200, 204, 302]) { expect(shouldLog(status, 0.04)).toBe(true); expect(shouldLog(status, 0.05)).toBe(false); expect(shouldLog(status, 0.9)).toBe(false); }
  });
});

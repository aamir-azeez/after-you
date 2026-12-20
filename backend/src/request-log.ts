// Privacy-safe request log line. Only method, a fixed route template, status, error code and duration leave the Worker:
// never ids, refs, room or invite codes, usernames, tokens, headers, IPs, bodies or query strings.
const STATIC_SEGMENTS: ReadonlySet<string> = new Set([
  "v1", "v2", "operator", "health", "app-status", "duels", "public", "challenge", "ghost", "party", "invite", "list", "all", "me",
  "entitlement", "friends", "accept", "request", "share", "join", "notifications", "identity", "deletion-ack", "recover",
  "invitations", "resolve", "leaderboards", "post", "live", "photo-transfer", "read", "restore-ack", "sessions", "operations", "entries",
  "platform", "link", "restore", "unlink", "pollen", "bundle-claims", "clear-claims", "equip", "history", "spend", "turn-claims", "claims",
  "presence", "profile", "name", "photos", "username", "photo-gate", "photo-operations", "room-inbox", "rooms", "queue", "duel", "friend",
  "safety", "block", "blocks", "config", "report", "reports", "terms", "social", "inbox", "publication", "tester", "full-journey-off",
  "capabilities", "categories", "registration", "players", "grant", "clear-name", "public-unpause", "purge-resolved", "purge", "resolve",
  "remove-photo", "turns", "fork", "advance", "collection", "reactions", "redo", "leave", "pairs", "tries", "end-reactions", "hard-reset",
  "hard", "reaction-operations", "delivery", "ack", "replay-transfer", "manifest", "turn-copies", "want", "friend-link",
  "chat", "chat-record", "age", "ready", "uphold", "lift", "restrict", "age-reset",
]);
/** The segment right after one of these can be a username or a friend code, so it is ":x" even when it spells a static word ("name", "resolve", "friends"). */
const NAMED_PARENTS: ReadonlySet<string> = new Set(["players", "friend-link", "profile"]);
/** Maps a request path to a fixed template: known static words stay, every other segment becomes ":x". Odd shapes become "other". */
export function routeTemplate(path: string): string {
  if (path.length > 300 || !path.startsWith("/")) return "other";
  const parts = path.split("/").slice(1);
  if (parts.length > 8) return "other";
  const out = parts.map((part, i) => (part === "" ? "" : STATIC_SEGMENTS.has(part) && part.length <= 20 && !NAMED_PARENTS.has(parts[i - 1] ?? "") ? part : ":x"));
  // A static word that follows nothing recognisable is still safe; the first segment must be a known root or the path is unknown.
  if (!["v1", "v2", "operator", "health"].includes(parts[0] ?? "")) return "other";
  return "/" + out.join("/");
}
export function requestLogLine(method: string, path: string, status: number, code: string | undefined, ms: number) {
  return { m: method.slice(0, 7).toUpperCase(), p: routeTemplate(path), s: status, ...(code ? { c: code } : {}), ms };
}
/** Every error (status >= 400) is logged; successes and redirects only at this share. */
export const SUCCESS_LOG_SHARE = 0.05;
export function shouldLog(status: number, random: number): boolean { return status >= 400 || random < SUCCESS_LOG_SHARE; }

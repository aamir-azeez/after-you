import { foldName } from "./name-filter";

/**
 * The text checks for typed chat (typed-chat-routes.ts), in the order a message meets them:
 * - cleanChatText: the text as stored. NFC; control characters read as spaces; format characters (zero width, joiners,
 *   direction marks) removed, so they can neither hide a word nor reorder what the partner sees; at most two marks on a
 *   letter; spaces collapsed and trimmed; 1 to MAX_CHAT_CHARS code points.
 * - the word check is name-filter.ts blockedName, called by the route; chat has no word list or engine of its own. When
 *   the list secret is missing the route refuses typed messages with 503 name_filter_unavailable (calm retry, quick chat
 *   unaffected); here foldName works from the rules file alone, so strictHit needs no list.
 * - strictHit: "contact" (all chats): links, domains, "@", emails, typed share codes, outside app names and 4 or more digits
 *   or number words in one message (short numbers are fine, "level 3"); the room also counts numbers over the author's last
 *   two messages. Each is a filter hit. "ask" (strangers only): asks for contact or meeting ("add me", "how old"),
 *   refused with no strike.
 * Cost: a few linear passes over at most 120 code points; the word filter's patterns are compiled once per isolate and it reads at most MAX_INPUT (256) characters.
 */
export const MAX_CHAT_CHARS = 120;
export type StrictHit = "ask" | "contact";

/** The text as stored and shown, or null when it is empty or too long. */
export function cleanChatText(raw: unknown): string | null {
  if (typeof raw !== "string" || raw.length > 8 * MAX_CHAT_CHARS) return null;
  const text = raw.normalize("NFC").replace(/[\p{Cc}\u2028\u2029]/gu, " ").replace(/[\p{Cf}\p{Co}\p{Cs}\p{Cn}]/gu, "")
    .replace(/(\P{M}\p{M}{0,2})\p{M}+/gu, "$1").replace(/\s+/gu, " ").trim();
  const length = [...text].length;
  return length >= 1 && length <= MAX_CHAT_CHARS ? text : null;
}

/** Longest first, so a count reads "seventeen" as one word. */
const NUMBER_WORDS = "seventeen|thirteen|fourteen|eighteen|nineteen|fifteen|sixteen|thousand|hundred|eleven|twelve|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|zero|three|seven|eight|four|five|nine|one|two|six|ten";
const NUMBER_RUN = new RegExp(`^(?:${NUMBER_WORDS})+$`, "u");
const NUMBER_ONE = new RegExp(NUMBER_WORDS, "gu");
/** Outside apps and mail, matched anywhere in the letters run together ("snap chat", "d i s c o r d"). */
const APPS_JOINED = /snapchat|instagram|tiktok|discord|whatsapp|telegram|skype|facebook|facetime|twitter|youtube|roblox|hotmail|outlook|yahoo|protonmail|kakaotalk|linktree|gamertag|reddit|onlyfans/u;
/** Outside apps and contact words that are too short or too common to match inside other words: whole words only. */
const APPS_WORDS = new Set(["insta", "ig", "fb", "yt", "psn", "kik", "xbox", "twitch", "wechat", "viber", "email", "gmail", "icloud", "http", "https", "www", "com"]);
/** Everyday words that also name an app or a way to reach someone ("oh snap", "kettle steam"): refused to strangers with no strike. */
const ASK_WORDS = new Set(["snap", "mail", "steam", "dm", "dms", "pm", "signal", "gram", "handle"]);
/** Domains written out: "site.com" (no spaces round the dot, so "for me. me too" stays), "site dot com", "site (dot) com". */
const DOMAIN = /[a-z0-9](?:\.|\s*\bdot\b\s*|\s*\(dot\)\s*|\s*\[dot\]\s*)(?:com|net|org|io|gg|me|co|ly|app|xyz|tv|uk|us|ca|de|link|site|online|info|biz)\b/u;
/** The same with spaces round the dot ("site . net"), for the endings that are not everyday words ("well played. gg" is game talk). */
const DOMAIN_SPACED = /[a-z0-9]\s*\.\s*(?:com|net|org|io|ly|xyz|tv|biz|info)\b/u;
/** Digits and symbols read as the letters they stand for ("d1sc0rd", "$napchat", "d!scord"), for the app names only. */
const SWAPS: Record<string, string> = { "0": "o", "1": "i", "!": "i", "|": "i", "3": "e", "4": "a", "@": "a", "5": "s", "$": "s", "7": "t", "+": "t", "8": "b", "9": "g" };
/** Typed share codes (friend-<id>, room-<code>). */
const SHARE_CODE = /\b(?:friend|room)\s*[-_]\s*[a-z0-9_]/u;
/** Asks for contact, age or place, as whole phrases of the folded text. */
const ASKS = /\b(?:add me|add my|follow me|my tag|gamer tag|my handle|my user|text me|call me|dm me|pm me|msg me|message me|snap me|my number|your number|phone|cell|username|user name|my name is|real name|address|where do you live|where you live|where u live|what school|which school|how old|ur age|your age|asl|irl|in real life|meet up|meetup|private chat|another app|other app)\b/u;
/** Phone, mail and message symbols, before folding. */
const CONTACT_SYMBOLS = /[\u260E\u260F\u{1F4DE}\u{1F4F1}\u{1F4F2}\u{1F4E7}\u2709\u{1F4E8}\u{1F4E9}\u{1F4EB}\u{1F4EC}\u{1F4ED}\u{1F4EE}\u{1F4F3}\u{1F4F4}\u{1F4DF}\u{1F4E0}]/u;

/** Words split at anything that is not a letter, with runs of single letters ("f i v e") joined into one. */
function words(folded: string): string[] {
  const out: string[] = [];
  let run = "";
  for (const part of folded.split(/[^\p{L}]+/u)) {
    if (part.length === 0) continue;
    if ([...part].length === 1) { run += part; continue; }
    if (run.length > 0) { out.push(run); run = ""; }
    out.push(part);
  }
  if (run.length > 0) out.push(run);
  return out;
}

/** Digits plus number words that read as a phone number: this many in one message. */
export const PHONE_DIGITS = 4;
/**
 * Why a message is refused, or null when it may go. The strongest reason wins.
 * Everywhere (friends and strangers, all ages): "contact" is a link, a domain, "@", an email, a typed share code, an
 * outside app name, or PHONE_DIGITS or more digits and number words together, however they are split ("5 5 5-1 2").
 * Short numbers (up to 3) are fine for everyone ("level 3"). Only strangers also get "ask" (asks for contact or age).
 * `phone` false leaves the digit count out, for text joined from older messages (the room counts numbers over a
 * shorter window, TYPED_NUMBER_MS).
 */
export function strictHit(text: string, tier: "strangers" | "friends" = "strangers", phone = true): StrictHit | null {
  const folded = foldName(text);
  const parts = words(folded), joined = parts.join("");
  const swappedJoined = words([...folded].map(c => SWAPS[c] ?? c).join("")).join("");
  if (folded.includes("@") || DOMAIN.test(folded) || DOMAIN_SPACED.test(folded) || SHARE_CODE.test(folded) || APPS_JOINED.test(joined) || APPS_JOINED.test(swappedJoined) || parts.some(word => APPS_WORDS.has(word)) || (phone && phoneLike(text))) return "contact";
  if (tier === "friends") return null;
  // Two words that make an app name together ("ins ta", "x box") are refused with no strike: "we chat" is also plain talk.
  const paired = parts.some((word, i) => i > 0 && APPS_WORDS.has(parts[i - 1] + word));
  if (paired || CONTACT_SYMBOLS.test(text) || parts.some(word => ASK_WORDS.has(word)) || ASKS.test(parts.join(" "))) return "ask";
  return null;
}

/** What kind of contact a refused message tried to share (the suspicion record, safety.ts), never the text itself. */
export type ContactKind = "phone" | "link" | "email" | "handle" | "app" | "other";
const EMAIL_JOINED = /hotmail|outlook|yahoo|protonmail|gmail|icloud|email/u;
const LINK_WORDS = new Set(["http", "https", "www", "com"]);
/** Digits plus number words in one message: PHONE_DIGITS or more reads as a phone number. */
export function phoneLike(text: string): boolean {
  const folded = foldName(text);
  let count = [...text.normalize("NFKD")].filter(c => /\p{N}/u.test(c)).length;
  for (const word of words(folded)) if (NUMBER_RUN.test(word)) count += word.match(NUMBER_ONE)?.length ?? 0;
  return count >= PHONE_DIGITS;
}
/** The kind of a message the strict filter called "contact" ("other" for one that only reads as contact joined with earlier pieces). */
export function contactKind(text: string): ContactKind {
  const folded = foldName(text), parts = words(folded), joined = parts.join("");
  const swappedJoined = words([...folded].map(c => SWAPS[c] ?? c).join("")).join("");
  if (/[a-z0-9]@[a-z0-9]/u.test(folded) || EMAIL_JOINED.test(joined) || EMAIL_JOINED.test(swappedJoined)) return "email";
  if (DOMAIN.test(folded) || DOMAIN_SPACED.test(folded) || SHARE_CODE.test(folded) || parts.some(word => LINK_WORDS.has(word))) return "link";
  if (folded.includes("@")) return "handle";
  if (APPS_JOINED.test(joined) || APPS_JOINED.test(swappedJoined) || parts.some(word => APPS_WORDS.has(word))) return "app";
  return phoneLike(text) ? "phone" : "other";
}

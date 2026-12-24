import { env } from "cloudflare:workers";

/**
 * Loaded before every suite (vitest.config.ts): suites make many identities from the same few test addresses, so the
 * identity limit (src/limits.ts limitIdentity) is open here. limits.test.ts pins it with its own limiters and the
 * binding's own number.
 */
export const realIdentityLimiter = env.IDENTITY_LIMITER;
env.IDENTITY_LIMITER = { limit: () => Promise.resolve({ success: true }) };

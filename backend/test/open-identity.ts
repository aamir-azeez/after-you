import { env } from "cloudflare:workers";

/**
 * Loaded before every suite (vitest.config.ts): suites make many identities from the same few test addresses, so the
 * identity limit (src/limits.ts limitIdentity, 5 a minute per address) is open here. limits.test.ts pins it with its
 * own limiter.
 */
const limiter = env.TESTER_CODE_LIMITER;
env.TESTER_CODE_LIMITER = { limit: options => options.key.startsWith("identity-ip:") ? Promise.resolve({ success: true }) : limiter.limit(options) };

import { readFileSync } from "node:fs";
import { cloudflareTest } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

/**
 * The word filter's words are secrets (src/name-filter.ts), so the tests load a made-up list as the same bindings,
 * one per piece. NAME_FILTER_PIECES_FILE points at another file of the same shape (the owner's check of the real list;
 * the vectors in test/fixtures only hold for the made-up one).
 */
const pieces: object[] = JSON.parse(readFileSync(process.env.NAME_FILTER_PIECES_FILE ?? "test/fixtures/name-filter-pieces.json", "utf8")).pieces;
const bindings = Object.fromEntries(pieces.map((piece, index) => [`NAME_FILTER_${index + 1}`, JSON.stringify(piece)]));

// AI is a remote-only binding; the tests never open a remote proxy session (they pass AI: undefined or a fake), so no Cloudflare login is needed.
export default defineConfig({
  plugins: [cloudflareTest({ wrangler: { configPath: "./wrangler.jsonc" }, miniflare: { bindings }, remoteBindings: false })],
  test: { include: ["test/**/*.test.ts"], setupFiles: ["test/open-identity.ts"], testTimeout: 15000 }
});

#!/usr/bin/env node
// The leaderboard replay job's network steps (.github/workflows/leaderboard-check.yml).
//   node scripts/leaderboard-check.mjs pull <base-url> <pending.json>
//   node scripts/leaderboard-check.mjs push <base-url> <verdicts.json> <pending.json>
//   node scripts/leaderboard-check.mjs queues <base-url>
// queues asks for the match queues' sweep (refunds, settles and matches no request took up), one mode a call; it does
// not depend on leaderboards being on, and never fails the job.
// The credential comes only from the LEADERBOARD_JOB_TOKEN environment variable
// and is never printed. pull exits 0 and writes no entries when the server says
// leaderboards are off (503 leaderboards_disabled), so the job then does nothing.
// Godot (tests/leaderboard_replay_job.gd) does the checking in between. It
// writes its verdicts file after every run, in the pending order; when it
// stopped early, push sends the first run without a verdict to a person
// ("no_verdict") and leaves the rest for the next hour, so one run that
// crashes the engine can never stall the job.
import { readFile, writeFile } from "node:fs/promises";

const [mode, base, file, pendingFile] = process.argv.slice(2);
const token = process.env.LEADERBOARD_JOB_TOKEN ?? "";
if (!["pull", "push", "queues"].includes(mode) || !/^https:\/\/[a-z0-9.-]+$/.test(base ?? "") || (mode !== "queues" && !file)) {
  console.error("usage: leaderboard-check.mjs pull|push https://<worker host> <file> | queues https://<worker host>");
  process.exit(2);
}
if (!/^[A-Za-z0-9_-]{43}$/.test(token)) {
  console.error("LEADERBOARD_JOB_TOKEN is missing or malformed; nothing to do.");
  process.exit(mode === "push" ? 2 : 0);
}

async function post(action, body) {
  const response = await fetch(`${base}/operator/leaderboards/${action}`, {
    method: "POST", headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` }, body: JSON.stringify(body),
    signal: AbortSignal.timeout(120_000)
  });
  const text = await response.text();
  let parsed = null;
  try { parsed = JSON.parse(text); } catch { parsed = null; }
  return { status: response.status, body: parsed };
}

if (mode === "queues") {
  for (const queue of ["duel", "friend"]) {
    try {
      const answer = await post("queues", { schema_version: 1, mode: queue });
      console.log(`Queue sweep ${queue}: HTTP ${answer.status}`);
    } catch (error) { console.log(`Queue sweep ${queue} failed: ${error?.name ?? "error"}`); }
  }
} else if (mode === "pull") {
  const answer = await post("pending", { schema_version: 1 });
  if (answer.status === 503 && answer.body?.error?.code === "leaderboards_disabled") {
    await writeFile(file, JSON.stringify({ schema_version: 1, entries: [] }));
    console.log("Leaderboards are off on the server; nothing to check.");
    process.exit(0);
  }
  if (answer.status !== 200 || !Array.isArray(answer.body?.entries)) { console.error(`pending: HTTP ${answer.status} ${answer.body?.error?.code ?? ""}`); process.exit(1); }
  await writeFile(file, JSON.stringify(answer.body));
  console.log(`Runs to check: ${answer.body.entries.length}`);
} else {
  let verdicts;
  try { verdicts = JSON.parse(await readFile(file, "utf8")); } catch { verdicts = null; }
  if (verdicts?.schema_version !== 1 || !Array.isArray(verdicts.verdicts)) { console.error("verdicts file is missing or malformed"); process.exit(1); }
  if (pendingFile) {
    const pending = JSON.parse(await readFile(pendingFile, "utf8"));
    const done = new Set(verdicts.verdicts.map(item => item.entry_id));
    const stalled = (pending.entries ?? []).find(entry => !done.has(entry.entry_id));
    if (stalled) {
      verdicts.verdicts.push({ board: stalled.board, entry_id: stalled.entry_id, proof_hash: stalled.proof_hash, valid: false, measured_ticks: 0, reason: "no_verdict" });
      console.log("The check stopped early; the run it stopped on goes to a person.");
    }
  }
  for (let start = 0; start < verdicts.verdicts.length; start += 64) {
    const answer = await post("verdicts", { schema_version: 1, verdicts: verdicts.verdicts.slice(start, start + 64) });
    if (answer.status !== 200) { console.error(`verdicts: HTTP ${answer.status} ${answer.body?.error?.code ?? ""}`); process.exit(1); }
    console.log(`Verdicts posted: ${Math.min(start + 64, verdicts.verdicts.length)}; ranked now: ${answer.body.ranked.length}`);
  }
  if (!verdicts.verdicts.length) console.log("No verdicts to post.");
}

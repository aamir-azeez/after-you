import { ApiError, boundedJson, isObject, unwrap } from "../protocol";
import { OPERATOR_TARGET, resolveOperatorPlayer } from "../operator-players";
import { FRUIT_PREFIX, purse } from "./currency";
import { applyLedger, inLedger, walletBalance } from "./wallet";

/** The most one call may pay of each currency (inclusive). Balances are safe integers, so this never nears an overflow. */
export const MAX_OPERATOR_GRANT = 1_000_000;
const GRANT_ID = /^[A-Za-z0-9_-]{8,64}$/;
const OPERATOR_PATH = new RegExp(`^/operator/players/(${OPERATOR_TARGET})/grant$`);
export const OPERATOR_GRANT_KIND = "operator_grant";
export const OPERATOR_GRANT_FRUIT_KIND = "fruitoperator_grant";

export type GrantInput = { grant_id: string; pollen: number; fruits: number };
export type GrantReply = { schema_version: 1; granted: boolean; balance: number; fruit_balance: number };

/**
 * Pays an operator gift into the wallet through the ledger (wallet.ts applyLedger), inside the caller's transaction.
 * Keys `operatorgrant:<id>` (Pollen) and `fruit:operatorgrant:<id>` (Fruits): a retried grant_id is already in the ledger
 * and changes nothing (granted false). A gift is not earned play, so it never adds to lifetime earned.
 */
export function operatorGrant(storage: DurableObjectStorage, input: GrantInput, now: number): GrantReply {
  const entries = [
    ...(input.pollen > 0 ? [{ key: `operatorgrant:${input.grant_id}`, kind: OPERATOR_GRANT_KIND, amount: input.pollen, earns: false as const, detail: { reason: "operator_grant" } }] : []),
    ...(input.fruits > 0 ? [{ key: `${FRUIT_PREFIX}operatorgrant:${input.grant_id}`, kind: OPERATOR_GRANT_FRUIT_KIND, amount: input.fruits, earns: false as const, detail: { reason: "operator_grant" } }] : [])
  ];
  const fresh = entries.filter(entry => !inLedger(storage, entry.key)).length > 0;
  if (fresh) applyLedger(storage, entries, now);
  return { schema_version: 1, granted: fresh, balance: walletBalance(storage, now), fruit_balance: purse(storage, "fruits").balance };
}

const amount = (value: unknown): number => {
  if (value === undefined) return 0;
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value < 0 || value > MAX_OPERATOR_GRANT) throw new ApiError(400, "invalid_grant");
  return value;
};

/** Validates a grant body: {grant_id, pollen?, fruits?}; at least one amount above 0. */
export function parseGrant(body: unknown): GrantInput {
  if (!isObject(body) || Object.keys(body).some(key => !["grant_id", "pollen", "fruits"].includes(key)) || typeof body.grant_id !== "string" || !GRANT_ID.test(body.grant_id)) throw new ApiError(400, "invalid_grant");
  const pollen = amount(body.pollen), fruits = amount(body.fruits);
  if (pollen + fruits === 0) throw new ApiError(400, "invalid_grant");
  return { grant_id: body.grant_id, pollen, fruits };
}

/** POST /operator/players/<id or username>/grant, after requireOperator. One Player request, plus one index request for a username. Null when the path is another one. */
export async function routeOperatorGrant(request: Request, path: string, env: Env): Promise<GrantReply | null> {
  const match = OPERATOR_PATH.exec(path);
  if (!match) return null;
  if (request.method !== "POST") throw new ApiError(405, "method_not_allowed");
  const input = parseGrant(await boundedJson(request, 1024));
  const player = await resolveOperatorPlayer(env, match[1]);
  return unwrap(await env.PLAYERS.getByName(player).operatorGrant(player, input));
}

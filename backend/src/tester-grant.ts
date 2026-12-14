import { isObject } from "./protocol";

/** A Full Journey grant stored on a player's identity by the retired tester-code redemption. Players who hold one keep it; nothing writes a new one. */
export type TesterGrant = { schema_version: 1; granted_at: string };
export function validTesterGrant(value: unknown): value is TesterGrant {
  if (!isObject(value) || Object.keys(value).sort().join() !== "granted_at,schema_version" || value.schema_version !== 1 || typeof value.granted_at !== "string" ||
      !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/.test(value.granted_at)) return false;
  const time = Date.parse(value.granted_at);
  return Number.isFinite(time) && new Date(time).toISOString() === value.granted_at;
}

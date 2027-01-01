import { MAX_PACKED_CHARS, PACKED_KEY } from "./recording-codec";
import { ApiError, integer } from "../protocol";
import { comfortRules } from "./chapter-types";

export const MAX_RECORDING_BYTES = 49_152;
export const MAX_CHECKPOINT_BYTES = 229_376;
export const MAX_V2_BODY_BYTES = 327_680;
/** How far (cm) from the origin any position may be: a kilometre, over seven times the farthest level. What a level has there is checked against its own floors. */
export const MAX_POSITION_CM = 100_000;
/** Where a pip or a thing stands, in whole cm: the one reader of a position a phone sends. */
export function position(value: Record<string, unknown>): { x: number; z: number; height: number } {
  return { x: integer(value.x, -MAX_POSITION_CM, MAX_POSITION_CM), z: integer(value.z, -MAX_POSITION_CM, MAX_POSITION_CM), height: integer(value.height, 0, MAX_POSITION_CM) };
}
export function exact(value: Record<string, unknown>, keys: readonly string[]): void {
  if (Object.keys(value).length !== keys.length || keys.some(key => !Object.hasOwn(value, key))) throw new ApiError(400, "unexpected_fields");
}
export function boundedValue(value: unknown, bytes: number, values = 24_000): void {
  boundedStructure(value, bytes, values);
}
export function boundedTurnValue(value: unknown, limits?: { turn_body_bytes: number; turn_body_values: number }): void {
  if (limits) { boundedStructure(value, limits.turn_body_bytes, limits.turn_body_values); return; }
  // A full second-pair physical8 proof contains four records plus the submitted
  // receiver record again. Only that versioned envelope needs the larger cap;
  // the adapter and room still independently validate the exact version/pin.
  const input = typeof value === "object" && value !== null && !Array.isArray(value) ? value as Record<string, unknown> : {};
  const r = typeof input.recording === "object" && input.recording !== null && !Array.isArray(input.recording) ? input.recording as Record<string, unknown> : {};
  const comfortReceiver = comfortRules(r.simulation_version) && (r.schema_version === 6 || r.schema_version === 7) && r.role === "b";
  boundedStructure(value, MAX_V2_BODY_BYTES, comfortReceiver ? 32_000 : 24_000);
}
function boundedStructure(value: unknown, bytes: number, maximumNodes: number): void {
  // Iterative preflight bounds untrusted proof trees before recursive JSON
  // serialization or canonical hashing. A checkpoint has at most two ancestors.
  const pending: { value: unknown; depth: number; key?: string }[] = [{ value, depth: 0 }];
  let nodes = 0;
  while (pending.length) {
    const item = pending.pop()!;
    if (++nodes > maximumNodes || item.depth > 16) throw new ApiError(413, "structure_too_large");
    if (typeof item.value === "string") {
      // A packed record's runs and checks are one string (v2/recording-codec.ts); the byte bound below still holds.
      if (item.value.length > (item.key === PACKED_KEY ? MAX_PACKED_CHARS : 512)) throw new ApiError(400, "invalid_text_length");
    } else if (typeof item.value === "number") {
      if (!Number.isSafeInteger(item.value)) throw new ApiError(400, "invalid_integer");
    } else if (typeof item.value === "object" && item.value !== null) {
      for (const [key, child] of Object.entries(item.value)) {
        if (key.length > 80) throw new ApiError(400, "invalid_field_name");
        pending.push({ value: child, depth: item.depth + 1, key });
        if (pending.length > maximumNodes) throw new ApiError(413, "structure_too_large");
      }
    } else if (item.value !== null && typeof item.value !== "boolean") throw new ApiError(400, "invalid_json_value");
  }
  if (new TextEncoder().encode(JSON.stringify(value)).byteLength > bytes) throw new ApiError(413, "value_too_large");
}

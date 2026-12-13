import { bearerDigest } from "./http";
import { ApiError, boundedJson, object, unwrap } from "./protocol";
import { exact } from "./v2/protocol";

/** GET and PUT /v1/profile/photos, after auth(): the player's Photos switch (Player.photosSetting). One Player request. */
export async function routePhotosSetting(request: Request, playerId: string, env: Env): Promise<{ schema_version: 1; on: boolean }> {
  const player = env.PLAYERS.getByName(playerId), digest = await bearerDigest(request);
  if (request.method === "GET") return unwrap(await player.photosSetting(playerId, digest));
  if (request.method !== "PUT") throw new ApiError(405, "method_not_allowed");
  const input = object(await boundedJson(request, 256)); exact(input, ["schema_version", "on"]);
  if (input.schema_version !== 1 || typeof input.on !== "boolean") throw new ApiError(400, "invalid_photos_setting");
  return unwrap(await player.photosSetting(playerId, digest, input.on));
}

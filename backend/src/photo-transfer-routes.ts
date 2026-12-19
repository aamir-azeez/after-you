import { ApiError, boundedJson, IDEMPOTENCY_PATTERN, text, unwrap } from "./protocol";
import { json, bearerDigest } from "./http";
import { flags } from "./flags";
import { TRANSFER_BODY_BYTES } from "./photo-transfer";
import { limitPhotoTransfer } from "./limits";

/** Authenticated account-only transfer; no room read/share or gameplay mutation. */
export async function routePhotoTransfer(request: Request, path: string, owner: string, env: Env): Promise<Response> {
  const upload = path === "/v1/photo-transfer/sessions" || /^\/v1\/photo-transfer\/[^/]+\/entries$/.test(path);
  if (upload && (!flags.photoTransfer(env) || flags.photoPurge(env))) throw new ApiError(503, "photo_transfer_disabled");
  // Paused (off, not retired): inventory, reads, restore acknowledgements and receipts are refused too; stored data is kept as is.
  // Retired (PHOTO_PURGE_ENABLED) keeps its own answers: every transfer reads as removed.
  if (!flags.photoTransfer(env) && !flags.photoPurge(env)) throw new ApiError(503, "photo_transfer_disabled");
  await limitPhotoTransfer(env, owner, path === "/v1/photo-transfer/restore-ack");
  const device = await bearerDigest(request), transfer = env.PHOTO_TRANSFERS.getByName(owner);
  let value: unknown;
  if (path === "/v1/photo-transfer" && request.method === "GET") value = unwrap(await transfer.inventory(owner, device));
  else if (path === "/v1/photo-transfer/sessions" && request.method === "POST") value = unwrap(await transfer.start(owner, device, await boundedJson(request, 4096)));
  else if (path === "/v1/photo-transfer/read" && request.method === "POST") value = unwrap(await transfer.read(owner, device, await boundedJson(request, 8192)));
  else if (path === "/v1/photo-transfer/restore-ack" && request.method === "POST") value = unwrap(await transfer.acknowledge(owner, device, await boundedJson(request, 8192)));
  else {
    const operation = path.match(/^\/v1\/photo-transfer\/operations\/([a-zA-Z0-9_-]{8,80})$/);
    const entries = path.match(/^\/v1\/photo-transfer\/([a-zA-Z0-9_-]{8,80})\/entries$/);
    if (operation && request.method === "GET") value = unwrap(await transfer.operation(owner, device, text(operation[1], IDEMPOTENCY_PATTERN)));
    else if (entries && request.method === "POST") value = unwrap(await transfer.upload(owner, device, text(entries[1], IDEMPOTENCY_PATTERN), await boundedJson(request, TRANSFER_BODY_BYTES)));
    else throw new ApiError(404, "not_found");
  }
  return json(value);
}

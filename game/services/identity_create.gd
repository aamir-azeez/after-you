extends RefCounted
## Makes a new friend code: asks the server, keeps the answer in secure storage and only then signs `api` in with it. No name,
## sign-in or terms are part of it. Main (main.gd _create_identity) and a solo level (presentation/level_account.gd) share this;
## whether one may be made is theirs to check first.
const NOT_STORED := "identity_not_stored"

## `keep` (value) -> {"ok"} writes the secret "player_identity" and waits for it. Returns the server's reply, ok once kept.
static func make(api: Node, keep: Callable) -> Dictionary:
	var response: Dictionary = await api.request_json(HTTPClient.METHOD_POST, "/v1/identity")
	if not response.ok: return response
	var persisted: Dictionary = await keep.call(JSON.stringify(response.data))
	if not persisted.ok: return {"ok": false, "code": NOT_STORED, "status": 200, "retry_helps": false}
	api.player_id = str(response.data.player_id)
	api.device_token = str(response.data.device_token)
	return response

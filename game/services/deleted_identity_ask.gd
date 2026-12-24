extends RefCounted
## The player asked to delete the account with a credential the server had just accepted, and the answer may still be
## out. The server remembers a finished deletion for a while only (backend/src/safety.ts ERASURE_RECEIPT_DAYS), so a
## later retry can be refused as if the account had never been there. The same refusal comes when the account moved to
## another phone, and this phone can't tell which: it clears its own copy, says nothing about the account, and leaves
## the Saved Games, which a living account still uses.
const Photos = preload("res://services/deleted_identity_photo_cleanup.gd")
const Typed = preload("res://services/typed_values.gd")
const KEY := "deleted_identity_ask"

static func _record(save: RefCounted, owner: String) -> Dictionary:
	var value: Variant = save.data.get(KEY)
	if not value is Dictionary or value.size() != 4 or not Typed.equal(value.get("schema_version"), 1) or not Photos.valid_owner(owner): return {}
	return value if Typed.equal(value.get("owner"), owner) and value.get("credential") is String and value.get("unreachable") is bool else {}

## Written before the first DELETE; only the credential's hash is kept.
static func note(api: Node, save: RefCounted) -> bool:
	return save.update_values(changes(api, false))

static func changes(api: Node, unreachable: bool) -> Dictionary:
	return {KEY: {"schema_version": 1, "owner": api.player_id, "credential": api.device_token.sha256_text(), "unreachable": unreachable}}

## Whether this very credential asked before. One a recovery replaced starts over.
static func standing(api: Node, save: RefCounted) -> bool:
	return _record(save, api.player_id).get("credential", "") == api.device_token.sha256_text()

## The server's own word that this credential opens nothing, never a network's page.
static func refused(response: Dictionary) -> bool:
	return not response.get("ok", false) and int(response.get("status", 0)) == 401 and response.get("code", "") == "invalid_auth"

## Whether the cleanup under way for `owner` is one the server never confirmed.
static func unreachable(save: RefCounted, owner: String) -> bool:
	return bool(_record(save, owner).get("unreachable", false))

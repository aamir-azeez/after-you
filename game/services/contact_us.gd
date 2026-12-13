extends RefCounted
## The one way a player reaches the owner for help: a mail draft with the app version, the
## platform and a short reference (the failing code and a short hash, never the player id),
## or, when no mail app opens, the address to copy. The address is the one the policy pages
## publish (backend/src/public-policy.ts SUPPORT_EMAIL) and lives only here in the client.
## The button for it is presentation/kit/contact_button.gd.
const ClientIdentity = preload("res://services/client_identity.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

const ADDRESS := "hackathon-shipaton@aamirazeez.com"
## Letters of the id's hash in a reference.
const HASH_LENGTH := 8

## Tests replace this with a callable taking the mail link and returning an Error.
static var opener := Callable()

## "code-1a2b3c4d": the failing code and a short hash of the player id (the id itself never goes out).
static func ref_for(code: String, player_id: String) -> String:
	var parts: Array[String] = []
	if not code.is_empty(): parts.append(code)
	if not player_id.is_empty(): parts.append(player_id.sha256_text().substr(0, HASH_LENGTH))
	return "-".join(parts)

## The draft's text: the player's own blank line comes first.
static func body(ref: String, version: String = "", platform: String = "") -> String:
	var shown_version := version if not version.is_empty() else ClientIdentity.version()
	var shown_platform := platform if not platform.is_empty() else OS.get_name()
	return "\n\n" + PlayerCopy.CONTACT_BODY_NOTE + "\n" + PlayerCopy.CONTACT_BODY_REFERENCE % [shown_version, shown_platform, ref if not ref.is_empty() else "none"]

static func mailto(ref: String, version: String = "", platform: String = "") -> String:
	return "mailto:%s?subject=%s&body=%s" % [ADDRESS, PlayerCopy.CONTACT_SUBJECT.uri_encode(), body(ref, version, platform).uri_encode()]

## Opens the mail draft; false when nothing could open it.
static func open(ref: String) -> bool:
	var link := mailto(ref)
	var result: int = opener.call(link) if opener.is_valid() else OS.shell_open(link)
	return result == OK

extends RefCounted
## Your own player overview from what this phone keeps, so it opens with no server (offline, or a server
## without profiles yet). Shaped like services/profile_client.gd clean(): the page draws it the same way.
## Only what is saved here shows: the name, the level and the Pollen earned. Everything that needs the
## server (times, games, duels, Fruits) is left out, and the page shows its dash for it, never an error.
const DisplayNames = preload("res://services/display_names.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")

## `server` and `owner` are the signed-in scope ("" for both while there is none).
static func build(server: String, owner: String) -> Dictionary:
	var result := {"own": true, "name": "", "best": {}, "outfit": {}, "record": "", "since": "", "favourite": ""}
	if server.is_empty() or owner.is_empty(): return result
	# The name this phone saved (the claim or the friends list confirmed it) shows before the server answers.
	var saved: String = DisplayNames.shared().username(server, owner)
	if DisplayNames.shared().shows_own_name(server, owner): saved = DisplayNames.shared().own_name(server, owner)
	result.name = saved if not saved.is_empty() else DisplayNames.shared().own_shown(server, owner)
	var level: int = int(PlayerLevel.shared().shown(server, owner).get("level", 0))
	if level >= 1: result.level = level
	var wallet: Dictionary = PollenWallet.shared().wallet(server, owner)
	if wallet.has("earned"): result.pollen = int(wallet.earned)
	return result

extends RefCounted
## The one place a game that ran out of time is told to the player (owner, 2026-12-14): an online room
## invite, a duel challenge nobody answered, a running duel nobody played in time, a public duel nobody
## joined, a queue or a match found that ended with no game, a queue match room with no turn for a week or left by its other player. Each reader (services/duels_client.gd,
## services/queue_client.gd, presentation/relay_lobby_flow.gd) calls `note` with what it saw; the first
## time for one game it keeps the game as seen and calls `listener` (main.gd posts
## the shared toast with `words`), never again for the same game. The seen set is per player id, in
## its own file through atomic_file, capped per case. The server says all of this already (duel status "expired",
## a result reason "stalled" or "nobody_joined", a queue entry state "expired", the join code
## "invite_expired"), so nothing here needs the server to change.
const AtomicFile = preload("res://services/atomic_file.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DuelModel = preload("res://services/duel_model.gd")

const PATH := "user://expired-games.json"
const MAX_PLAYERS := 8
## Keys kept per case, so a busy case (each friend turn, each invite) never pushes out another's.
const MAX_SEEN := 80
## A duel that ended longer ago than this is old news, not shown after an update or a new phone.
const FRESH_MS := 14 * 86_400_000

## The cases. A reader passes one of these as `kind`.
const CHALLENGE_MINE := "challenge_mine"
const CHALLENGE_THEIRS := "challenge_theirs"
const DUEL_STALLED := "duel_stalled"
const DUEL_NOBODY := "duel_nobody"
const QUEUE_DUEL := "queue_duel"
const QUEUE_FRIEND := "queue_friend"
const INVITE := "invite"
## A queue match room that ended after a week with no turns (the room list read it as closed and expired).
const QUEUE_ROOM := "queue_room"
## Not expired but told the same once: the other player of a queue match room closed it or erased their account (the
## room list read it as closed with `match_left`, or the push came first: presentation/notification_flow.gd).
const QUEUE_ROOM_LEFT := "queue_room_left"
## Not expired but told the same once: your teammate gave up the duel (it ended for your pair at once). The give-up push
## (presentation/notification_flow.gd) tells it first with the teammate's name; the lobby read after it finds it seen.
const PARTNER_GAVE_UP := "partner_gave_up"
## Not expired but told the same once: the other pair gave up, so the duel is won. The line is the result page's own.
const OTHER_GAVE_UP := "other_gave_up"
## The cases a duel's result page says in its own line: their toast carries the duel id (`extra.about`), so
## the page can take it back.
const GIVE_UPS := [PARTNER_GAVE_UP, OTHER_GAVE_UP]
## Not a case to tell: the Match found popup was shown for this match (keep and seen only).
const MATCH_SHOWN := "match_shown"
const KINDS := [CHALLENGE_MINE, CHALLENGE_THEIRS, DUEL_STALLED, DUEL_NOBODY, QUEUE_DUEL, QUEUE_FRIEND, INVITE, QUEUE_ROOM, QUEUE_ROOM_LEFT, PARTNER_GAVE_UP, OTHER_GAVE_UP]

## Called with (kind, extra) when a game the player has not been told about expired.
static var listener: Callable = Callable()
## A player's shown name by id (duels_flow.gd), so a duel's give-up read from the lobby names the teammate.
static var name_of: Callable = Callable()

static func _read(path: String) -> Dictionary:
	var value: Variant = AtomicFile.read_json(path, func(candidate: Variant) -> bool: return candidate is Dictionary) if FileAccess.file_exists(path) else null
	var out := {}
	if not value is Dictionary: return out
	for owner: Variant in value:
		if owner is String and value[owner] is Array:
			var keys: Array = []
			for key: Variant in value[owner]:
				if key is String and not (key as String).is_empty(): keys.append(key)
			out[owner] = keys
	return out

## The seen key of one game: the case plus a short fingerprint of its id (a room code is never stored).
static func key_of(kind: String, id: String) -> String:
	return kind + ":" + id.sha256_text().substr(0, 16)

static func seen(owner: String, kind: String, id: String, path: String = PATH) -> bool:
	return _read(path).get(owner, []).has(key_of(kind, id))

## Whether a duel's own `updated_ms` (server time, the moment it ended) is still worth telling.
static func fresh(updated_ms: int) -> bool:
	return updated_ms <= 0 or Time.get_unix_time_from_system() * 1000.0 - updated_ms < FRESH_MS

## {line, go}: the toast's one short line for a case (a refunded queue adds the sprout line) and the label of its button.
static func words(kind: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"line": PlayerCopy.EXPIRED_QUEUE, "go": PlayerCopy.EXPIRED_GO_QUEUE}
	match kind:
		CHALLENGE_MINE: out = {"line": PlayerCopy.EXPIRED_CHALLENGE_MINE, "go": PlayerCopy.EXPIRED_GO_CHALLENGE}
		CHALLENGE_THEIRS: out = {"line": PlayerCopy.EXPIRED_CHALLENGE_THEIRS, "go": PlayerCopy.EXPIRED_GO_DUEL}
		DUEL_STALLED: out = {"line": PlayerCopy.EXPIRED_DUEL_STALLED, "go": PlayerCopy.EXPIRED_GO_DUEL}
		DUEL_NOBODY: out = {"line": PlayerCopy.EXPIRED_DUEL_NOBODY, "go": PlayerCopy.EXPIRED_GO_QUEUE}
		INVITE: out = {"line": PlayerCopy.EXPIRED_INVITE, "go": PlayerCopy.EXPIRED_GO_INVITE}
		QUEUE_ROOM: out = {"line": PlayerCopy.EXPIRED_QUEUE_ROOM, "go": PlayerCopy.EXPIRED_GO_QUEUE}
		QUEUE_ROOM_LEFT: out = {"line": PlayerCopy.QUEUE_ROOM_LEFT, "go": PlayerCopy.EXPIRED_GO_QUEUE}
		# `extra.line` is the push's notice, which names the teammate when the duel is known (duels_flow.gd partner_gave_up_line).
		PARTNER_GAVE_UP: out = {"line": str(extra.get("line", PlayerCopy.DUEL_PARTNER_GAVE_UP_THEM)), "go": PlayerCopy.EXPIRED_GO_DUEL}
		OTHER_GAVE_UP: out = {"line": str(extra.get("line", PlayerCopy.DUEL_RESULT_OTHER_GAVE_UP)), "go": PlayerCopy.EXPIRED_GO_DUEL}
	if kind in [QUEUE_DUEL, QUEUE_FRIEND] and extra.get("refunded", false): out.line += " " + PlayerCopy.QUEUE_REFUND
	return out

## A game `id` of case `kind` ran out. Returns whether the toast was asked for (false: seen before, no
## listener, or not a known case). `extra` is for the toast's words ({refunded: true} for a queue).
static func note(owner: String, kind: String, id: String, extra: Dictionary = {}, path: String = PATH) -> bool:
	if owner.is_empty() or id.is_empty() or not kind in KINDS or not listener.is_valid() or seen(owner, kind, id, path): return false
	keep(owner, kind, id, path)
	listener.call(kind, extra.merged({"about": id}) if kind in GIVE_UPS else extra)
	return true

## Remembers that game `id` of case `kind` was shown to `owner`, in the same seen file (capped, atomic).
## Also the Match found popup's "already shown" mark (services/queue_client.gd), which tells nothing more.
static func keep(owner: String, kind: String, id: String, path: String = PATH) -> void:
	if owner.is_empty() or id.is_empty() or seen(owner, kind, id, path): return
	var held := _read(path)
	var keys: Array = held.get(owner, [])
	keys.append(key_of(kind, id))
	var same: Array = keys.filter(func(key: String) -> bool: return key.begins_with(kind + ":"))
	for index in range(same.size() - MAX_SEEN): keys.erase(same[index])
	held.erase(owner)
	while held.size() >= MAX_PLAYERS: held.erase(held.keys()[0])
	held[owner] = keys
	AtomicFile.write_text(path, JSON.stringify(held))

## A duel view read from the lobby: tells its expiry when it has one, and returns whether it did.
static func tell_duel(owner: String, view: Dictionary, path: String = PATH) -> bool:
	if not fresh(int(view.get("updated_ms", 0))): return false
	var kind := case_of(owner, view)
	var extra := {}
	if kind == PARTNER_GAVE_UP and name_of.is_valid(): extra.line = DuelModel.partner_gave_up_line(view, owner, name_of)
	if kind == OTHER_GAVE_UP and name_of.is_valid(): extra.line = DuelModel.result_line(view, name_of, owner)
	return not kind.is_empty() and note(owner, kind, str(view.get("duel_id", "")), extra, path)

## The duel's result page is up and says how it ended: a give-up counts as told. True when it is one.
static func told_by_result(owner: String, view: Dictionary, path: String = PATH) -> bool:
	var kind := case_of(owner, view)
	if not kind in GIVE_UPS: return false
	keep(owner, kind, str(view.get("duel_id", "")), path)
	return true

## The case follows the server's own word: a challenge nobody answered (`status` expired; `mine` 0 sent it),
## or a duel that ended with no result because nobody played (reason stalled) or nobody joined.
static func case_of(owner: String, view: Dictionary) -> String:
	var kind := ""
	if view.get("status") == "expired": kind = CHALLENGE_MINE if int(view.get("mine", 0)) == 0 else CHALLENGE_THEIRS
	elif view.get("status") == "decided" and view.get("sides") is Array and DuelModel.gave_up_by(view, int(view.get("mine", 0)), owner) == "partner": kind = PARTNER_GAVE_UP
	elif view.get("sides") is Array and DuelModel.won_by_give_up(view): kind = OTHER_GAVE_UP
	elif view.get("status") == "unfinished" and view.get("result") is Dictionary:
		match view.result.get("reason"):
			"stalled": kind = DUEL_STALLED
			"nobody_joined": kind = DUEL_NOBODY
	return kind

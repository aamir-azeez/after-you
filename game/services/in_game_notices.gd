extends RefCounted
## The one waiting line for in-game notices (owner, 2026-12-20): a friend played and it is this player's
## turn, a new duel invite, a friend request that came in, and the game-ended lines (services/expired_games.gd).
## Each reader (presentation/notification_flow.gd, from the room list read) hands what it saw to `collect_*`
## or `add`; the flow shows the result through the shared toast (presentation/toast.gd) when `take` allows, so a notice never lands over a card or before the identity is ready (a level or room does not hold it: the match found pop-up shows there too). Several waiting at once come out as one line.
##
## - Once per turn per room, once per invite: the keys are kept per player in expired_games.gd's seen file.
## - A turn in the room that is open, in a duel's room, long ago, or one the friend did not play is no news.
## - Nothing here reads the Turn notifications (push) setting: the toast and the dots are in-game only.
## - Calm: no notice for a timer running low, a friend coming online or a reaction.
const ExpiredGames = preload("res://services/expired_games.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")

## The seen-file cases of this module's notices (ids are fingerprinted by expired_games.gd).
const TURN_KIND := "turn_toast"
const INVITE_KIND := "duel_invite_toast"
## A turn older than this is not news any more (seconds, like the room list's activity_at).
const TURN_FRESH_SEC := 2 * 86400

const TURN := "turn"
const INVITE := "invite"
const REQUEST := "request"
const PLAIN := "plain"

## The seen file (a test points it elsewhere).
var seen_path := ExpiredGames.PATH
var _pending: Array[Dictionary] = []

func pending() -> Array[Dictionary]:
	return _pending.duplicate(true)

func empty() -> bool:
	return _pending.is_empty()

func clear() -> void:
	_pending.clear()

## Queues a notice {kind, line, icon, action_text, action, ready, key}. The same key waits once.
func add(entry: Dictionary) -> void:
	var key := str(entry.get("key", ""))
	if not key.is_empty():
		for held: Dictionary in _pending:
			if held.get("key") == key: return
	_pending.append(entry)

## The rooms a friend has played and that wait for this player: the room list's your_turn rooms with
## remote activity and a turn played, fresh, not a duel's room. Each turn is told once (`room_id:remote_activity_sequence`).
## `skip`: Callable(room_id) -> bool, true for the room that is open or a duel's room (such a turn is kept as seen).
## Returns how many notices were queued.
func collect_turns(owner: String, rooms: Array, now_sec: float, skip: Callable = Callable()) -> int:
	var queued := 0
	for room: Variant in rooms:
		if not room is Dictionary or room.get("status") != "your_turn": continue
		var sequence := int(room.get("remote_activity_sequence", 0))
		var room_id := str(room.get("room_id", ""))
		if sequence <= 0 or room_id.is_empty(): continue
		var at := int(room.get("activity_at", 0))
		if at > 0 and now_sec - at > TURN_FRESH_SEC: continue
		# A room at revision 1 has had its join and no turn yet (a room starts at 0): the server counts the join as the
		# other player's activity too, but nobody has played.
		if int(room.get("revision", 2)) <= 1: continue
		var id := "%s:%d" % [room_id, sequence]
		if ExpiredGames.seen(owner, TURN_KIND, id, seen_path): continue
		ExpiredGames.keep(owner, TURN_KIND, id, seen_path)
		if skip.is_valid() and skip.call(room_id) == true: continue
		add({"kind": TURN, "room_id": room_id, "sequence": sequence, "key": TURN_KIND + ":" + id})
		queued += 1
	return queued

## A duel room whose other player left (the room list's partner_left) is told once through expired_games.gd, with
## the same case and id as a queue room's leave, so the push, this read and the Duels read never say it twice.
## This never reads the push setting. Returns how many were told.
func tell_left(owner: String, rooms: Array, duel_room: Callable) -> int:
	var told := 0
	for room: Variant in rooms:
		if not room is Dictionary or room.get("partner_left") != true: continue
		var room_id := str(room.get("room_id", ""))
		if room_id.is_empty() or not duel_room.is_valid() or str(duel_room.call(room_id)).is_empty(): continue
		if ExpiredGames.note(owner, ExpiredGames.QUEUE_ROOM_LEFT, room_id, {}, seen_path): told += 1
	return told

## New duel party invites ({from, at}), each told once. `name_of`: Callable(player_id) -> String.
## `hold`: true when the invite already shows another way (Home's own card): it is kept as seen and queues nothing.
func collect_invites(owner: String, invites: Array, name_of: Callable, hold: bool = false) -> int:
	var queued := 0
	for invite: Variant in invites:
		if not invite is Dictionary or str(invite.get("from", "")).is_empty(): continue
		var id := "%s:%d" % [invite.from, int(invite.get("at", 0))]
		if ExpiredGames.seen(owner, INVITE_KIND, id, seen_path): continue
		ExpiredGames.keep(owner, INVITE_KIND, id, seen_path)
		if hold: continue
		var name := FriendNicknames.sentence_start(str(name_of.call(str(invite.from))))
		add({"kind": INVITE, "line": PlayerCopy.DUELS_PARTY_INVITED % name, "key": INVITE_KIND + ":" + id})
		queued += 1
	return queued

## The line for friend requests that just came in: one names the friend, several count them.
static func request_line(names: Array) -> String:
	if names.is_empty(): return PlayerCopy.FRIEND_REQUEST_SOME
	if names.size() == 1: return PlayerCopy.FRIEND_WANTS_TOAST % FriendNicknames.sentence_start(str(names[0]))
	return PlayerCopy.FRIEND_REQUESTS_MANY % names.size()

## What to show now, or {} while `ready` is false (a level, a room or a card is up) or nothing waits.
## `still_turn`: Callable(room_id, sequence) -> bool, whether that turn still waits (the room is not open and
## the list still says your_turn); a turn that does not is dropped. One waiting notice comes out as it is; several
## become one line: {kind, line, room_id (one turn only), many (the number of notices)}.
func take(ready: bool, still_turn: Callable = Callable()) -> Dictionary:
	if not ready or _pending.is_empty(): return {}
	var live: Array[Dictionary] = []
	for entry: Dictionary in _pending:
		if entry.kind == TURN and still_turn.is_valid() and still_turn.call(entry.room_id, entry.sequence) != true: continue
		live.append(entry)
	_pending.clear()
	if live.is_empty(): return {}
	if live.size() == 1:
		var only := live[0].duplicate()
		only.many = 1
		if only.kind == TURN: only.line = PlayerCopy.YOUR_TURN_TOAST
		return only
	var turns := live.filter(func(entry: Dictionary) -> bool: return entry.kind == TURN)
	if turns.size() == live.size(): return {"kind": TURN, "line": PlayerCopy.YOUR_TURN_MANY % turns.size(), "many": turns.size(), "room_id": ""}
	return {"kind": PLAIN, "line": PlayerCopy.NOTICES_MANY % live.size(), "many": live.size()}

extends RefCounted
## Chat over a room's or a leaderboard run's replay (shared_replay_view.gd), in
## the live game's bubble (quick_chat_player.gd). Quick lines are in the
## recording and play from the tick events. Typed lines are never in it: they
## come from this phone's copy (services/typed_chat_keep.gd), for a room this
## player is in alone, each on the tick it was said (at the turn's end without
## one).
const QuickChatPlayer = preload("res://presentation/quick_chat_player.gd")
const Keep = preload("res://services/typed_chat_keep.gd")
const SafetyStore = preload("res://services/safety_store.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")

var bubbles := QuickChatPlayer.new()
var _kept: Dictionary = {}
## The stretch now playing: tick -> [[slot, text]].
var _due: Dictionary = {}

## The room's kept lines, or none (`room_id` "" for a leaderboard run). A block
## made since they were kept removes them first.
func open(owner: String, room_id: String) -> void:
	_kept = {}
	_due = {}
	if room_id.is_empty(): return
	var safety: Dictionary = SafetyStore.new().read(owner)
	if safety.get("ok", false): Keep.drop_blocked(owner, safety.value.blocked_players, safety.value.blocked_rooms)
	var value := Keep.read(owner, room_id)
	if not value.messages.is_empty(): _kept = value

## The stretch of `turns` that watches turn `index`, the one before replaying
## beside it from the hand-off on. `opening`: these turns start the room.
func begin(turns: Array, index: int, opening: bool) -> void:
	_due = {}
	if _kept.is_empty(): return
	for part: Array in stretch_turns(turns, index): _add(turns[part[0]], part[1], opening and part[0] == 0)

## The turns whose moments the stretch watching turn `index` shows, each as [its
## index, the tick of its own clock the stretch starts at]. The viewer's
## end-of-turn reactions go by it too.
static func stretch_turns(turns: Array, index: int) -> Array:
	var watched: Dictionary = turns[index]
	var parts: Array = [[index, 0]]
	# A turn played whole over the one before (before carry-over turns) already showed that one's moments.
	if index == 1 or OpenTurnStore.carried(watched): parts.append([index - 1, int(watched.get(OpenTurns.HANDOFF_TICK, 0))])
	return parts

func _add(turn: Dictionary, from: int, first: bool) -> void:
	var last := maxi(0, int(turn.get("duration_ticks", 0)) - 1)
	for message: Dictionary in Keep.of_turn(_kept, str(turn.get("recording_hash", "")), first):
		# A line shows on the tick after the one it was said on, as the live replay does.
		var at := int(message.place.get("tick", last)) + 1 - from
		if at <= 0: continue
		if not _due.has(at): _due[at] = []
		_due[at].append([str(turn.get("player_slot", "")), str(message.text)])

## After each shown tick.
func note(state: Dictionary) -> void:
	bubbles.note_state(state)
	for line: Array in _due.get(int(state.get("tick", -1)), []): bubbles.show_text(line[0], line[1])

func clear() -> void:
	bubbles.clear()

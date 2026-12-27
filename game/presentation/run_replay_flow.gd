extends RefCounted
## Watching saved runs on the chapter screen (relay_preview.gd), as run by run rather than
## turn by turn: the stage bar and Older runs over the replay (presentation/replay_deck.gd),
## where each stage starts (services/replay_starts.gd), and the list of the player's runs of
## this level (presentation/run_card.gd). The screen still plays each stage itself
## (_play_collection_pair) and calls in here at its seams; a room's replay, a replay opened
## from Home and a kept Hard run play through the same.
const Archive = preload("res://services/attempt_archive.gd")
const Collection = preload("res://services/solo_replay_collection.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ReplayDeck = preload("res://presentation/replay_deck.gd")
const ReplayLoadingBar = preload("res://presentation/replay_loading_bar.gd")
const ReplayRun = preload("res://services/replay_run.gd")
const ReplayStarts = preload("res://services/replay_starts.gd")
const RunCard = preload("res://presentation/run_card.gd")
const SoloRuns = preload("res://services/solo_runs.gd")
const Visibility = preload("res://services/solo_replay_visibility.gd")
## The screen's mode while the list of runs is open.
const MODE := "replay_collection"

var host: Node
var deck: Control
var _starts: ReplayStarts
## The level's stage number of each pair that plays.
var _stages: Array = []
## The pair waited for, -1 for none, and whether the replay stands still meanwhile
## (its last stage has played out).
var _asked := -1
var _standing := false
## The other runs of this level on this phone, read once a visit to the replay.
var _scan: Collection
var _older: Array = []
## The mode the list opened over, which Back returns to.
var _over := ""
var _wait_bar: ReplayLoadingBar

func _init(screen: Node) -> void:
	host = screen

## A new set of pairs is about to play, or none. `known`: starts already worked out for them.
func reset(known: Array = []) -> void:
	if _starts != null: _starts.cancel()
	_starts = null
	_stages = []
	_forget_asked()
	if not known.is_empty(): _open(host._pairs(), known)

## The checkpoint pair `index` starts from: {"start"} or {"error"}.
func start_of(pairs: Array, index: int) -> Dictionary:
	if _starts == null or _starts.count() != pairs.size(): _open(pairs)
	return _starts.start(index)

func _open(pairs: Array, known: Array = []) -> void:
	reset()
	_starts = ReplayStarts.new(host.chapter_key, host.definition, host._simulation, pairs, known)
	_starts.begin()
	var ids: Array = host.definition.stages.map(func(stage: Dictionary) -> String: return str(stage.id))
	for index in range(pairs.size()):
		var stage := ids.find(str(pairs[index].get("b", {}).get("stage_id", "")))
		_stages.append(stage if stage >= 0 else index)
	if deck != null: _draw_stages()

## Pair `index` started playing.
func playing(index: int) -> void:
	_forget_asked()
	if deck == null:
		deck = ReplayDeck.attach(host.controls)
		deck.stage_chosen.connect(_chose)
		deck.older_runs_asked.connect(open_older)
		_draw_stages()
	deck.mark(_stages[index])
	deck.offer_older(_offers_older())
	_look_for_older()
	sync()

func _draw_stages() -> void:
	var shown: Array = []
	for index in range(_stages.size()):
		if not index in host._replay_skip: shown.append(_stages[index])
	deck.show_run(host.chapter_key, shown)

## The bar belongs to a saved run's replay, never to a turn's Preview, a turn being
## played or the last turn played back. Called every tick; only a change does anything.
func sync() -> void:
	if deck != null: deck.set_on(host.replay_pair_index >= 0 and _on_replay())

func _on_replay() -> bool:
	return host.mode == "replay" or (host.mode == "bloom" and host._completion_is_replay)

func _chose(stage: int) -> void:
	if not _on_replay() or host.backgrounded: return
	go_to(_stages.find(stage))

## Plays pair `index` as soon as its start is worked out: at once, or once the worker has it.
## `standing`: nothing plays meanwhile (the stage before it is over).
func go_to(index: int, standing: bool = false) -> void:
	_asked = index
	_standing = standing
	service()
	if _asked >= 0 and deck != null: deck.set_waiting(true)

## Whether the replay stands between two stages.
func standing() -> bool:
	return _asked >= 0 and _standing

## Each frame: a stage waited for, and the search for other runs.
func service() -> void:
	# Away, a solo stage still starts, on its pause card; a room's waits for the player to be back (_start_replay).
	if _asked >= 0 and _on_replay() and (not host.backgrounded or host.online_session == null) and (_starts == null or _starts.ready(_asked)):
		var index := _asked
		_forget_asked()
		# Whatever was due when the stage before it ended is due no longer.
		host._replay_hold += 1
		if is_instance_valid(host.soundscape): host.soundscape.stop_reunion()
		host.replay_pair_index = index
		host._play_collection_pair(true)
	if _scan != null and _scan.scan_pending():
		var looking := _scan.advance_scan()
		if is_instance_valid(_wait_bar): _wait_bar.update_progress(_scan.scan_progress())
		if not looking: _found()

func _forget_asked() -> void:
	_asked = -1
	_standing = false
	if deck != null: deck.set_waiting(false)

# The player's other runs of this level.

## Replays on a solo card: the run just played, from its first stage at once. With no stage
## kept yet, the runs before it.
func play_own() -> void:
	var own: Array = host.journey.pairs()
	if own.is_empty(): open_older()
	else: host._watch_local_pairs(own)

## The player left the replay's page: the next visit looks again.
func forget_older() -> void:
	if _scan != null: _scan.release_workers()
	_scan = null
	_older = []

## A solo level's own page only: Home's Replays lists every run itself, and a Hard run is kept apart.
func _may_have_older() -> bool:
	return host.online_session == null and host.journey != null and not host._solo_replay_only and not host._hard_on()

func _offers_older() -> bool:
	return _may_have_older() and not _older.is_empty()

func _look_for_older() -> void:
	if _scan != null or not _may_have_older(): return
	var path: String = host.journey.save_path()
	if Archive.attempt_count(path) < 1: return
	_scan = Collection.new({host.chapter_key: path})
	_scan.chapters = [host.chapter_key]
	_scan.begin_scan()

func _found() -> void:
	var visibility := Visibility.new()
	_older = SoloRuns.of(_scan.items(false), visibility.is_hidden, visibility.is_run_hidden).filter(func(run: Dictionary) -> bool: return not run.current)
	if deck != null: deck.offer_older(_offers_older())
	if host.mode == MODE: _draw_runs()

func open_older() -> void:
	_over = host.mode if _on_replay() else ""
	if is_instance_valid(host.soundscape): host.soundscape.stop_reunion()
	_look_for_older()
	host.mode = MODE
	host._retry_cancel = close_older
	_draw_runs()

func close_older() -> void:
	if host.mode != MODE: return
	if _over == "replay": host._resume_replay()
	elif _over == "bloom": host._resume_completion()
	else: host._show_ready()

func _draw_runs() -> void:
	var card: VBoxContainer = host._card("Replays", "")
	var own: Array = host.journey.pairs()
	var runs: Array = _older.duplicate()
	if not own.is_empty(): runs.push_front(ReplayRun.of(host.chapter_key, own, {"own": true}))
	ReplayRun.mark(runs)
	for run: Dictionary in runs:
		var mine: bool = run.get("own", false)
		card.add_child(RunCard.build(RunCard.sheet_words(run, mine, host.controls.title_font), RunCard.Look.OWN if mine else RunCard.Look.SHEET, _watch.bind(run)).panel)
	_wait_bar = null
	if _scan != null and _scan.scan_pending():
		_wait_bar = ReplayLoadingBar.new()
		_wait_bar.reduced_motion = bool(host.settings.get("reduced_motion", false))
		card.add_child(_wait_bar)
		_wait_bar.update_progress(_scan.scan_progress())
	elif runs.is_empty(): card.add_child(host._label(PlayerCopy.EMPTY_SOLO_TITLE))
	# Below the list, which scrolls: Back stays on screen however many runs there are.
	host.controls.pin_below(host._action_button("back", close_older))

func _watch(run: Dictionary) -> void:
	if host.mode != MODE: return
	if run.get("own", false): host._watch_local_pairs(host.journey.pairs())
	else:
		var rows: Array = run.playback_rows
		var listed: Array = run.stages
		host._watch_local_pairs(rows.map(func(row: Dictionary) -> Dictionary: return row.pair), range(rows.size()).filter(func(index: int) -> bool: return not int(rows[index].stage_index) in listed))

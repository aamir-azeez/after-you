extends RefCounted
## Plays the actions of a talk's lines (services/talk_actions.gd) as their words come up, for the panel, the big moments and
## the bubbles alike. presentation/level_talk.gd hands it each line and answers who stands where; whoever types the line says
## how far it is (reached()). An action that lands (a tap, a snap) starts early enough to land on the word right after its tag;
## where the line has too little before that word, line() answers how long the words wait, so nobody writes offsets. It has no
## clock of its own: the characters and pips play and time what they do, so a pause that holds them holds it. Everything here
## is only drawn and heard: no tick, recording, save or room ever knows of it.
const TalkActions = preload("res://services/talk_actions.gd")
const TalkVoice = preload("res://services/talk_voice.gd")

## Nobody draws back farther than this for an action (m).
const MOST_BACK := 0.45

var reduced := false
var soundscape: Node
## (id) -> its Node3D, or null when it does not stand here.
var figure: Callable
## (who does it, who or what it is at, as the tag says, "" for whoever is nearest) -> {"at": Vector3, "ids": who stands there,
## "each": where each of them is, "room": how far ahead (m) nobody stands, on the way there and from one to the other}.
var aimed: Callable
## (pip's slot, a point or Vector3.INF): where a pip looks while it does something; a talk in play leaves pips as they are.
var look: Callable
## (row): the speaker's sticker shows it too.
var sticker: Callable
## (0 to 1): a small shake of the view.
var shake: Callable
## What is still to come, as written; "start": seconds from the line's first word, before 0 while the words wait.
var _left: Array = []
## Who has started an action of the line up, and which line that is: a hit left over from an earlier one tells nobody.
var _started: Array[String] = []
var _line := 0
var _busy: Array[String] = []
var _speaker := ""
var _before := ""
## Shows what the line gives those who hear it: once its words begin, or with something in it that `makes` them jump, on the hit.
var _hears: Callable
var _on_hit := false

## `speaker` starts a line that asks for `acts`, typed as `plan` (services/talk_voice.gd) has `text`; without one every action
## starts at once. What was held for the last line is let go. The seconds its words wait for an action to wind up.
func line(acts: Array, speaker: String, plan: Dictionary = {}, text: String = "", hears: Callable = Callable()) -> float:
	if speaker != _speaker:
		_before = _speaker
		_speaker = speaker
	var going: Array[String] = []
	for id: String in _busy:
		var stands := _stands(id)
		if stands == null: continue
		_look(id, Vector3.INF)
		stands.let_go()
		if stands.acting(): going.append(id)
	_busy = going
	_left = []
	_started = []
	_line += 1
	_on_hit = false
	var wait := 0.0
	# Nobody's tag starts before one of theirs written earlier.
	var after := {}
	for act: Dictionary in acts:
		var start := 0.0
		var lead := 0.0
		for doer: Dictionary in _doers(act):
			_on_hit = _on_hit or (doer.row.has("makes") and doer.stands != null and not reduced)
			if doer.stands != null and doer.stands.has_method("lead") and not reduced: lead = maxf(lead, doer.stands.lead(doer.row, doer.aim))
		if not plan.is_empty(): start = TalkVoice.due(plan, text, int(act.at)) - lead
		for id: String in _ids(act): start = maxf(start, after.get(id, -INF))
		for id: String in _ids(act): after[id] = start
		wait = maxf(wait, -start)
		_left.append(act.merged({"start": start}))
	_hears = hears
	if wait == 0.0 and not _on_hit: _heard()
	return wait

## The line is `at` seconds past its first word, before 0 while its words wait. Told on after its end too: whoever still has
## an action of theirs to land, or only just begun, starts the next one after it.
func reached(at: float) -> void:
	var held: Array[String] = []
	var next := 0
	while next < _left.size():
		var act: Dictionary = _left[next]
		var ids := _ids(act)
		if at >= float(act.start) and not ids.any(func(id: String) -> bool: return id in held or _landing(id)):
			_left.remove_at(next)
			_play(act, false)
		else:
			held.append_array(ids)
			next += 1
	if at >= 0.0 and not _on_hit: _heard()

## The rest of the line came at once, by a tap: what was still to come is not made up for, whoever would have ended in a pose stands in it.
func through() -> void:
	var last := {}
	for act: Dictionary in _left: last[act.who] = act
	_left = []
	for act: Dictionary in last.values(): _play(act, true)
	_heard()

## The talk is over, skipped or left: everyone goes back to standing.
func stop() -> void:
	_left = []
	_hears = Callable()
	_speaker = ""
	_before = ""
	for id: String in _busy:
		var stands := _stands(id)
		if stands == null: continue
		_look(id, Vector3.INF)
		stands.end_action()
	_busy.clear()

func _heard() -> void:
	var hears := _hears
	_hears = Callable()
	if hears.is_valid(): hears.call()

func _stands(id: String) -> Node3D:
	return figure.call(id) if figure.is_valid() else null

## Who `act` asks, by id.
func _ids(act: Dictionary) -> Array:
	var who: String = _speaker if str(act.who).is_empty() else act.who
	return ["p0", "p1"] if who == "both" else [who]

func _landing(id: String) -> bool:
	if reduced or id not in _started: return false
	var stands := _stands(id)
	return stands != null and stands.has_method("landing") and stands.landing()

func _look(id: String, at: Vector3) -> void:
	if id in TalkActions.PIPS and look.is_valid(): look.call(id, at)

## Everyone who does `act`, how it is done from where they stand now, and at whom: {"id", "row", "stands", "ids", "at", "aim"}.
## Two of them get one after the other from an action that goes from one to the next ("sweep"); with less room ahead than it
## takes ("reach") it is done close to the body ("near"), or from that much further back, so no cane or claw ever ends up in
## somebody.
func _doers(act: Dictionary) -> Array:
	var speaks: bool = str(act.who).is_empty()
	# A tag's own word for whoever they talk to: the last one who spoke, or for somebody else's action the speaker.
	var to := str(act.to)
	if to.is_empty(): to = _before if speaks else _speaker
	var found: Array = []
	for id: String in _ids(act):
		var row := TalkActions.row(id, act.do)
		if row.is_empty(): continue
		var stands := _stands(id)
		if stands != null and not stands.has_method("do_action"): stands = null
		var there: Dictionary = aimed.call(id, to) if stands != null and aimed.is_valid() else {"at": Vector3.INF, "ids": []}
		var at: Vector3 = there.at
		if row.has("sweep") and there.get("each", []).size() == 2:
			at = there.each[0]
			row = row.merged({"next": there.each[1]})
		var missing := float(row.get("reach", 0.0)) - float(there.get("room", INF))
		if missing > 0.0: row = row.merged({"clip": row.near} if row.has("near") else {"room": minf(missing, MOST_BACK)}, true)
		found.append({"id": id, "row": row, "stands": stands, "ids": there.ids, "at": at, "aim": at if bool(row.get("turn", false)) else Vector3.INF})
	return found

func _play(act: Dictionary, over: bool) -> void:
	for doer: Dictionary in _doers(act):
		var id: String = doer.id
		var row: Dictionary = doer.row
		if str(act.who).is_empty() and not over and sticker.is_valid(): sticker.call(row)
		if doer.stands == null:
			# Only heard, over the whistle.
			if not over: _land(row.merged({"shake": 0.0}, true), id, [], _line)
		elif not over or bool(row.get("hold", false)):
			_look(id, doer.aim)
			if id not in _busy: _busy.append(id)
			if id not in _started: _started.append(id)
			doer.stands.do_action(row, doer.at if row.has("play") else doer.aim, _land.bind(row, id, doer.ids, _line), reduced, over)

## An action lands: its sound, its shake, and what it makes its target do. None of it with Reduce motion, where nothing moves.
func _land(row: Dictionary, by: String, ids: Array, asked: int) -> void:
	if reduced: return
	if row.has("sound") and is_instance_valid(soundscape): soundscape.play_fixed_cue(row.sound)
	if float(row.get("shake", 0.0)) > 0.0 and shake.is_valid(): shake.call(float(row.shake))
	if not row.has("makes"): return
	if asked == _line: _heard()
	if row.has("next") and ids.size() == 2: ids = [ids[1 if _stands(by).swept() else 0]]
	for id: String in ids:
		var made := TalkActions.row(id, row.makes)
		var stands := _stands(id)
		if made.is_empty() or stands == null or not stands.has_method("do_action"): continue
		stands.do_action(made, _stands(by).global_position, Callable(), false)

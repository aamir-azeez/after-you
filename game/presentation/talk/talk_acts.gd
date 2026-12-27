extends RefCounted
## Plays the actions of a talk's lines (services/talk_actions.gd) as their letters come up, for the panel, the big moments and
## the bubbles alike. presentation/level_talk.gd hands it each line and answers who stands where; whoever types the line says
## how far it is (reached()). It has no clock of its own: the characters and pips play and time what they do, so a pause that
## holds them holds it. Everything here is only drawn and heard: no tick, recording, save or room ever knows of it.
const TalkActions = preload("res://services/talk_actions.gd")

var reduced := false
var soundscape: Node
## (id) -> its Node3D, or null when it does not stand here.
var figure: Callable
## (who does it, who or what it is at, as the tag says, "" for whoever is nearest) -> {"at": Vector3, "ids": who stands there}.
var aimed: Callable
## (pip's slot, a point or Vector3.INF): where a pip looks while it does something; a talk in play leaves pips as they are.
var look: Callable
## (row): the speaker's sticker shows it too.
var sticker: Callable
## (0 to 1): a small shake of the view.
var shake: Callable
var _left: Array = []
var _busy: Array[String] = []
var _speaker := ""
var _before := ""

## `speaker` starts a line that asks for `acts`. What was held for the last one is let go.
func line(acts: Array, speaker: String) -> void:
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
	_left = acts.duplicate()

## `letters` of the line are out.
func reached(letters: int) -> void:
	while not _left.is_empty() and letters >= int(_left[0].at): _play(_left.pop_front(), false)

## The rest of the line came at once: what was still to come is not made up for, whoever would have ended in a pose stands in it.
func through() -> void:
	var last := {}
	for act: Dictionary in _left: last[act.who] = act
	_left = []
	for act: Dictionary in last.values(): _play(act, true)

## The talk is over, skipped or left: everyone goes back to standing.
func stop() -> void:
	_left = []
	_speaker = ""
	_before = ""
	for id: String in _busy:
		var stands := _stands(id)
		if stands == null: continue
		_look(id, Vector3.INF)
		stands.end_action()
	_busy.clear()

func _stands(id: String) -> Node3D:
	return figure.call(id) if figure.is_valid() else null

func _look(id: String, at: Vector3) -> void:
	if id in TalkActions.PIPS and look.is_valid(): look.call(id, at)

func _play(act: Dictionary, over: bool) -> void:
	var speaks: bool = str(act.who).is_empty()
	var who: String = _speaker if speaks else act.who
	# A tag's own word for whoever they talk to: the last one who spoke, or for somebody else's action the speaker.
	var to := str(act.to)
	if to.is_empty(): to = _before if speaks else _speaker
	for id: String in (["p0", "p1"] if who == "both" else [who]):
		var row := TalkActions.row(id, act.do)
		if row.is_empty(): continue
		if speaks and not over and sticker.is_valid(): sticker.call(row)
		var stands := _stands(id)
		if stands == null or not stands.has_method("do_action"):
			# Only heard, over the whistle.
			if not over: _land(row.merged({"shake": 0.0}, true), id, [])
			continue
		var at: Dictionary = aimed.call(id, to) if aimed.is_valid() else {"at": Vector3.INF, "ids": []}
		var aim: Vector3 = at.at if bool(row.get("turn", false)) else Vector3.INF
		if not over or bool(row.get("hold", false)):
			_look(id, aim)
			if id not in _busy: _busy.append(id)
			stands.do_action(row, at.at if row.has("play") else aim, _land.bind(row, id, at.ids), reduced, over)

## An action lands: its sound, its shake, and what it makes its target do. None of it with Reduce motion, where nothing moves.
func _land(row: Dictionary, by: String, ids: Array) -> void:
	if reduced: return
	if row.has("sound") and is_instance_valid(soundscape): soundscape.play_fixed_cue(row.sound)
	if float(row.get("shake", 0.0)) > 0.0 and shake.is_valid(): shake.call(float(row.shake))
	if not row.has("makes"): return
	for id: String in ids:
		var made := TalkActions.row(id, row.makes)
		var stands := _stands(id)
		if made.is_empty() or stands == null or not stands.has_method("do_action"): continue
		stands.do_action(made, _stands(by).global_position, Callable(), false)

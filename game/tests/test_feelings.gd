extends SceneTree
## The feelings (presentation/feelings.gd): every entry can be drawn by all who read it, a pip and any character's model act
## them out and end as they began, whoever listens starts a moment later, and Reduce motion keeps only the face.
const Feelings = preload("res://presentation/feelings.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Personality = preload("res://services/personality.gd")
const TalkWindow = preload("res://presentation/talk/talk_window.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const STEP := 1.0 / 60.0
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_entries()
	_curves()
	_stickers()
	_pip()
	for file: String in ResourceLoader.list_directory(Talker.FOLDER):
		if file.ends_with(".glb"): _character(file.get_basename())
	_pages()
	print("FEELINGS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _entries() -> void:
	_check(Feelings.TEMPERS.keys() == Personality.LIST, "Every personality has its own entry")
	for table: Dictionary in [Feelings.LIST, Feelings.TEMPERS]:
		for id: String in table:
			var entry: Dictionary = table[id]
			_check(not str(entry.name).is_empty() and Look.has(entry.face), "%s has a name and a face of the pips'" % id)
			_check(Feelings.frames(entry) in [2, 3], "%s has two or three drawings" % id)
			for pose: Dictionary in entry.held + entry.get("act", []).map(func(key: Array) -> Dictionary: return key[1]):
				_check(pose.keys().all(func(key: String) -> bool: return Feelings.POSE.has(key)), "%s poses only what a pose has" % id)
			if entry.has("marks"): _check(entry.marks.size() == Feelings.frames(entry), "%s has marks for each drawing" % id)
			if entry.has("act"): _check(entry.act[0][1].is_empty() and entry.act[-1][1].is_empty(), "%s begins and ends at rest" % id)
	_check(Feelings.entry("normal", Personality.GRUMBLY) == Feelings.TEMPERS.grumbly and Feelings.entry("mad", Personality.CHEERY) == Feelings.LIST.mad, "A personality shows while the pip feels nothing else")
	_check(Feelings.entry("no such feeling") == Feelings.LIST.normal, "A feeling nobody knows is no feeling")

func _curves() -> void:
	var startled: Dictionary = Feelings.LIST.startled
	var most := 0.0
	for index in 120: most = maxf(most, float(Feelings.body(startled, index * STEP, 2.0).hop))
	_check(most > 0.15, "Startled leaves the ground (%s m)" % most)
	_check(Feelings.body(startled, 0.0, 2.0) == Feelings.POSE and Feelings.body(startled, 2.0, 2.0) == Feelings.POSE, "It starts and ends at rest")
	_check(Feelings.stay(0.1) == Feelings.LEAST and Feelings.stay(3.0) == 3.0 + Feelings.LINGER, "A one word line still shows its feeling")

func _stickers() -> void:
	for id: String in DirAccess.get_directories_at(Sticker.FOLDER):
		if TalkWindow.FOLDER == Sticker.FOLDER + id + "/": continue
		for feeling: String in Feelings.LIST:
			var entry: Dictionary = Feelings.LIST[feeling]
			if not entry.has("marks") if id == Sticker.PIP else entry.get("pips", false): continue
			for index in Feelings.frames(entry): _check(ResourceLoader.exists(Sticker._path(id, feeling, index)), "%s has its drawing %d of %s" % [id, index, feeling])

func _pip() -> void:
	var pip: Node3D = Spirit.new()
	root.add_child(pip)
	pip.advance_motion(Vector3.ZERO, STEP, false)
	pip.feel("startled", 0.2, false, false)
	pip.advance_motion(Vector3.ZERO, STEP, false)
	_check(pip.expression_target() == Look.NORMAL and pip.facing.position.y == 0.0, "Who listens has not noticed yet")
	var high := 0.0
	var seen := false
	for _index in int(2.0 / STEP):
		pip.advance_motion(Vector3.ZERO, STEP, false)
		high = maxf(high, pip.facing.position.y)
		seen = seen or pip.expression_target() == Look.STARTLED
	_check(seen and high > 0.15, "Then it jumps (%s m)" % high)
	_check(pip.expression_target() == Look.NORMAL and pip.facing.position.y == 0.0, "And stands as before")
	pip.feel("startled", 0.2, true, true)
	high = 0.0
	for _index in 30:
		pip.advance_motion(Vector3.ZERO, STEP, true)
		high = maxf(high, pip.facing.position.y)
	_check(pip.expression_target() == Look.STARTLED and high == 0.0, "Reduce motion keeps only the face")
	pip.free()

func _character(id: String) -> void:
	var who: Node3D = Talker.new()
	root.add_child(who)
	who.setup(id, 0.0)
	_check((who._parts.has("both") or (who._parts.has("arm") and who._parts.has("arm_r"))) and (who._parts.has("head") or who._parts.has("bare_head")), "%s has a head and arms to pose" % id)
	var ink: Dictionary = who._meta.get("marks", {})
	_check(ink.keys().all(func(key: String) -> bool: return who.find_child(ink[key], true, false).visible == (key in who._meta.marks_shown)), "%s wears only the ink it has" % id)
	for feeling: String in Feelings.LIST:
		who.feel(feeling, 0.2, true)
		var high := 0.0
		var faces := {}
		for _index in int(4.0 / STEP):
			who.advance(STEP, PackedVector3Array(), false)
			high = maxf(high, who._body.position.y)
			faces[who._face.shown] = true
		var own: String = who._meta.get("faces", {}).get(String(Feelings.LIST[feeling].face), Feelings.LIST[feeling].face)
		_check(faces.has(StringName(own)), "%s shows %s on its face" % [id, feeling])
		_check(who._body.transform == Transform3D.IDENTITY and who._feeling.is_empty(), "%s stands as before after %s" % [id, feeling])
		if feeling == "startled": _check(high > 0.15, "%s jumps (%s m)" % [id, high])
		# And so do its parts: one the clips never turn must not keep what the feeling added to it.
		var fresh: Node3D = Talker.new()
		root.add_child(fresh)
		fresh.setup(id, 0.0)
		# From another clip, so both start idle afresh; past its blend.
		for each: Node3D in [who, fresh]:
			each._play("talk")
			each._play("idle")
			for _index in int(1.0 / STEP): each.advance(STEP, PackedVector3Array(), false)
		for group: String in who._parts:
			for index in who._parts[group].size():
				var part: Node3D = who._parts[group][index]
				_check(part.transform.is_equal_approx((fresh._parts[group][index] as Node3D).transform), "%s's %s is as before after %s" % [id, part.name, feeling])
		fresh.free()
	who.feel("mad", 0.2, true, true)
	who.advance(STEP, PackedVector3Array(), true)
	who.advance(STEP, PackedVector3Array(), true)
	_check(who._body.transform == Transform3D.IDENTITY, "%s stands still with Reduce motion" % id)
	who.free()

## A line of several pages makes a listener jump once.
func _pages() -> void:
	var pages: Array = TalkCues.pages([{"id": "a", "on": "open", "speaker": "elder", "mood": "mad", "text": ["One.", "Two."], "listeners": {"orange": "startled"}}])
	_check(pages.size() == 2 and pages[0].has("listeners") and not pages[1].has("listeners"), "Only the first page startles")

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)

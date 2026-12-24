extends SceneTree
## Cloud save when the solo journals outgrow one Saved Games slot: every chapter must stay in the
## account. The fake account keeps slots by name and, like iOS, lets only one be open at a time.
const Sync = preload("res://services/platform_games/cloud_save_sync.gd")
const Bundle = preload("res://services/platform_games/cloud_save_bundle.gd")
const State = preload("res://services/platform_games/platform_games_state.gd")

class Account extends "res://services/platform_games/games_provider.gd":
	var slots := {}
	var conflicts := {}
	var offline: Array = []
	var open_name := ""
	var handle := 0
	var log: Array = []
	## Saved Games are held back while the native call of this number is under way (0: never).
	var hold_at := 0
	func held() -> bool: return hold_at > 0 and log.size() >= hold_at
	func _answer() -> Dictionary:
		handle += 1
		var out := {"ok": true, "handle": str(handle), "data": slots.get(open_name, PackedByteArray())}
		if conflicts.has(open_name): out.conflict = {"data": conflicts[open_name]}
		return out
	func snapshot_open(name: String) -> Dictionary:
		if name in offline: return {"ok": false, "code": "offline"}
		log.append("open " + name)
		open_name = name
		return _answer()
	func snapshot_resolve(held: String, bytes: PackedByteArray) -> Dictionary:
		if held != str(handle): return {"ok": false, "code": "failed"}
		log.append("resolve " + open_name)
		slots[open_name] = bytes
		conflicts.erase(open_name)
		return _answer()
	func snapshot_commit(held: String, bytes: PackedByteArray, _description: String) -> Dictionary:
		if held != str(handle): return {"ok": false, "code": "failed"}
		log.append("commit " + open_name)
		slots[open_name] = bytes
		return {"ok": true}
	func snapshot_discard(_held: String) -> Dictionary: return {"ok": true}
	func chapters() -> Array:
		var names := {}
		for name: String in slots:
			for journal: String in Bundle.decode(slots[name]).journals: names[journal] = true
		var out: Array = names.keys()
		out.sort()
		return out

class Phone extends RefCounted:
	var bundle: Dictionary = Bundle.empty()
	func ready() -> bool: return true
	func at_home() -> bool: return true
	func stamp() -> String: return Bundle.fingerprint(bundle)
	func collect() -> Dictionary: return bundle.duplicate(true)
	func apply(merged: Dictionary) -> bool:
		bundle = Bundle.merge(bundle, merged)
		return true

var checks := 0
var failures := 0
var dir := "user://platform-games-overflow-%d" % Time.get_ticks_usec()
var random := RandomNumberGenerator.new()

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _name(index: int) -> String: return "chapter-%d-journey-v1.json" % index

## A journal of about 1.6 MB that does not compress: two fit one slot, three do not.
func _journal(stages: int) -> Dictionary:
	var noise := PackedByteArray()
	noise.resize(1_200_000)
	for at: int in range(0, noise.size(), 4): noise.encode_u32(at, random.randi())
	var pairs: Array = []
	for _stage: int in stages: pairs.append({"a": {}, "b": {}})
	pairs[0].a.noise = Marshalls.raw_to_base64(noise)
	return {"stages": stages, "envelope": {"version": 5, "generation": stages, "relay": {"pairs": pairs}}}

## The chain Platform games builds, for a phone with these journals.
func _sync(account: RefCounted, phone: RefCounted, file: String, slots: int = Bundle.OVERFLOW_SLOTS) -> RefCounted:
	var state: RefCounted = State.new(dir.path_join(file))
	var sync: RefCounted = null
	for index: int in range(slots, -1, -1):
		var next: RefCounted = Sync.new(account, null, state, Bundle.slot_name(index), Bundle, "" if index == 0 else "o%d_" % index)
		next.overflow = sync
		sync = next
	sync.set_sources(phone)
	return sync

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	random.seed = 7
	var all: Array = range(5).map(_name)

	# Small progress uses the one slot every build reads, and never opens another.
	var small := Account.new()
	var light := Phone.new()
	light.bundle.completed["first-light"] = true
	var ran: Dictionary = await _sync(small, light, "small.json").run()
	_check(ran.ok and small.log == ["open " + Bundle.SLOT, "commit " + Bundle.SLOT], "Progress that fits opens one slot only")

	# Five journals, room for two a slot: all five are in the account, the first slot written last.
	var account := Account.new()
	var phone := Phone.new()
	for index: int in 5: phone.bundle.journals[_name(index)] = _journal(index + 1)
	var sync := _sync(account, phone, "a.json")
	account.offline = [Bundle.slot_name(1)]
	ran = await sync.run()
	_check(not ran.ok and ran.code == "offline" and sync.due() == false and not account.slots.has(Bundle.SLOT), "Nothing is left out of the first slot while the next one cannot take it")
	account.offline = []
	sync.flush()
	ran = await sync.run()
	_check(ran.ok and account.chapters() == all, "Every chapter is in the account: %s" % [account.chapters()])
	_check(account.log.back() == "commit " + Bundle.SLOT, "The first slot goes last, once the others hold what it leaves out")
	_check(account.slots.values().all(func(bytes: PackedByteArray) -> bool: return bytes.size() <= Bundle.MAX_BYTES), "No slot is over the platform's limit")
	_check(sync.left_out == 0, "Nothing fitted nowhere")
	var first := Bundle.decode(account.slots[Bundle.SLOT])
	_check(not first.is_empty() and first.journals.has(_name(4)) and first.schema_version == 1, "The first slot stays in the format older builds read")

	# Nothing new: no slot is uploaded again.
	account.log.clear()
	sync.flush(true)
	ran = await sync.run()
	_check(ran.ok and not ran.wrote and not account.log.any(func(line: String) -> bool: return line.begins_with("commit")), "A pull with nothing new uploads nothing")

	# A new phone gets every chapter back.
	var other := Phone.new()
	ran = await _sync(account, other, "b.json").run()
	var restored: Array = other.bundle.journals.keys()
	restored.sort()
	_check(ran.ok and restored == all, "A new phone restores every chapter: %s" % [restored])

	# Another phone, with one big chapter of its own and none of the others, pushes nothing out.
	var third := Phone.new()
	third.bundle.journals[_name(8)] = _journal(9)
	ran = await _sync(account, third, "c.json").run()
	_check(ran.ok and account.chapters() == all + [_name(8)], "A chapter from another phone pushes none out: %s" % [account.chapters()])

	# Two copies in conflict that do not fit one slot together: both keep all their chapters.
	var torn := Account.new()
	var mine := Bundle.empty()
	var theirs := Bundle.empty()
	for index: int in 2: mine.journals[_name(index)] = _journal(index + 1)
	for index: int in [2, 3]: theirs.journals[_name(index)] = _journal(index + 1)
	torn.slots[Bundle.SLOT] = Bundle.encode(mine)
	torn.conflicts[Bundle.SLOT] = Bundle.encode(theirs)
	var fourth := Phone.new()
	ran = await _sync(torn, fourth, "d.json").run()
	_check(ran.ok and torn.chapters() == range(4).map(_name) and fourth.bundle.journals.size() == 4, "A conflict loses no chapter: %s" % [torn.chapters()])
	var resolved := torn.log.find("resolve " + Bundle.SLOT)
	_check(resolved > torn.log.find("commit " + Bundle.slot_name(1)) and torn.log.has("commit " + Bundle.slot_name(1)), "What does not fit is saved before the conflict is settled")

	# With every slot full the rest is counted, so the player is told.
	var full := Account.new()
	var crowded := _sync(full, phone, "e.json", 1)
	ran = await crowded.run()
	_check(ran.ok and full.chapters().size() == 4 and crowded.left_out == 1, "A chapter no slot can take is counted, never dropped unseen")

	# The account is deleted while a sync is under way: whichever native call it is in, that one is the last.
	var steps := 0
	while true:
		var leaving := Account.new()
		leaving.slots[Bundle.SLOT] = Bundle.encode(mine)
		leaving.conflicts[Bundle.SLOT] = Bundle.encode(theirs)
		leaving.hold_at = steps + 1
		var stopping := _sync(leaving, Phone.new(), "h%d.json" % steps, 1)
		var next := stopping
		while next != null:
			next.hold = leaving.held
			next = next.overflow
		ran = await stopping.run()
		if leaving.log.size() <= steps: break
		steps += 1
		_check(leaving.log.size() == steps, "Nothing is opened or written after the hold: %s" % [leaving.log.slice(steps)])
		if ran.ok: _check(leaving.log.back() == "commit " + Bundle.SLOT, "Only a sync that was in its last write still ends")
		else: _check(ran.code == "held" and not stopping.due(), "The sync stops and is not due again")
	_check(steps >= 6, "The hold was tried at every step: %d" % steps)

	for file: String in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	print("PLATFORM GAMES OVERFLOW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

extends SceneTree
## The ability worn on the pip's back is told to the server (services/wardrobe_client.gd report_back), so other players
## see the pack on the profile; and an item this build has the model for is drawn on another player's pip whether
## or not it is released here (services/outfit.gd, Catalog.drawable), while the shop's released() keeps its gate.
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const AbilityState = preload("res://services/ability_state.gd")
const AbilityStateSuite = preload("res://tests/test_ability_state.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const Outfit = preload("res://services/outfit.gd")
const Index = preload("res://content/chapters/index.gd")

const SERVER := "https://back.example.test"
const ME := "aaaaaaaaaaaaaaaaaaaaaa"

var checks := 0
var failures := 0
var _paths: Array[String] = []

class Online extends RefCounted:
	signal changed(online: bool)
	func online() -> bool: return true
	func check_now() -> void: pass

class Fake extends RefCounted:
	var sent: Array = []
	var replies: Array = []
	func call_it(method: int, path: String, body: Dictionary) -> Dictionary:
		await Engine.get_main_loop().process_frame
		sent.append({"method": method, "path": path, "body": body.duplicate(true)})
		return replies.pop_front() if not replies.is_empty() else {"ok": false, "status": 0, "code": "connection_interrupted"}

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _path(stem: String) -> String:
	var path := "user://test-back-%s-%s.json" % [stem, Crypto.new().generate_random_bytes(6).hex_encode()]
	_paths.append(path)
	return path

func _setup() -> Dictionary:
	var fake := Fake.new()
	var ability_path := _path("abilities")
	var abilities: RefCounted = AbilityState.new(ability_path)
	var store: RefCounted = Wardrobe.new(_path("wardrobe"))
	var wallet: RefCounted = PollenWallet.new(_path("wallet"))
	var client: RefCounted = WardrobeClient.new(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, fake.call_it, store, wallet, null, null, null, abilities)
	store.set_enabled(SERVER, ME, true)
	abilities.note_view(SERVER, ME, AbilityStateSuite.part({"sleep": 2.0}))
	return {"fake": fake, "abilities": abilities, "client": client, "path": ability_path}

func _run() -> void:
	Connectivity.use_shared(Online.new())
	_drawable()
	await _report()
	Connectivity.use_shared(null)
	for path: String in _paths:
		for candidate: String in [path, path + ".tmp", path + ".backup"]:
			if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
	print("ABILITY BACK REPORT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _drawable() -> void:
	Catalog.set_offered([])
	_check(not Catalog.released("paper_boat") and Catalog.drawable("paper_boat"), "An item not released here is not for sale or equipping but can be drawn")
	_check(Outfit.from({"hat": "paper_boat"}) == {"hat": "paper_boat"}, "Another player's unreleased hat stays in their look")
	_check(Outfit.from({"hat": "no_such_hat", "body": "paper_boat"}).is_empty(), "An item this phone does not have, or one in the wrong slot, drops to the slot default")
	for id: String in Catalog.ids():
		if Catalog.held(id): _check(Outfit.from({Catalog.slot(id): id}).is_empty(), "A held-back item is never drawn: " + id)
	# A Fruit item draws too, whether or not Fruits show here.
	var fruit := ""
	for id: String in Catalog.ids():
		if Catalog.currency(id) == "fruits" and not Catalog.held(id) and not Catalog.slot(id).is_empty(): fruit = id
	_check(fruit.is_empty() or Outfit.from({Catalog.slot(fruit): fruit}).has(Catalog.slot(fruit)), "A Fruit item shows on another player's pip")

func _report() -> void:
	var t := _setup()
	var fake: Fake = t.fake
	# Nothing worn and nothing told: nothing is sent.
	t.abilities.wear(SERVER, ME, "")
	var quiet: Dictionary = await t.client.report_back()
	_check(quiet.ok and fake.sent.is_empty(), "No pack and nothing told before sends nothing")
	# Wearing one sends it once, with a rising revision.
	t.abilities.wear(SERVER, ME, "sleep")
	fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "back": "sleep:2", "revision": 1.0}}]
	var told: Dictionary = await t.client.report_back()
	await process_frame
	_check(told.ok and fake.sent.size() == 1 and fake.sent[0].path == "/v1/pollen/back" and fake.sent[0].body.back == "sleep:2" and fake.sent[0].body.schema_version == 1, "Wearing sleep at level 2 tells the server sleep:2")
	_check(int(fake.sent[0].body.revision) > 1000000000000, "The revision is the clock")
	var first_revision: int = int(fake.sent[0].body.revision)
	await t.client.report_back()
	_check(fake.sent.size() == 1, "The same pack is not sent again")
	# Many wallet reads, and a new launch (the state read back from its file), send nothing while what is worn is what the server confirmed.
	for _i in range(5): await t.client.report_back()
	var relaunched: RefCounted = AbilityState.new(t.path)
	var again: RefCounted = WardrobeClient.new(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, fake.call_it, Wardrobe.new(_path("wardrobe2")), PollenWallet.new(_path("wallet2")), null, null, null, relaunched)
	await again.report_back()
	_check(relaunched.back_told(SERVER, ME) == "sleep:2" and fake.sent.size() == 1, "Refreshes and a new launch send nothing while the confirmed pack is the worn one")
	# Taking it off tells the server none.
	t.abilities.wear(SERVER, ME, "")
	fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "back": "", "revision": 2.0}}]
	await t.client.report_back()
	_check(fake.sent.size() == 2 and fake.sent[1].body.back == "" and int(fake.sent[1].body.revision) > first_revision, "Taking it off tells the server no pack, with a newer revision")
	# A lost connection is asked again; a server that does not take it is left alone.
	t.abilities.wear(SERVER, ME, "sleep")
	fake.replies = []
	var lost: Dictionary = await t.client.report_back()
	var tries: int = fake.sent.size()
	_check(not lost.ok, "A lost connection is not told")
	fake.replies = [{"ok": false, "status": 404, "code": "not_found"}]
	await t.client.report_back()
	_check(t.client._back_off, "An older server's refusal stops asking this launch")
	var count: int = fake.sent.size()
	await t.client.report_back()
	_check(fake.sent.size() == count and count > tries, "Nothing more is sent after it")
	await _server_view()
	await _not_owned()

## The wallet read says which pack the server shows, and that replaces what the phone remembers.
func _server_view() -> void:
	var t := _setup()
	var fake: Fake = t.fake
	var view: Dictionary = AbilityStateSuite.part({"sleep": 2.0})
	# A reinstall: the server still shows the old pack and this phone wears none.
	view["wardrobe"] = {"back": "sleep:2"}
	t.abilities.note_view(SERVER, ME, view)
	fake.replies = [{"ok": true, "status": 200, "data": {}}]
	await t.client.report_back()
	await process_frame
	_check(fake.sent.size() == 1 and fake.sent[0].body.back == "", "After a reinstall the server is told no pack is worn")
	# A server that no longer says (rolled back): what was told is forgotten, and the worn pack is told again.
	t.abilities.wear(SERVER, ME, "sleep")
	t.abilities.note_back_told(SERVER, ME, "sleep:2")
	view["wardrobe"] = {}
	t.abilities.note_view(SERVER, ME, view)
	_check(t.abilities.back_told(SERVER, ME) == null, "A view without the pack forgets what was told")
	view["wardrobe"] = {"back": ""}
	t.abilities.note_view(SERVER, ME, view)
	fake.replies = [{"ok": true, "status": 200, "data": {}}]
	await t.client.report_back()
	await process_frame
	_check(fake.sent.size() == 2 and fake.sent[1].body.back == "sleep:2", "A server that lost the pack is told it again")
	view["wardrobe"] = {"back": 7.0}
	t.abilities.note_view(SERVER, ME, view)
	_check(t.abilities.back_told(SERVER, ME) == null, "A pack off the contract reads as none said")

## A server that does not count the pack as owned yet (today's, with a free Sleep) is asked once, and again when a read
## lists it.
func _not_owned() -> void:
	var t := _setup()
	var fake: Fake = t.fake
	t.abilities.note_view(SERVER, ME, AbilityStateSuite.part({}))
	var refusal := {"ok": false, "status": 403, "code": "not_owned"}
	# Worn as a free level would be: owned here, not listed by the server.
	t.abilities._scope(SERVER, ME).worn = "sleep"
	t.abilities._scope(SERVER, ME).levels = {}
	OS.set_environment(Index.STORY_ENV, "1")
	fake.replies = [refusal]
	await t.client.report_back()
	for _i in range(5): await t.client.report_back()
	_check(fake.sent.size() == 1 and fake.sent[0].body.back == "sleep:1", "A refused free Sleep is not sent again after each wallet read")
	t.abilities.note_view(SERVER, ME, AbilityStateSuite.part({"sleep": 1.0}))
	fake.replies = [{"ok": true, "status": 200, "data": {}}]
	await t.client.report_back()
	await process_frame
	_check(fake.sent.size() == 2 and t.abilities.back_told(SERVER, ME) == "sleep:1", "Once the server lists it, it is told")
	OS.set_environment(Index.STORY_ENV, "")

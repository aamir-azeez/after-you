extends RefCounted






const Main = preload("res://main.gd")
const WardrobeFlow = preload("res://presentation/wardrobe_flow.gd")
const PollenStoreFlow = preload("res://presentation/pollen_store_flow.gd")
const PLAYER := "PPPPPPPPPPPPPPPPPPPPPP"
const SERVER := "https://synthetic.invalid"

class OpenWardrobe extends WardrobeFlow:
	func available() -> bool: return true
	func refresh() -> void: pass

class OpenStore extends PollenStoreFlow:
	func available() -> bool: return true
	func load_store() -> void: pass
	func fruits_shown() -> bool: return true

class App extends Main:

	var fake_marks: Variant = null
	func _chapter_marks() -> Dictionary: return fake_marks if fake_marks != null else super()

	var fake_unlocks: Variant = null
	func _chapter_unlocks() -> Dictionary: return fake_unlocks if fake_unlocks != null else super()
	func _tester_checks_enabled() -> bool: return false
	func _tester_active() -> bool: return false
	func _relay_identity() -> Dictionary: return {"ready": true, "player_id": "PPPPPPPPPPPPPPPPPPPPPP", "epoch": 1}
	func _new_wardrobe_flow() -> WardrobeFlow: return OpenWardrobe.new(self)
	func _new_pollen_store_flow() -> PollenStoreFlow: return OpenStore.new(self)


static func open(cap: Object, shot: Dictionary) -> Node:
	var connectivity: Variant = cap.game_script("res://services/connectivity.gd")
	if connectivity != null: connectivity.shared().note_reached()


	var award_letter: Variant = cap.game_script("res://content/award_letter.gd")
	if award_letter != null: award_letter.enabled = false

	if shot.has("unread"):
		for path: String in ["res://services/unread_marks.gd", "res://services/friend_roster.gd"]: (load(path) as GDScript).use_shared(null)
	var app := App.new()
	cap.view.add_child(app)
	await cap.frames(30)
	var settings := {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false, "graphics_quality": "high", "photo_prompts": false}
	settings.merge(shot.get("settings", {}), true)
	app.saves.data.settings.merge(settings, true)
	app._apply_settings()
	app.identity_loading = false
	app.home_keepsakes.cancel_backfill()
	app.api.player_id = PLAYER
	app.api.base_url = SERVER
	if str(shot.get("marks", "")) == "all":
		var registry: Variant = cap.game_script("res://services/chapter_registry.gd")
		var fake := {}
		for key: String in registry.offered_keys(): fake[key] = {"solo": true, "friend": false}
		app.fake_marks = fake
	app._show_home()
	app.home_keepsakes.cancel_backfill()
	await cap.frames(30)
	_unread(app, shot)
	return app



static func _unread(app: Node, shot: Dictionary) -> void:
	var unread: Dictionary = shot.get("unread", {})
	if unread.is_empty(): return
	var classes := {}
	var script: Script = app.get_script()
	while script != null:
		for key: Variant in script.get_script_constant_map():
			if not classes.has(key): classes[key] = script.get_script_constant_map()[key]
		script = script.get_base_script()
	var marks: RefCounted = classes.UnreadMarks.shared()
	for source: String in unread.get("seed", {}): marks.unseen(source, unread.seed[source], true)
	if unread.has("seed_chain"): marks.unseen("chapters", classes.ChapterUnlocks.chain().slice(0, int(unread.seed_chain)), true)
	for source: String in unread.get("raise", {}):
		for id: String in unread.raise[source]: marks.raise(source, id)
	if unread.has("roster_count"): (load("res://services/friend_roster.gd") as GDScript).shared().note_incoming_count(SERVER, PLAYER, int(unread.roster_count))
	marks.touch()



static func shop(cap: Object, app: Node, state: Dictionary) -> Dictionary:
	var surfaces: Variant = cap.game_script("res://services/pollen_surfaces.gd")
	if surfaces != null: surfaces.set_shared_for_tests(true, true)
	var data := {"schema_version": 1.0, "balance": float(state.get("balance", 9000)), "earned": 30000.0, "bank": 15.0, "name_price": 1000.0, "name_price_next": 1000.0,
		"wardrobe": {"items": state.get("owned", []), "packs": [], "look": state.get("look", {}), "look_revision": 1.0, "offered": state.get("offered", []), "offered_packs": [], "sets": {}, "unlocked": state.get("owned", [])}}
	var Wallet: Variant = cap.game_script("res://services/pollen_wallet.gd")
	var wallet: RefCounted = Wallet.new("user://capture-wallet-%d.json" % Time.get_ticks_usec())
	Wallet.use_shared(wallet)
	wallet.set_enabled(SERVER, PLAYER, true)
	wallet.note_wallet(SERVER, PLAYER, data)
	var Wardrobe: Variant = cap.game_script("res://services/wardrobe.gd")
	var wardrobe: RefCounted = Wardrobe.new("user://capture-wardrobe-%d.json" % Time.get_ticks_usec())
	Wardrobe.use_shared(wardrobe)
	wardrobe.scope_source = app._names_scope
	wardrobe.set_enabled(SERVER, PLAYER, true, bool(state.get("shop_on", true)), false)
	wardrobe.note_view(SERVER, PLAYER, data)
	return {"data": data, "wallet": wallet, "wardrobe": wardrobe}


static func quiet_home(app: Node) -> void:
	var stage: Variant = app.get("home_stage_view")
	if stage is Control:
		for n: String in ["_hint", "_hint_icon", "_reset"]:
			if n in stage and is_instance_valid(stage.get(n)): (stage.get(n) as CanvasItem).visible = false
	for child: Node in app.find_children("*", "Label", true, false):
		var text := (child as Label).text
		if text.begins_with("Scroll to zoom") or text.begins_with("Pinch to zoom"):
			var target: CanvasItem = child.get_parent() if child.get_parent() is HBoxContainer else child
			target.modulate.a = 0.0



static func your_turn(app: Node) -> void:
	var now := Time.get_unix_time_from_system()
	var flow: Object = app.notification_flow
	flow.notices.seen_path = "user://capture-notices-%d.json" % Time.get_ticks_usec()
	flow.notices.collect_turns(PLAYER, [{"room_id": "r1", "status": "your_turn", "remote_activity_sequence": 1, "activity_at": int(now)}], now)
	app.toast.dismiss()
	flow.show_next(func(_room: String, _sequence: int) -> bool: return true)

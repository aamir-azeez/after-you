extends RefCounted














const MainKit = preload("res://_capture/presets/_main.gd")
const Fakes = preload("res://_capture/presets/_fakes.gd")

func run(cap: Object, shot: Dictionary) -> void:
	var app: Node = await MainKit.open(cap, shot)
	var state: Dictionary = shot.get("state", {})
	if state.has("keepsakes"):
		app.set_process(false)
		await look(cap, app, str(state.keepsakes))
	if shot.has("select"): await _select(cap, app, str(shot.select))
	if state.has("invite") and "redo_home_card" in app:
		var friend := Fakes.id_of(str(state.invite))
		app.friend_nicknames.set_nickname(str(app.api.base_url), str(app.api.player_id), friend, str(Fakes.NAMES.get(friend, "Maya")))
		app.redo_home_card.open_invite({"from": friend, "at": 1763150000000})

		var watch: Callable = app.redo_home_card._watch
		if app.get_tree().process_frame.is_connected(watch): app.get_tree().process_frame.disconnect(watch)
	if state.has("look"):
		cap.game_script("res://services/outfit.gd").show_unreleased = true
		var worn: Dictionary = state.look
		MainKit.shop(cap, app, {"look": worn, "owned": worn.values(), "offered": []})
		await cap.frames(4)
		app.home_menu_view.refresh_wardrobe_look()
		await cap.frames(8)
	if shot.get("hide_hint", true): MainKit.quiet_home(app)

	if state.get("report_warning", false):
		var card: Variant = cap.game_script("res://presentation/report_warning_card.gd")
		card.show_over(app.ui, "capture", 1, "user://capture-report-warning.json")
	if state.get("rows", false):
		var menu: Control = app.home_menu_view

		cap.game_script("res://services/server_switches.gd").shared().note(str(app.api.base_url), {"duels": true})
		app.duels_flow.offer(menu)
		menu.show_wardrobe(true)
		menu.show_leaderboard(true)
		await cap.frames(4)
	if state.has("level"):

		var told: Dictionary = state.level
		var Levels: Variant = cap.game_script("res://services/player_level.gd")
		var rules := {"max_level": 30, "cost": {"base": 60, "step": 15}, "xp": {"new_stage": 40, "replay": 10, "first_of_day": 30, "duel": 25}, "gates": {}}
		var level := int(told.get("level", 1))
		var xp := int(Levels.xp_for_level(Levels.checked_rules(rules), level) + float(told.get("progress", 0.0)) * Levels.cost(Levels.checked_rules(rules), level))
		var scope: Dictionary = app._names_scope()
		Levels.shared().note_view(str(scope.get("server", "")), str(scope.get("owner", "")), {"abilities": {"player_level": {"rules": rules, "xp": xp}}})
		cap.game_script("res://services/connectivity.gd").shared().force(true)
		app._refresh_home_pollen()
		await cap.frames(3)

	if state.has("dots"):
		app.home_menu_view.set_dots(state.dots)
		await cap.frames(8)
	if shot.get("your_turn", false):
		MainKit.your_turn(app)
		await cap.frames(12)
	await cap.save(str(shot.name), 30)
	if shot.get("dump", false): cap.dump(str(shot.name), app.ui)


static func look(cap: Object, app: Node, which: String) -> void:
	var Catalog: Variant = cap.game_script("res://services/home_keepsake_catalog.gd")
	var HardMode: Variant = cap.game_script("res://services/hard_mode.gd")
	var stage: Control = app.home_stage_view
	var items: Array[Dictionary] = []
	var hard := {}
	if which != "none":
		var first_family := str(Catalog.all()[0].family)
		for item: Dictionary in Catalog.all():
			if which == "first" and str(item.family) != first_family: continue
			var earned := item.duplicate(true)
			earned.solo = true
			earned.friend = which in ["together", "full"] and bool(item.get("friend_available", true))
			items.append(earned)
	if which in ["hard", "full"] and HardMode != null:
		for key: String in HardMode.eligible_keys(): hard[key] = {"solo": true, "together": which == "full"}
	stage.set_hard(hard, true)
	stage.set_keepsakes(items)
	var layer: Node3D = stage._keepsake_layer
	var until := Time.get_ticks_msec() + 75000
	await cap.frames(2)
	while is_instance_valid(layer) and layer.settling() and Time.get_ticks_msec() < until: await cap.process_frame
	while stage.folding() and Time.get_ticks_msec() < until: await cap.process_frame
	await cap.frames(4)



static func _select(cap: Object, app: Node, id: String) -> void:
	var stage: Control = app.home_stage_view
	if not stage.select_keepsake(id):
		print("NOTE select: no keepsake %s on Home" % id)
		return
	app.world.reduced_motion = true
	stage.frame_selected()
	for frame in range(4):
		stage._process(0.0)
		await cap.frames(1)
	app.world.reduced_motion = false

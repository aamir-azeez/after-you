extends "res://tests/test_home_scene_navigation.gd"
## Exercise the real menu buttons and packed scene changes in an isolated,
## offline test profile. Store responses are synthetic; no purchase is made.
const Driver = preload("res://tests/world_picker_driver.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Unlocks = preload("res://services/chapter_unlocks.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const StoryRun = preload("res://tests/story_run.gd")

func _run() -> void:
	StoryRun.openings_seen()
	root.size = Vector2i(1280,720)
	# Every cooperative chapter is opened: count each as played.
	_check(preload("res://tests/unlock_fixture.gd").seed_played(), "Every chapter counts as played")
	for key: String in Registry.keys():
		var scene := Registry.solo_scene(key)
		_check(not scene.is_empty() and ResourceLoader.exists(scene),"Every bundled chapter has a loadable solo scene: " + key)
		if not Registry.is_cooperative(key) or key not in Registry.offered_keys(): continue
		await _navigate(key)
	await _home_leg()
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
		await process_frame
	await create_timer(0.2).timeout
	print("CHAPTER NAVIGATION: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

## A solo chapter's Home button leaves as Back does but lands on Home, not the list.
func _home_leg() -> void:
	change_scene_to_file("res://main.tscn")
	if not await _wait_for_scene("res://main.tscn"): return
	current_scene.journey_flow.open_solo_chapter(Registry.RELAY)
	if not await _wait_for_scene(Registry.solo_scene(Registry.RELAY)): return
	var chapter: Node = current_scene
	var frames := 0
	while chapter.has_method("building") and chapter.building() and frames < 600:
		await process_frame
		frames += 1
	# Every card's Home square goes Home (the save error's here), never where the player came from.
	chapter._show_error("")
	(chapter.overlay.find_child("CardHome", true, false) as Button).pressed.emit()
	var target: String = chapter.leave_target
	chapter = null
	if not await _wait_for_scene("res://main.tscn"): return
	_check(current_scene.mode == "home" and target == "home","A solo chapter's Home button lands on Home")

## A Full Journey chapter to a player without it: premium, or priced in Fruits.
func _paid(key: String) -> bool:
	return Registry.descriptor(key).premium or Unlocks.price(key) > 0

## What a locked chapter's card says: Full Journey, or the reason a chapter priced in Fruits is locked.
func _access(app: Node, key: String) -> String:
	return "Full Journey" if Registry.descriptor(key).premium else Unlocks.reason(key, app._chapter_unlocks(), true)

func _navigate(key: String) -> void:
	change_scene_to_file("res://main.tscn")
	if not await _wait_for_scene("res://main.tscn"): return
	var app: Node = current_scene
	_check(not app.api.configured(),"Navigation test has no live service configuration")
	if app.api.configured(): return
	app.set_process(false)
	app.set_physics_process(false)
	app.identity_loading = false
	app.identity_busy = false
	app.identity_restart_required = false
	app.config.purchase_mode = "google_play"
	app.config.entitlement_id = "full_journey_play"
	app.purchases._configuration = {"purchase_mode":"google_play","entitlement_id":"full_journey_play"}
	app.purchases.customer_info = {}
	var item := Registry.descriptor(key)
	var solo_label := str(item.title) + " · Solo" + (" · " + _access(app,key) if _paid(key) else "")
	app.journey_flow.show_journey()
	var solo := _chapter_solo(app,key)
	_check(solo != null,"Journey exposes the authored chapter: " + key)
	if solo == null: return
	_check(_button(solo.get_parent(),"Together") == null,"Play Solo offers no Together button: " + key)
	# Playing together starts from Play with your friend; hosting there checks
	# the chapter online through relay_lobby_flow.open_lobby. Practice lives in Play Solo.
	if not Registry.solo_only(key):
		app.relay_lobby_flow.open_lobby(key)
		_check(app.room_hub_flow.selected_chapter == key,"Hosting selects this chapter before checking connection: " + key)
	var label := solo_label
	solo.pressed.emit()
	if _paid(key):
		await process_frame
		_check(current_scene == app and app.mode == "paywall","A nonbuyer reaches Full Journey from " + label)
		# A configured synthetic Play identity permits the real parent route.
		app.api.player_id = "HHHHHHHHHHHHHHHHHHHHHH"
		app.api.device_token = "DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"
		app.store_flow.store_owner = app.api.player_id
		app.store_flow.store_configured = true
		app.purchases.customer_info = {"schema_version":1,"mode":"google_play","entitlements":{"full_journey_play":{"active":true,"store":"PLAY_STORE","product_id":"after_you_full_journey"}}}
		app.journey_flow.show_journey()
		_chapter_solo(app,key).pressed.emit()
	app = null
	if not await _wait_for_scene(Registry.solo_scene(key)): return
	var chapter: Node = current_scene
	# A chapter opened from Main builds its world over a few frames first.
	var building_frames := 0
	while chapter.has_method("building") and chapter.building() and building_frames < 600:
		await process_frame
		building_frames += 1
	_check(chapter.chapter_key == key and (chapter.mode == "ready" or chapter.level_talk.talking()) and chapter.world.get_script() == Registry.world_script(key),"The actual scene opens the correct chapter and presentation: " + key)
	# The pause card's Back square goes to the level's lobby, and Back there leaves.
	chapter._show_paused("play")
	var back_square := chapter.overlay.find_child("CardBack", true, false) as Button
	_check(back_square != null and back_square.accessibility_name == PlayerCopy.CARD_BACK_LOBBY,"The pause card has a Back square named Back to lobby: " + key)
	if back_square != null: back_square.pressed.emit()
	_check(chapter.mode == "ready" and not chapter._leaving,"The pause card's Back goes to the level's lobby: " + key)
	chapter.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	chapter = null
	_check(await _wait_for_scene("res://main.tscn"),"Back returns to the real home scene: " + key)
	# A solo chapter's Back lands on the chapter list it started from (services/leave_route.gd).
	var back_to: Node = current_scene
	_check(back_to.mode == "journey" and is_instance_valid(back_to.journey_flow.picker),"A solo chapter's Back opens the chapter list: " + key)

func _chapter_solo(app: Node, key: String) -> Button:
	## The world picker shows each chapter as one tile whose picture opens it solo
	## and whose screen reader label says its title and Free to play or Full Journey.
	## Return that tap. A solo only chapter is a button beside the tiles.
	var item := Registry.descriptor(key)
	var picker: Control = app.journey_flow.picker
	if picker == null: return null
	if Registry.solo_only(key):
		Driver.contents(picker)
		return picker.opener_for(key)
	var play := Driver.button(picker,key)
	var row: Node = picker.tile_for(key)
	if play == null or row == null: return null
	var title: Label = row.find_child("Title",true,false)
	if title == null or title.text != str(item.title): return null
	# A level bought with Fruits has no access words once it is open.
	var access := _access(app,key) if _paid(key) else "Free to play"
	if not access.is_empty() and not play.accessibility_name.contains(access): return null
	if not play.accessibility_name.ends_with(" · Solo"): return null
	return play

func _button(node: Node, label: String) -> Button:
	if node is Button and node.text == label: return node
	for child: Node in node.get_children():
		var found := _button(child,label)
		if found != null: return found
	return null

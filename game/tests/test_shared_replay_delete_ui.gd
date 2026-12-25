extends "res://tests/test_shared_replays.gd"

class LocalReplayApi extends Api:
	func _init() -> void:
		base_url = "https://replay-ui.invalid"

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size=Vector2i(960,540)
	root.add_child(viewport)
	var app := Main.new()
	app.saves=Save.new("user://replay-delete-ui-%d.json" % Time.get_ticks_usec())
	app.saves.data.settings.haptics=false
	_check(app.saves.flush(),"Isolated UI save is ready")
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.api.queue_free()
	var api := LocalReplayApi.new()
	app.add_child(api)
	app.api=api
	app.identity_read_state=Main.IdentityReadState.LOADED
	app.identity_loading=false
	app.identity_data={"player_id":HOST,"device_token":"synthetic-token"}
	var cache := Memory.new()
	var online := OnlineMemory.new()
	var finished := Coordinator.new(_offline, online.load_scope, online.save_game, app._relay_identity)
	_check(finished.bind_room(ROOM) and finished._accept_snapshot(_snapshot(Registry.FIRST_STEPS)),"A finished two-part First Steps room is saved on this phone")
	var unfinished := Coordinator.new(_offline, online.load_scope, online.save_game, app._relay_identity)
	_check(unfinished.bind_room(OTHER) and unfinished._accept_snapshot(_snapshot(Registry.FIRST_STEPS, OTHER, 0)),"An unfinished room is saved too")
	online.values["relay-lobby-v2:" + HOST] = {"schema_version": 1, "owner_player_id": HOST, "room_ids": [ROOM, OTHER], "last_room": OTHER, "pending": {}}
	app.shared_replays=Collection.new(api,app._relay_identity,cache,online)
	_check(app.shared_replays.load_saved() and app.shared_replays.rooms().size() == 2,"Both rooms are found on this phone, the finished one with its two verified parts")
	var key := "chapter:"+ROOM
	app.replays_flow.show_shared_replays()
	_check(app.shared_replays.rooms().size() == 2 and app.mode == "shared_memories" and app.replays_flow.shared_replay_room == key,"Together opens straight into the only room with a saved replay while retaining empty room metadata")
	_check(app.replays_flow._listed_shared_rooms().size() == 1,"The unfinished room without a saved replay is kept but not offered")
	await _loading_layout(app,viewport,key)
	app.replays_flow.show_shared_replay_room(key)
	await process_frame
	await process_frame
	await _sync_photos_settles(app)
	var before := Canonical.digest(cache.values)
	var remove := _button(app.overlay,"Delete")
	_check(remove != null and not remove.disabled,"Saved row exposes a usable Delete button")
	if remove == null:
		app.queue_free()
		quit(1)
		return
	_check(remove.text.is_empty() and remove.icon != null and remove.custom_minimum_size.x >= 48 and remove.custom_minimum_size.y >= 48 and remove.accessibility_name == remove.tooltip_text,"Saved replay deletion uses an accessible trash icon with a 48px target")
	_check(remove.get_global_rect().end.x <= viewport.get_visible_rect().end.x,"Delete control fits the narrow viewport")
	remove.pressed.emit()
	_check(app.mode == "confirm_delete_replay" and _has_text(app.overlay,Main.PlayerCopy.photo_words(Main.PlayerCopy.SHARED_REPLAY_DELETE_CONFIRM,Main.PlayerCopy.SHARED_REPLAY_DELETE_CONFIRM_NO_PHOTOS)),"Confirmation explicitly says this phone only and the friend's copy remains")
	_check(Canonical.digest(cache.values) == before,"Opening confirmation does not delete anything")
	_button(app.overlay,"Cancel").pressed.emit()
	_check(app.mode == "shared_memories" and Canonical.digest(cache.values) == before,"Cancel returns without modifying local replays")
	_button(app.overlay,"Delete").pressed.emit()
	api.busy=true
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(app.mode == "shared_memories" and Canonical.digest(cache.values) == before,"Android Back cancels deletion even when transport becomes busy")
	api.busy=false
	app.replays_flow.show_shared_replay_room(key)
	_button(app.overlay,"Delete").pressed.emit()
	var stale := _button(app.overlay,"Delete")
	app._show_home()
	stale.pressed.emit()
	_check(app.mode == "home" and Canonical.digest(cache.values) == before,"A stale confirmation cannot delete after navigation")
	app.replays_flow.show_shared_replay_room(key)
	_button(app.overlay,"Delete").pressed.emit()
	stale=_button(app.overlay,"Delete")
	api.player_id=OTHER
	app.relay_identity_epoch+=1
	stale.pressed.emit()
	_check(Canonical.digest(cache.values) == before,"A changed identity invalidates the old confirmation")
	_button(app.overlay,"Cancel").pressed.emit()
	_check(app.mode == "shared_replays","A changed identity can still dismiss the old confirmation")
	api.player_id=HOST
	app.relay_identity_epoch+=1
	app.replays_flow._shared_archive_sync=true
	app.replays_flow.show_shared_replay_room(key)
	_check(_button(app.overlay,"Delete").disabled,"Archive delivery keeps deletion disabled")
	app.replays_flow._shared_archive_sync=false
	app.replays_flow.show_shared_replay_room(key)
	_button(app.overlay,"Delete").pressed.emit()
	var confirm := _button(app.overlay,"Delete")
	confirm.pressed.emit()
	var after := Canonical.digest(cache.values)
	confirm.pressed.emit()
	_check(app.mode == "shared_memories" and app.shared_replays.memories(key,true).size() == 1,"Confirmed deletion removes only the selected saved row")
	_check(Canonical.digest(cache.values) == after,"Double activation cannot repeat deletion")
	app.replays_flow.show_shared_replays()
	await _drain_local(app.shared_replays)
	app.replays_flow._open_default_shared_room()
	_check(app.mode == "shared_memories" and app.replays_flow.shared_replay_room == key and app.replays_flow._listed_shared_rooms().size() == 1,"Reopening keeps the room with its one remaining saved replay")
	_button(app.overlay,"Delete").pressed.emit()
	_button(app.overlay,"Delete").pressed.emit()
	_check(app.shared_replays.memories(key,true).is_empty() and _button(app.overlay,"Delete") == null,"Deleting the final saved replay leaves no replay rows")
	app.replays_flow.show_shared_replays()
	await _drain_local(app.shared_replays)
	app.replays_flow._open_default_shared_room()
	_check(app.replays_flow._listed_shared_rooms().is_empty() and app.mode == "shared_replays" and _has_text(app.overlay,Main.PlayerCopy.EMPTY_TOGETHER_TEXT),"Deleting the last replay drops its room so Together shows the empty state")
	app.shared_replays=Collection.new(api,app._relay_identity,cache,online)
	var replay_reads: int = cache.reads.count("shared-replays:"+HOST+":"+key)
	app.replays_flow.show_shared_replays()
	_check(cache.reads.count("shared-replays:"+HOST+":"+key) == replay_reads,"Opening Together never synchronously loads an unverified replay cache")
	await _drain_local(app.shared_replays)
	app.replays_flow._open_default_shared_room()
	_check(app.shared_replays.rooms().size() == 2 and app.replays_flow._listed_shared_rooms().is_empty(),"Reopening honors both removals despite the retained completed room and preserves all room metadata")
	# Home's own room list read (redo_home_card.gd, once a session) is not the deletion's.
	_check(api.calls.filter(func(call: Dictionary) -> bool: return call.method != HTTPClient.METHOD_GET).is_empty(),"Local deletion and its confirmation send no request that changes anything: " + str(api.calls.map(func(call: Dictionary) -> String: return str(call.path))))
	viewport.queue_free()
	await process_frame
	print("REPLAY DELETE UI: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _loading_layout(app: Node, viewport: SubViewport, key: String) -> void:
	app.shared_replays._local_queue.append(key)
	for size: Vector2i in [Vector2i(960,540),Vector2i(1280,720)]:
		viewport.size=size
		app.replays_flow.show_shared_replay_room(key)
		app._apply_safe_area(Rect2(0,18,size.x,size.y-36))
		for frame in range(4): await process_frame
		# The wide Replays page scrolls its preview card in a scroller of its own (replays_flow.gd PreviewScroll) and a run's stage pictures in theirs; the list is the one counted.
		var scrolls: Array[Node]=app.overlay.find_children("*","ScrollContainer",true,false).filter(func(n: Node) -> bool: return n.name not in [&"PreviewScroll",&"ReplayStages"])
		_check(scrolls.size()==1,"The loading replay view uses one bounded scroller at %s" % size)
		if scrolls.size()!=1: continue
		var scroll := scrolls[0] as ScrollContainer
		_check(app.ui.get_global_rect().grow(1).encloses(scroll.get_global_rect()),"The loading replay list fits within the safe screen at %s" % size)
		var back := _button(app.overlay,"Back")
		_check(back != null and not back.disabled and app.ui.get_global_rect().grow(1).encloses(back.get_global_rect()),"Back stays reachable at %s" % size)
		_check(is_instance_valid(app.replays_flow._shared_replay_loading_bar),"Layout exercises the visible loading bar")
	app.shared_replays._local_queue.clear()
	viewport.size=Vector2i(960,540)
	app._refresh_safe_area()

## Sync photos draws its own "Syncing photos…" status and must redraw the page
## through the real draw path when it ends, not leave that status up.
func _sync_photos_settles(app: Node) -> void:
	var view: int = app.store_view_generation
	await app.replays_flow._sync_shared_photos()
	_check(app.mode == "shared_memories" and app.store_view_generation > view + 1 and not _has_text(app.overlay,"Syncing photos…"),"Sync photos redraws the room when it ends instead of staying on its status")

func _scroll_parent(node: Node) -> ScrollContainer:
	var parent := node.get_parent()
	while parent != null:
		if parent is ScrollContainer: return parent
		parent=parent.get_parent()
	return null

func _has_text(node: Node, text: String) -> bool:
	if node is Label and node.text == text: return true
	for child: Node in node.get_children():
		if _has_text(child,text): return true
	return false

func _button(node: Node, text: String) -> Button:
	if node is Button and (node.text == text or (text == "Delete" and node.tooltip_text.begins_with("Delete replay:"))): return node
	for child: Node in node.get_children():
		var found := _button(child,text)
		if found != null: return found
	return null

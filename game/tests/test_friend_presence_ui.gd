extends "res://tests/chapter_exit_case.gd"
const Presence = preload("res://services/friend_presence.gd")
const PresenceTests = preload("res://tests/test_friend_presence.gd")
const LiveTick = preload("res://services/relay_journey.gd")
const FriendRoster = preload("res://services/friend_roster.gd")
const StoryRun = preload("res://tests/story_run.gd")

class NoRoom:
	extends RefCounted
	var rooms := false
	func may_have_room() -> bool: return rooms

func _run() -> void:
	StoryRun.openings_seen()
	for key: String in Registry.keys().filter(func(id: String) -> bool: return not Registry.solo_only(id)):
		_load_chapter(key)
		await _room_ui(key)
	await _singleton_ownership()
	for path: String in cleanup_paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	await create_timer(0.15).timeout
	print("FRIEND PRESENCE UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _room_ui(key: String) -> void:
	var scene := await _open_case(key)
	var app: Node = scene.app
	app._leave_online_relay()
	await process_frame
	var service := Presence.new()
	var presence_api := PresenceTests.Api.new()
	var clock := PresenceTests.Clock.new()
	service.api = presence_api
	service.clock_ms = clock.read
	root.add_child(service)
	service.set_process(false)
	app.friend_presence = service
	app.api.base_url = "https://presence.invalid"
	await RoomEntry.enter(self, app)
	var preview: Node = app.relay_child
	# A public duel's room shows no partner presence (RoomPartnerNames.presence_shown), so it asks for none; any other room does.
	var room_id: String = app.relay_session.last_room()
	_check(service._room == room_id, "An ordinary room's partner presence is read: " + key)
	var duels: RefCounted = DuelsClient.shared(app.api, str(app.api.player_id))
	var kept: Dictionary = duels._saved.duplicate(true)
	duels._saved = {"rooms": {room_id: "public"}}
	app._sync_presence()
	_check(service._room.is_empty(), "A public duel's room reads no partner presence: " + key)
	duels._saved = kept
	app._sync_presence()
	_check(service._room == room_id, "and the same room reads it again once it is not public: " + key)
	# A settled room rebuilds and hashes its binding once, not every frame.
	var runs_before: int = app._presence_gate.runs
	var context_before: RefCounted = service._room_context
	for frame in 60: app._sync_presence()
	_check(app._presence_gate.runs == runs_before and service._room_context == context_before, "A settled room's presence binding is not rebuilt per frame: " + key)
	app.relay_session._evidence_revision += 1
	app._sync_presence()
	_check(app._presence_gate.runs == runs_before + 1 and service._room == room_id, "A changed room kind rebuilds it once: " + key)
	preview.set_process(false)
	preview.set_physics_process(false)
	await process_frame
	var badge: Label = preview.overlay.find_child("FriendPresence", true, false)
	_check(badge != null and badge.text.contains("Checking friend status"), "Actual chapter ready card shows a text status before network reply: " + key)
	var saved_before := Canonical.digest(scene.store.values)
	var requests_before: int = scene.api.calls.size()
	# A busy gameplay connection cannot hold the independent presence transport.
	scene.api.busy = true
	await service.service()
	await service.service()
	scene.api.busy = false
	_check(badge != null and badge.text == "● Friend online", "A fresh partner result updates the actual chapter card: " + key)
	_check(presence_api != scene.api and scene.api.calls.size() == requests_before and Canonical.digest(scene.store.values) == saved_before, "Presence never uses gameplay HTTP or changes a room journal: " + key)
	preview._begin()
	await process_frame
	var badge_rect: Rect2 = preview.presence_hud.get_global_rect()
	_check(preview.controls.ui.get_global_rect().encloses(badge_rect), "The room status stays inside the gameplay safe area: " + key)
	for control: Control in [preview.controls.pause_button, preview.controls.progress_label, preview.controls.turn_progress, preview.chapter_label, preview.stick, preview.action_button, preview.finish_button]:
		_check(not badge_rect.intersects(control.get_global_rect()), "The room status leaves gameplay controls and progress unobstructed: " + key)
	preview.advance_input({"move_x": 0, "move_z": 0, "interact": false})
	var tick: int = LiveTick.tick_of(preview.sim)
	var hash_before: String = preview.sim.state_hash()
	var draft_before: Dictionary = preview.journey.draft()
	clock.now += 30000
	presence_api.response = {"ok": false, "status": 503}
	await service.service()
	await service.service()
	_check(preview.presence_hud.text.contains("status unavailable") and preview.running and LiveTick.tick_of(preview.sim) == tick and preview.sim.state_hash() == hash_before and Canonical.same(preview.journey.draft(), draft_before), "A status failure only changes HUD text, never the live turn: " + key)
	preview._pause()
	preview._leave()
	_check(service._room.is_empty(), "Returning from a chapter clears its room lookup immediately: " + key)
	await process_frame
	app.settings_flow.show_settings("friends")
	var toggle := app.overlay.find_child("share_online_status", true, false) as CheckButton
	_check(toggle != null and toggle.button_pressed, "Existing/default settings expose sharing as enabled: " + key)
	if toggle != null: toggle.button_pressed = false
	var reloaded := Save.new(app.saves.path)
	reloaded.load_data()
	_check(not service.enabled and reloaded.data.settings.share_online_status == false, "Opt-out updates the service and survives a fresh save read: " + key)
	var before_offline := presence_api.calls.size()
	await service.service()
	_check(presence_api.calls.size() == before_offline + 1 and not presence_api.calls.back().body.online, "Settings opt-out sends only its lease's offline request: " + key)
	_audience_rule(app, key)
	app._invalidate_relay_identity()
	_check(service._identity_key.is_empty() and service.view("v2", "L".repeat(22)).state == "checking", "Real identity invalidation clears cached presence immediately: " + key)
	app.identity_loading = true
	app._sync_presence()
	var before_missing := presence_api.calls.size()
	clock.now += 120000
	await service.service()
	_check(presence_api.calls.size() == before_missing, "An unreadable/loading identity cannot republish a cached credential: " + key)
	app.identity_loading = false
	app.api.player_id = "N".repeat(22)
	app.api.device_token = "new-synthetic-credential"
	app._sync_presence()
	_check(service._identity.player_id == "N".repeat(22) and not service.enabled, "A loaded replacement identity keeps the persisted opt-out: " + key)
	scene.viewport.queue_free()
	await process_frame
	_check(is_instance_valid(service) and service.is_inside_tree() and service._room.is_empty(), "Leaving the scene retains global presence but clears room selection: " + key)
	var weak_api: WeakRef = weakref(presence_api)
	service.queue_free()
	await process_frame
	_check(weak_api.get_ref() == null, "Explicit fixture shutdown frees the separate transport: " + key)

## Who could see the player online (main.gd _presence_audience).
func _audience_rule(app: Node, key: String) -> void:
	var path := "user://presence-roster-%d.json" % Time.get_ticks_usec()
	cleanup_paths.append(path)
	var roster := FriendRoster.new(path)
	FriendRoster.use_shared(roster)
	var session: RefCounted = app.relay_session
	var none := NoRoom.new()
	app.relay_session = none
	var scope: Dictionary = app._names_scope()
	app._friends_asked_for = "%s|%s" % [scope.server, scope.owner]  # No friends read from this test.
	_check(app._presence_audience(), "A friends list never read counts as maybe having friends: " + key)
	roster.take_page(scope.server, scope.owner, {"friends": []})
	_check(FriendRoster.new(path).known(scope.server, scope.owner) and not app._presence_audience(), "No friends and no room: nobody could see: " + key)
	roster.take_page(scope.server, scope.owner, {"friends": [{"player_id": "F".repeat(22), "status": "incoming"}]})
	_check(not app._presence_audience(), "A request not yet accepted cannot see: " + key)
	for status: String in ["outgoing", "accepted"]:
		roster.take_page(scope.server, scope.owner, {"friends": [{"player_id": "F".repeat(22), "status": status}]})
		_check(app._presence_audience(), "A friend, or one who can accept, could see: " + status + " " + key)
	roster.take_page(scope.server, scope.owner, {"friends": []})
	none.rooms = true
	_check(app._presence_audience(), "A partner in an online room could see: " + key)
	app.relay_session = session
	FriendRoster.use_shared(null)

func _singleton_ownership() -> void:
	var first := Presence.shared(self)
	var second := Presence.shared(self)
	_check(first == second, "Two callers before deferred attachment still share one root owner")
	await process_frame
	_check(first.get_parent() == root and first.api != null and first._identity.is_empty(), "Singleton owns its transport and begins without another fixture's credentials")
	first.queue_free()
	await process_frame
	_check(not root.has_meta(Presence.SINGLETON_NAME) and root.get_node_or_null(Presence.SINGLETON_NAME) == null, "Shutdown removes root ownership metadata as well as the node")

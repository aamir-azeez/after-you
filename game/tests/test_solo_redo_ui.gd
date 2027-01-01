extends SceneTree
## Solo turns on the room page (claude-20261011/solo-save board), by tapping:
## the scene beside the room's panel, its rows in the room's order. After Save
## turn the panel says Your turn is saved above Record, Play my turn again and
## Start over; Play my turn again reopens the turn (Your turn again, Record,
## Keep it as it is) and the saved turn stays until a new one is saved. A kept
## stage and the chapter end head the panel. Start over asks first, then the
## chapter goes back to its first stage. Pause and review match the room's
## cards. Narrow screens keep the centred card. Online rooms, replay-only
## screens, hard runs and a chapter without access get none of it.
const RecordedRules = preload("res://tests/recorded_rules.gd")
const Preview = preload("res://relay_preview.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const Journey = preload("res://services/relay_journey.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Storage = preload("res://services/local_save.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const AccessTests = preload("res://tests/test_chapter_access.gd")
const StoryRun = preload("res://tests/story_run.gd")
const AGAIN := PlayerCopy.REDO_PLAY_AGAIN
const KEEP := PlayerCopy.REDO_KEEP
const OVER := PlayerCopy.START_OVER_ASK
const SAVED := "Your turn is saved"
const SETTINGS := {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
var checks := 0
var failures := 0
var paths: Array[String] = []

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	StoryRun.openings_seen()
	root.size = Vector2i(1280, 720)
	await _saved_turn()
	await _stage_kept()
	await _pause_and_review()
	await _pause_to_lobby()
	await _finished_chapter()
	await _finished_xp()
	await _finished_xp_by_chapter()
	await _finish_left_on_review()
	await _claimed_before_ending()
	await _back_keeps_the_finale()
	await _start_over()
	await _narrow_card()
	await _closed_contexts()
	await _back_on_held_replay()
	await _shared_chapter("the-wishing-well@2", "journey/the-wishing-well-v2-")
	await _shared_chapter("turn-of-the-tide@3", "journey/turn-of-the-tide-v3-")
	await _premium_access("rolling-home@2")
	_cleanup()
	await process_frame
	await create_timer(0.15).timeout
	print("SOLO REDO UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The first turn's page, then Your turn is saved: Play my turn again and Keep
## it as it is write nothing; a new turn saved replaces the old one.
func _saved_turn() -> void:
	var path := _seeded("saved")
	var app := _open(Registry.RELAY, path)
	_check(app.mode == "ready" and _panel(app) != null and _texts(app) == ["Play"], "The chapter's first page has the panel with Play alone, nothing yet to start over: " + str(_texts(app)))
	_check(app.overlay.find_child("TurnNewsHeading", true, false) == null, "Nothing has happened yet, so no heading leads the panel")
	await _play(app, _fixture("relay-a"))
	_check(_texts(app).filter(func(text: String) -> bool: return text != "React") == ["Preview", "Try again", "Save turn"] and _home_corner(app), "The review card matches the room's, Retry above Save turn, Home at its top left: " + str(_texts(app)))
	await _tap(app, "Save turn")
	_check(app.mode == "ready" and app.role == "b" and _heading(app) == SAVED, "After Save turn the panel says Your turn is saved")
	_check(_texts(app) == ["Play", AGAIN, OVER], "Play, Play my turn again and Start over, in the room's order: " + str(_texts(app)))
	var bytes := _save_bytes(path)
	var saved_a: Dictionary = app.journey.prior_recording()
	await _tap(app, AGAIN)
	_check(app.mode == "ready" and app.role == "a" and app.journey.replacing() and _heading(app) == PlayerCopy.REDO_AGAIN_NOTE and _texts(app) == ["Play", KEEP], "Play my turn again reopens the turn: Your turn again, Play, Keep it as it is: " + str(_texts(app)))
	_check(app.sim.role == "a" and app.journey.is_live_simulation(app.sim) and Canonical.same(bytes, _save_bytes(path)), "The turn is set up again and nothing is written")
	await _tap(app, KEEP)
	_check(app.mode == "ready" and app.role == "b" and not app.journey.replacing() and _heading(app) == SAVED and Canonical.same(app.journey.prior_recording(), saved_a) and Canonical.same(bytes, _save_bytes(path)), "Keep it as it is goes back to the saved turn")
	await _tap(app, AGAIN)
	app.queue_free()
	await _settle()
	var reopened := Journey.new(path)
	reopened.load_data()
	_check(reopened.role() == "b" and Canonical.same(reopened.prior_recording(), saved_a), "Leaving a turn played again keeps the saved one")
	app = _open(Registry.RELAY, path)
	await _tap(app, AGAIN)
	await _play(app, _fixture("relay-a"))
	await _tap(app, "Save turn")
	_check(app.mode == "ready" and app.role == "b" and not app.journey.replacing() and _heading(app) == SAVED and not Canonical.same(bytes, _save_bytes(path)) and app.journey.archived_attempts().is_empty(), "The new turn replaces the saved one; a first turn keeps no archive")
	await _close(app)

## A kept stage heads the next stage's panel, and Replays sits
## under it; Play my turn again reopens the stage at its last turn and
## keeps the old attempt in Replays once the new one is saved.
func _stage_kept() -> void:
	var path := _seeded("stage")
	var app := _open(Registry.RELAY, path)
	for name: String in ["relay-a", "relay-b"]: _check(app.journey.accept_recording(_fixture(name)), "Stage fixture accepts " + name)
	app._show_ready()
	await _play(app, _fixture("relay-c"))
	await _tap(app, "Save turn")
	_check(app.mode == "ready" and app.role == "a" and app.stage.id == "garden" and _heading(app) == str(app.chapter.checkpoint_title) and not _card_text(app).contains(str(app.chapter.checkpoint_text)), "A kept stage heads the next stage's panel, with no word of a friend")
	_check(_texts(app) == ["Play", AGAIN, "Replays", OVER], "Play, Play my turn again, Replays, then Start over last: " + str(_texts(app)))
	var bytes := _save_bytes(path)
	await _tap(app, AGAIN)
	_check(app.mode == "ready" and app.role == "b" and app.stage.id == "relay" and _heading(app) == PlayerCopy.REDO_AGAIN_NOTE and Canonical.same(app.journey.prior_recording(), _fixture("relay-b")) and Canonical.same(bytes, _save_bytes(path)), "Play my turn again reopens stage one at its last turn, writing nothing")
	await _play(app, _fixture("relay-c"))
	await _tap(app, "Save turn")
	_check(app.mode == "ready" and app.stage.id == "garden" and app.journey.pairs().size() == 1 and app.journey.archived_attempts().size() == 1, "Saving it again keeps the old attempt in Replays")
	await _close(app)

## Pause matches the room's card and offers Play last turn again after a saved turn;
## a turn played again is paused and resumed in memory, writing nothing.
func _pause_and_review() -> void:
	var path := _seeded("pause")
	var app := _open(Registry.RELAY, path)
	_check(app.journey.accept_recording(_fixture("relay-a")), "Pause fixture accepts the first turn")
	app._show_ready()
	# A turn paused after a saved one offers Play last turn again, as a turn ending's card does.
	app._begin()
	for input: Dictionary in app._simulation.expand_recording_inputs(_fixture("relay-b")).slice(0, 20): app.advance_input(input)
	app._pause()
	_check(app.mode == "paused" and _texts(app) == ["Resume", "Try again", AGAIN] and _back_corner(app, PlayerCopy.CARD_BACK_LOBBY), "Pause offers Play last turn again, and Home at its top left in place of Back, Back beside it: " + str(_texts(app)))
	# Watching a turn back paused after a saved one offers it too, the same row.
	app._show_paused("watch")
	_check(app.mode == "paused" and _texts(app) == ["Resume", "Try again", AGAIN], "Pause over a watched turn offers Play last turn again: " + str(_texts(app)))
	app._show_paused("play")
	var paused := _save_bytes(path)
	await _tap(app, AGAIN)
	_check(app.mode == "ready" and app.role == "a" and app.journey.replacing() and _heading(app) == PlayerCopy.REDO_AGAIN_NOTE and Canonical.same(paused, _save_bytes(path)), "Play last turn again from Pause reopens the saved turn, writing nothing")
	await _tap(app, KEEP)
	_check(app.mode == "ready" and app.role == "b" and not app.journey.replacing() and app.journey.has_draft(), "Keep it as it is goes back to the paused turn")
	var bytes := _save_bytes(path)
	await _tap(app, AGAIN)
	app._begin()
	var inputs: Array = app._simulation.expand_recording_inputs(_fixture("relay-a"))
	for input: Dictionary in inputs.slice(0, 20): app.advance_input(input)
	var tick: int = app.sim.tick
	app._pause()
	_check(app.mode == "paused" and _texts(app) == ["Resume", "Try again"] and _back_corner(app, PlayerCopy.CARD_BACK_LOBBY) and _card_text(app) == "Take your time.", "The pause card matches the room's, its title alone with no line under it: " + str(_texts(app)))
	_check(app.journey.has_draft() and Canonical.same(bytes, _save_bytes(path)), "A turn played again keeps its draft in memory")
	await _tap(app, "Resume")
	_check(app.mode == "play" and app.sim.tick == tick, "Resume goes on from the paused turn")
	await _close(app)

## The pause card's Back, Android Back and Escape all go to the level's lobby: the turn waits
## there on Resume, held still, and the next Back leaves.
func _pause_to_lobby() -> void:
	var app := _open(Registry.RELAY, _seeded("lobby"))
	_check(app.journey.accept_recording(_fixture("relay-a")), "Lobby fixture accepts the first turn")
	app._show_ready()
	app._begin()
	for input: Dictionary in app._simulation.expand_recording_inputs(_fixture("relay-b")).slice(0, 20): app.advance_input(input)
	var tick: int = app.sim.tick
	app._pause()
	var back := app.overlay.find_child("CardBack", true, false) as Button
	back.pressed.emit()
	# A second tap in the same frame does nothing more.
	back.pressed.emit()
	_check(app.mode == "ready" and not app._leaving and not app.running and app.journey.has_draft() and "Resume" in _texts(app), "The pause card's Back goes to the lobby with the turn waiting: %s %s" % [app.mode, _texts(app)])
	await _tap(app, "Resume")
	_check(app.mode == "play" and app.sim.tick == tick, "Resume goes on from the same tick")
	app._pause()
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(app.mode == "ready" and not app._leaving, "Android Back on the pause card goes to the lobby: " + str(app.mode))
	app._show_paused("play")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	app._unhandled_key_input(escape)
	_check(app.mode == "ready" and not app._leaving and app.journey.has_draft(), "So does Escape: " + str(app.mode))
	await _close(app)

## A solo chapter's first clear that gave XP: its end card shows the shared XP row once the claim's answer is in, and the
## panel's buttons stay whole inside the screen with nothing scrolling.
func _finished_xp() -> void:
	var server := "https://solo-xp.example.test"
	var owner := "SSSSSSSSSSSSSSSSSSSSSS"
	var wallet_path := _new_path("solo-xp-wallet")
	PollenWallet.use_shared(PollenWallet.new(wallet_path))
	PollenSurfaces.set_shared_for_tests(true)
	PlayerLevel.shared().note_view(server, owner, {"abilities": {"player_level": {"rules": {"max_level": 30.0, "cost": {"base": 100.0, "step": 50.0},
		"xp": {"new_stage": 20.0, "replay": 5.0, "first_of_day": 10.0, "duel": 40.0}, "gates": {}}, "xp": 320.0, "level": 2.0}}})
	PollenWallet.shared().set_enabled(server, owner, true)
	var path := _seeded("end-xp")
	var app := _open(Registry.RELAY, path)
	app.pollen_scope = func() -> Dictionary: return {"server": server, "owner": owner}
	var claimed: Array[String] = []
	app.solo_finished = func(level: String, _finish: String, _fish: Dictionary) -> void: claimed.append(level)
	for name: String in ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b", "garden-c"]:
		_check(app.journey.accept_recording(_fixture(name)), "Finished fixture accepts " + name)
	app._show_ready()
	await _settle()
	_check(claimed == [Registry.RELAY.get_slice("@", 0)], "A solo finish claims its first clear at once, not at the next launch: " + str(claimed))
	var heading := app.overlay.find_child("TurnNewsHeading", true, false) as Label
	var shell := _panel(app) as Control
	_check(heading != null and heading.text == PlayerCopy.SOLO_CHAPTER_DONE, "A solo finish says so, not the partner's line")
	_check(heading != null and shell != null and heading.get_global_rect().position.x - shell.get_global_rect().position.x < 60.0, "The solo heading starts at the panel's left edge, no empty slot beside it")
	_check(app.mode == "complete" and app.overlay.find_child("PlayerXpLine", true, false) == null, "No receipt yet, no XP row on the solo end card")
	var wallet := PollenWallet.shared()
	var key := "level:" + Registry.RELAY.get_slice("@", 0)
	_check(wallet.queue_clear(server, owner, key), "The first solo clear waits to be claimed")
	wallet.settle_clear(server, owner, key, {"status": "credited", "level_id": Registry.RELAY.get_slice("@", 0), "receipt": {"schema_version": 1.0, "earned": 300.0, "balance": 300.0, "clears": [], "xp": {"gain": 60.0, "total": 380.0, "level": 3.0}}})
	await _settle()
	_check(app.overlay.find_child("PlayerXpLine", true, false) != null, "The claim's answer brings the shared XP row to the solo end card")
	_check(app.overlay.find_child("XpNote", true, false) == null, "A first clear shows its full XP with no note")
	# A repeat finish keeps its own result under its run id: its row shows the repeat note, then the cap note.
	app._finish_id = "0123456789abcdef"
	var level_id := Registry.RELAY.get_slice("@", 0)
	var repeat_key := "solo:%s:%s" % [level_id, app._finish_id]
	_check(wallet.queue_clear(server, owner, repeat_key), "A solo finish waits as its own claim")
	wallet.settle_clear(server, owner, repeat_key, {"status": "credited", "level_id": level_id, "finish": app._finish_id, "receipt": {"schema_version": 1.0, "earned": 20.0, "balance": 320.0, "clears": [], "xp": {"gain": 20.0, "total": 400.0, "level": 3.0, "note": "repeat", "pollen": 20.0}}})
	app._show_completed()
	await _settle()
	var pollen_row: Node = app.overlay.find_child("PollenResultLine", true, false)
	_check(pollen_row != null and pollen_row.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text == "20"), "A repeat's Pollen shows in the card's Pollen row as a Pollen row with its amount")
	_check(pollen_row != null and pollen_row.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text == PlayerCopy.POLLEN_PLAY_TITLE), "and that row says Pollen on the left")
	var xp_row := app.overlay.find_child("PlayerXpLine", true, false) as Control
	var panel_box := _panel(app) as Control
	_check(xp_row != null and panel_box != null and xp_row.size.x > panel_box.size.x * 0.8, "The solo XP row spans the panel's width, not a right-hand column: %s of %s" % [xp_row.size.x if xp_row != null else -1.0, panel_box.size.x if panel_box != null else -1.0])
	var note := app.overlay.find_child("XpNote", true, false) as Label
	_check(note != null and note.text == PlayerCopy.LEVEL_XP_REPEAT, "A repeat clear's row carries the repeat note")
	var gained := app.overlay.find_child("XpGain", true, false) as Label
	_check(gained != null and gained.text == "+20 XP", "and its smaller XP")
	app._finish_id = "fedcba9876543210"
	repeat_key = "solo:%s:%s" % [level_id, app._finish_id]
	wallet.queue_clear(server, owner, repeat_key)
	wallet.settle_clear(server, owner, repeat_key, {"status": "credited", "level_id": level_id, "finish": app._finish_id, "receipt": {"schema_version": 1.0, "earned": 0.0, "balance": 320.0, "clears": [], "xp": {"gain": 0.0, "total": 400.0, "level": 3.0, "note": "cap", "pollen": 0.0}}})
	app._show_completed()
	await _settle()
	gained = app.overlay.find_child("XpGain", true, false) as Label
	_check(gained != null and gained.text == PlayerCopy.LEVEL_XP_CAP and app.overlay.find_child("XpNote", true, false) == null, "A finish the daily cap paid nothing for says so in the row")
	_check(app.overlay.find_child("PollenResultLine", true, false) == null, "and shows no zero Pollen row")
	# A Pollen-only cap: the XP paid in full, so the row keeps its XP and says "Repeat clear", not the limit note.
	app._finish_id = "1111222233334444"
	var pollen_key := "solo:%s:%s" % [level_id, app._finish_id]
	wallet.queue_clear(server, owner, pollen_key)
	wallet.settle_clear(server, owner, pollen_key, {"status": "credited", "level_id": level_id, "finish": app._finish_id, "receipt": {"schema_version": 1.0, "earned": 0.0, "balance": 320.0, "clears": [], "xp": {"gain": 20.0, "total": 400.0, "level": 3.0, "note": "repeat", "pollen": 0.0}}})
	app._show_completed()
	await _settle()
	gained = app.overlay.find_child("XpGain", true, false) as Label
	note = app.overlay.find_child("XpNote", true, false) as Label
	_check(gained != null and gained.text == "+20 XP" and note != null and note.text == PlayerCopy.LEVEL_XP_REPEAT, "A Pollen-only cap keeps the XP and shows Repeat clear")
	_check(app.overlay.find_child("PollenResultLine", true, false) == null, "and shows no zero Pollen row for it")
	app._finish_id = ""
	app._show_completed()
	await _settle()
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(1280, 960)]:
		root.size = size
		app._show_completed()
		await _settle()
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		var scroll := app.overlay.find_child("RoomActionsScroll", true, false) as ScrollContainer
		_check(scroll != null and scroll.get_v_scroll_bar().max_value <= scroll.size.y + 0.5, "The solo end card fits without scrolling at %s" % size)
		for button: Button in app.overlay.find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and button.size.x > 0.0: _check(screen.encloses(button.get_global_rect()), "'%s' is whole inside the screen at %s" % [button.text, size])
	root.size = Vector2i(1280, 720)
	await _close(app)
	PollenWallet.use_shared(null)
	PollenSurfaces.set_shared_for_tests(null)

## A chapter finished live while the server does not count finish ids (SOLO_REPEAT_XP off): the claim goes as the chapter's
## first clear and its XP is kept under the chapter, so the end card reads it there, not under the run id it never got.
func _finished_xp_by_chapter() -> void:
	var server := "https://solo-xp-chapter.example.test"
	var owner := "TTTTTTTTTTTTTTTTTTTTTT"
	PollenWallet.use_shared(PollenWallet.new(_new_path("solo-xp-chapter-wallet")))
	PollenSurfaces.set_shared_for_tests(true)
	PlayerLevel.shared().note_view(server, owner, {"abilities": {"player_level": {"rules": {"max_level": 30.0, "cost": {"base": 100.0, "step": 50.0},
		"xp": {"new_stage": 20.0, "replay": 5.0, "first_of_day": 10.0, "duel": 40.0}, "gates": {}}, "xp": 320.0, "level": 2.0}}})
	var wallet := PollenWallet.shared()
	wallet.set_enabled(server, owner, true)
	var app := _open(Registry.RELAY, _seeded("end-xp-chapter"))
	app.pollen_scope = func() -> Dictionary: return {"server": server, "owner": owner}
	var level_id := Registry.RELAY.get_slice("@", 0)
	var key := "level:" + level_id
	var claimed: Array = []
	# As services/pollen_client.gd note_solo_clear answers without the capability: the plain claim, read under the chapter.
	app.solo_finished = func(level: String, finish: String, _fish: Dictionary) -> String:
		claimed.append([level, finish])
		wallet.queue_clear(server, owner, "level:" + level)
		return ""
	for name: String in ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b", "garden-c"]:
		_check(app.journey.accept_recording(_fixture(name)), "Finished fixture accepts " + name)
	app._begin_completion(false)
	var finish: String = app._finish_id
	app._show_completed()
	await _settle()
	_check(claimed == [[level_id, finish]] and finish.length() == 16, "A live finish claims once with its run id: " + str(claimed))
	_check(app.overlay.find_child("PlayerXpLine", true, false) == null, "No answer yet, no XP row")
	# A run with catches says what they add while its claim waits (services/fish_pay.gd).
	wallet.note_fish_pay(server, owner, {"prices": [1, 1, 2, 2, 3, 3, 4, 5], "stage": 20, "game": 50, "day": 200})
	wallet.queue_clear(server, owner, "solo:%s:%s" % [level_id, finish], {"game": "f".repeat(16), "stages": ["0a1b2c:p0:3:0"]})
	app._fill_end_pollen()
	var waits := app.overlay.find_child("SoloXpWaiting", true, false) as Label
	_check(waits != null and waits.text.ends_with(PlayerCopy.SOLO_FISH_WAITING % "3"), "The waiting line has the fishing Pollen too (%s)" % (waits.text if waits != null else ""))
	wallet.settle_clear(server, owner, "solo:%s:%s" % [level_id, finish], {"status": "refused"})
	wallet.settle_clear(server, owner, key, {"status": "credited", "level_id": level_id, "receipt": {"schema_version": 1.0, "earned": 300.0, "balance": 300.0, "clears": [], "xp": {"gain": 60.0, "total": 380.0, "level": 3.0}}})
	await _settle()
	var gained := app.overlay.find_child("XpGain", true, false) as Label
	_check(app.overlay.find_child("PlayerXpLine", true, false) != null and gained != null and gained.text == "+60 XP", "The chapter's first clear brings its XP row to the live finish's end card")
	_check(app.overlay.find_child("XpNote", true, false) == null, "with its full XP and no repeat note")
	await _close(app)
	PollenWallet.use_shared(null)
	PollenSurfaces.set_shared_for_tests(null)

## Android Back in a finale still owed goes to the finished chapter's page, the finale still to come.
func _back_keeps_the_finale() -> void:
	var app := _open(Registry.RELAY, _seeded("end-back"))
	for name: String in ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b", "garden-c"]:
		_check(app.journey.accept_recording(_fixture(name)), "Back fixture accepts " + name)
	app._show_ready()
	await _settle()
	app.ending_flow.owe()
	app._hold_finale()
	await _settle()
	_check(app.mode == "complete" and app.ending_flow.owed() and app._talk_waits, "The finale waits on the page: %s" % app.mode)
	app.ending_flow.owe(false)
	await _close(app)

## The last turn left on its review card, the app closed: resuming it is still
## this player's finish, with its ending due and its own id for the reward.
func _finish_left_on_review() -> void:
	var path := _seeded("end-resume")
	var app := _open(Registry.RELAY, path)
	for name: String in ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b"]:
		_check(app.journey.accept_recording(_fixture(name)), "Resume fixture accepts " + name)
	app._show_ready()
	app._begin()
	for input: Dictionary in app.sim.get_script().expand_recording_inputs(_fixture("garden-c")):
		if app.mode == "watch":
			while app.mode == "watch": app._physics_process(1.0 / 30.0)
		if app.mode != "play": break
		app.advance_input(input)
	_check(app.sim.snapshot().get("complete", false) and not app.review.is_empty(), "The last turn finishes the chapter: " + str(app.mode))
	await _close(app)
	app = _open(Registry.RELAY, path)
	app._show_ready()
	app._resume_draft()
	await _settle()
	_check(app.mode == "review" and app._ending_due and str(app._finish_id).length() == 16, "The resumed finishing turn is this player's finish: %s %s" % [app.mode, app._ending_due])
	await _close(app)

## The reward is claimed as the ending starts, so closing the app during it loses nothing.
class HeldEnding extends EndingFlow:
	func offered() -> bool: return true
	func play_once(_then: Callable) -> bool: return true

func _claimed_before_ending() -> void:
	var app := _open(Registry.RELAY, _seeded("end-claim"))
	var claimed: Array = []
	app.solo_finished = func(level: String, _finish: String, _fish: Dictionary) -> void: claimed.append(level)
	app.ending_flow = HeldEnding.new(app)
	for name: String in ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b", "garden-c"]:
		_check(app.journey.accept_recording(_fixture(name)), "Claim fixture accepts " + name)
	app._begin_completion(false)
	app._show_completed()
	await _settle()
	_check(claimed.size() == 1, "Claimed once while the ending still plays: " + str(claimed))
	app._show_completed()
	_check(claimed.size() == 1, "and not again")
	await _close(app)

## The chapter end on the panel: its two lines, then Play my turn again, Start
## over and Replays, and nothing else.
func _finished_chapter() -> void:
	var path := _seeded("end")
	var app := _open(Registry.RELAY, path)
	for name: String in ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b", "garden-c"]:
		_check(app.journey.accept_recording(_fixture(name)), "Finished fixture accepts " + name)
	app._show_ready()
	_check(app.mode == "complete" and _panel(app) != null and _heading(app) == PlayerCopy.SOLO_CHAPTER_DONE and _card_text(app).contains(str(app.chapter.completion_text)), "The chapter end heads the panel with its own lines")
	_check(_texts(app) == [AGAIN, "Replays", OVER], "Play my turn again, Replays, then Start over last: " + str(_texts(app)))
	_check(Registry.letter(app.chapter_key).is_empty() or app.overlay.find_child("ChapterLetter", true, false) != null, "The finished chapter's page keeps the envelope, as every room page does")
	await _tap(app, AGAIN)
	_check(app.mode == "ready" and app.role == "b" and app.stage.id == "garden" and not app.journey.chapter_complete() and _heading(app) == PlayerCopy.REDO_AGAIN_NOTE, "Play my turn again reopens the last stage at its last turn")
	await _tap(app, KEEP)
	_check(app.mode == "complete" and app.journey.chapter_complete() and app.journey.archived_attempts().is_empty(), "Keep it as it is goes back to the finished chapter")
	await _close(app)

## Start over asks first on the room's card with the chapter's line; Cancel
## writes nothing; confirming goes back to stage one and keeps the attempt.
func _start_over() -> void:
	var path := _seeded("over")
	var app := _open(Registry.RELAY, path)
	for name: String in ["relay-a", "relay-b", "relay-c", "garden-a"]:
		_check(app.journey.accept_recording(_fixture(name)), "Start over fixture accepts " + name)
	app._show_ready()
	var bytes := _save_bytes(path)
	await _tap(app, OVER)
	var card: Node = app.ui.find_child("StartOverConfirm", true, false)
	_check(card != null and _labels(card).contains(PlayerCopy.SOLO_START_OVER_BODY) and Canonical.same(bytes, _save_bytes(path)), "Start over asks first, with the chapter's line")
	_press_in(card, PlayerCopy.START_OVER_CANCEL)
	await _settle()
	_check(app.mode == "ready" and app.journey.pairs().size() == 1 and Canonical.same(bytes, _save_bytes(path)), "Cancel writes nothing")
	await _tap(app, OVER)
	card = app.ui.find_child("StartOverConfirm", true, false)
	_press_in(card, PlayerCopy.START_OVER_CONFIRM)
	await _settle()
	_check(app.mode == "ready" and app.role == "a" and app.stage.id == "relay" and app.journey.pairs().is_empty() and app.journey.archived_attempts().size() == 1, "Start over goes back to the first stage and keeps the attempt in Replays")
	_check(_texts(app) == ["Play", "Replays"], "Back at the start: Play, and the kept attempt's Replays: " + str(_texts(app)))
	await _close(app)

## Screens narrower than 880 keep the centred card, with the same rows.
func _narrow_card() -> void:
	# A phone held upright: the logical screen narrower than 880.
	var base := root.content_scale_size
	root.content_scale_size = Vector2i(800, 720)
	root.size = Vector2i(800, 720)
	var path := _seeded("narrow")
	var app := _open(Registry.RELAY, path)
	_check(app.journey.accept_recording(_fixture("relay-a")), "Narrow fixture accepts the first turn")
	await _settle()
	app._show_ready()
	_check(app.ui.size.x < 880 and app.mode == "ready" and _panel(app) == null, "A narrow screen keeps the centred card: %s" % app.ui.size)
	_check(_heading(app) == SAVED and _find_button(app.overlay, AGAIN) != null and _find_button(app.overlay, OVER) != null, "with the same heading and rows: " + str(_texts(app)))
	await _close(app)
	root.content_scale_size = base
	root.size = Vector2i(1280, 720)

## No solo rows for an online room, a replay-only screen, a hard run or a held journal.
func _closed_contexts() -> void:
	var path := _seeded("closed")
	var app := _open(Registry.RELAY, path)
	_check(app.journey.accept_recording(_fixture("relay-a")), "Closed-context fixture accepts the first turn")
	app._show_ready()
	_check(app.redo_flow.can_replace() and app.redo_flow.can_ask_start_over(), "The solo page offers both")
	var bytes := _save_bytes(path)
	app._solo_replay_only = true
	_check(not app.redo_flow.solo() and not app.redo_flow.can_replace(), "A replay-only screen offers neither")
	app._solo_replay_only = false
	app.journey.read_only = true
	_check(not app.redo_flow.solo() and not app.journey.begin_replace(app.journey.redo_plan()), "A held journal offers and takes nothing")
	app.journey.read_only = false
	app.mode = "play"
	await app._redo_self()
	app._start_over_ask()
	_check(app.mode == "play" and not app.journey.replacing() and app.ui.find_child("StartOverConfirm", true, false) == null, "A tap from a page that moved on does nothing")
	app.mode = "ready"
	_check(Canonical.same(bytes, _save_bytes(path)) and app.journey.role() == "b", "Nothing was written")
	await _close(app)

## The Well and the Tide use the shared chapter screen; it works the same.
func _shared_chapter(key: String, prefix: String) -> void:
	var stage_id := str(Registry.definition(key).stages[0].id)
	var path := _new_path("solo-panel-" + key.validate_filename())
	var app := _open(key, path)
	_check(app.mode == "ready" and app.get_script().resource_path == "res://cooperative_preview.gd" and _find_button(app.overlay, AGAIN) == null, key + ": opens on the shared screen with nothing to play again")
	_check(app.journey.accept_recording(_any_fixture(prefix + stage_id + "-a")), key + ": accepts the first turn")
	app._show_ready()
	var bytes := _save_bytes(path)
	await _tap(app, AGAIN)
	_check(app.mode == "ready" and app.role == "a" and app.journey.replacing() and Canonical.same(bytes, _save_bytes(path)), key + ": Play my turn again reopens the first turn")
	await _tap(app, KEEP)
	_check(app.mode == "ready" and app.role == "b" and not app.journey.replacing(), key + ": Keep it as it is goes back")
	await _close(app)

## A paid chapter whose access is withdrawn plays nothing again and starts nothing over.
func _premium_access(key: String) -> void:
	_check(Registry.descriptor(key).get("premium", false), key + " is a paid chapter")
	var stage_id := str(Registry.definition(key).stages[0].id)
	var path := _new_path("solo-panel-paid")
	var seed := Journey.new(path, null, key)
	seed.load_data()
	_check(seed.accept_recording(_any_fixture("cooperative/rolling-home-v2-" + stage_id + "-a")), "Paid fixture accepts the first turn")
	var store := AccessTests.Store.new()
	store._configuration = {"purchase_mode": "google_play", "entitlement_id": "full_journey_play"}
	var app: Node = load(Registry.solo_scene(key)).instantiate()
	app.chapter_key = key
	app.journey = Journey.new(path, null, key)
	app.settings = SETTINGS.duplicate()
	app.purchase_service_factory = func(): return store
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	store.answer(store.requests[-1], true)
	_check(app._prepared and app.mode == "ready" and app.role == "b" and _find_button(app.overlay, AGAIN) != null, "With access the paid chapter offers Play my turn again")
	var bytes := _save_bytes(path)
	store.revoke()
	_check(app.mode == "access", "Withdrawn access replaces the page")
	await app._redo_self()
	app._start_over_ask()
	_check(app.mode == "access" and not app.journey.replacing() and app.journey.role() == "b" and Canonical.same(bytes, _save_bytes(path)), "Without access nothing is played again or started over")
	app.admission.check_access()
	store.answer(store.requests[-1], true)
	await _tap(app, AGAIN)
	_check(app.mode == "ready" and app.role == "a" and app.journey.replacing(), "With access back Play my turn again works")
	app.ending_flow = PlayingEnding.new(app)
	app.mode = EndingFlow.MODE
	store.revoke()
	_check(app.mode == EndingFlow.MODE, "Access re-checked during an ending leaves the scene up: " + str(app.mode))
	await _close(app)

class PlayingEnding extends EndingFlow:
	func playing() -> bool: return true

## Back during the hold at a replay's end (its faces popping) pauses, never leaves.
func _back_on_held_replay() -> void:
	var app := _open(Registry.RELAY, _seeded("held-replay"))
	_check(app.journey.accept_recording(_fixture("relay-a")), "Held replay fixture accepts the first turn")
	app._show_ready()
	app.mode = "replay"
	app.running = false
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(app.mode == "paused" and not app._leaving, "Back on a held replay pauses it: " + str(app.mode))
	await _close(app)

func _open(key: String, path: String) -> Node:
	var app: Node = load(Registry.solo_scene(key)).instantiate()
	app.chapter_key = key
	app.journey = Journey.new(path, null, key)
	app.settings = SETTINGS.duplicate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	return app

## A fresh journal path for the relay's solo page.
func _seeded(label: String) -> String:
	return _new_path("solo-panel-" + label)

func _close(app: Node) -> void:
	app.queue_free()
	await _settle()

## The room page's panel, when the page is drawn on it.
func _panel(app: Node) -> Node:
	return app.overlay.find_child("RoomActionsPanel", true, false)

## What heads the page: the panel's (or card's) news heading.
func _heading(app: Node) -> String:
	var heading := app.overlay.find_child("TurnNewsHeading", true, false) as Label
	return heading.text if heading != null and heading.is_visible_in_tree() else ""

## The card's Home square: first on its title line, before the title, a full
## touch target, named Home for screen readers.
func _home_corner(app: Node) -> bool:
	var home := app.overlay.find_child("CardHome", true, false) as Button
	if home == null or home.get_parent().name != "CardTitleLine" or home.get_index() != 0: return false
	return home.is_visible_in_tree() and home.get_parent().get_child(1) is Label and home.custom_minimum_size.x >= 48.0 and home.custom_minimum_size.y >= 48.0 and home.accessibility_name == PlayerCopy.MENU_HOME

## The pause card's Back square: first on the title line, then Home, then the title, the same size as Home.
func _back_corner(app: Node, label: String) -> bool:
	var back := app.overlay.find_child("CardBack", true, false) as Button
	var home := app.overlay.find_child("CardHome", true, false) as Button
	if back == null or home == null or back.get_parent().name != "CardTitleLine" or back.get_index() != 0 or home.get_index() != 1: return false
	return back.is_visible_in_tree() and back.get_parent().get_child(2) is Label and back.custom_minimum_size == home.custom_minimum_size and back.custom_minimum_size.x >= 48.0 and back.accessibility_name == label

## The page's buttons that show, in order, without the panel's Back.
func _texts(app: Node) -> Array[String]:
	var texts: Array[String] = []
	for button: Button in app.overlay.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.text.is_empty(): texts.append(button.text)
	return texts

## Plays a recording on the real screen up to its review.
func _play(app: Node, recording: Dictionary) -> void:
	app._begin()
	# A turn after the first plays the friend's turn back before its own ticks.
	for _tick in range(100000):
		if app.mode != "watch": break
		app.advance_input({})
	for input: Dictionary in app._simulation.expand_recording_inputs(recording): app.advance_input(input)
	app._finish()
	if app.mode == "bloom": app._process(Preview.COMPLETION_DURATION)
	await _until(app, "review")

func _until(app: Node, wanted: String, msec: int = 0) -> void:
	var deadline := Time.get_ticks_msec() + msec
	var frame := 0
	while frame < 30 or Time.get_ticks_msec() < deadline:
		if app.mode == wanted: return
		frame += 1
		await process_frame

func _card_text(app: Node) -> String:
	return _labels(app.overlay)

func _labels(node: Node) -> String:
	var parts := PackedStringArray()
	for label: Node in node.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree(): parts.append((label as Label).text)
	return "\n".join(parts)

func _any_fixture(name: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/" + name + ".json"))
	if not value is Dictionary:
		_check(false, "Fixture is readable: " + name)
		return {}
	return value

func _tap(app: Node, text: String) -> void:
	await _settle()
	var button := _find_button(app.overlay, text)
	_check(button != null and not button.disabled, "Rendered chapter action is reachable: " + text)
	if button == null or button.disabled: return
	_check(app.ui.get_global_rect().encloses(button.get_global_rect()), "Chapter action stays within the scaled safe viewport: " + text)
	var point := button.get_global_rect().get_center()
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)
	await _settle()

func _settle() -> void:
	await process_frame
	await process_frame

func _cleanup() -> void:
	for path: String in paths:
		var directory := DirAccess.open(path.get_base_dir())
		if directory == null: continue
		for name: String in directory.get_files():
			if name == path.get_file() or name.begins_with(path.get_file() + "."):
				DirAccess.remove_absolute(path.get_base_dir().path_join(name))

# --- Shared helpers ---------------------------------------------------------------

func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text and node.is_visible_in_tree(): return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null: return found
	return null

## Presses a button inside one card (a modal over the page).
func _press_in(card: Node, text: String) -> void:
	var button := _find_button(card, text) if card != null else null
	_check(button != null, "The card offers " + text)
	if button != null: button.pressed.emit()

func _save_bytes(path: String) -> Dictionary:
	var result: Dictionary = {}
	for suffix: String in ["", ".tmp", ".backup"]:
		result[suffix] = FileAccess.get_file_as_bytes(path + suffix) if FileAccess.file_exists(path + suffix) else null
	return result

func _new_path(label: String) -> String:
	var path := "user://relay-preview-" + label + "-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	paths.append(path)
	return path

## A relay-isles@3 stage fixture: "relay-a", "garden-c" ...
func _fixture(name: String) -> Dictionary:
	return _any_fixture("journey/relay-isles-v3-" + name)

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

extends Node3D
const ChapterIndex = preload("res://content/chapters/index.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
## The same chapter presentation can use local practice or a retained online owner.
signal closed
## Start over on a room this phone cannot verify: sent just before closed, for a
## new room of `chapter` (main.gd hosts it through room_hub_flow.gd host_again).
signal new_room_requested(chapter: String)

const Registry = preload("res://services/chapter_registry.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const LetterView = preload("res://presentation/letter/letter_view.gd")
const ForgivingCatches = preload("res://services/forgiving_catches.gd")
const SlotLooks = preload("res://presentation/slot_looks.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Outfit = preload("res://services/outfit.gd")
const OwnLook = preload("res://services/own_look.gd")
const Journey = preload("res://services/relay_journey.gd")
const Controls = preload("res://presentation/chapter_controls.gd")
const ButtonTicks = preload("res://presentation/button_ticks.gd")
const RefreshClock = preload("res://services/refresh_schedule.gd")
const BusyTapGate = preload("res://presentation/busy_tap_gate.gd")
const Joystick = preload("res://presentation/joystick.gd")
const LegacySave = preload("res://services/local_save.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const Frames = preload("res://services/frame_policy.gd")
const Soundscape = preload("res://services/soundscape.gd")
const AbilityState = preload("res://services/ability_state.gd")
const LeaderboardCelebration = preload("res://presentation/leaderboard_celebration.gd")
const ChapterSoundMap = preload("res://services/chapter_sound_map.gd")
## Where a tick's input meets a barrier, or a control its pip may not work.
const BarrierRefusals = preload("res://presentation/barrier_refusals.gd")
const WorldPrewarm = preload("res://services/world_prewarm.gd")
const ReactionPhotos = preload("res://presentation/reaction_photo_flow.gd")
const ReactionStrip = preload("res://presentation/reaction_photo_strip.gd")
const BlockPopup = preload("res://presentation/block_popup.gd")
const ReportPopup = preload("res://presentation/report_popup.gd")
const RedoClient = preload("res://services/redo_client.gd")
const RaceGhostView = preload("res://presentation/race_ghost_view.gd")
const RedoScreen = preload("res://presentation/redo_screen.gd")
const RedoFlow = preload("res://presentation/redo_flow.gd")
const PresenceBadge = preload("res://presentation/friend_presence_badge.gd")
const RoomReadyPanel = preload("res://presentation/room_ready_panel.gd")
const XpLine = preload("res://presentation/xp_line.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const BreakdownView = preload("res://presentation/pollen_breakdown_view.gd")
const RoomActions = preload("res://presentation/room_actions.gd")
const RoomFriendStrip = preload("res://presentation/room_friend_strip.gd")
const RoomPageBuilder = preload("res://presentation/room_page_builder.gd")
const WaitFraming = preload("res://presentation/wait_framing.gd")
## Seconds the room panel's camera takes to ease into a new framing.
const FRAMING_EASE := 0.6
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const DisplayNames = preload("res://services/display_names.gd")
const PartnerFriends = preload("res://services/partner_friends.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const DuelsClient = preload("res://services/duels_client.gd")
const DuelPenalty = preload("res://services/duel_penalty.gd")
const RoomPartnerNames = preload("res://services/room_partner_names.gd")
const MemoryWait = preload("res://presentation/memory_wait.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const Toast = preload("res://presentation/toast.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const AbilityRules = preload("res://core/physical/abilities.gd")
const AbilityFx = preload("res://presentation/kit/ability_fx.gd")
const TurnPaths = preload("res://presentation/kit/turn_paths.gd")
const TurnEndings = preload("res://presentation/turn_endings.gd")
const EndingBadge = preload("res://presentation/ending_badge.gd")
const CREAM := Color("eceddb")
const MINT := Color("a6d9c4")
const MUTED := Color("afc7bd")
const COMPLETION_DURATION := 3.0
const SoloReplayLaunch = preload("res://services/solo_replay_launch.gd")
const TurnTries = preload("res://services/turn_tries.gd")
const EndReactionScreen = preload("res://presentation/end_reaction_screen.gd")
const RunReactions = preload("res://presentation/run_reactions.gd")
const RunReactionPlayer = preload("res://presentation/run_reaction_player.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const QuickChat = preload("res://services/quick_chat.gd")
const QuickChatPlayer = preload("res://presentation/quick_chat_player.gd")
const QuickChatPicker = preload("res://presentation/quick_chat_picker.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const TypedChatDrawer = preload("res://presentation/typed_chat_drawer.gd")
const TypedChatFlow = preload("res://presentation/typed_chat_flow.gd")
const TypedChatGame = preload("res://presentation/typed_chat_game.gd")
const RunReactionStore = preload("res://services/run_reaction_store.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const TurnLine = preload("res://presentation/kit/turn_line.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardRunFlow = preload("res://presentation/hard_run_flow.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const RoomRefreshFlow = preload("res://presentation/room_refresh_flow.gd")
# Short status labels for the shared waiting panel (concept 06).
const WAITING_FOR_FRIEND := "Waiting for friend"
const ROOM_CLOSED := "Room closed"
const WAITING_TURN_SAVED := "Your turn is saved"
const FRIEND_JOINED := "Friend joined"
# Names whose turn is pending once a partner is in the room (concept 06). %s is
# the local nickname, or the partner's short friend code when none is saved.
const WAITING_FOR_PARTNER_TURN := "Waiting for %s's turn"
const CHIP_FILL := Color("1d4b44")

@export var chapter_key := Registry.RELAY
var chapter: Dictionary = {}
var _simulation: Script
var journey: RefCounted = Journey.new()
var online_session: RefCounted
## The player's chapter unlock state, read on demand (Main._chapter_unlocks): the
## letter is readable only where ChapterUnlocks.letter_open says so.
var letter_unlocks := Callable()
var friend_presence: Node
## The phone's live socket (services/live_connection.gd), or null. A hint for
## this room asks the poll for one read now, and while the socket is healthy
## the poll slows to the socket's safety interval.
var live_connection: Node:
	set(value):
		live_connection = value
		if is_instance_valid(value):
			value.room_changed.connect(refresh_flow.on_live_room_changed)
			value.missed_hints.connect(refresh_flow.live_caught_up)
var presence_hud: Label
var _block_popup: CanvasLayer
var _report_popup: CanvasLayer
var _redo_screen: CanvasLayer
var online_refresh_queued := false
var online_request_generation := 0
var reaction_photos_enabled := ReactionPhotos.FEATURE_ENABLED
var reaction_photos: Node
## Native photo service override for tests; null uses the native plugin.
var photo_native: Object
var reaction_strip: Control
var clipboard_copy: Callable = _copy_with_display_server
var definition: Dictionary = {}
var sim: RefCounted
var world: Node3D
var soundscape: Node
## The chapter finished on this visit (_begin_completion), played or watched.
var _completion_live := false
## A solo chapter finished live gets one run id (16 hex characters), claimed once: the server pays a first clear in full and a repeat
## less, once per id, and the end card's XP row is kept under it. Empty for a finish watched or a card reopened.
var _finish_id := ""
var _finish_claimed := false
## The finish went as the chapter's plain first clear (the server does not count finish ids): its XP is kept under the chapter.
var _finish_as_chapter := false
## The chapter's ending scene plays before its card: the chapter finished in
## this screen's own live turn, or (a room) the friend's closing turn landed
## while this screen had the room open and was played back here. A replay's
## completion never sets it (presentation/ending_flow.gd).
var _ending_due := false
## A room this screen showed unfinished: a completion it reads later landed
## while it was open, so the friend's closing turn plays back here first.
var _saw_unfinished := false
## The worn Bell sound has played on this screen (_ring_bell_sound), and
## how long after the end card it rings (seconds).
var _bell_rung := false
const BELL_AFTER := 0.4
## How many pitch steps the worn Bell sound picks between (_bell_variant).
const BELL_VARIANTS := 8
var controls: CanvasLayer
## The wait for the friend's memory at the end of a second turn.
var memory_wait := MemoryWait.new()
## Reactions during a run: the React pill and what records and shows them.
var run_reactions: Button
var run_player := RunReactionPlayer.new()
## Quick chat (core/physical/chat_lines.gd): the bubbles over the pips, the line the picker chose for the next tick, the open picker.
var chat_player := QuickChatPlayer.new()
var _chat_press: Variant = null
var _chat_picker: Control
## Typed chat in this level (presentation/typed_chat_game.gd): made once a live chat turn begins and the server offers it.
var _typed_game: Node
## The room page's typed chat (the left drawer), kept per room so its open state survives a page redraw.
var _typed_page: RefCounted
## The finished turn's own reactions, kept with it when it is saved or sent.
var _review_track: Array = []
var ui: Control
var refresh_schedule := RefreshClock.new()
var online_sync_status: Label
var online_last_checked_ms := -1
var hud: Control
var overlay: Control
var stick: Control
var action_button: Button
var finish_button: Button
var timer_label: Label
var chapter_label: Label
var hint_label: Label
var review: Dictionary = {}
var replay_frames: Array = []
var replay_cursor := 0
var _replay_context: Dictionary = {}
var _continue_replay_context := false
## Open turns: the turns under a replayed closing turn's memory, for _start_replay only.
var _replay_chain: Array = []
var replay_pair_index := -1
var _replay_collection: Array = []
var _solo_replay_only := false
## A friend's redo request on this screen: the chip in play, the nudge, the room page's rows.
var redo_flow := RedoFlow.new(self)
## (parent: Control) -> void: asks once whether to hear about redo requests (notification_flow.gd).
var offer_redo_alerts: Callable
## The redo rows' buttons as last drawn, so a waiting tap keeps its label.
var _redo_buttons: Dictionary = {}
## Every start of a turn counts a try; the pill shows the live turn's count.
var turn_tries := TurnTries.new()
## The turn a replay plays and its memory, for their reactions at its end.
var _replay_runs: Array = []
var _replay_hold := 0
## This screen's hard run (services/hard_run.gd), or null outside hard mode,
## and how the screen shows it (presentation/hard_run_flow.gd).
var hard: RefCounted = null
var hard_flow: RefCounted = HardRunFlow.new(self)
## The chapter's ending scene, played before the card of a chapter finished just now.
var ending_flow: RefCounted = EndingFlow.new(self)
var refresh_flow: RefCounted = RoomRefreshFlow.new(self)
var _live_tries := 0
## A start whose try is still to be counted, at its first tick (see _begin).
var _try_due := false
var _try_slot := ""
## Whether the turn waits on its opening glance at its goal (_glance_at_goal).
var _glancing := false
## Whether the stick was off centre last tick (a fresh move ends the drift follow).
var _stick_was_down := false
var _shown_pill := ""
var _solo_replay_context_error := false
var running := false
var mode := "ready"
var action_pressed := false
## Open turns: an ability use for the next live tick (_with_ability), null for
## none; a Sleep taken this tick dozes once the rules took it (_begin_sleep);
## the way the pip last walked, where the Throw's aim opens.
var _ability_press: Variant = null
## Whether this screen has asked yet whether its level is new (_kept_ability).
var _ability_level_seen := false
var _toast_line: Toast
## The ability bursts (kit/ability_fx.gd) still showing, advanced each frame.
var _ability_bursts: Array = []
## The Throw's trails in flight (item id to trail), ended by the item's landing or loss.
var _throw_trails: Dictionary = {}
## The Throw's ground cues (kit/throw_ring.gd), slot to cue, and the recorded wind-ups the last tick showed, slot to wind.
var _throw_rings: Dictionary = {}
var _throw_winds: Dictionary = {}
## The slots whose pip dozes from a recorded Sleep right now (_note_sleep), by slot.
var _recorded_dozes: Dictionary = {}
var _sleep_due := false
var _facing_move := Vector2(1, 0)
var stage: Dictionary = {}
var checkpoint: Dictionary = {}
var prior: Dictionary = {}
var role := "a"
var settings: Dictionary = {}
var save_photo_prompt_preference: Callable
var turn_notification_status: Callable
var enable_turn_notifications: Callable
var share_current_room: Callable
## Main's view of this room's sharing: {"shared": bool, "busy": bool}.
var room_share_state: Callable
## func(snapshot, chapter_key) -> Control or null: the leaderboard line on a
## finished together run's card (presentation/board_feedback_flow.gd). Main sets
## it, and that flow may celebrate the run's place over this screen's ui.
var board_line: Callable
## services/partner_friends.gd: whether this room offers to add its partner as
## a friend, and the request. Main sets it; without it nothing is offered.
var partner_friends: RefCounted
## func(item_id) -> bool, awaited: wears an item an item bloom just brought
## (presentation/wardrobe_flow.gd wear_item); and func() -> bool, whether the
## Wardrobe is on now. Main sets both; without them the card offers no Wear it.
## Friends' flow (presentation/friends_flow.gd) for Turn saved's people strip: set by Main, null where there is none.
var people_flow: Object = null
var _asked_partner := false
var wear_item: Callable
var wear_available: Callable
var _sharing_room := false
var _room_ready_panel: Control
## Notes from outside the room (a friend's room is ready, a tapped notification
## that waits), newest last. Each card of this room visit shows them.
var _deferred_notes: PackedStringArray = []
const DEFERRED_NOTES := 3
var _room_camera: Dictionary = {}
var _camera_tween: Tween
## The room panel's framing is on screen; a redraw in the same frame keeps
## easing from what was shown (_shown_framing) instead of starting over.
var _room_framed := false
var _shown_framing: Dictionary = {}
## Begin and Resume on the ready card, by action, for the busy-tap gate.
var _ready_turn_buttons: Dictionary = {}
var notification_hint: Label
var notification_offer: Button
var _waiting_notify_section := false
var _waiting_notify_offered := false
## The room action table state drawn now ("" for any other card).
var _room_state := ""
var completion_remaining := 0.0
var _completion_is_replay := false
var backgrounded := false
## Solo ticks played since the last hand-over to the solo tally (_hand_solo_time).
var _solo_ticks := 0
var _retry_cancel: Callable
## Solo work that will hold the screen for a noticeable time waits behind a
## card that is drawn first (see _after_visible_wait).
const VISIBLE_WAIT_USEC := 150000
## How long a drowned spirit is seen going under before the review card.
const DROWN_BEAT_FRAMES := 45
var _drown_frames := 0
## The turn ending being shown (turn_endings.gd), or {}.
var _ending: Dictionary = {}
var _wait_then: Callable
var _wait_frames := 0
## The solo live simulation the ready card set up, as it was then. Start turn
## plays it instead of setting up the same turn twice.
var _fresh_live: Dictionary = {}
const Reaper = preload("res://services/worker_reaper.gd")
const ScreenSwitch = preload("res://services/screen_switch.gd")
const OpeningCard = preload("res://presentation/chapter_loading_card.gd")
const Proofs = preload("res://services/journey_proofs.gd")
const Typed = preload("res://services/typed_values.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const CheckpointPairs = preload("res://services/checkpoint_pairs.gd")
const PollenResultLine = preload("res://presentation/pollen_result_line.gd")
const PeopleStrip = preload("res://presentation/kit/people_strip.gd")
const TurnLooks = preload("res://services/turn_looks.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const SoloTally = preload("res://services/solo_tally.gd")
## Live solo ticks are handed to the solo tally in chunks this size (30 s), and when play stops.
const SOLO_TIME_CHUNK := 900
## The turn after a solo first turn, set up on a worker while its review card
## is up, so Save turn need not replay that turn again on this thread. Joined
## in _process once it ends, before use; leaving hands it to the reaper.
var _prefetch_thread: Thread
## The check of the turn just finished, running on its worker (_start_turn_check).
var _check_thread: Thread
var _check_job: Dictionary = {}
## A reopened finished chapter's final scene, set up on its worker
## (_start_final_scene), and what it built.
var _scene_thread: Thread
var _scene_built: Dictionary = {}
var _prefetch_job: Dictionary = {}
var _prefetch_built: Dictionary = {}
var _leaving := false
## A long chapter's solo journal loads on a worker (it replays every saved
## stage the proof cache does not already know); nothing reads it until joined.
var _journal_loader: RefCounted
var _leave_after_load := false
## A staged world build, asked for by Main's chapter open behind its card
## (request_staged_build): the world builds over several frames, a few
## milliseconds each, while this screen waits in "loading" and the card keeps
## moving; or by Main's online room open (staged_room_open). Any other way of
## making this screen builds the world at once.
## Every chapter stages (island_world.build_staged), straight to the stage the
## screen opens on, a slice of each frame sized to the device
## (island_world.frame_budget_usec). Tests set staged_build_usec to stage a
## build however fast the machine is; 0 leaves the slice to the world.
static var staged_build_usec := 0
static var _staged_request := ""
static var _letter_unlocks := Callable()
## Main's online room open (main.gd _enter_online_relay) sets this before
## adding the room screen: its world builds the same staged way, straight to
## the room's stage, behind this screen's own loading card. It built in the
## frame Main added the screen (a Turn of the Tide room held one desktop frame
## for 130 to 195 ms). Any other way of making an online screen builds at once.
var staged_room_open := false
var _world_building := false
var _leave_after_build := false

## Main asks for one staged build of the scene it is about to open.
static func request_staged_build(scene: String) -> void:
	_staged_request = scene

## Main hands the next solo lobby its unlock state (letter_unlocks), as it hands the staged build.
## The state is read now and kept as a value: Main frees itself when the chapter
## opens, and a Callable on it would turn invalid before the page is drawn.
static func request_letter_unlocks(source: Callable) -> void:
	if not source.is_valid():
		_letter_unlocks = Callable()
		return
	var state: Dictionary = source.call()
	_letter_unlocks = func() -> Dictionary: return state

## True while the world is still being built (the chapter card waits for it).
func building() -> bool:
	return _world_building
var _loading_label: Label
## The bridges at the previous tick, for cues that name the bridge that opened.
var _sound_seen: Dictionary = {}
## This turn's refusal finder: its pushes and locked controls ride each tick's
## snapshot into the tick's sounds and the world.
var _refusals := BarrierRefusals.new()
var title_font: Font
var modal_shade: ColorRect
## A replay whose room changed under it locks this screen with an error.
var _room_context_lost := false


func _ready() -> void:
	if settings.is_empty():
		var old_save := LegacySave.new()
		old_save.load_data()
		settings = old_save.data.settings.duplicate(true)
	if online_session != null:
		journey = online_session.coordinator
		chapter_key = journey.chapter_key()
	chapter = Registry.descriptor(chapter_key)
	if online_session == null:
		letter_unlocks = _letter_unlocks
		_letter_unlocks = Callable()
	if chapter.is_empty():
		_build_ui()
		_show_error(PlayerCopy.RELAY_PREVIEW_7D6EECC5B2C3)
		return
	definition = Registry.definition(chapter_key)
	_simulation = Registry.simulation_script(chapter_key)
	sim = _simulation.new()
	# Only an open Main made as a solo replay reads the context; never online.
	var injected := SoloReplayLaunch.consume(solo_replay_rules(chapter_key, definition, _simulation)) if SoloReplayLaunch.claim(online_session != null) else {"status": "none"}
	if injected.get("status") == "error":
		_solo_replay_context_error = true
	elif injected.get("status") == "consumed":
		_solo_replay_only = true
		_replay_collection = injected.context.accepted_pairs.duplicate(true)
		replay_pair_index = int(injected.context.get("start_stage_index", injected.context.selected_stage_index))
	_claim_hard()
	var staged: bool = staged_room_open if online_session != null else (not scene_file_path.is_empty() and _staged_request == scene_file_path)
	_staged_request = ""
	if online_session == null and not _solo_replay_only and not _solo_replay_context_error:
		if _hard_on():
			journey = Journey.new(HardMode.journal_path(chapter_key), null, chapter_key)
		elif journey == null or journey.chapter_key() != chapter_key:
			journey = Journey.new("", null, chapter_key)
		# A staged open loads every journal on the worker, behind the card: its
		# read, parse and check held the scene-change frame (tens of ms here).
		if _loads_threaded() or staged:
			_journal_loader = JournalLoader.new()
			if _journal_loader.start(journey) != OK: _journal_loader = null
		if _journal_loader == null: journey.load_data()
	soundscape = Soundscape.new()
	soundscape.configure(settings)
	add_child(soundscape)
	world = Registry.world_script(chapter_key).new()
	world.fold_over_frames = true
	add_child(world)
	GraphicsPolicy.apply(world, settings)
	world.footstep.connect(func(spirit: String, surface: String):
		if _pips_heard(): soundscape.play_footstep(spirit, surface))
	world.hopped.connect(func(spirit: String, kind: String):
		if _pips_heard(): soundscape.play_hop(spirit, kind))
	world.reunion.connect(func():
		if running and mode in ["play", "replay", "watch"]: soundscape.play_reunion())
	# A big change buzzes only in the player's own turn (theirs or their memory's).
	world.big_change_haptic = func(duration_ms: int, amplitude: float) -> void:
		if running and mode == "play": soundscape.haptic(duration_ms, amplitude)
	# The level is this screen's place from the start, so a chapter reopened finished (its card, its ending) has its track and bed too.
	soundscape.listen_to(world, chapter_key)
	world.reduced_motion = bool(settings.get("reduced_motion", false))
	world.big_change_shake = bool(settings.get("haptics", true))
	# Solo pips are built in the player's look, so the ready card shows it too.
	if online_session == null: _dress([])
	if staged and OpeningCard.covering():
		# Main's opening card covers this screen: its controls and loading
		# card are made at the start of the next frame (before any step of
		# the build resumes), not in the frame of the scene change; that frame
		# shows the empty stage under the card. Anything of this screen that
		# runs earlier (input, its own frame) makes them first
		# (_finish_ready_due). An open quick enough to show no card makes
		# them at once, so its own loading card is drawn in this frame.
		mode = "loading"
		running = false
		_controls_due = true
		get_tree().process_frame.connect(_finish_ready_due, CONNECT_ONE_SHOT)
		_build_world_staged()
		return
	if staged: _build_world_staged()
	else: world.load_level(definition)
	_finish_ready()

## A staged open's controls are still to be made (see _ready).
var _controls_due := false

## Makes a staged open's controls and loading card now, if still due.
func _finish_ready_due() -> void:
	if not _controls_due or not is_inside_tree(): return
	_controls_due = false
	_finish_ready()

## The rest of _ready: the controls, then the first view or the loading card.
func _finish_ready() -> void:
	_build_ui()
	world.configure_camera_exploration(_camera_exploration_active, _camera_exploration_allowed)
	world.camera_exploration.frame_applied.connect(_position_replay_photos)
	if online_session != null and reaction_photos_enabled:
		reaction_photos = ReactionPhotos.new()
		reaction_photos.native_override = photo_native
		reaction_photos.configure(self, online_session)
		reaction_photos.prompts_enabled = _photo_prompts_enabled
		reaction_photos.save_prompt_preference = _save_photo_prompts
		reaction_photos.reduced_motion = func() -> bool: return bool(settings.get("reduced_motion", false))
		add_child(reaction_photos)
		reaction_strip = ReactionStrip.new()
		reaction_strip.configure(online_session)
		reaction_strip.report_requested.connect(_report_partner_photo)
		reaction_strip.edit_requested.connect(_edit_replay_photo)
		hud.add_child(reaction_strip)
		reaction_strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_resize)
	_resize()
	get_tree().auto_accept_quit = false
	if _world_building: _show_journal_loading()
	else: _show_first_view()


func _show_first_view() -> void:
	if _solo_replay_context_error:
		_show_error(PlayerCopy.RELAY_PREVIEW_3DB2A54BEB93)
	elif _solo_replay_only:
		_play_collection_pair()
	else:
		_show_ready()
		_resume_photo()


## A turn of this room may still wait for its photo: After You closed while the camera was
## open. Its photo card opens again with that photo (reaction_photo_flow.gd).
func _resume_photo() -> void:
	if online_session == null or not is_instance_valid(reaction_photos) or mode not in ["ready", "online_waiting"]: return
	var room_id := str(journey.snapshot().get("room_id", ""))
	if room_id.is_empty(): return
	reaction_photos.resume_for_room(room_id, _show_ready, func() -> bool: return mode in ["ready", "online_waiting"] and not running and not _leaving and not backgrounded)


## Builds the world a few milliseconds a frame (see staged_build_usec). The
## world does not run until it is whole, and is not drawn either: drawing the
## half-built world under the card took a growing share of every build frame.
## Once whole it shows over a few frames (island_world.reveal_staged), still
## behind the card. Back waits for the build and the reveal to finish.
## It builds the stage the screen opens on. The journal, loading on its
## worker, names that stage only once joined, so the build waits for it
## behind the card, then builds that stage once.
func _build_world_staged() -> void:
	_world_building = true
	var held := world.process_mode
	world.process_mode = Node.PROCESS_MODE_DISABLED
	var shown := world.visible
	world.visible = false
	var waited := false
	while _journal_loader != null and not _leaving:
		await get_tree().process_frame
		waited = true
		_finish_ready_due()
		# Joined here as soon as it ends, not a frame later from _process.
		if mode == "loading": _poll_journal_load()
	# The build never starts in the frame this screen entered: that frame
	# draws the loading card (an online room's open has just checked the room
	# in it), and the frame cap the build's slice reads has caught up with
	# the build (frame_policy.gd LOADING).
	if not waited and not _leaving:
		await get_tree().process_frame
		_finish_ready_due()
	if not _leaving and not _leave_after_build:
		# The ready card's fresh turn is set up on a worker meanwhile (it
		# replays the partner's turn): the same setup the card would run.
		_start_opening_turn()
		await world.build_staged(definition, staged_build_usec, _opening_stage_id())
		# A Home warm-up of this stage would only build it again (world_prewarm.gd).
		var built: Variant = world.get("_built_stage_id")
		if built is String and not _leaving and not _leave_after_build: WorldPrewarm.note_built(chapter_key, built)
		if shown: await world.reveal_staged()
		# The ready card is built in a frame of its own, not on the build's last.
		await get_tree().process_frame
		while _prefetch_thread != null and _prefetch_thread.is_alive() and not _leaving:
			await get_tree().process_frame
	world.process_mode = held
	world.visible = shown
	_world_building = false
	if _leaving: return
	if _leave_after_build:
		_leave()
	elif mode == "loading" and _journal_loader == null:
		_show_first_view()

## A ready card whose turn replays its partner's turn to set up (First Steps
## and Relay; the other rules take the journey's proof) sets it up on a
## worker during the build, as Save turn's prefetch does (_prefetch_turn).
func _start_opening_turn() -> void:
	if online_session != null or _solo_replay_only or _solo_replay_context_error or journey == null or _journal_loader != null: return
	if journey.read_only or not journey.has_method("next_turn_job") or journey.chapter_complete(): return
	var job: Dictionary = journey.next_turn_job({}, true)
	if not job.is_empty() and Proofs.setup_replays(job): _prefetch_turn(job)

## The stage the first view shows, as far as this screen knows before its
## world is built: the solo journal's or the room's current stage, or its
## last for a finished chapter, or a collection replay's stage. "" (the first
## stage) for anything else. A guess that misses costs only a rebuild of the
## right stage (island_world.present_stage).
func _opening_stage_id() -> String:
	if _solo_replay_only:
		# A replay from the collection plays its chosen stage.
		if replay_pair_index < 0 or replay_pair_index >= _replay_collection.size() or not _replay_collection[replay_pair_index] is Dictionary: return ""
		var pair: Dictionary = _replay_collection[replay_pair_index]
		return str(pair.b.get("stage_id", "")) if pair.get("b") is Dictionary else ""
	if _solo_replay_context_error or journey == null or _journal_loader != null: return ""
	if journey.read_only or not journey.has_method("stage_id"): return ""
	if journey.chapter_complete():
		var stages: Array = definition.get("stages", [])
		return str(stages[-1].get("id", "")) if not stages.is_empty() and stages[-1] is Dictionary else ""
	return str(journey.stage_id())


## Chapters with more than two stages: up to a dozen saved turns to replay.
func _loads_threaded() -> bool:
	return int(chapter.get("stage_count", 2)) > 2

func _show_journal_loading() -> void:
	mode = "loading"
	running = false
	# A room keeps no saved paths on this device: its card says only that the room opens.
	var card := _card("Opening your chapter", PlayerCopy.HUB_OPENING_ROOM if online_session != null else PlayerCopy.LIGHTHOUSE_PREVIEW_E52C132C24BE)
	if online_session == null:
		_loading_label = _label(PlayerCopy.LIGHTHOUSE_PREVIEW_DA74C3A728FC, 18)
		card.add_child(_loading_label)
	_card_home()

## Joins the journal worker once it ends; the journal is used only after that.
func _poll_journal_load() -> void:
	if _journal_loader == null or not _journal_loader.ready(): return
	var loaded: RefCounted = _journal_loader.take_result()
	_journal_loader = null
	if _leave_after_load:
		_leave()
		return
	if loaded == null:
		_show_error(PlayerCopy.LIGHTHOUSE_PREVIEW_E51024E31751)
		return
	journey = loaded
	_show_ready()

## What a solo replay hand-off must hold for this chapter (services/solo_replay_launch.gd):
## every accepted pair rebuilds its stage's checkpoint from the chapter's start.
static func solo_replay_rules(chapter: String, level: Dictionary, simulation_script: Script) -> Dictionary:
	var stage_ids: Array = []
	for stage: Variant in level.get("stages", []):
		stage_ids.append(str(stage.get("id", stage.get("stage_id", ""))) if stage is Dictionary else "")
	return {"chapter_key": chapter, "stage_ids": stage_ids, "pairs_valid": func(pairs: Array) -> bool:
		var checkpoint: Dictionary = Registry.initial_checkpoint(chapter)
		if checkpoint.is_empty(): return false
		for pair: Dictionary in pairs:
			var derived: Dictionary = CheckpointPairs.derive(simulation_script, level, checkpoint, pair)
			if not derived.get("valid", false) or not derived.get("checkpoint") is Dictionary: return false
			checkpoint = derived.checkpoint
		return true}


func _build_ui() -> void:
	controls=Controls.new()
	controls.settings=settings.duplicate(true)
	add_child(controls)
	# A card, menu or letter over the level muffles its world (sound included).
	if soundscape != null: soundscape.muffle_under(controls)
	ui=controls.ui
	hud=controls.hud
	overlay=controls.overlay
	stick=controls.stick
	action_button=controls.action_button
	finish_button=controls.finish_button
	timer_label=controls.timer_label
	chapter_label=controls.chapter_label
	hint_label=controls.hint_label
	title_font=controls.title_font
	controls.pause_requested.connect(_pause)
	controls.redo_chip_pressed.connect(func() -> void: redo_flow.ask(controls.redo_chip))
	controls.watch_view(world)
	controls.action_requested.connect(_request_action)
	controls.finish_requested.connect(_finish)
	controls.skip_wait_requested.connect(_skip_memory_wait)
	controls.ability_requested.connect(_request_ability)
	controls.chat_requested.connect(_chat_tapped)
	controls.throw_aim.aimed.connect(_throw_aimed)
	controls.throw_aim.cancelled.connect(_throw_cancelled)
	controls.throw_aim.sounded.connect(_throw_aim_sounded)
	run_reactions = RunReactions.new()
	run_reactions.settings = settings
	run_reactions.visible = false
	controls.dock_beside_finish(run_reactions, RunReactions.SIZE)
	run_reactions.reacted.connect(_react_in_run)
	if _presence_available():
		presence_hud = _presence_badge()
		hud.add_child(presence_hud)
		presence_hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		presence_hud.offset_left = -270
		presence_hud.offset_right = -36
		presence_hud.offset_top = 88
		presence_hud.offset_bottom = 112
		presence_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _photo_prompts_enabled() -> bool:
	return bool(settings.get("photo_prompts", true))

func _save_photo_prompts(enabled: bool) -> bool:
	if not save_photo_prompt_preference.is_valid() or save_photo_prompt_preference.call(enabled) != true:
		return false
	settings.photo_prompts = enabled
	return true


func _anchor_rect(control: Control, preset: int, rect: Rect2) -> void:
	# Set offsets, not absolute positions, after the control has a parent.
	control.set_anchors_and_offsets_preset(preset)
	control.offset_left = rect.position.x
	control.offset_top = rect.position.y
	control.offset_right = rect.end.x
	control.offset_bottom = rect.end.y


func _resize() -> void:
	if not is_inside_tree(): return
	if is_instance_valid(controls): controls._resize()
	if is_instance_valid(_room_ready_panel) and mode in ["ready", "online_waiting"]:
		if ui.size.x < 880 or _room_ready_panel.short_layout != (ui.size.y < 640): _show_ready.call_deferred()
		else: _frame_ready_world.call_deferred()


func _style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(16)
	style.set_border_width_all(1)
	style.border_color = Color("54766a")
	return style


func _label(text: String, size: int = 20) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _action_button(action_id: String, callback: Callable, primary: Variant = null) -> Button:
	var button: Button = controls.button_for(action_id, callback, primary)
	# A hard run never offers a way to play a turn again (services/hard_mode.gd).
	if not hard_flow.offers(action_id):
		button.visible = false
		button.disabled = true
	# A duel's Try again says what it costs: a second on the pair's time (services/duel_penalty.gd).
	elif action_id in ["retry", "try_again"] and _duel_room(): controls.attach_penalty(button, DuelPenalty.RETRY_SECONDS)
	return button


func _button(text: String, callback: Callable, primary: bool=true) -> Button:
	return controls.button(text,callback,primary)


func _card(title: String, body: String) -> VBoxContainer:
	var card := _plain_card(title, body)
	if _presence_available(): card.add_child(_presence_badge())
	return card

## The optional photo card's place: the room's dimmed overlay, cleared for the polaroid card
## that reaction_photo_flow.gd builds.
func _photo_overlay() -> Control:
	_plain_card("", "")
	controls.modal_scroll = null
	controls.modal_stack = null
	for child: Node in overlay.get_children():
		if child == controls.modal_shade: continue
		overlay.remove_child(child)
		child.queue_free()
	return overlay

func _plain_card(title: String, body: String) -> VBoxContainer:
	_leave_room_page()
	var card: VBoxContainer=controls.card(title,body)
	modal_shade=controls.modal_shade
	_show_deferred_notes.call_deferred()
	return card

## What every card does to the room page first: the live world and its
## panel stop, and the turn's state is let go.
func _leave_room_page() -> void:
	_end_glance()
	if is_instance_valid(world) and world.has_method("set_goal_beacon_live"): world.set_goal_beacon_live(false)
	_restore_ready_world()
	_room_ready_panel = null
	_set_room_state("")
	_ready_turn_buttons.clear()
	running=false
	action_pressed=false

func _presence_available() -> bool:
	return is_instance_valid(friend_presence) and online_session != null and RoomPartnerNames.presence_shown(str(journey.snapshot().get("room_id", "")) if journey != null else "")

func _presence_badge() -> Label:
	var badge := PresenceBadge.new()
	badge.configure(friend_presence, "v2", str(journey.snapshot().get("room_id", "")))
	return badge


func _show_ready() -> void:
	refresh_flow.forget_owed_redraw()
	if _journal_loader != null or _world_building:
		_show_journal_loading()
		return
	_restore_ready_world()
	if _room_context_lost:
		_show_error(PlayerCopy.RELAY_PREVIEW_17179ABFBE5C)
		return
	_clear_reaction_view()
	_replay_collection = []
	mode = "ready"
	replay_pair_index = -1
	if journey.read_only:
		_show_error(journey.last_error)
		return
	if _room_gone():
		_show_room_gone()
		return
	# A turn refused after a hard room started again belongs to the old run.
	hard_flow.settle_held()
	if online_session != null and not journey.pending().is_empty():
		_show_online_waiting()
		return
	if _ordinary_redo_available() and not redo_flow.replacing():
		var redo: RefCounted = online_session.redo_client()
		if not redo.busy: redo.bind_room("relay",journey.snapshot())
		if redo.accept_pending():
			_show_online_waiting()
			return
	if hard_flow.holds(): return
	if journey.chapter_complete():
		_show_completed()
		return
	_saw_unfinished = true
	if online_session != null and not journey.my_turn():
		_show_online_waiting()
		return
	checkpoint = journey.checkpoint()
	prior = journey.prior_recording()
	role = journey.role()
	for item: Dictionary in definition.stages:
		if str(item.id) == journey.stage_id():
			stage = item
	if not _reset_live():
		return
	world.present(sim.snapshot(), true)
	var body := _chapter_body(int(checkpoint.stage_index), role, stage)
	body += hard_flow.ready_note()
	var invited: bool = online_session != null and not online_session.invitation_code().is_empty()
	var joined: bool = online_session != null and journey.snapshot().get("guest_id") != null
	if invited and not joined:
		body += "\n\nInvitation: " + ShareCodes.display(ShareCodes.ROOM, online_session.invitation_code())
	var title: String = hard_flow.heading(_turn_title(int(checkpoint.stage_index), role))
	var compact: bool = _room_panel_fits()
	var facts := _room_facts()
	# A friend's start over request leads the page (redo_flow.gd): its rows follow.
	var start_over_asked: bool = online_session != null and _room_fact("start_over_answer", "", {})
	if start_over_asked: title = PlayerCopy.START_OVER_ASKED_FOR % FriendNicknames.sentence_start(_waiting_partner_name(journey.snapshot()))
	var news := {} if start_over_asked else _turn_news()
	if compact:
		var hint: String = PlayerCopy.START_OVER_LINE if start_over_asked else PlayerCopy.from_canonical(str(Registry.stage_presentation(chapter_key,stage)["hint_"+role]), online_session == null) + hard_flow.ready_note()
		var panel := _ordinary_room_card(title,hint)
		_set_room_state(RoomActions.panel_state("ready", facts))
		# A solo chapter has no friend strip: the panel opens on what just happened.
		if online_session != null: _add_friend_strip(panel, joined)
		_add_news(RoomPageBuilder.group(panel, 4), news)
		_add_room_panel_actions(panel, facts)
	else:
		var card := _plain_card(title,body)
		_add_news(card, news, true)
		# Before a friend joins, the invitation heading already states that status.
		if _presence_available() and (joined or not invited): card.add_child(_presence_badge())
		_set_room_state("ready_card")
		if invited: _add_friend_status(card, joined)
		_add_room_actions(card, "ready_card", "invite", facts)
		_add_room_actions(card, "ready_card", "turn", facts)
		_add_chapter_letter(card)
	# A tap still waiting keeps its label on the redrawn button.
	if _turn_gate != null and _ready_turn_buttons.has(_turn_gate_action): _turn_gate.follow(_ready_turn_buttons[_turn_gate_action])
	if online_session != null:
		redo_flow.start_if_accepted.call_deferred()
		redo_flow.ensure_read.call_deferred()
	redo_flow.offer_owed_alerts.call_deferred()

func _set_room_state(state: String) -> void:
	_room_state = state

## One draw's facts for the room action table: each is read at most once, in
## the order the rows ask for them.
func _room_facts() -> Callable:
	return _room_fact.bind({})

func _room_fact(name: String, state: String, known: Dictionary) -> bool:
	if not known.has(name):
		known[name] = false
		known[name] = _read_room_fact(name, state, known)
	return known[name]

func _read_room_fact(name: String, state: String, known: Dictionary) -> bool:
	match name:
		"online": return online_session != null
		"solo": return online_session == null
		"hard": return _hard_on()
		"ending": return mode == "complete" and ending_flow.offered()
		# A hard run with a saved draft goes on only from it.
		"resume_only": return _hard_on() and _room_fact("draft", state, known)
		"invited": return online_session != null and not online_session.invitation_code().is_empty()
		"joined": return journey.snapshot().get("guest_id") != null
		"share": return _share_available()
		# A solo draft is checked only on Resume, behind the wait card.
		"draft": return journey.has_draft() if journey.has_method("has_draft") else not journey.draft().is_empty()
		"pending": return online_session != null and not journey.pending().is_empty()
		"held": return online_session != null and bool(journey.pending().get("held", false))
		# Turn alerts can be offered and are still off.
		"notifications": return _notifications_available() and not turn_notification_status.call().get("registered", false)
		"alerts": return _notifications_available()
		# A finished chapter always has its replays; otherwise finished pairs,
		# or solo an archived attempt.
		"watchable": return mode == "complete" or not _pairs().is_empty() or (online_session == null and not journey.archived_attempts().is_empty())
		"redo": return _redo_offered()
		"redo_accept": return online_session != null and online_session.redo_client().can_accept()
		"redo_ask": return redo_flow.can_ask()
		"redo_answered": return not redo_flow.answer().is_empty()
		"redo_unsettled": return redo_flow.unsettled()
		# Play my turn again before the friend has it (solo, after any save), and start over (redo_flow.gd).
		"redo_self": return (online_session == null or _bound_redo()) and redo_flow.can_replace()
		"replacing": return redo_flow.replacing()
		"start_over_ask": return (online_session == null or _bound_redo()) and redo_flow.can_ask_start_over()
		"start_over_answer": return _bound_redo() and redo_flow.can_answer_start_over()
		"start_over_answered": return _bound_redo() and not redo_flow.start_over_line().is_empty()
		"my_turn": return journey.my_turn()
		"photo": return not _recent_photo_receipt().is_empty()
		"safety": return _safety_available()
		"partner_addable": return _partner_friend_state() == PartnerFriends.ADDABLE
		"partner_requested": return _partner_friend_state() == PartnerFriends.REQUESTED
	push_error("Unknown room action fact: " + name)
	return false

## Each RoomActions row's hooks on this screen, by id:
##   run: a plain row's handler; the row's bind and with_receipt give its
##   arguments.
##   widget: builds and wires a widget row. It takes (parent, id, facts, look)
##   and returns the row's button, if any.
##   drawn: told about the row's button once it is drawn.
## Method references, not names, so renaming or moving a handler is a parse
## error. They still call by name, so a subclass's override answers.
var _room_hooks: Dictionary = {}
func _room_action_hooks() -> Dictionary:
	if not _room_hooks.is_empty(): return _room_hooks
	_room_hooks = {
		"copy_code": {"widget": _add_invitation_code_row},
		"copy_code_button": {"widget": _add_copy_code_button},
		"share": {"widget": _add_share_row},
		"check_saved": {"run": _online_refresh},
		"keep_held": {"run": _keep_held_turn},
		"alerts": {"widget": _add_alerts_status},
		"notify": {"run": _enable_turn_notifications, "drawn": _track_notify_offer},
		"resume": {"run": _turn_tap, "drawn": _track_turn_button},
		"record": {"run": _turn_tap, "drawn": _track_turn_button},
		"replays": {"run": _play_replays},
		"local_replays": {"run": _show_local_replays},
		"redo_play": {"run": _redo_play, "drawn": _track_redo_play},
		"redo_keep": {"run": _redo_keep, "drawn": _track_redo_keep},
		"redo": {"run": _redo_ask, "drawn": _track_redo_ask},
		"redo_status": {"widget": _add_redo_status},
		"redo_retry": {"run": _open_redo},
		"redo_self": {"run": _redo_self, "drawn": _track_redo_self},
		"redo_self_keep": {"run": _redo_self_keep, "drawn": _track_redo_self_keep},
		"start_over": {"run": _start_over_ask, "drawn": _track_start_over_ask},
		"start_over_status": {"widget": _add_start_over_status},
		"start_over_agree": {"run": _start_over_agree, "drawn": _track_start_over_agree},
		"start_over_keep": {"run": _start_over_keep, "drawn": _track_start_over_keep},
		"photo": {"run": _offer_recent_photo},
		"hard_again": {"run": _hard_again},
		"ending": {"run": _watch_ending},
		"new_room": {"run": _create_another_room, "drawn": _track_new_room_button},
		"add_friend": {"run": _add_partner_friend},
		"friend_requested": {"run": _partner_friend_requested},
		"safety": {"run": _open_report},
		"report": {"run": _open_report},
		"block": {"run": _open_block},
		"back": {"widget": _add_card_home},
	}
	return _room_hooks

## A plain table row's handler, with its bound arguments and, for a
## with_receipt row, the receipt it was drawn for.
func _room_action_handler(id: String) -> Callable:
	var row: Dictionary = RoomActions.ACTIONS[id]
	var run: Callable = _room_action_hooks()[id].run.bindv(row.get("bind", []))
	return run.bind(_recent_photo_receipt()) if row.get("with_receipt", false) else run

## A plain table row as the shared action button or a plain card button, cream
## when its slot's look (or, where the look leaves it, the row) says so.
func _room_action_button(id: String, facts: Callable, cream: bool) -> Button:
	var row: Dictionary = RoomActions.ACTIONS[id]
	var run := _room_action_handler(id)
	if row.has("button"):
		var shared := _action_button(str(row.button), run, cream)
		shared.text = RoomActions.label(id, facts)
		return shared
	return _button(RoomActions.label(id, facts), run, cream)

## One slot of a room state, in the table's order and its slot's look.
func _add_room_actions(parent: Container, state: String, slot: String, facts: Callable) -> void:
	var look := RoomActions.look(state, slot, is_instance_valid(_room_ready_panel) and _room_ready_panel.short_layout)
	for id: String in RoomActions.shown(state, slot, facts): _add_room_action(parent, id, facts, look)

## A wide panel's actions under its status: the invitation, a divider, the
## cream rows, the outlined rows, then the last line's rows side by side.
func _add_room_panel_actions(card: VBoxContainer, facts: Callable) -> void:
	var state := _room_state
	if not RoomActions.shown(state, "invite", facts).is_empty(): _add_room_actions(RoomPageBuilder.group(card, 8), state, "invite", facts)
	# The divider sets the turn's actions apart (RoomPageBuilder.divide: never around nothing); an invitation that
	# leads the panel's actions (a cream Share) stays one block with the code above it.
	var primary := RoomActions.shown(state, "primary", facts)
	var main_rows := primary.size() + RoomActions.shown(state, "turn", facts).size() + RoomActions.shown(state, "pair", facts).size()
	if main_rows > 0 and (primary.is_empty() or RoomActions.ACTIONS[primary[0]].get("section", "") != "invite"): RoomPageBuilder.divide(card)
	_add_room_actions(card, state, "primary", facts)
	_add_room_actions(card, state, "turn", facts)
	var line := HBoxContainer.new()
	line.name = "RoomPanelLastLine"
	line.add_theme_constant_override("separation", 10)
	card.add_child(line)
	_add_room_actions(line, state, "pair", facts)
	# A page with nothing on its last line keeps no gap for it.
	line.visible = line.get_child_count() > 0
	# A destructive action (Start over) comes last and set apart.
	if not RoomActions.shown(state, "last", facts).is_empty():
		RoomPageBuilder.divide(card)
		_add_room_actions(card, state, "last", facts)

## Adds one table row when it applies, drawn in `look` (RoomActions.look), and
## returns its button. A plain row is one button; a widget row is built by its
## widget hook (_room_action_hooks).
func _add_room_action(parent: Container, id: String, facts: Callable = Callable(), look: Dictionary = {}) -> Button:
	if not facts.is_valid(): facts = _room_facts()
	if not RoomActions.applies(id, facts, _room_state): return null
	var row: Dictionary = RoomActions.ACTIONS[id]
	var hooks: Dictionary = _room_action_hooks()[id]
	# One white row per state: the first that wants it (RoomActions.lead).
	var cream: bool = RoomActions.wants_primary(id, look) and RoomActions.lead(_room_state, facts) == id
	if look.has("cream") and not cream: look = look.merged({"cream": false})
	if look.get("heading", false) and row.get("heading", false):
		var divider := HSeparator.new()
		divider.name = "RoomRowDivider"
		parent.add_child(divider)
		var heading := _label(RoomActions.label(id), 17)
		heading.name = "RoomRowHeading"
		heading.add_theme_color_override("font_color", CREAM)
		parent.add_child(heading)
	var button: Button
	if hooks.has("widget"):
		button = hooks.widget.call(parent, id, facts, look)
	else:
		button = _room_action_button(id, facts, cream)
		parent.add_child(button)
	if button == null: return null
	if look.get("icon_only", false): RoomPageBuilder.icon_button(button, row.icon, button.text, true)
	elif look.get("icon", false): RoomPageBuilder.panel_row_look(button, RoomActions.icon(id), cream)
	if look.get("icon", false) and row.get("alert", false): RoomPageBuilder.alert_outline(button)
	if row.get("danger", false): ControlTheme.danger(button, RoomActions.icon(id))
	elif row.get("quiet", false): ControlTheme.danger_quiet(button, RoomActions.icon(id))
	if look.has("height"): button.custom_minimum_size.y = look.height
	if look.get("fill", false): button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if hooks.has("drawn"): hooks.drawn.call(button)
	return button

## Widget rows (widget hooks): each takes (parent, id, facts, look).

## The narrow card's Copy invitation code button and its result line.
func _add_copy_code_button(parent: Container, id: String, _facts: Callable, _look: Dictionary) -> Button:
	var status := RoomPageBuilder.feedback_label("RelayCopyStatus")
	var button := RoomPageBuilder.panel_button(RoomActions.label(id), false)
	button.name = "CopyInvitationCode"
	button.pressed.connect(_copy_invitation.bind(status))
	parent.add_child(button)
	parent.add_child(status)
	return button

## Share and its result line, which shows the row's line where the look has lines.
func _add_share_row(parent: Container, id: String, _facts: Callable, look: Dictionary) -> Button:
	var share := RoomPageBuilder.panel_button(RoomActions.label(id), look.get("cream", false))
	parent.add_child(share)
	var lined: bool = look.get("line", false)
	var status := _label(str(RoomActions.ACTIONS[id].line) if lined else "", 17)
	status.visible = lined
	parent.add_child(status)
	_wire_share(share, status)
	return share

## Turn alerts' status line ("Turn notifications are on", or a problem). It
## shows only when it has something to say; Notify is its own row.
func _add_alerts_status(parent: Container, _id: String, _facts: Callable, _look: Dictionary) -> Button:
	notification_hint = _label("", 16)
	notification_hint.name = "WaitingNotificationHint"
	notification_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(notification_hint)
	# A change in registration redraws the panel (see update_notification_offer).
	_waiting_notify_section = true
	_waiting_notify_offered = not turn_notification_status.call().get("registered", false)
	update_notification_offer()
	return null

## Drawn hooks: each takes the row's button.

## A tap still waiting keeps its label on the redrawn Record or Resume.
func _track_turn_button(button: Button) -> void:
	_ready_turn_buttons[str(button.get_meta("action_id"))] = button

func _track_notify_offer(button: Button) -> void:
	notification_offer = button
	update_notification_offer()

## The online replays row: the finished pairs from the first.
func _play_replays() -> void:
	# A tap proves the app is in front: a focus-out that never got its focus-in (a system popup over the end card) must not block it.
	backgrounded = false
	var before := mode
	replay_pair_index = 0
	_play_collection_pair()
	# A start that bailed without a card or a replay still tells the player why.
	if mode == before and not running:
		replay_pair_index = -1
		OfflineHold.say_reason(PlayerCopy.REFUSED_REPLAY_NOT_STARTED)

## The held turn's row: archive it and read the room again.
func _keep_held_turn() -> void:
	if journey.archive_held_submission():
		_online_refresh()
	else:
		_show_online_waiting()

func _enable_turn_notifications() -> void:
	enable_turn_notifications.call()
	update_notification_offer()

func _chapter_body(stage_index: int, for_role: String, stage_item: Dictionary) -> String:
	return Registry.turn_intro(chapter_key, stage_index) + PlayerCopy.from_canonical(str(Registry.stage_presentation(chapter_key,stage_item)["hint_" + for_role]), online_session == null) + (PlayerCopy.RELAY_PREVIEW_441E8D9C7D61 if online_session != null else PlayerCopy.RELAY_PREVIEW_DC436BB6F967)

func _turn_title(stage_index: int, for_role: String) -> String:
	return "%d / %d  ·  %s" % [stage_index + 1, definition.stages.size(), "Leave a path" if for_role == "a" else "Follow the recording"]

func _room_panel_fits() -> bool:
	# Wide screens use the side panel; narrow ones keep the centred card.
	return ui.size.x >= 880

## What just happened, heading the turn's panel (or card): the turn played
## again, the stage just kept, or this player's saved turn. Read from the saved
## journey or room, so it stays across redraws and reopening. {} when nothing
## leads the turn. A friend's room states its own saved turn on its waiting page.
func _turn_news() -> Dictionary:
	if redo_flow.replacing(): return {"heading": PlayerCopy.REDO_AGAIN_NOTE}
	if journey.chapter_complete(): return {}
	if online_session == null:
		if journey.role() == "b": return {"heading": WAITING_TURN_SAVED}
		if not journey.pairs().is_empty(): return {"heading": str(chapter.checkpoint_title), "sub": str(chapter.checkpoint_text)}
		return {}
	var room: Dictionary = journey.snapshot()
	if str(room.get("active_role", "")) == "a" and int(room.get("stage_index", 0)) > 0: return {"heading": str(chapter.checkpoint_title), "sub": str(chapter.checkpoint_text)}
	return {}

## The news's heading and line on a panel's top group, or (`card`) leading a
## centred card. On the panel a divider follows (_add_room_panel_actions); with
## no news the empty group goes, and nothing stands above the first row.
func _add_news(parent: VBoxContainer, news: Dictionary, card: bool = false) -> void:
	if news.is_empty():
		if not card and parent.get_child_count() == 0:
			parent.get_parent().remove_child(parent)
			parent.queue_free()
		return
	var before := parent.get_child_count()
	var heading := _label(str(news.heading), 30)
	heading.name = "TurnNewsHeading"
	heading.add_theme_font_override("font", title_font)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(heading)
	RoomPageBuilder.waiting_lines(parent, str(news.get("sub", "")), "", PackedStringArray())
	# The stage just kept is the stage cleared card: under stage pay it shows the stage's Pollen, whoever closed it.
	if news.get("pollen", true): _add_pollen_line(parent, _stage_result() if str(news.heading) == str(chapter.checkpoint_title) else {})
	if not card: return
	for index in range(parent.get_child_count() - before): parent.move_child(parent.get_child(before + index), index)

func _ordinary_room_card(title: String, hint: String) -> VBoxContainer:
	_plain_card("", "")
	# The ordinary card's deferred width constraints must not own this layout.
	controls.modal_scroll = null
	controls.modal_stack = null
	for child: Node in overlay.get_children():
		if child == controls.modal_shade: continue
		overlay.remove_child(child)
		child.queue_free()
	controls.modal_shade.color = Color(0.025,0.10,0.10,0.26)
	_room_ready_panel = RoomReadyPanel.new()
	overlay.add_child(_room_ready_panel)
	var card: VBoxContainer = _room_ready_panel.build(str(chapter.title),title,hint,title_font,_leave)
	_room_ready_panel.scene_space.resized.connect(_frame_ready_world.call_deferred)
	var camera: Camera3D = world.camera
	_room_camera = {"transform":camera.transform,"size":camera.size,"keep_aspect":camera.keep_aspect,"h_offset":camera.h_offset,"v_offset":camera.v_offset}
	world.set_process(false)
	_frame_ready_world.call_deferred()
	# The envelope sits on every room page (ready, waiting, finished), here once.
	var envelope: Button = controls.letter_button(chapter_key, _show_chapter_letter, _letter_readable())
	if envelope != null: _room_ready_panel.add_letter(envelope)
	_add_typed_drawer()
	return card

## A queue-made room becomes a chat room once the second phone has read it, which this phone only hears by asking: the room
## page gets its drawer then, and a turn in play its chat button (the live simulation is told by the coordinator).
func _probe_chat_room() -> void:
	if _chat_probing or online_session == null or journey == null or not RoomsApi.chat_supported or not journey.has_method("probe_chat_room"): return
	if mode not in ["ready", "online_waiting", "play", "complete"] or journey.chat_room() or journey.snapshot().get("guest_id") == null: return
	_chat_probing = true
	var found: bool = await journey.probe_chat_room()
	_chat_probing = false
	if found and mode in ["ready", "online_waiting", "complete"] and is_instance_valid(overlay) and overlay.find_child("TypedChatDrawer", false, false) == null: _add_typed_drawer()

var _chat_probing := false

## The chat drawer on a room page (presentation/typed_chat_drawer.gd): nothing at all while the server's typed chat flag is
## off, the room is not a chat room or the friend has not joined. It floats over the page, so nothing else moves.
func _add_typed_drawer() -> void:
	if online_session == null or not RoomsApi.typed_chat_supported or not journey.has_method("chat_room") or not journey.chat_room(): return
	var room: Dictionary = journey.snapshot()
	if room.get("guest_id") == null: return
	var room_id := str(room.get("room_id", ""))
	if _typed_page == null or _typed_page.room_id != room_id:
		_typed_page = TypedChatFlow.new(online_session.typed_chat(), room_id)
		_typed_page.toast = _toast
		_typed_page.card_parent = func() -> Control: return overlay
	var drawer := TypedChatDrawer.new()
	drawer.reduced_motion = bool(settings.get("reduced_motion", false))
	drawer.block = _open_block
	overlay.add_child(drawer)
	drawer.build(_typed_page, _waiting_partner_name(room))
	_typed_page.refresh()

## The chapter's envelope at the foot of a narrow card (the wide pages get it in _ordinary_room_card).
func _add_chapter_letter(card: VBoxContainer) -> void:
	var envelope: Button = controls.letter_button(chapter_key, _show_chapter_letter, _letter_readable())
	if envelope != null: card.add_child(envelope)

## Frames the scene beside the room panel: the whole chapter, then eased in
## closer on the spirits (WaitFraming) while waiting or before recording.
func _frame_ready_world() -> void:
	if _room_camera.is_empty() or not is_instance_valid(_room_ready_panel) or mode not in ["ready", "online_waiting", "complete"]: return
	var target: Rect2 = _room_ready_panel.scene_space.get_global_rect()
	if target.size.x < 80 or target.size.y < 60: return
	var camera: Camera3D = world.camera
	var shown: Dictionary = WaitFraming.of(camera) if _room_framed else _shown_framing.get("framing", {}) if _shown_framing.get("frame", -1) == Engine.get_process_frames() else {}
	_shown_framing = {}
	camera.transform = _room_camera.transform
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.h_offset = _room_camera.h_offset
	camera.v_offset = _room_camera.v_offset
	var viewport := get_viewport().get_visible_rect()
	var whole := WaitFraming.whole(camera, float(_room_camera.size), target, viewport)
	WaitFraming.apply(camera, whole)
	var goal := WaitFraming.closer(camera, _framing_points(), target, viewport)
	_room_framed = true
	_ease_camera(camera, shown if not shown.is_empty() else whole, whole if goal.is_empty() else goal)

## The spirits on the scene, and on this player's turn the goal pieces too.
func _framing_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for actor: Variant in world.actors.values():
		if is_instance_valid(actor) and actor.is_visible_in_tree(): points.append(actor.global_position)
	if mode == "ready" and world.has_method("_doze_anchors"):
		for anchor: Node3D in world._doze_anchors():
			if is_instance_valid(anchor) and anchor.is_inside_tree(): points.append(anchor.global_position)
	return points

func _ease_camera(camera: Camera3D, from: Dictionary, to: Dictionary) -> void:
	_stop_camera_ease()
	if bool(settings.get("reduced_motion", false)) or WaitFraming.same(from, to):
		WaitFraming.apply(camera, to)
		return
	WaitFraming.apply(camera, from)
	_camera_tween = create_tween()
	_camera_tween.tween_method(func(weight: float): if is_instance_valid(camera): WaitFraming.apply(camera, WaitFraming.blend(from, to, weight)), 0.0, 1.0, FRAMING_EASE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_camera_ease() -> void:
	if is_instance_valid(_camera_tween): _camera_tween.kill()
	_camera_tween = null

func _restore_ready_world() -> void:
	if _room_camera.is_empty(): return
	_stop_camera_ease()
	if is_instance_valid(world) and is_instance_valid(world.camera):
		var camera: Camera3D = world.camera
		# A redraw that frames again this frame eases on from here.
		# Leaving (_exit_tree) the camera has left the tree already, and nothing frames again.
		if _room_framed and camera.is_inside_tree(): _shown_framing = {"frame": Engine.get_process_frames(), "framing": WaitFraming.of(camera)}
		camera.transform = _room_camera.transform
		camera.size = _room_camera.size
		camera.keep_aspect = _room_camera.keep_aspect
		camera.h_offset = _room_camera.h_offset
		camera.v_offset = _room_camera.v_offset
		# A world that frames its own view (a stage built after the panel took
		# the camera, a following view) frames it again from where it stands now.
		if world.has_method("_frame_camera") and world.is_inside_tree(): world._frame_camera()
	_room_framed = false
	_room_camera.clear()

func _add_room_status_chip(card: VBoxContainer, fixed_text: String = "") -> PanelContainer:
	# One pill for the room's status: fixed text when the room snapshot already
	# knows it, otherwise the live presence label.
	var text: Label
	if not fixed_text.is_empty():
		text = _label(fixed_text, 16)
		text.add_theme_color_override("font_color", MINT)
	elif _presence_available():
		text = _presence_badge()
	else:
		return null
	var chip := PanelContainer.new()
	chip.name = "RoomStatusChip"
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("panel", ControlTheme.padded(ControlTheme.rounded(CHIP_FILL, 14), 14.0, 6.0))
	chip.add_child(text)
	card.add_child(chip)
	return chip


## The friend-nickname store; tests pass one with its own file. Left empty, the
## device's saved nicknames are read when the waiting card is drawn.
var nickname_store: RefCounted = null
## Open turns (core/physical/open_turns.gd): the stage's turn as the turn line
## chip draws it (kit/turn_line.gd view()), read from the room's coordinator or
## the Solo journal (open_turns()); {} in a replay or on a chapter without open
## turns. `friend` and `offset` are view()'s: the HUD plays the friend's turn
## back as the one before the current turn.
func _open_turns_view(friend: bool = false, offset: int = 0) -> Dictionary:
	if mode == "replay" or not journey.has_method("open_turns"): return {}
	var open: Dictionary = journey.open_turns()
	var index := int(open.get("stage_index", -1))
	if open.is_empty() or index < 0 or index >= definition.stages.size(): return {}
	# Carry-over turns: a later stage starts with the pip its checkpoint names.
	return TurnLine.view(open, OpenTurnStore.first_slot(definition.stages[index], checkpoint), friend, offset)

## The turn line chip in place of the room page's line that names whose turn it
## is (WaitingPartnerLine): the friend's turn and the turns left.
func _add_turn_line(card: Control) -> void:
	var open := _open_turns_view(true)
	var line := card.find_child("WaitingPartnerLine", true, false) as Control
	if open.is_empty() or line == null: return
	var room: Dictionary = journey.snapshot()
	var chip := TurnLine.new(24, bool(settings.get("reduced_motion", false)))
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.friend_id = _partner_id(room)
	chip.show_line(open, _turn_line_name(room))
	line.visible = false
	line.get_parent().add_child(chip)
	line.get_parent().move_child(chip, line.get_index() + 1)

func _waiting_partner_name(room: Dictionary) -> String:
	# The viewer's slot is p0 when they host and p1 when they joined, so the
	# partner is the other player id. Use the local nickname when one is saved,
	# otherwise "a friend" (as the room hub does). Never the raw id.
	var id := _partner_id(room)
	if id.is_empty(): return ""
	var scope: Dictionary = online_session.nickname_scope() if online_session != null and online_session.has_method("nickname_scope") else {}
	var names: RefCounted = nickname_store if nickname_store != null else FriendNicknames.new()
	# A public duel's room: the partner as the duel names them, never "a friend" for a stand-in id.
	var public := RoomPartnerNames.public_partner(str(room.get("room_id", "")), func(friend: String) -> String: return names.display_name(str(scope.server), str(scope.owner), friend) if not scope.is_empty() else "")
	if not public.is_empty(): return public
	if scope.is_empty(): return FriendNicknames.FALLBACK
	return names.display_name(str(scope.server), str(scope.owner), id)


## The Pollen the viewer's latest turn in this room earned, once the server
## confirmed it, on the screen drawn after that turn (`mode` names it). Each
## credit shows once (presentation/pollen_result_line.gd once). A turn still
## being sent has no credit yet, and the last receipt is then an earlier turn's.
## `receipt` is another credit's ({} for that turn), as the end card's room clear.
var _pollen_seen: Dictionary = {}
## () -> {server, owner} of the signed-in player (Main._names_scope), the solo end card's XP row reads its level rules with.
var pollen_scope: Callable
## (level id, finish id) -> String, Main: claims a chapter finished solo at once (services/pollen_client.gd note_solo_clear) and
## returns the run id its XP is kept under ("" for the chapter's first clear, when the server does not count finish ids).
var solo_finished: Callable

## Whose credits this screen shows: the room's player, or a solo game's signed-in player; {} when there is none.
func _pollen_scope() -> Dictionary:
	if online_session != null: return online_session.nickname_scope() if online_session.has_method("nickname_scope") else {}
	return pollen_scope.call() if pollen_scope.is_valid() else {}
func _add_pollen_line(parent: Container, receipt: Dictionary = {}) -> void:
	var scope := _pollen_scope()
	if scope.is_empty() or (online_session != null and not journey.pending().is_empty()): return
	# The XP row's beat (presentation/xp_line.gd) plays on the first showing, its low chime when a new level is reached.
	var motion := {"reduced": bool(settings.get("reduced_motion", false)), "on_level": func() -> void: if is_instance_valid(soundscape): soundscape.play_fixed_cue("ui_level_up")}
	# A solo journey keeps no room receipt: with none given there is nothing to show (its finish names its own receipt).
	if receipt.is_empty() and online_session == null: return
	var line := PollenResultLine.once(_pollen_seen, mode, scope, receipt if not receipt.is_empty() else journey.last_receipt(), MUTED, null, motion)
	if line == null: return
	parent.add_child(line)
	# Pollen arriving sparkles once, the first time its line shows.
	if line.has_meta(PollenResultLine.FIRST_SHOWN) and is_instance_valid(soundscape): soundscape.play_fixed_cue("ui_pollen")

## Stage pay (services/pollen_wallet.gd stage_pay): the newest stage result for
## this room, as _add_pollen_line takes it (which shows it once), or {}.
## The member who did not close the stage gets theirs beside a room read.
func _stage_result() -> Dictionary:
	if online_session == null or not online_session.has_method("nickname_scope"): return {}
	var scope: Dictionary = online_session.nickname_scope()
	if scope.is_empty(): return {}
	return PollenWallet.shared().stage_result(str(scope.server), str(scope.owner), str(journey.snapshot().get("room_id", "")))

## The end card's Pollen: the finishing turn's credit, and the first clear the
## finish paid the friend, which their phone learns from its clear claim, often
## after the card is up; it joins the card then.
var _end_pollen: VBoxContainer = null
## A wide end panel's right column: the Fruit lines and the XP row move there from the Pollen lines.
var _end_right: VBoxContainer = null
func _add_end_pollen(card: Container, right: VBoxContainer = null) -> void:
	_end_pollen = null
	_end_right = right
	if _pollen_scope().is_empty(): return
	_end_pollen = VBoxContainer.new()
	_end_pollen.name = "EndPollenLines"
	_end_pollen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_end_pollen)
	_fill_end_pollen()
	PollenResultLine.watch(_pollen_noted)

func _fill_end_pollen() -> void:
	for line: Node in _end_pollen.get_children():
		_end_pollen.remove_child(line)
		line.queue_free()
	if online_session != null:
		_add_pollen_line(_end_pollen)
		# Stage pay: the last stage's line for the member who did not close it (the closer's is the line above).
		var stage := _stage_result()
		if not stage.is_empty() and stage.recording_hash != str(journey.last_receipt().get("recording_hash", "")): _add_pollen_line(_end_pollen, stage)
		_add_pollen_line(_end_pollen, PollenResultLine.room_clear(str(journey.snapshot().get("room_id", ""))))
	else:
		# A solo game's first clear: the XP it gave, once the claim's answer is in.
		_add_pollen_line(_end_pollen, _solo_receipt())
		if _end_pollen.get_child_count() == 0: _add_solo_waiting_line()
	_end_pollen.visible = _end_pollen.get_child_count() > 0
	if not is_instance_valid(_end_right): return
	for line: Node in _end_right.get_children():
		_end_right.remove_child(line)
		line.queue_free()
	# The Fruit lines first, then the XP row.
	var moved: Array[Node] = []
	var found: Array[Node] = _end_pollen.find_children("*", "Control", true, false)
	for node: Node in found:
		if node.has_meta(BreakdownView.FRUIT_ID): moved.append(node)
	for node: Node in found:
		if node is XpLine.Beat: moved.append(node)
	for node: Node in moved:
		node.get_parent().remove_child(node)
		_end_right.add_child(node)
	_end_right.visible = _end_right.get_child_count() > 0

## A solo finish whose claim has not been answered (offline, or the server refused it for now): the XP it will count, from the
## kept rules, saved with the claim and sent when the phone is next online. Never a silent card.
func _add_solo_waiting_line() -> void:
	var scope := _pollen_scope()
	var level := chapter_key.get_slice("@", 0)
	var wallet: RefCounted = PollenWallet.shared()
	if scope.is_empty() or not wallet.clear_waiting(str(scope.server), str(scope.owner), level): return
	var rules: Dictionary = PlayerLevel.shared().rules(str(scope.server), str(scope.owner))
	var per: int = int(rules.get("xp", {}).get("replay" if wallet.cleared(str(scope.server), str(scope.owner), "level:" + level) else "new_stage", 0))
	var gain: int = per * definition.stages.size()
	var label := Label.new()
	label.name = "SoloXpWaiting"
	label.text = ("+%d XP saved. " % gain if gain > 0 else "XP and Pollen saved. ") + "It counts when you are online."
	label.add_theme_color_override("font_color", MUTED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_pollen.add_child(label)

func _pollen_noted(_server: String, _owner: String, room_id: String, recording_hash: String) -> void:
	if mode != "complete" or not is_instance_valid(_end_pollen) or not _end_pollen.is_inside_tree(): return
	var mine: bool = room_id == str(journey.snapshot().get("room_id", "")) if online_session != null else _solo_receipt() == {"room_id": room_id, "recording_hash": recording_hash}
	if mine: _fill_end_pollen()

## The solo end card's XP receipt: this finish's run id, else the chapter's first clear (pollen_result_line.gd solo_clear).
func _solo_receipt() -> Dictionary:
	return PollenResultLine.solo_clear(chapter_key.get_slice("@", 0), "" if _finish_as_chapter else _finish_id)


## Each slot's pip in its own player's look (presentation/slot_looks.gd). A live
## turn and the waiting view dress the viewer in their own look and the partner
## in theirs, with `recordings` that play in the turn in their own turn's look; a
## replay (`replay`) dresses each slot in its recording's look only, and a turn
## not accepted yet (the Watch preview) in the viewer's look. Solo play
## has both pips the player's own, so both wear the player's look.
func _dress(recordings: Array, replay: bool = false) -> void:
	if not is_instance_valid(world) or not world.has_method("wear_slots"): return
	if online_session == null:
		world.wear_slots(SlotLooks.solo(_kept_ability()))
		return
	var room: Dictionary = journey.snapshot() if journey != null and journey.has_method("snapshot") else {}
	world.wear_slots(SlotLooks.replay(recordings, null, _unsent_hashes()) if replay else SlotLooks.live(room, recordings, null, _kept_ability()))

## The turns this phone holds that the room has not accepted yet: the one in
## review and the one sent and waiting. They are the viewer's own, played now.
func _unsent_hashes() -> Array:
	var held: Array = [review.get("recording_hash")]
	if journey != null and journey.has_method("pending_recording_hash"): held.append(journey.pending_recording_hash())
	return held.filter(func(value: Variant) -> bool: return value is String and not value.is_empty())


## The other player's id: the viewer's slot is p0 when they host, p1 when they joined.
func _partner_id(room: Dictionary) -> String:
	var partner: Variant = room.get("guest_id") if room.get("player_slot") == "p0" else room.get("host_id")
	return str(partner) if partner != null else ""


## A replay names each spirit from this player's side: "You", and the friend
## as the one resolver names them (FriendNicknames.display_name: nickname, then
## their chosen name; "Friend" when neither). Live turns keep their usual badges. The room
## and nickname are read once per room view, not every tick.
var _replay_label: Dictionary = {}
func _replay_badges(state: Dictionary) -> Dictionary:
	if _replay_label.is_empty():
		var room: Dictionary = journey.snapshot() if journey != null and journey.has_method("snapshot") else {}
		var slot := str(room.get("player_slot", ""))
		var shown := _waiting_partner_name(room)
		_replay_label = {"slot": slot, "name": "" if shown == FriendNicknames.FALLBACK else shown}
	return preload("res://presentation/kit/badges.gd").viewer_labels(state, _replay_label.slot, _replay_label.name)


func _viewer_is_first(room: Dictionary) -> bool:
	var viewer: Variant = room.get("host_id") if room.get("player_slot") == "p0" else room.get("guest_id")
	return viewer != null and room.get("first_player_id") == viewer


func _viewer_saved_turn(room: Dictionary) -> bool:
	# The viewer recorded this stage's first turn and the partner follows it.
	return not room.is_empty() and str(room.get("active_role", "")) == "b" and _viewer_is_first(room)


## Whether this player may read the chapter's letter (ChapterUnlocks.letter_open).
## Without an unlock state the letter stays shut.
func _letter_readable() -> bool:
	return letter_unlocks.is_valid() and ChapterUnlocks.letter_open(chapter_key, letter_unlocks.call())


## The envelope on the level page: the chapter's letter over the dimmed world,
## whose Back returns to the level page (ChapterControls.show_letter).
func _show_chapter_letter() -> void:
	if mode not in ["ready", "online_waiting", "complete"] or not _letter_readable(): return
	# Back returns to the page the letter was opened from.
	var from_mode := mode
	var back := func() -> void:
		mode = from_mode
		match from_mode:
			"complete": _draw_completed(false)
			"online_waiting": _show_online_waiting()
			_: _show_ready()
	_leave_room_page()
	mode = "room_details"
	controls.show_letter(str(chapter.title), chapter_key, back, _letter_names())
	modal_shade = controls.modal_shade
	soundscape.duck(Soundscape.CARD_DUCK)


## A friends room's letter is from the friend: the player's own and the
## friend's names (the shared display-name path; a nickname first for the
## friend). Solo play, hard solo and duels keep the letter's own words, as does a
## missing name.
func _letter_names() -> Dictionary:
	if online_session == null or _duel_room(): return {}
	var scope: Dictionary = online_session.nickname_scope() if online_session.has_method("nickname_scope") else {}
	if scope.is_empty(): return {}
	var names: Dictionary = {}
	var display := DisplayNames.shared()
	if display.enabled(str(scope.server), str(scope.owner)): names.to = display.own_shown(str(scope.server), str(scope.owner))
	var friend := _waiting_partner_name(journey.snapshot())
	if not friend.is_empty() and friend != FriendNicknames.FALLBACK: names["from"] = friend
	return names

func _share_available() -> bool:
	return online_session != null and not online_session.invitation_code().is_empty() and share_current_room.is_valid()


func _notifications_available() -> bool:
	return turn_notification_status.is_valid() and enable_turn_notifications.is_valid()


## The other player closed this room (or it is otherwise gone for good).
func _room_gone() -> bool:
	return online_session != null and journey.has_method("room_gone") and journey.room_gone()

## A gone room has nothing left to wait for or retry: say so once and offer
## the way back. Polling stops here (this mode is not polled).
func _show_room_gone() -> void:
	mode = "room_gone"
	var card := _card(ROOM_CLOSED, PlayerCopy.ROOMS_API_A7ACF38988EE)
	var rooms := _button("Your rooms", _leave)
	rooms.name = "YourRooms"
	card.add_child(rooms)

func _show_online_waiting() -> void:
	if _room_gone():
		_show_room_gone()
		return
	if hard_flow.holds(): return
	mode = "online_waiting"
	var room: Dictionary = journey.snapshot()
	var pending: Dictionary = journey.pending()
	if not room.is_empty() and room.stage_index < definition.stages.size():
		var display_sim: RefCounted = _simulation.new()
		var first: Dictionary = room.recording_a if room.recording_a is Dictionary else {}
		if display_sim.reset(definition,room.stage_id,room.checkpoint,first,room.active_role):
			_dress([first])
			_present_stage_history(_simulation.stage_by_id(definition,room.stage_id),room.checkpoint)
			var display: Dictionary = display_sim.snapshot()
			# The verified room identifies the viewer; the simulation still owns
			# the active player. This hint belongs only to this waiting preview.
			if room.get("player_slot") in ["p0", "p1"]: display["viewer_slot"] = room.player_slot
			world.present(display,true)
	var notices: PackedStringArray = []
	if not pending.is_empty():
		notices.append(PlayerCopy.SHARED_TURN_HELD_HINT if pending.get("held", false) else PlayerCopy.RELAY_PREVIEW_53416F9C53E3)
	elif room.is_empty():
		notices.append(PlayerCopy.RELAY_PREVIEW_17179ABFBE5C)
	if not journey.last_error.is_empty(): notices.append(journey.last_error)
	if not online_session.mutations_enabled(): notices.append(PlayerCopy.RELAY_PREVIEW_F8EBEB9FEF49.strip_edges())
	# Concept 06: what happened, whose turn is next, then the one thing to do.
	var joined: bool = not room.is_empty() and room.get("guest_id") != null
	var partner_present: bool = joined or not pending.is_empty()
	var saved: bool = not pending.is_empty() or _viewer_saved_turn(room)
	var partner := _waiting_partner_name(room)
	var whose := WAITING_FOR_PARTNER_TURN % (partner if not partner.is_empty() else "your friend")
	# Open turns: "Maya's turn", which the turn line chip replaces with the turns left (_add_turn_line).
	if not _open_turns_view().is_empty(): whose = PlayerCopy.OPEN_TURNS_PARTNER_TURN % FriendNicknames.sentence_start(partner if not partner.is_empty() else "your friend")
	var heading := WAITING_TURN_SAVED if saved else whose if partner_present else WAITING_FOR_FRIEND
	var subline := whose if saved and partner_present else "" if room.is_empty() else PlayerCopy.RELAY_PREVIEW_06FE980C1040
	# A friend's redo request leads the page (redo_flow.gd): its rows follow.
	if pending.is_empty() and redo_flow.available() and online_session.redo_client().can_accept():
		heading = PlayerCopy.REDO_ASKED_FOR % FriendNicknames.sentence_start(partner)
		subline = PlayerCopy.REDO_FIRST_TURN
	elif pending.is_empty() and redo_flow.can_answer_start_over():
		heading = PlayerCopy.START_OVER_ASKED_FOR % FriendNicknames.sentence_start(partner)
		subline = PlayerCopy.START_OVER_LINE
	# A stage just kept leads the page, with whose turn is next under it.
	elif not saved and partner_present and not _turn_news().is_empty():
		heading = str(_turn_news().heading)
		subline = whose
	notification_hint = null
	notification_offer = null
	_waiting_notify_section = false
	_waiting_notify_offered = false
	if _room_panel_fits():
		_show_waiting_panel(room, heading, subline, whose, partner_present, saved, notices)
		return
	# The narrow card: the chip carries the room status the heading does not state.
	var chip_text := ""
	if not joined: chip_text = WAITING_FOR_FRIEND if heading != WAITING_FOR_FRIEND else ""
	elif not _presence_available() and not _stranger_room(room): chip_text = FRIEND_JOINED
	var card := _plain_card(heading, "")
	card.get_child(1).visible = false
	if heading == whose: card.get_child(0).name = "WaitingPartnerLine"
	var chip: PanelContainer = _add_room_status_chip(card, chip_text) if joined or not chip_text.is_empty() else null
	if chip != null: card.move_child(chip, 0)
	RoomPageBuilder.waiting_lines(card, subline, whose, notices)
	_add_turn_line(card)
	if saved: _add_pollen_line(card)
	_set_room_state("waiting_card")
	var facts := _room_facts()
	_add_room_actions(card, "waiting_card", "invite", facts)
	_add_room_actions(card, "waiting_card", "turn", facts)
	refresh_flow.add_sync_status(card)
	_add_room_actions(card, "waiting_card", "more", facts)
	_add_chapter_letter(card)

## Concept 04 and 05: the friend strip, then what happened and whose turn is
## next, then the panel's actions.
func _show_waiting_panel(room: Dictionary, heading: String, subline: String, whose: String, partner_present: bool, saved: bool, notices: PackedStringArray) -> void:
	var card := _ordinary_room_card(_room_stage_title(), "")
	var facts := _room_facts()
	_set_room_state(RoomActions.panel_state("waiting", facts))
	var top := RoomPageBuilder.group(card, 4)
	# Before a friend arrives the strip says so, and carries the saved turn.
	_add_friend_strip(top, room.get("guest_id") != null, WAITING_TURN_SAVED if saved and not partner_present else "")
	if partner_present:
		var gap := Control.new()
		gap.custom_minimum_size.y = 8
		top.add_child(gap)
		var title := _label(heading, 30)
		title.add_theme_font_override("font", title_font)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if heading == whose: title.name = "WaitingPartnerLine"
		top.add_child(title)
	RoomPageBuilder.waiting_lines(top, subline if partner_present or not saved else "", whose, notices)
	_add_turn_line(top)
	if saved: _add_pollen_line(top)
	_add_room_actions(top, _room_state, "status", facts)
	_add_room_panel_actions(card, facts)
	refresh_flow.add_sync_status(card, true)
	online_sync_status.add_theme_color_override("font_color", MUTED)
	online_sync_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	online_sync_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

## Share sends the room to all friends; its result replaces the status text,
## which otherwise reads `status`'s idle text.
func _wire_share(share: Button, status: Label) -> void:
	share.name = "ShareCurrentRoom"
	share.accessibility_name = RoomActions.SHARE
	status.name = "RoomShareStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.set_meta("idle_text", status.text)
	share.set_meta("status", status)
	share.pressed.connect(_share_room_from_card.bind(share, status))
	_style_share(share)


func _share_target() -> Dictionary:
	return {"api_version": 2, "room_id": str(journey.snapshot().get("room_id", ""))}


func _room_shared() -> bool:
	return room_share_state.is_valid() and room_share_state.call(_share_target()).get("shared", false)


## Restyles the Share controls in place after this room's sharing changes.
func update_share_controls(message: String = "") -> void:
	if not is_instance_valid(ui): return
	for share: Button in ui.find_children("ShareCurrentRoom", "Button", true, false): _style_share(share, message)


func _style_share(share: Button, message: String = "") -> void:
	# A shared room offers Stop sharing; otherwise the original Share text.
	var state: Dictionary = room_share_state.call(_share_target()) if room_share_state.is_valid() else {}
	var shared: bool = state.get("shared", false)
	var text: String = RoomActions.STOP_SHARING if shared else RoomActions.SHARE
	share.text = text
	share.accessibility_name = text
	share.tooltip_text = text if share.icon != null else ""
	share.disabled = _sharing_room or state.get("busy", false) or online_session.busy()
	var status: Variant = share.get_meta("status", null)
	if status is Label and is_instance_valid(status):
		RoomPageBuilder.set_feedback(status, message if not message.is_empty() else RoomActions.SHARED if shared else str(status.get_meta("idle_text", "")))


func _refresh_waiting_panel() -> void:
	# Turn-notification registration moves the panel's primary action.
	if mode != "online_waiting" or running or _leaving or not _waiting_notify_section or not turn_notification_status.is_valid(): return
	if (not turn_notification_status.call().get("registered", false)) != _waiting_notify_offered: _show_ready()


## The photo row: a receipt-backed way back to an unfinished optional photo even
## before the partner completes this stage and its combined replay is available.
func _offer_recent_photo(receipt: Dictionary) -> void:
	reaction_photos.offer(receipt, _show_ready)

func _recent_photo_receipt() -> Dictionary:
	if not is_instance_valid(reaction_photos) or not journey.pending().is_empty(): return {}
	var receipt: Dictionary = journey.last_receipt()
	# A public duel's room takes no photos (the server refuses them): its partner is someone you don't know.
	if DuelsClient.public_room(str(receipt.get("room_id", ""))): return {}
	# Only where the server last said this room takes photos between its two players (their friendship and both Photos switches).
	if online_session == null or (online_session.has_method("photo_gate_known") and not online_session.photo_gate_known(str(receipt.get("room_id", "")))): return {}
	return receipt if Typed.equal(receipt.get("operation"), "turns") else {}

func _ordinary_redo_available() -> bool:
	return online_session != null and journey != null

## The redo rows on a card outside the room panel: the review card's, or
## (`ids`) the pause card's, which adds Play last turn again as a turn ending's does.
func _add_redo_action(card: VBoxContainer, ids: Array = RoomActions.REDO_ACTIONS) -> void:
	_add_redo_actions_to(card, ids)

## The redo actions this room or journal offers now, into any row or column.
func _add_redo_actions_to(parent: Container, ids: Array = RoomActions.REDO_ACTIONS) -> void:
	var facts := _room_facts()
	for id: String in ids: _add_room_action(parent, id, facts)

## A solo turn played again, kept as it was, or a chapter started over: the
## screen's turn starts afresh (redo_flow.gd).
func _solo_turn_changed() -> void:
	_restart_tries()
	_fresh_live = {}
	review = {}
	replay_pair_index = -1

## Whether this online room offers a redo button now. Reading it binds the
## room's redo client.
func _redo_offered() -> bool:
	if not _ordinary_redo_available() or not journey.pending().is_empty() or redo_flow.replacing(): return false
	var client: RefCounted = online_session.redo_client()
	if not client.busy: client.bind_room("relay",journey.snapshot())
	if not online_session.mutations_enabled() and client.pending().is_empty(): return false
	return not (RedoClient.source_for("relay",journey.snapshot()).is_empty() and client.pending().is_empty())

## The redo rows (presentation/redo_flow.gd): each tap goes through the flow's one tap path.
func _redo_ask() -> void:
	await redo_flow.ask(_redo_buttons.get("redo"))

func _redo_play() -> void:
	await redo_flow.play_again(_redo_buttons.get("redo_play"))

func _redo_keep() -> void:
	await redo_flow.keep(_redo_buttons.get("redo_keep"))

func _track_redo_ask(button: Button) -> void:
	_track_redo_button(button, "redo")

func _track_redo_keep(button: Button) -> void:
	_track_redo_button(button, "redo_keep")

func _track_redo_button(button: Button, id: String) -> void:
	_redo_buttons[id] = button
	# A solo chapter's rows need no server.
	if online_session != null: RedoFlow.hold(button)

## A friend's request leads the page: the first time one shows, the player is
## asked once about redo alerts.
func _track_redo_play(button: Button) -> void:
	_redo_buttons["redo_play"] = button
	RedoFlow.hold(button)
	redo_flow.request_drawn.call_deferred(button)

## Home's Play my turn again (or Start over, `kind` "start_over") opened this room: the
## request's own button answers it once drawn.
func accept_redo_on_open(room_id: String, kind: String = "redo") -> void:
	redo_flow.accept_on_open(room_id, kind)

## The room's redo client bound to the room as it shows (never while a saved turn is played
## again: that room is this phone's own). True when it is bound.
func _bound_redo() -> bool:
	if not _ordinary_redo_available() or redo_flow.replacing() or not journey.pending().is_empty(): return false
	var client: RefCounted = online_session.redo_client()
	return client.busy or client.bind_room("relay", journey.snapshot())

## Play my turn again, Keep it as it is, and the start over rows (presentation/redo_flow.gd).
func _redo_self() -> void:
	await redo_flow.replace(_redo_buttons.get("redo_self"))

func _redo_self_keep() -> void:
	await redo_flow.keep_saved(_redo_buttons.get("redo_self_keep"))

func _start_over_ask() -> void:
	redo_flow.confirm_start_over(_redo_buttons.get("start_over"), false)

func _start_over_agree() -> void:
	redo_flow.confirm_start_over(_redo_buttons.get("start_over_agree"), true)

func _start_over_keep() -> void:
	await redo_flow.keep_playing(_redo_buttons.get("start_over_keep"))

func _track_redo_self(button: Button) -> void:
	_track_redo_button(button, "redo_self")

func _track_redo_self_keep(button: Button) -> void:
	_redo_buttons["redo_self_keep"] = button

func _track_start_over_ask(button: Button) -> void:
	_track_redo_button(button, "start_over")

func _track_start_over_keep(button: Button) -> void:
	_track_redo_button(button, "start_over_keep")

## The friend's start over was drawn: Home's Start over agrees once it shows.
func _track_start_over_agree(button: Button) -> void:
	_track_redo_button(button, "start_over_agree")
	redo_flow.start_over_drawn.call_deferred(button)

## "Asked Sam" or "Sam wants to keep playing" in place of Start over.
func _add_start_over_status(parent: Container, _id: String, _facts: Callable, _look: Dictionary) -> Button:
	var line := _label(redo_flow.start_over_line(), 18)
	line.name = "StartOverAnswerLine"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_color_override("font_color", MUTED)
	parent.add_child(line)
	return null

## "Asked Sam" or "Sam kept their turn" in place of Ask for a redo.
func _add_redo_status(parent: Container, _id: String, _facts: Callable, _look: Dictionary) -> Button:
	var line := _label(redo_flow.answer_line(), 18)
	line.name = "RedoAnswerLine"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_color_override("font_color", MUTED)
	parent.add_child(line)
	return null

func _open_redo() -> void:
	if not _ordinary_redo_available() or online_session.busy() or running or backgrounded or _room_context_lost or is_instance_valid(_redo_screen): return
	if mode not in ["ready", "online_waiting", "paused", "review"]: return
	var client: RefCounted = online_session.redo_client()
	if not client.bind_room("relay",journey.snapshot()): return
	var previous_mode := mode
	mode = "redo_requests"
	ui.visible = false
	_redo_screen = RedoScreen.new()
	_redo_screen.client = client
	_redo_screen.allow_mutations = online_session.mutations_enabled()
	_redo_screen.offer_play = hard_flow.offers("redo_play")
	_redo_screen.closed.connect(func():
		var accepted: bool = _redo_screen.accepted or client.accepted
		_redo_screen = null
		if _leaving or not is_inside_tree(): return
		ui.visible = true
		if accepted:
			# Reconcile the accepted fork before exposing any saved recording
			# controls. The old dependent draft stays durable until that succeeds.
			if not backgrounded and not online_session.busy(): _online_refresh()
			# A read that could not start (the server asked to wait, or the
			# session is busy) waits on the waiting card, which reads the room
			# when it may.
			if mode == "redo_requests":
				mode = "online_waiting"
				_show_online_waiting()
				online_refresh_queued = true
		elif previous_mode == "paused":
			_restore_paused_draft()
		elif previous_mode == "review":
			if client.accept_pending():
				# A redo accepted from review: the room is read again soon.
				refresh_schedule.note_activity(Time.get_ticks_msec())
				_show_online_waiting()
			else: _show_review()
		else:
			_show_ready()
			if not backgrounded and not online_session.busy(): _online_refresh()
			else: online_refresh_queued = true)
	add_child(_redo_screen)

## The friend agreed to this player's redo request and plays their turn again now: this player's turn
## ends where it is (redo_flow.gd answered), and the room read that follows shows the friend's turn.
func _leave_turn_for_redo() -> void:
	# On the ready page the room read that told it is already drawing the friend's turn.
	if not is_inside_tree() or _leaving or mode not in ["play", "paused", "drowning", "review"]: return
	_close_throw_aim()
	running = false
	_show_online_waiting()
	if not backgrounded and not online_session.busy(): _online_refresh()
	else: online_refresh_queued = true

func _restore_paused_draft() -> void:
	if not _reset_live(true):
		hard_flow.resume_failed()
		return
	var draft: Dictionary = journey.draft()
	sim.catch_assistance = bool(draft.get("catch_assistance", true))
	# A resumed draft is the same try, after an app restart too.
	_live_tries = turn_tries.resume(_tries_slot())
	_try_due = false
	_fast_forward(draft)
	_wait().show(sim.snapshot(), true)
	running = false
	mode = "paused"
	var card := _card("Take your time.", "")
	card.add_child(_action_button("resume", _start_play))
	card.add_child(_action_button("retry", _begin))
	_add_safety_flag()
	_add_redo_action(card, RoomActions.TURN_REDO_ACTIONS)
	_card_home()

## A refused redo or retry leaves the journey as it was, so its reason goes on
## the card the player is back on instead of a card with only Back.
func _note_refusal(reason: String) -> void:
	if reason.is_empty() or mode == "error" or not is_instance_valid(controls.modal_stack): return
	var note := Label.new()
	note.name = "RefusalNote"
	note.text = reason
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 550
	note.add_theme_font_size_override("font_size", 20)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.modal_stack.add_child(note)
	controls.modal_stack.move_child(note, mini(2, controls.modal_stack.get_child_count() - 1))

## The redo state after a room read, then the friend's answer to this player's own request, if any (redo_flow.gd note_answers).
func _refresh_redo() -> bool:
	var changed := await _read_redo()
	if is_inside_tree() and not _leaving and not _room_context_lost and not backgrounded: redo_flow.note_answers()
	return changed

func _read_redo() -> bool:
	if not _ordinary_redo_available() or backgrounded or _room_context_lost or not journey.pending().is_empty(): return false
	var client: RefCounted = online_session.redo_client()
	if client.busy: return false
	var before: Dictionary = client.view()
	var room: Dictionary = journey.snapshot()
	if redo_flow.replacing(): return false
	# A version 2 server also holds start over requests, at any stage of a room in play.
	if RedoClient.source_for("relay",room).is_empty() and client.pending().is_empty() and not (online_session.redo_extras_supported() and room.get("guest_id") != null and room.get("active_role") in ["a", "b"]): return false
	if not client.bind_room("relay",room): return false
	# The poll that just ran carried the redo state (X-AfterYou-Poll-Redo): no second read.
	if not client.observe(online_session.take_polled_redo(room)): await client.refresh()
	# The friend agreed to start over since this phone last read the room: the old run goes from it too.
	var reset: String = client.take_run_reset()
	if not reset.is_empty(): online_session.forget_room_run(reset)
	return before != client.view()

## The narrow card's line saying whether the friend has joined.
func _add_friend_status(card: VBoxContainer, joined: bool) -> void:
	var friend_status := _label(FRIEND_JOINED if joined else WAITING_FOR_FRIEND,20)
	friend_status.name = "RoomFriendStatus"
	friend_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(friend_status)

## The friend strip at the top of the wide room panel.
func _add_friend_strip(parent: VBoxContainer, joined: bool, waiting_line: String = "") -> void:
	var strip := _friend_strip(joined, waiting_line, 44.0 if _room_ready_panel.short_layout else 52.0)
	parent.add_child(strip)
	# Report and Block: icon buttons at the right of the name row (room_actions.gd "strip" slot).
	_add_room_actions(strip, _room_state, "strip", _room_facts())

## The friend's avatar, name and presence; before a friend joins, the waiting
## title with `waiting_line` under it. Presence waits for the friend too.
func _friend_strip(joined: bool, waiting_line: String, avatar_size: float) -> HBoxContainer:
	if not joined:
		return RoomFriendStrip.build("", WAITING_FOR_FRIEND, RoomFriendStrip.line(waiting_line) if not waiting_line.is_empty() else null, title_font, avatar_size)
	var room: Dictionary = journey.snapshot()
	# A stranger's room (a duel's stand-in partner) has no presence and is no friend: no status line under the name.
	var status: Label = _presence_badge() if _presence_available() else (null if _stranger_room(room) else RoomFriendStrip.line(FRIEND_JOINED))
	var strip := RoomFriendStrip.build(_partner_id(room), FriendNicknames.sentence_start(_waiting_partner_name(room)), status, title_font, avatar_size, room.get("player_slot") != "p0", _partner_view(room))
	var shown := _end_reaction_context()
	shown["line"] = mode == "ready"
	EndReactionScreen.attach_friend_latest(shown, strip)
	return strip

## Whether this room's partner is a stranger (a public duel's room), never a friend.
func _stranger_room(room: Dictionary) -> bool:
	return not RoomPartnerNames.presence_shown(str(room.get("room_id", "")))

## A tap on the room's friend (pip or name) opens their overview through the shared path; invalid for a public duel's
## stand-in partner, who has no room to ask by (the duel's own seats open it).
func _partner_view(room: Dictionary) -> Callable:
	var room_id := str(room.get("room_id", ""))
	if people_flow == null or room_id.is_empty() or not RoomPartnerNames.public_partner(room_id, func(_friend: String) -> String: return "").is_empty(): return Callable()
	return func() -> void: people_flow.show_room_partner(self, room_id, str(room.get("host_id", "")), str(room.get("guest_id", "")))

## The stage the room panel is on, as its title row says it.
func _room_stage_title() -> String:
	if mode == "ready": return _turn_title(int(checkpoint.stage_index), role)
	var room: Dictionary = journey.snapshot()
	if room.is_empty() or int(room.get("stage_index", definition.stages.size())) >= definition.stages.size(): return ""
	return _turn_title(int(room.stage_index), "a" if _viewer_is_first(room) else "b")

## The invitation code row (RoomPageBuilder.invitation_code_row).
func _add_invitation_code_row(card: Container, _id: String, _facts: Callable, look: Dictionary) -> Button:
	RoomPageBuilder.invitation_code_row(card, ShareCodes.display(ShareCodes.ROOM, online_session.invitation_code()), look, _copy_invitation)
	return null

func _share_room_from_card(button: Button, status: Label) -> void:
	if _sharing_room or backgrounded or running or _leaving or _room_context_lost or online_session == null or online_session.busy() or not share_current_room.is_valid() or not is_instance_valid(button) or not button.is_inside_tree(): return
	var target := _share_target()
	# An automatic share already in flight owns the request; the button waits.
	if room_share_state.is_valid() and room_share_state.call(target).get("busy", false): return
	var source: RefCounted = journey
	var stop := _room_shared()
	button.disabled = true
	_sharing_room = true
	var result: Dictionary = await share_current_room.call(target, not stop)
	_sharing_room = false
	if not is_inside_tree() or backgrounded or running or _leaving or source != journey or target.room_id != journey.snapshot().get("room_id") or not is_instance_valid(button) or not button.is_inside_tree() or result.get("ignored", false): return
	update_share_controls(str(result.get("message", "Friends unavailable")))

func _copy_invitation(status: Label) -> void:
	# Copy the typed room-<code>; joining accepts it and strips the prefix.
	var code: String = ShareCodes.format(ShareCodes.ROOM, online_session.invitation_code()) if online_session != null else ""
	if code.is_empty() or not clipboard_copy.is_valid() or clipboard_copy.call(code) != true:
		RoomPageBuilder.set_feedback(status, PlayerCopy.RELAY_PREVIEW_6D5192F38DBE)
		return
	RoomPageBuilder.set_feedback(status, PlayerCopy.RELAY_PREVIEW_87AB91E6F763)

static func _copy_with_display_server(code: String) -> bool:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		return false
	DisplayServer.clipboard_set(code)
	return DisplayServer.clipboard_get() == code


## Room reads live in presentation/room_refresh_flow.gd. Its room actions,
## _process and tests call these names on the screen.
func _online_refresh() -> void:
	await refresh_flow.manual()

func _service_online_refresh() -> void:
	await refresh_flow.service()

func _online_refresh_context() -> String:
	return refresh_flow.context()

static func poll_changed(source: RefCounted, before: Dictionary, before_my_turn: bool, saved_pending: Dictionary, succeeded: bool, redo_changed: bool) -> bool:
	return RoomRefreshFlow.poll_changed(source, before, before_my_turn, saved_pending, succeeded, redo_changed)


func identity_invalidated() -> void:
	online_request_generation += 1
	if is_instance_valid(_redo_screen):
		_redo_screen.invalidate()
		_redo_screen = null
		ui.visible = true
	_clear_reaction_view()
	if is_instance_valid(reaction_photos):
		reaction_photos.invalidate()
	running = false
	if is_instance_valid(ui):
		_show_error(PlayerCopy.RELAY_PREVIEW_34409DD3D3AA)


func _pairs() -> Array:
	if online_session == null and not _replay_collection.is_empty(): return _replay_collection.duplicate(true)
	return online_session.chapter_pairs() if online_session != null else journey.pairs()


func _begin() -> void:
	if _room_context_lost: return
	if online_session != null and online_session.busy(): return
	_watch = {}
	if not _reset_live():
		return
	review = {}
	replay_pair_index = -1
	# The first start of a turn, each Retry and a restart after a failed ending.
	# A turn's first start is counted at its first tick (advance_input): one
	# stopped before it (a pause, Back or the app sent away during the glance
	# at the goal) is not a try, so a hard run goes on from it. Every later
	# start counts at once.
	# The slot is taken once here: building it copies the turn's recordings.
	_note_ability_change()
	_try_slot = _tries_slot()
	_live_tries = turn_tries.next(_try_slot)
	_try_due = _live_tries == 1
	if not _try_due: _live_tries = turn_tries.start(_try_slot)
	if hard_flow.slipped_on_start(_live_tries): return
	world.present(sim.snapshot(), true)
	# The redo nudge opens between tries; the try starts when it closes.
	var before := mode
	if redo_flow.nudge_before(_live_tries, _try_slot, func() -> void:
		if mode == before and not running and not _leaving and not backgrounded:
			_open_turn()): return
	_open_turn()

## A turn's first try first watches the friend's turn up to the hand-off
## (_start_watch); every other start goes straight to play.
func _open_turn() -> void:
	if _start_watch(): return
	_start_play()
	_glance_at_goal()

## Carry-over turns (services/open_turn_store.gd playback): the live turn
## waiting at its hand-off while its first try watches the friend's turn, and
## the stage that turn is on ({} when none plays). Retry starts at the hand-off.
var _watch: Dictionary = {}
## The playback's last state as shown, for its HUD.
var _watch_state: Dictionary = {}

## Plays the friend's turn from its start up to this turn's hand-off, or
## before a later stage's first turn their closing turn whole. Their turn is
## the one shown, so the camera follows them; Fast-forward and Skip to end
## step it through the wait's own stepper (memory_wait.gd begin_playback).
## The clock and controls come at the hand-off (_hand_off). False when there
## is nothing to watch.
func _start_watch() -> bool:
	if _live_tries != 1 or not journey.has_method("playback"): return false
	return _watch_turn(journey.playback(), false)

## Plays `shown` (a playback(): {turns, ticks, stage_id, checkpoint}) as the
## friend's turn; `closing`: a finished room's closing turn, which ends on the
## completion (_closing_watched) instead of a hand-off. False when there is
## nothing to watch.
func _watch_turn(shown: Dictionary, closing: bool) -> bool:
	if shown.is_empty(): return false
	var turns: Array = shown.turns
	var watched: Dictionary = turns[-1]
	var replay: RefCounted = _simulation.new()
	if not Registry.reset_simulation(replay, chapter_key, definition, str(shown.stage_id), shown.checkpoint, turns[-2], str(watched.role), watched, turns.slice(0, turns.size() - 2)): return false
	_watch = {"live": sim, "stage": str(shown.stage_id), "closing": closing}
	sim = replay
	# A finished room's screen may never have set up a turn: its HUD counts the stage played back.
	if closing: checkpoint = shown.checkpoint.duplicate(true)
	_begin_sound_turn()
	# The friend's reactions show as their turn plays, each on its tick.
	_begin_run_reactions(false, watched, turns[-2])
	_refusals.begin(chapter_key, definition, sim.snapshot(), turns[-2])
	if str(shown.stage_id) != journey.stage_id(): _present_stage_history(_simulation.stage_by_id(definition, str(shown.stage_id)), shown.checkpoint)
	_wait().reduced_motion = bool(settings.get("reduced_motion", false))
	memory_wait.auto_skip = MemoryWait.skip_waits(settings)
	var frames: Array = _simulation.expand_recording_inputs(watched)
	memory_wait.begin_playback(int(shown.ticks) if int(shown.ticks) >= 0 else frames.size(), frames)
	_restore_ready_world()
	mode = "watch"
	overlay.visible = false
	hud.visible = true
	running = true
	_watch_state = sim.snapshot()
	_wait().show(_watch_state, true)
	_update_hud(_watch_state)
	return true

## One physics tick of the playback: Skip to end, Hold to fast-forward or
## one ordinary tick, then the hand-off once it is over.
func _step_watch() -> void:
	var held: bool = controls.has_method("fast_forward_held") and controls.fast_forward_held()
	var reached: Dictionary = _wait().playback_tick(sim, _turn_sounds, _advance_watch, held, func() -> bool: return running and mode == "watch" and not backgrounded)
	if not reached.is_empty(): _watch_state = reached
	if mode != "watch": return
	if memory_wait.waiting(): _update_hud(_watch_state)
	else: _hand_off()

## One tick of the friend's turn, by its recorded input.
func _advance_watch(_input: Dictionary) -> void:
	if mode != "watch" or bool(sim.get("finished")) or not memory_wait.waiting(): return
	var before := _actor_spots()
	var state: Dictionary = sim.step(memory_wait.playback_input())
	_watch_state = _wait().step(state, _sounds_of(state), false)
	_run_player().step(int(state.tick))
	_ability_effects(state, before)
	_note_throw_wind(state)
	_note_sleep(state)
	_chat().note_state(state)
	_typed_note(state)

## The playback is over: this turn's own live simulation, built at the
## hand-off, takes over in that same world. The friend's pip becomes the
## memory beside this one's, which turns live.
func _hand_off() -> void:
	if _watch.get("closing", false):
		_closing_watched()
		return
	var stage_changed: bool = str(_watch.get("stage", "")) != journey.stage_id()
	sim = _watch.live
	_watch = {}
	_watch_state = {}
	if stage_changed: _present_stage_history(_simulation.stage_by_id(definition, journey.stage_id()), journey.checkpoint())
	_begin_sound_turn()
	_begin_memory_wait(journey.role(), journey.prior_recording(), true)
	_begin_run_reactions(true, {}, journey.prior_recording())
	_wait().show(sim.snapshot(), stage_changed)
	_start_play()
	_glance_at_goal()

## A finished room's closing turn has played back: its ending, then the card.
func _closing_watched() -> void:
	sim = _watch.live
	_watch = {}
	_watch_state = {}
	running = false
	_show_completed()

## The closing turn of a finished chapter as playback() gives a later
## stage's first turn: the last stage's closing turn whole, from the
## checkpoint before it. {} when it cannot be shown.
func _closing_playback() -> Dictionary:
	var pairs: Array = _pairs()
	var final: Dictionary = journey.full_checkpoint() if journey.has_method("full_checkpoint") else journey.checkpoint()
	if pairs.is_empty() or not pairs[-1] is Dictionary: return {}
	var shown := OpenTurnStore.playback([], OpenTurns.pair_turns(pairs[-1]))
	var start := Registry.previous_checkpoint(chapter_key, final)
	if shown.is_empty() or start.is_empty(): return {}
	shown = shown.duplicate(true)
	shown["stage_id"] = str(shown.turns[-1].get("stage_id", ""))
	shown["checkpoint"] = start
	return shown

## Pause over the playback: Resume goes on watching where it was.
func _resume_watch() -> void:
	if _watch.is_empty(): return
	mode = "watch"
	overlay.visible = false
	hud.visible = true
	running = true
	_update_hud(_watch_state)


## The turn being played, for its try count (services/turn_tries.gd).
func _tries_slot() -> String:
	return TurnTries.slot_for(journey, _tries_chapter(), online_session != null)

## A solo hard run counts its tries apart from the chapter's own.
func _tries_chapter() -> String:
	return hard_flow.tries_chapter(chapter_key)

## Taking back a turn or restarting the chapter starts every solo count again.
func _restart_tries() -> void:
	turn_tries.restart_solo(_tries_chapter())

func _show_tries() -> void:
	var tries := _live_tries if mode == "play" else 0
	# A hard run has no second try: its pill says so and where the run is.
	var label: String = hard_flow.hud_label(int(checkpoint.get("stage_index", 0)), definition.stages.size()) if mode == "play" else ""
	var shown := "%d|%s" % [tries, label]
	_show_sunshine()
	if shown == _shown_pill: return
	_shown_pill = shown
	if label.is_empty(): controls.show_tries(tries)
	else: controls.show_tries(tries, label)
	# A duel turn's retries so far, a second each, beside the timer.
	controls.show_penalty((tries - 1) * DuelPenalty.RETRY_SECONDS if tries > 1 and _duel_room() else 0)

## Whether the Sunshine pill shows now (it starts hidden), and what it was last
## worked out for: the mode, and whether the kept Fruits changed since.
var _sunshine_pill := false
var _sunshine_mode := ""
var _sunshine_stale := true

## The Sunshine pill under the try pill: worked out again only when the mode
## changes or the kept Fruits do (services/fruit_wallet.gd changed), never per frame.
func _show_sunshine() -> void:
	if mode == _sunshine_mode and not _sunshine_stale: return
	_sunshine_mode = mode
	_sunshine_stale = false
	var sunny := mode == "play" and _sunshine_left()
	if sunny != _sunshine_pill:
		_sunshine_pill = sunny
		controls.show_sunshine(sunny)

func _on_sunshine_changed(_server: String, _owner: String) -> void:
	_sunshine_stale = true

## Whether this turn would get Sunshine: an online turn while Fruits show, the
## player's Sunshine has turns left (services/fruit_wallet.gd) and the bank has
## full rate turns (services/pollen_wallet.gd), as only bank turns use it.
func _sunshine_left() -> bool:
	if online_session == null or not online_session.has_method("nickname_scope"): return false
	var fruits: RefCounted = FruitWallet.shared()
	if not fruits.changed.is_connected(_on_sunshine_changed): fruits.changed.connect(_on_sunshine_changed)
	var scope: Dictionary = online_session.nickname_scope()
	if scope.is_empty() or not PollenSurfaces.shared().fruits_visible(fruits, scope): return false
	if int(PollenWallet.shared().wallet(str(scope.server), str(scope.owner)).get("bank", 0)) <= 0: return false
	return int(fruits.sunshine(str(scope.server), str(scope.owner)).get("left", 0)) > 0


## Begin and Resume stay live while a room poll (or another room request) is
## out. A tap made then waits in the busy-tap gate (presentation/busy_tap_gate.gd),
## the latest one only, with the tapped button reading "Checking room…", and runs
## when the request lands if it is still this player's turn on the same stage.
## One that waits past the gate's limit gives the card back as it was.
var _turn_gate: BusyTapGate
var _turn_gate_action := ""

func _turn_tap(action: String) -> void:
	if _turn_gate == null: _turn_gate = BusyTapGate.new(controls)
	var key := _turn_key()
	_turn_gate_action = action
	await _turn_gate.tap(_ready_turn_buttons.get(action), PlayerCopy.ROOM_CHECKING,
		func() -> bool: return online_session == null or not online_session.busy(),
		_run_turn_tap.bind(action),
		func() -> bool: return mode == "ready" and not _leaving and (online_session == null or (journey.my_turn() and _turn_key() == key)),
		_show_ready)

func _run_turn_tap(action: String) -> void:
	if action == "resume": _after_visible_wait(_resume_draft)
	else: _begin()

## Whether the pips' steps and hops sound: in a turn being played, replayed or
## watched, and through an ending scene, whose pips walk and hop on their own.
func _pips_heard() -> bool:
	return mode == EndingFlow.MODE or (running and mode in ["play", "replay", "watch"])

func _turn_key() -> String:
	var room: Dictionary = journey.snapshot() if online_session != null else {}
	return "%s:%s:%s" % [str(room.get("branch", "")), str(room.get("stage_index", "")), str(room.get("active_role", ""))]

func _reset_live(resume_draft: bool = false) -> bool:
	_close_throw_aim()
	if _ordinary_redo_available() and online_session.redo_client().accept_pending():
		_show_online_waiting()
		return false
	var reuse: bool = not resume_draft and _fresh_live_unchanged()
	var live: RefCounted = sim if reuse else (null if resume_draft else _take_prefetch())
	if live == null: live = journey.create_live_simulation(resume_draft)
	if live == null:
		_fresh_live = {}
		_show_error(journey.last_error)
		return false
	sim = live
	_fresh_live = _live_fingerprint(sim) if not resume_draft and online_session == null and journey.has_method("is_live_simulation") else {}
	_begin_sound_turn()
	_begin_memory_wait(journey.role(), journey.prior_recording(), true)
	_begin_run_reactions(true, {}, journey.prior_recording())
	# A family with no catch to assist (the Lighthouse) and a duel's room always record false.
	sim.catch_assistance = ForgivingCatches.on(bool(settings.get("assistance", true)), chapter_key, _duel_room())
	_dress([journey.prior_recording()])
	_present_stage_history(_simulation.stage_by_id(definition,journey.stage_id()),journey.checkpoint())
	return true

## The ready card's simulation can start the turn when the journey still holds
## it as its live engine, it has not moved, and nothing has reset it since: a
## reset with these same inputs would build exactly this state again.
func _fresh_live_unchanged() -> bool:
	if _fresh_live.is_empty() or online_session != null or sim == null or not journey.has_method("is_live_simulation") or not journey.is_live_simulation(sim): return false
	if Journey.tick_of(sim) != 0 or not str(sim.get("error")).is_empty(): return false
	var now := _live_fingerprint(sim)
	return now == _fresh_live and now.role == journey.role() and now.stage == journey.stage_id() and now.checkpoint == str(journey.checkpoint().get("checkpoint_hash", "")) and now.prior == Canonical.digest(journey.prior_recording())

func _live_fingerprint(simulation: RefCounted) -> Dictionary:
	var held_stage: Variant = simulation.get("stage")
	var held_checkpoint: Variant = simulation.get("_checkpoint")
	return {"id": simulation.get_instance_id(), "role": str(simulation.get("role")), "stage": str(held_stage.get("id", "")) if held_stage is Dictionary else "",
		"checkpoint": str(held_checkpoint.get("checkpoint_hash", "")) if held_checkpoint is Dictionary else "", "prior": Canonical.digest(simulation.get("_prior")), "rules": simulation.get("simulation_version")}

func _present_stage_history(authored: Dictionary, verified_checkpoint: Dictionary) -> void:
	world.present_stage(authored)
	world.present_history(verified_checkpoint)


func _start_play() -> void:
	if _room_context_lost: return
	_restore_ready_world()
	mode = "play"
	_ability_press = null
	_chat_press = null
	_chat().clear()
	# A bar left open by the turn before (a retry) closes with it, with its "Replying to" mark.
	_chat_close_picker()
	_sleep_due = false
	overlay.visible = false
	hud.visible = true
	running = true
	# Resumed from a pause: the same aim, sweeping on from where it stood.
	if _throw_aiming(): controls.throw_aim.hold(false)
	_update_hud(sim.snapshot())
	_show_race_ghost()
	redo_flow.update_hud()

## The race ghost (presentation/race_ghost_view.gd) while this turn is a ghost
## race's, the server has it on and Settings shows it: the raced run's matching
## turn, read by this turn's tick. Gone when the turn stops playing.
var _race_ghost: Node
var _race_ghost_token := 0

func _show_race_ghost() -> void:
	_hide_race_ghost()
	if online_session == null or not bool(settings.get("race_ghost", true)) or not is_instance_valid(journey) or not journey.has_method("duel_room"): return
	var ghosts: RefCounted = online_session.race_ghost()
	if ghosts == null: return
	var token := _race_ghost_token
	var track: Dictionary = await ghosts.turn(str(journey.snapshot().get("room_id", "")), journey.duel_room(), chapter_key, int(checkpoint.stage_index), role)
	if token != _race_ghost_token or mode != "play" or track.is_empty() or not is_instance_valid(world) or not is_inside_tree(): return
	var view: Node = RaceGhostView.new()
	add_child(view)
	var state: Dictionary = sim.snapshot()
	if not view.show_track(world, track, controls.turn_progress, int(state.get("duration_ticks", 600)), bool(settings.get("reduced_motion", false))):
		view.queue_free()
		return
	view.at_tick(int(state.get("tick", 0)), true)
	_race_ghost = view

func _hide_race_ghost() -> void:
	_race_ghost_token += 1
	if is_instance_valid(_race_ghost):
		_race_ghost.release()
		_race_ghost.queue_free()
	_race_ghost = null


## A pip's first turn of a stage (turn 1 or 2: the two pips each play one first)
## glances at its goal when the goal starts off screen (the world's goal beacon,
## presentation/kit/goal_beacon.gd): the camera eases there and back on the
## world's clock while the turn waits, so no tick passes and the recording, the
## timer and any memory start as they would without it. Later turns of the
## stage never glance, nor does a retry. Any touch, stick or key skips it, and
## that input still counts; Reduce motion never shows it. Only _begin starts
## one, after any watching of the friend's turn, so a resumed draft, a memory
## and a replay never do, and any card ends it.
func _glance_at_goal() -> void:
	_glancing = false
	if _live_tries != 1 or bool(settings.get("reduced_motion", false)) or not world.has_method("glance_at_goal"): return
	if not journey.has_method("open_turns") or int(journey.open_turns().get("turn", 0)) not in [1, 2]: return
	_glancing = float(world.glance_at_goal()) > 0.0

func _end_glance() -> void:
	_glancing = false
	if is_instance_valid(world) and world.has_method("end_glance"): world.end_glance()

## Any fresh touch, click or key, or a stick that starts moving, hands the
## camera back from an item it follows drifting (world.follow_drift) at once;
## the turn goes on untouched, the timer included, and the input still counts.
## The tap that flipped the current came before the drift began, so it never
## cancels it, and a stick or finger still held from then does not either.
func _input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.is_pressed() and not (event is InputEventKey and event.is_echo())
	if _glancing and pressed: _end_glance()
	if pressed: _end_drift_follow()

## Each tick: a stick that has just moved off centre ends the drift follow.
func _note_stick() -> void:
	var down: bool = is_instance_valid(stick) and stick.value != Vector2.ZERO
	if down and not _stick_was_down: _end_drift_follow()
	_stick_was_down = down

func _end_drift_follow() -> void:
	if is_instance_valid(world) and world.has_method("end_drift"): world.end_drift()


func _resume_draft() -> void:
	if _room_context_lost: return
	if online_session != null and online_session.busy(): return
	var draft: Dictionary = journey.draft()
	if not _reset_live(true):
		# A hard draft that cannot go on ends the run (presentation/hard_run_flow.gd).
		hard_flow.resume_failed()
		return
	sim.catch_assistance = bool(draft.get("catch_assistance", true))
	# A resumed draft is the same try, after an app restart too.
	_live_tries = turn_tries.resume(_tries_slot())
	_try_due = false
	_fast_forward(draft)
	_wait().show(sim.snapshot(), true)
	if sim.finished:
		review = draft
		_show_review()
	else:
		_start_play()


func _physics_process(_delta: float) -> void:
	if mode == "drowning":
		_advance_drown_beat()
		return
	if not running or backgrounded:
		return
	# Every live solo tick is play time, whether the turn is kept or not (services/solo_tally.gd).
	if mode == "play" and online_session == null:
		_solo_ticks += 1
		if _solo_ticks >= SOLO_TIME_CHUNK: _hand_solo_time()
	_note_stick()
	if _glancing:
		if world.glancing() and stick.value == Vector2.ZERO and not action_pressed: return
		_end_glance()
	if mode == "watch":
		_step_watch()
		return
	var input: Dictionary
	if mode == "replay":
		if not _replay_ready(): return
		if replay_cursor >= replay_frames.size():
			if not _next_stretch(): _finish_replay_playback()
			return
		_step_replay()
		return
	elif _fast_forward_wait():
		_drop_throw_press()
		return
	elif _standing_still():
		# Open turns: the pip ended its turn early and stands still while the memory plays out.
		input = _with_chat(MemoryWait.STILL_INPUT.duplicate())
		action_pressed = false
		_drop_throw_press()
	else:
		var move: Vector2 = stick.value
		var aiming := _throw_aiming()
		var keyboard := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
		if keyboard.length() > 0:
			move = keyboard.limit_length()
		move = _throw_still(move)
		if aiming or _throw_due():
			# No press while it aims or throws. A started aim always throws: on the turn's last tick
			# it throws along the aim as it stands, so the timer never takes the throw away.
			action_pressed = false
			if int(sim.tick) + 1 >= int(sim.duration_limit()): controls.throw_aim.release()
		var right: Vector3 = world.camera.global_basis.x
		var forward: Vector3 = world.camera.global_basis.z
		var direction := (Vector3(right.x, 0, right.z).normalized() * move.x + Vector3(forward.x, 0, forward.z).normalized() * move.y).limit_length()
		if direction.length() > 0.2: _facing_move = Vector2(direction.x, direction.z)
		input = _with_chat(_with_ability({"move_x": direction.x, "move_z": direction.z, "interact": action_pressed}))
		action_pressed = false
	advance_input(input)
	# A turn that ended (a fall, the goal) ends an aim still open; the last tick already threw it.
	if bool(sim.get("finished")): _close_throw_aim()
	if _sleep_due: _begin_sleep()


## The solo ticks played since the last hand-over go to the phone's solo tally.
func _hand_solo_time() -> void:
	if _solo_ticks <= 0: return
	SoloTally.shared().add_time(_solo_ticks)
	_solo_ticks = 0


## One physics tick of a replay (the Preview of a turn, a saved turn): Skip to
## end, Hold to fast-forward or one ordinary tick, through the same stepper as
## a wait (MemoryWait.playback_tick). A skip steps the turn's own recorded
## inputs silently, so the world, cues and item drops are those of watching it.
func _step_replay() -> void:
	var held: bool = controls.has_method("fast_forward_held") and controls.fast_forward_held()
	var skipped := memory_wait.skipping
	var sounds := func(state: Dictionary) -> Dictionary: return _turn_sounds(state, memory_wait.playback_input())
	var reached: Dictionary = _wait().playback_tick(sim, sounds, _advance_replay, held, _replaying_now, false)
	if not reached.is_empty(): _update_hud(reached)
	# A skip can reach the turn's end inside its silent ticks: it ends as it would watched.
	if skipped and mode == "replay" and running and bool(sim.get("finished")): _finish_replay_playback()

## One tick of the replay by its recorded input, the cursor where a skip left the simulation.
func _advance_replay(input: Dictionary) -> void:
	replay_cursor = Journey.tick_of(sim)
	advance_input(input)

func _replaying_now() -> bool:
	return running and mode == "replay" and not backgrounded

func advance_input(input: Dictionary) -> void:
	if _room_context_lost:
		_hide_race_ghost()
		return
	# A drift the camera follows: any flip while a turn is watched, only the live
	# spirit's own in a live turn (journey_world.gd _note_drifts).
	if is_instance_valid(world) and "drift_own_only" in world:
		world.drift_own_only = mode == "play"
		world.drift_own_tick = bool(input.get("interact", false))
	# The friend's turn before the hand-off plays its own recorded inputs.
	if mode == "watch":
		_advance_watch(input)
		if mode == "watch" and not memory_wait.waiting(): _hand_off()
		return
	if mode == "replay":
		if not _replay_ready() or replay_cursor >= replay_frames.size(): return
		input = replay_frames[replay_cursor]
	# Both touch/keyboard input and input-driven QA use this single tick path.
	var before := _actor_spots()
	var state: Dictionary = sim.step(input)
	if mode == "replay": replay_cursor += 1
	if is_instance_valid(_race_ghost):
		if mode == "play": _race_ghost.at_tick(int(state.tick))
		else: _hide_race_ghost()
	if mode == "play" and _try_due:
		_try_due = false
		_live_tries = turn_tries.start(_try_slot)
	state = _refusals.annotate(state, input)
	_wait().step(state, _sounds_of(state), mode == "play")
	_run_player().step(int(state.tick))
	_update_hud(state)
	_ability_effects(state, before)
	_note_throw_wind(state)
	_note_sleep(state)
	_chat().note_state(state)
	_typed_note(state)
	if mode == "play" and (int(state.tick) % 30 == 0 or hard_flow.saves_tick(int(state.tick))) and not state.finished and not _persist_draft("play", true):
		return
	if state.finished:
		if mode == "replay":
			_finish_replay_playback()
		elif not state.get("drowned", {}).is_empty():
			_begin_drown_beat()
		else:
			_finish()
	elif mode == "play" and memory_wait.ended_early() and not memory_wait.waiting() and sim.can_pass():
		# Open turns: the memory the pip ended its turn beside is over and the stage still open: the turn passes.
		_finish()

## A spirit drowned (journey tide rules): the world shows it going under for
## DROWN_BEAT_FRAMES physics frames, then the ending's beat (turn_endings.gd:
## its badge and line over the dimmed world, skipped by a tap), then its card.
## The rules keep no draft of such a turn (the earlier autosave is cleared),
## and the controls stop taking input while the beat shows.
func _begin_drown_beat() -> void:
	_hide_race_ghost()
	running = false
	action_pressed = false
	if not _persist_draft("review"): return
	mode = "drowning"
	_ending = TurnEndings.of(sim.snapshot(), online_session == null, world)
	_drown_frames = DROWN_BEAT_FRAMES + int(_ending.get("beat", 0))
	_update_hud(sim.snapshot())

func _advance_drown_beat() -> void:
	if backgrounded: return
	_drown_frames -= 1
	if _drown_frames == int(_ending.get("beat", 0)) and _drown_frames > 0: _show_ending_beat()
	if _drown_frames <= 0: _end_drown_beat()

## The ending's line, big, under its badge, over the dimmed world. Still; it
## only fades in, and not under Reduce motion. A tap goes straight on.
func _show_ending_beat() -> void:
	if _ending.is_empty(): return
	hud.visible = false
	# Whatever the overlay held before the turn (its intro card) goes first.
	for child: Node in overlay.get_children():
		overlay.remove_child(child)
		child.queue_free()
	overlay.visible = true
	var beat := Control.new()
	beat.name = "EndingBeat"
	beat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	beat.mouse_filter = Control.MOUSE_FILTER_STOP
	beat.gui_input.connect(_ending_beat_input)
	overlay.add_child(beat)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.10, 0.10, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	beat.add_child(shade)
	# Under a camera cutout too, like every full-screen dim (SafeArea.bleed).
	SafeArea.bleed(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	beat.add_child(center)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 10)
	center.add_child(stack)
	var badge := EndingBadge.new()
	badge.setup(_ending, 230.0)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(badge)
	var parts: Array = TurnEndings.line_parts(str(_ending.line))
	for index in range(2):
		if str(parts[index]).is_empty(): continue
		var label: Label = controls._label(str(parts[index]), 60 if index == 0 else 40)
		label.add_theme_font_override("font", controls.title_font)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", ControlTheme.CREAM if index == 0 else EndingBadge.LINE)
		stack.add_child(label)
	if not bool(settings.get("reduced_motion", false)):
		beat.modulate.a = 0.0
		create_tween().tween_property(beat, "modulate:a", 1.0, 0.2)

func _ending_beat_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed and mode == "drowning": _end_drown_beat()

## Pause, Back and the app going to the background end the beat at once: the
## card always follows a drowning.
func _end_drown_beat() -> void:
	_drown_frames = 0
	mode = "play"
	_finish()


## Maps one tick's simulation events to sound cues and who caused each one,
## after marking where `input` (the tick's own; a still one when skipped)
## pushed into a barrier (presentation/barrier_refusals.gd), for a tick stepped
## without being shown.
func _turn_sounds(state: Dictionary, input: Dictionary = MemoryWait.STILL_INPUT) -> Dictionary:
	return _sounds_of(_refusals.annotate(state, input))

## The cues of one tick's snapshot, already marked by the refusal finder.
func _sounds_of(state: Dictionary) -> Dictionary:
	return ChapterSoundMap.cues(chapter_key, state, _sound_seen)

## The simulation is back at tick zero: its cues restart their identities.
func _begin_sound_turn() -> void:
	var state: Dictionary = sim.snapshot()
	_sound_seen = ChapterSoundMap.remember(state, chapter_key)
	if is_instance_valid(soundscape): soundscape.begin_turn(chapter_key, str(state.get("stage_id", "")))

## Steps a saved draft silently, still counting its cues for the sound identity.
func _fast_forward(draft: Dictionary) -> void:
	for input: Dictionary in _simulation.expand_recording_inputs(draft):
		var state: Dictionary = sim.step(input)
		_wait().step_silently(state, _turn_sounds(state, input))

## The wait, pointed at this screen's current world and soundscape.
func _wait() -> RefCounted:
	memory_wait.world = world
	memory_wait.soundscape = soundscape
	if not memory_wait.present_state.is_valid():
		memory_wait.present_state = func(state: Dictionary, immediate: bool) -> void: world.present(_replay_badges(state) if mode in ["replay", "watch"] or (mode == "bloom" and _completion_is_replay) else state, immediate)
	return memory_wait

## The simulation is back at tick zero for `turn_role`, following `prior`.
## live: a turn being played, not a replay.
func _begin_memory_wait(turn_role: String, prior_recording: Variant, live: bool = false) -> void:
	_refusals.begin(chapter_key, definition, sim.snapshot(), prior_recording)
	var chain: Array = _replay_chain
	if live: chain = journey.memory_chain() if journey.has_method("memory_chain") else []
	# A world that keeps where the stage's pips have been gets this turn's history.
	if is_instance_valid(world) and world.has_method("wants_turn_paths") and world.wants_turn_paths():
		world.present_turn_paths(TurnPaths.of(sim, prior_recording if prior_recording is Dictionary else {}, chain))
	_wait().reduced_motion = bool(settings.get("reduced_motion", false))
	memory_wait.auto_skip = MemoryWait.skip_waits(settings)
	# Carry-over turns: the memory is the rest of the friend's turn after the hand-off.
	var ticks := OpenTurnStore.replay_ticks(prior_recording, chain)
	memory_wait.begin(turn_role, ticks, OpenTurnStore.carried(prior_recording))
	_memory_wait_text = ""
	_turn_line_friend = {}
	_update_memory_wait_hud()

## The friend the turn line names: {name, id}, read once per memory (not every tick).
var _turn_line_friend: Dictionary = {}
func _turn_line_friend_of() -> Dictionary:
	if _turn_line_friend.is_empty():
		var room: Dictionary = journey.snapshot()
		_turn_line_friend = {"name": _turn_line_name(room), "id": _partner_id(room)}
	return _turn_line_friend

## The friend as the turn line's chip says it: their nickname, "A friend" when
## they have none, "" before anyone joined.
func _turn_line_name(room: Dictionary) -> String:
	var friend := _waiting_partner_name(room)
	return FriendNicknames.sentence_start(friend) if not friend.is_empty() else ""

## The "Waiting for Sam" row, Fast-forward and Skip, shown only in a live wait.
func _update_memory_wait_hud() -> void:
	if not is_instance_valid(controls) or not controls.has_method("show_memory_wait"): return
	if mode == "play" and memory_wait.waiting(): controls.show_memory_wait(_memory_wait_label(), memory_wait.remaining_ratio(), memory_wait.skipping, not memory_wait.sleeping())
	elif mode == "watch" and controls.has_method("show_playback"): controls.show_playback(_memory_wait_label(), memory_wait.remaining_ratio(), memory_wait.skipping)
	elif mode != "replay": controls.hide_memory_wait()
	# A replay is watched too, with Fast-forward and Skip as in a wait; the stick's spot fills toward its end.
	if mode == "replay" and controls.has_method("show_playback"): controls.show_playback(PlayerCopy.REPLAY_WATCHING, memory_wait.replay_ratio(), memory_wait.skipping)
	elif mode == "replay" and controls.has_method("show_watching"): controls.show_watching(float(replay_cursor) / maxf(1.0, replay_frames.size()))
	elif mode != "watch" and controls.has_method("hide_watching"): controls.hide_watching()

## "Waiting for Sam": the friend by this player's nickname for them, or "a
## friend"; a solo turn waits for the player's own earlier memory.
var _memory_wait_text := ""
func _memory_wait_label() -> String:
	if _memory_wait_text.is_empty():
		if online_session == null: _memory_wait_text = PlayerCopy.MEMORY_WAIT_SOLO
		else:
			var room: Dictionary = journey.snapshot() if journey != null and journey.has_method("snapshot") else {}
			var name := _waiting_partner_name(room)
			_memory_wait_text = PlayerCopy.MEMORY_WAIT_FOR % (name if not name.is_empty() else FriendNicknames.FALLBACK)
	return _memory_wait_text

## Hold to fast-forward and a Skip under way, one physics tick of each
## (MemoryWait.fast_forward_tick, skip_tick). True when it used this tick.
func _fast_forward_wait() -> bool:
	if not controls.has_method("fast_forward_held"): return false
	# Always skip waits presses Skip, through the same checks as a tap. A
	# draft that cannot be saved first shows its problem and ends this tick.
	if memory_wait.auto_skip_due():
		_skip_memory_wait()
		if not running: return true
	if memory_wait.skipping and mode == "play":
		var reached: Dictionary = _wait().skip_tick(sim, _turn_sounds, advance_input)
		if not reached.is_empty(): _update_hud(reached)
		elif running and bool(sim.get("finished")):
			# Open turns: the stage completed before the memory's last tick, inside the silent steps: the turn ends from there.
			var done: Dictionary = sim.snapshot()
			_update_hud(done)
			if done.get("drowned", {}).is_empty(): _finish()
			else: _begin_drown_beat()
		return true
	# A Sleep doze runs at normal speed; the player speeds it up with Fast-forward.
	var holding: bool = mode == "play" and memory_wait.waiting() and controls.fast_forward_held()
	controls.dim_stick(holding or _standing_still())
	if holding: _wait().fast_forward_tick(advance_input, _playing_turn)
	return holding

## Open turns: the pip ended its turn early (_end_turn_early) and stands
## still while the memory plays out, and after it while a pass may still come
## (a tide crossing closing under a pip). On a turn that must finish the stage
## the pip has its controls back once the memory is over.
func _standing_still() -> bool:
	return mode == "play" and (memory_wait.sleeping() or memory_wait.ended_early() and (memory_wait.waiting() or sim.get("pass_allowed") == true))

# --- Open turns: the worn ability (core/physical/abilities.gd) ---

## The live pip's worn ability (services/ability_equip.gd) on its turn's first
## tick, and a use the ability button or the Throw's aim made, on `input`.
func _with_ability(input: Dictionary) -> Dictionary:
	if not sim.has_method("wears_abilities") or not sim.wears_abilities(): return input
	var worn: Dictionary = _kept_ability() if Journey.tick_of(sim) == 0 else {}
	if worn.is_empty() and _ability_press == null: return input
	if not worn.is_empty(): input[AbilityRules.WORN] = worn
	if _ability_press != null: input[AbilityRules.USE] = _ability_press
	_ability_press = null
	return input

## The ability this level keeps (AbilityEquip.in_level), the one the rules, the ability button and the pip's back item all use.
func _kept_ability() -> Variant:
	if sim == null or not sim.has_method("wears_abilities") or not sim.wears_abilities(): return null
	var key := _ability_level_key()
	if not _ability_level_seen:
		_ability_level_seen = true
		if _level_unbegun(): AbilityEquip.release_level(key)
	return AbilityEquip.in_level(key)

func _kept_ability_id() -> String:
	var kept: Variant = _kept_ability()
	return str(kept.get("id", "")) if kept is Dictionary else ""

## The first Record after the worn ability changed from the one this level keeps says so once (a pop-up, PlayerCopy.ABILITY_NEW_GAME_NOTE).
func _note_ability_change() -> void:
	if _kept_ability() == null or not AbilityEquip.change_note_due(_ability_level_key()): return
	_toast(PlayerCopy.ABILITY_NEW_GAME_NOTE)

## One line in this screen's own toast, made on first use.
func _toast(line: String) -> void:
	if not is_instance_valid(_toast_line):
		_toast_line = Toast.new()
		_toast_line.reduced_motion = func() -> bool: return bool(settings.get("reduced_motion", false))
		add_child(_toast_line)
	_toast_line.post(line)

## A level this screen opens that nothing was played or saved in yet, or that is finished, is new: it takes the ability
## worn now. Everything else (a retry, a taken-back turn, the next stage, a resume) keeps the one it started with.
func _level_unbegun() -> bool:
	if journey.chapter_complete(): return true
	return _pairs().is_empty() and (online_session != null or not journey.has_draft())

## The solo chapter went back to its first stage (Start over): its next ability ask is a new level's.
func _ability_level_restarted() -> void:
	_ability_level_seen = false

## The level the worn ability is kept for (AbilityEquip.in_level): this chapter in its room, or its solo
## run (the hard run is its own).
func _ability_level_key() -> String:
	var run := "room-" + str(journey.snapshot().get("room_id", "")) if online_session != null else ("hard" if _hard_on() else "solo")
	return chapter_key + "|" + run

## The ability button: Sleep dozes through the friend's replay (and a tap
## while dozing wakes), Swap is armed for the hand-over, Throw opens its aim.
## A lifesaver is never tapped.
func _request_ability() -> void:
	if not running or backgrounded or mode != "play" or _room_context_lost: return
	if memory_wait.sleeping():
		memory_wait.wake_up()
		_update_hud(sim.snapshot())
		return
	if _throw_aiming():
		controls.throw_aim.cancel()
		return
	if memory_wait.waiting() or _ability_press != null or not sim.has_method("ability_ready") or not sim.ability_ready(): return
	if _refuse_without_item(): return
	var slot := str(sim.get("active_slot"))
	match str(sim.ability_view().get(slot, {}).get("id", "")):
		AbilityCatalog.SLEEP:
			_ability_press = []
			_sleep_due = true
		AbilityCatalog.SWAP:
			_ability_press = []
		AbilityCatalog.THROW:
			var actors: Variant = world.get("actors")
			if not actors is Dictionary or not actors.has(slot): return
			controls.throw_aim.path_of = _throw_path.bind(slot)
			controls.throw_aim.start(world, world.camera, actors[slot], _aim_facing(actors[slot]))
			_update_hud(sim.snapshot())

## Whole degrees (0 along +x, 90 along +z) the pip `actor` faces, where its aim's cone
## opens: its own facing (spirit_visual.gd facing_target, a yaw from +z), so each pip's
## cone follows that pip, never the last stick push; the stick's way for an actor without one.
func _aim_facing(actor: Node) -> int:
	var yaw: Variant = actor.get("facing_target")
	if not yaw is float: return int(round(rad_to_deg(_facing_move.angle())))
	return posmod(int(round(rad_to_deg(atan2(cos(yaw), sin(yaw))))), 360)

## An ability that takes an item, tapped with empty hands: the locked cue, the button's
## item hint and a toast that says why, and nothing else (no aim, no charge, no recorded
## use). True when it did.
func _refuse_without_item() -> bool:
	var slot := str(sim.get("active_slot"))
	if not AbilityCatalog.needs_item(str(sim.ability_view().get(slot, {}).get("id", ""))) or not sim.has_method("holds_item") or sim.holds_item(slot): return false
	if is_instance_valid(soundscape): soundscape.play_fixed_cue("control_locked")
	controls.hint_item(bool(settings.get("reduced_motion", false)))
	_toast(PlayerCopy.ABILITY_NEEDS_ITEM)
	return true

## The aim's own blips and swish, on this room's soundscape (the thrower hears them; no recording has them).
func _throw_aim_sounded(cue: String, lift: int) -> void:
	if is_instance_valid(soundscape): soundscape.play_fixed_cue(cue, 0, lift)

## The flight `slot`'s throw (power, dir) would make now, for the aim to draw: the
## simulation's own flight (simulation.gd throw_path, the one the throw flies by) where
## this world draws the item on it (journey_world.gd throw_path_points).
func _throw_path(power: int, dir: int, slot: String) -> Dictionary:
	return world.throw_path_points(sim.throw_path(slot, power, dir))

## An aimed throw a tick did not take (the pip dozes or the friend's turn runs fast): it
## never fires later from somewhere else. Sleep's and Swap's presses ([]) keep.
func _drop_throw_press() -> void:
	if _ability_press is Array and (_ability_press as Array).size() == 2: _ability_press = null

## The stick's `move` for this tick: none while the pip aims and on the tick it throws, so it
## stands still (no walk, no press) and the throw leaves from where the arc and marker were
## drawn: they are the flight from where the pip stands in the rules. A deck or a shove can
## still carry it while it aims, and the aim, asked again every frame, goes with it.
func _throw_still(move: Vector2) -> Vector2:
	return Vector2.ZERO if _throw_aiming() or _throw_due() else move

## Whether an aimed throw waits for the next tick (its use goes on that tick's input).
func _throw_due() -> bool:
	return _ability_press is Array and (_ability_press as Array).size() == 2

func _throw_aimed(power: int, dir: int) -> void:
	if running and mode == "play" and _ability_press == null: _ability_press = [power, dir]

## A cancelled aim is the Throw's use with no numbers: the item stays in hand and the
## rest starts as for a throw (core/physical/abilities.gd).
func _throw_cancelled() -> void:
	if running and mode == "play" and _ability_press == null: _ability_press = []

## Where each pip stands now ({slot: position}), only while the rules wear abilities.
func _actor_spots() -> Dictionary:
	var spots := {}
	var actors: Variant = world.get("actors") if is_instance_valid(world) else null
	if not actors is Dictionary or not sim.has_method("wears_abilities") or not sim.wears_abilities(): return spots
	for slot: Variant in actors:
		if is_instance_valid(actors[slot]): spots[slot] = (actors[slot] as Node3D).position
	return spots

## The tick's ability moments (kit/ability_fx.gd): the swap's sparkle where each pip
## left and where it arrived, the lifesaver's pop round the pip it saved. Shown in every
## mode the event happens in (live, a friend's replay, the memory), never part of the rules.
func _ability_effects(state: Dictionary, before: Dictionary) -> void:
	if before.is_empty(): return
	var actors: Dictionary = world.get("actors")
	var reduced := bool(settings.get("reduced_motion", false))
	for event: Variant in state.get("events", []):
		var tag := str(event)
		if tag == "swapped":
			for slot: Variant in before:
				var pip := actors[slot] as Node3D
				for at: Vector3 in [before[slot], pip.position]:
					_ability_bursts.append(AbilityFx.start(AbilityFx.SWAP, pip.get_parent(), at, 0.5, reduced))
		elif tag.begins_with("lifesaved:"):
			var slot := tag.get_slice(":", 1)
			if actors.has(slot) and is_instance_valid(actors[slot]):
				var pip := actors[slot] as Node3D
				_ability_bursts.append(AbilityFx.start(AbilityFx.POP, pip.get_parent(), pip.position, 0.5, reduced))

	if sim.has_method("wears_abilities") and sim.wears_abilities() and world.has_method("item_node"):
		_ability_bursts.append_array(AbilityFx.throw_bursts(state.get("events", []), _throw_trails, Callable(world, "item_node"), reduced))

func _advance_ability_bursts(delta: float) -> void:
	for index in range(_ability_bursts.size() - 1, -1, -1):
		if not _ability_bursts[index].advance(delta): _ability_bursts.remove_at(index)
	_advance_throw_rings(delta)

## The Throw's wind-up the tick `state` reached, by slot (Abilities.wind_at): a pip playing
## a recording (a friend's turn watched, a replay) from its recorded frames, and the friend's
## pip beside a live turn from the simulation. The live pip's own aim joins it each frame.
func _note_throw_wind(state: Dictionary) -> void:
	_throw_winds = {}
	if not sim.has_method("wears_abilities") or not sim.wears_abilities(): return
	if mode in ["watch", "replay"]:
		var own: Dictionary = AbilityRules.wind_at(memory_wait.playback_frames(), int(state.get("tick", 0)))
		if not own.is_empty(): _throw_winds[str(state.get("active_slot", ""))] = own
	if sim.has_method("friend_wind") and not state.get("finished", false):
		var friend: Dictionary = sim.friend_wind()
		if not friend.is_empty(): _throw_winds[str(sim.get("memory_slot"))] = friend

## The Sleep doze of a pip playing a recording, read from its recorded frames
## (Abilities.dozing_at): a pip playing a recording (a friend's turn watched, a replay) and the
## friend's pip beside a live turn doze as the live pip does (the doze pose with its Zzz, and the
## mask and earplugs on the face, which follow the pose), and wake with the same start and cue.
## The live pip's own doze is memory_wait.gd's.
func _note_sleep(state: Dictionary) -> void:
	var now: Dictionary = {}
	if sim.has_method("wears_abilities") and sim.wears_abilities() and not state.get("finished", false) and not state.get("complete", false):
		if mode in ["watch", "replay"]:
			now[str(state.get("active_slot", ""))] = AbilityRules.dozing_at(memory_wait.playback_frames(), int(state.get("tick", 0)))
		elif sim.has_method("friend_dozing"):
			now[str(sim.get("memory_slot"))] = sim.friend_dozing()
	var actors: Variant = world.get("actors") if is_instance_valid(world) else null
	if not actors is Dictionary: return
	var reduced := bool(settings.get("reduced_motion", false))
	for slot: String in _recorded_dozes.keys() + now.keys():
		var actor: Variant = actors.get(slot)
		var asleep: bool = bool(now.get(slot, false))
		if asleep:
			_recorded_dozes[slot] = true
			if is_instance_valid(actor) and actor.has_method("set_pose") and actor.pose() != &"doze": actor.set_pose(&"doze")
		elif _recorded_dozes.has(slot):
			_recorded_dozes.erase(slot)
			if is_instance_valid(actor) and actor.has_method("play_wake") and actor.pose() == &"doze":
				actor.play_wake(reduced)
				if is_instance_valid(soundscape) and not memory_wait.skipping: soundscape.play_fixed_cue("spirit_woke")

func _advance_throw_rings(delta: float) -> void:
	# The controls are built a frame after the scene (_controls_due), so the first frames have none.
	var aiming: bool = is_instance_valid(controls) and controls.throw_aim.aiming()
	if _throw_rings.is_empty() and _throw_winds.is_empty() and not aiming: return
	var winds := _throw_winds.duplicate()
	if running and mode == "play" and aiming: winds[str(sim.get("active_slot"))] = controls.throw_aim.wind()
	if not running: winds = {}
	var actors: Variant = world.get("actors") if is_instance_valid(world) else null
	if not actors is Dictionary: return
	var reduced := bool(settings.get("reduced_motion", false))
	AbilityFx.throw_rings(_throw_rings, winds, actors, (world as Node3D).global_basis, reduced)
	AbilityFx.advance_rings(_throw_rings, delta)

## The tick that took a Sleep: the pip dozes once the rules took it.
func _begin_sleep() -> void:
	_sleep_due = false
	var state: Dictionary = sim.snapshot()
	if not ("ability:%s:%s" % [AbilityCatalog.SLEEP, str(state.get("active_slot", ""))]) in state.get("events", []): return
	memory_wait.sleep(state)
	_update_hud(state)

## The ability button for `state`: the live pip's worn ability while it plays.
func _show_ability(state: Dictionary) -> void:
	if not controls.has_method("show_ability"): return
	var view: Dictionary = state.get("abilities", {}).get(str(state.get("active_slot", "")), {}) if mode == "play" and running else {}
	if view.is_empty():
		# A pause keeps an open aim for the resume; a turn that is over ends it.
		if mode != "paused": _close_throw_aim()
		controls.show_ability({}, false)
		return
	var dozing: bool = memory_wait.sleeping()
	var id := str(view.get("id", ""))
	var cancel := _throw_aiming()
	var usable: bool = dozing or cancel or (not memory_wait.waiting() and _ability_press == null and sim.ability_ready() and id != AbilityCatalog.LIFESAVER)
	controls.show_ability(view, usable, dozing, cancel)

## Open turns: Finish while the memory still plays. The pip dozes where it
## stands, the wait runs with its Fast-forward and Skip to end, and the turn
## is the one a pip standing there until the memory ended records: it passes
## then, or the stage completes as when both pips reach the goal. The draft is
## saved first, as for Skip to end.
func _end_turn_early() -> void:
	if not running or backgrounded or mode != "play" or memory_wait.waiting() or _room_context_lost: return
	if not _persist_draft(): return
	action_pressed = false
	var state: Dictionary = sim.snapshot()
	_wait().end_early(state)
	_update_hud(state)

func _playing_turn() -> bool:
	return running and mode == "play" and not backgrounded

## Skip to end: the rest of the memory goes by on the next physics ticks.
## The draft is saved first, so an app closed mid-skip keeps the press.
func _skip_memory_wait() -> void:
	if not running or backgrounded or mode not in ["play", "watch", "replay"]: return
	if mode == "replay" and not memory_wait.replaying(): return
	if mode != "replay" and not memory_wait.waiting(): return
	# A Sleep doze has no Skip to end; the player wakes it with a tap or speeds it with Fast-forward.
	if memory_wait.sleeping(): return
	if _room_context_lost: return
	# The playback before a hand-off has no draft yet.
	if mode == "play" and not _persist_draft(): return
	memory_wait.skipping = true
	_update_memory_wait_hud()


func _update_hud(state: Dictionary) -> void:
	_show_tries()
	var index := int(checkpoint.stage_index)
	var turn := "Replay" if mode=="replay" else "Your first turn" if role=="a" else "Alongside a ghost"
	# Open turns: the turn line under the timer says which turn this is, so the line drops it once turns pass back and forth.
	var open := _open_turns_view()
	if not open.is_empty() and int(open.turn) >= 2: turn = ""
	var title := "%s · %d / %d · %s" % [chapter.title, index+1, definition.stages.size(), turn]
	var display := state
	match Registry.stage_hud(chapter_key):
		"stage_copy":
			var presentation := Registry.stage_presentation(chapter_key,definition.stages[index])
			var displayed_role := str(state.get("role",role))
			title = "%s · %d / %d · %s" % [presentation.title, index+1, definition.stages.size(), turn]
			display = state.duplicate()
			display.message = presentation["hint_"+displayed_role]
	display = _name_goal_place(display)
	display = _name_lever_action(display)
	display = _hold_action_while_aiming(display)
	if is_instance_valid(world) and world.has_method("set_goal_beacon_live"): world.set_goal_beacon_live(mode == "play", hard != null)
	_update_memory_wait_hud()
	if turn.is_empty(): title = title.trim_suffix(" · ")
	if controls.has_method("show_turns"):
		# A friend's turn plays back as the turn before this one.
		var playback := mode == "watch" and online_session != null
		var friend := _turn_line_friend_of() if playback else {}
		controls.show_turns(_open_turns_view(playback, 1 if playback else 0), str(friend.get("name", "")), str(friend.get("id", "")))
	controls.set("solo", online_session == null)
	controls.update_state(title,(int(state.get("duration_ticks", 600))-int(state.tick))/30.0,display,mode in ["play", "watch", "replay"])
	_show_ability(state)
	_show_chat()
	_update_run_pill(int(state.tick))

## A stage_copy chapter may name where a turn ends ("goal_a", "goal_b"): the
## goal card shows it under its count.
func _name_goal_place(display: Dictionary) -> Dictionary:
	if Registry.stage_hud(chapter_key) != "stage_copy" or not display.get("objective_display") is Dictionary: return display
	var place := str(Registry.stage_presentation(chapter_key, definition.stages[int(checkpoint.stage_index)]).get("goal_" + str(display.get("role", role)), ""))
	if place.is_empty(): return display
	var named := display.duplicate()
	named.objective_display = display.objective_display.duplicate()
	named.objective_display.detail = place
	return named

## The action button's words at a lever the descriptor names (a chain, a bar);
## any other action keeps the simulation's own.
func _name_lever_action(display: Dictionary) -> Dictionary:
	var action: Variant = display.get("context_action")
	if not action is Dictionary or str(action.get("id", "")) != "lever": return display
	var label := str(ChapterIndex.data(chapter_key).get("lever_actions", {}).get(str(action.get("target_id", "")), ""))
	if label.is_empty(): return display
	var named := display.duplicate()
	named.context_action = (action as Dictionary).duplicate()
	named.context_action.label = label
	return named

## The action button (Put down and the rest) and Finish grey out through their shared
## state (context_action "enabled", and can_commit, can_pass and can_end_early) for the
## whole of a throw's aim, and come back once it is thrown.
func _hold_action_while_aiming(display: Dictionary) -> Dictionary:
	if not _throw_aiming(): return display
	var held := display.duplicate()
	var action: Variant = display.get("context_action")
	if action is Dictionary:
		held.context_action = (action as Dictionary).duplicate()
		held.context_action.enabled = false
	for finish: String in ["can_commit", "can_pass", "can_end_early"]: held[finish] = false
	return held

func _throw_aiming() -> bool:
	if not is_instance_valid(controls): return false
	var aim: Variant = controls.get("throw_aim")
	return is_instance_valid(aim) and (aim as Object).has_method("aiming") and bool(aim.aiming())

## A turn that is over or begins again ends an open aim with no throw (never the player's choice).
func _close_throw_aim() -> void:
	if _throw_aiming(): controls.throw_aim.close()

func _request_action() -> void:
	if running and not backgrounded and mode=="play" and not _throw_aiming() and sim.context_action().get("enabled",false):
		action_pressed=true


func _persist_draft(after_retry: String = "play", periodic: bool = false) -> bool:
	if Journey.tick_of(sim) == 0:
		return true
	# A turn the rules keep nowhere (a drowning) leaves no draft, in a room or
	# solo: the last autosave of it goes too.
	if sim.has_method("keeps_draft") and not sim.keeps_draft():
		if journey.save_draft({}) or periodic: return true
		_show_save_problem(journey.last_error, after_retry)
		return false
	var saved: bool = journey.save_live_draft(sim, periodic) if journey.has_method("poll_live_draft_save") else journey.save_live_draft(sim)
	# A periodic save that fails never stops the turn: the next one, a second
	# on, tries again, and a pause, Back or the turn's end save for real and
	# show the problem if that fails too.
	if saved or periodic:
		return true
	_show_save_problem(journey.last_error, after_retry)
	return false


func _finish() -> void:
	# Greyed while a throw is aimed: the aim always ends in its throw first.
	if mode == "play" and _throw_aiming(): return
	if mode == "play" and sim.has_method("can_end_early") and sim.can_end_early():
		_end_turn_early()
		return
	_hide_race_ghost()
	# A stage finished on this turn gives the worn ability 1 XP (services/ability_state.gd): counted here, never sent.
	# It goes to the ability this level was played with (_kept_ability), never to what is worn now.
	if mode == "play" and bool(sim.snapshot().get("complete", false)): AbilityState.shared().note_stage_finished(str(_kept_ability_id()))
	# Open turns: a later turn the stage has not closed ends as a pass, once its memory is over.
	if not sim.snapshot().get("complete", false) and sim.has_method("can_pass") and sim.can_pass(): sim.pass_turn()
	_take_review()
	if review.is_empty():
		_show_ready()
		return
	if not _persist_draft("review"):
		return
	running = false
	_start_turn_check()
	if sim.snapshot().get("complete", false):
		_begin_completion(false)
	else:
		_after_visible_wait(_show_review)

func _begin_completion(from_replay: bool) -> void:
	# The chapter finishes on this visit, played or watched as a memory: its end card rings the Bell sound.
	_completion_live = true
	if not from_replay:
		_ending_due = true
		_finish_id = Crypto.new().generate_random_bytes(8).hex_encode()
		_finish_claimed = false
		_finish_as_chapter = false
	running = false
	mode = "bloom"
	_update_run_pill(Journey.tick_of(sim))
	_completion_is_replay = from_replay
	completion_remaining = COMPLETION_DURATION
	hint_label.text = PlayerCopy.RELAY_PREVIEW_AFC92040F3DB
	stick.release()
	stick.visible = false
	action_button.visible = false
	finish_button.visible = false

func _finish_replay_playback() -> void:
	# The rewatched turn's reactions pop above their spirits; a turn that does
	# not bloom holds on them a moment before going on.
	var hold := EndReactionScreen.pop_replay(_end_reaction_context(), _replay_runs)
	_replay_runs = []
	if sim.snapshot().get("complete", false): _begin_completion(true)
	elif hold > 0.0: _hold_replay_end(hold)
	else: _replay_ended()

## Holds a finished replay still for `seconds`, then ends it, unless the
## screen moved on meanwhile (paused, left, another replay).
func _hold_replay_end(seconds: float) -> void:
	running = false
	_replay_hold += 1
	var token := _replay_hold
	create_tween().tween_callback(func():
		# Backgrounded meanwhile or not, the replay goes on: nothing else would end it.
		if token == _replay_hold and mode == "replay" and not running: _replay_ended()).set_delay(seconds)

## What end-of-run reactions read of this screen (presentation/end_reaction_screen.gd).
func _end_reaction_context() -> Dictionary:
	var online := online_session != null
	var room: Dictionary = journey.snapshot() if online and journey != null and journey.has_method("snapshot") else {}
	var pending: bool = online and journey != null and journey.has_method("pending") and not journey.pending().is_empty()
	return {"online": online, "available": not online or (online_session.has_method("end_reactions_supported") and online_session.end_reactions_supported()),
		"pending": pending, "pending_face": journey.pending_reaction() if pending and journey.has_method("pending_reaction") else "",
		"chat": online and journey != null and journey.has_method("chat_room") and journey.chat_room() and QuickChat.enabled(settings),
		"room_id": str(room.get("room_id", "")), "viewer_slot": str(room.get("player_slot", "p0")), "chapter_key": chapter_key, "definition": definition,
		"prior": prior, "settings": settings, "soundscape": soundscape, "world": world, "hud": hud, "pairs": _pairs,
		"friend_name": func() -> String: return FriendNicknames.sentence_start(_waiting_partner_name(journey.snapshot())) if online else ""}

## The played turn's recording, and the reactions made during it, which go with it.
func _take_review() -> void:
	review = sim.export_recording()
	_review_track = run_player.live.track()

## Reactions during a run (presentation/run_reaction_player.gd): a turn starts
## on tick zero. `live`: the player plays it (their spirit can react); else
## `recording` is replayed. The memory alongside (`source`) plays its own track
## too, captioned as the friend's in a room.
func _begin_run_reactions(live: bool, recording: Dictionary, source: Variant) -> void:
	var player := _run_player()
	if live:
		_review_track = []
		player.begin(str(sim.snapshot().get("active_slot", "")) if _run_reactions_available() else "")
	else:
		player.begin()
	if not _run_reactions_available(): return
	var store := RunReactionStore.new()
	if not live: player.play(recording, _track_of(store, recording))
	if source is Dictionary and not source.is_empty():
		# Carry-over turns: the friend's turn goes on from where this one took it over.
		var handoff: int = int(sim.get("handoff_tick")) if live and sim.get("handoff_tick") != null else int(recording.get(OpenTurns.HANDOFF_TICK, 0))
		player.play(source, _track_of(store, source), PlayerCopy.RUN_REACTIONS_MEMORY if live and online_session != null else "", handoff)
	if is_instance_valid(run_reactions): run_reactions.color = str(SpiritLook.SLOT_COLOR_NAMES.get(player.live_slot, "peach"))

## A recording's track: kept on this phone, or the finished turn's own while it waits to be saved.
func _track_of(store: RefCounted, recording: Dictionary) -> Array:
	var recording_hash := str(recording.get("recording_hash", ""))
	if not review.is_empty() and recording_hash == str(review.get("recording_hash", "")) and not _review_track.is_empty(): return _review_track
	return store.track(recording_hash)

# --- Quick chat (core/physical/chat_lines.gd, presentation/quick_chat_*.gd) ---

func _chat() -> RefCounted:
	chat_player.world = world
	chat_player.hud = hud
	chat_player.settings = settings
	chat_player.avoid = _chat_avoid
	chat_player.clear_of = _chat_clear_of
	return chat_player

## Your own pip's head and body in the HUD's space, for a friend's bubble to stay off (the same placement as the controls');
## your own bubble belongs over it, so it has none.
func _chat_clear_of(slot: String) -> Array:
	var own := str(sim.active_slot)
	if slot == own or not is_instance_valid(world) or not world.get("actors") is Dictionary: return []
	var top: Variant = EndReactions.point_above(world.camera, world.actors.get(own), hud, 1.7)
	var foot: Variant = EndReactions.point_above(world.camera, world.actors.get(own), hud, 0.0)
	if not top is Vector2 or not foot is Vector2: return []
	return [Rect2(Vector2(top.x - 55.0, top.y), Vector2(110.0, maxf(foot.y - top.y, 1.0)))]

## What a bubble must stay clear of: the HUD's controls and the world's label bubbles, in the HUD's space.
func _chat_avoid() -> Array:
	var rects: Array = []
	for node: Variant in [controls.pause_button, controls.chat_button, controls.action_button, controls.finish_button, controls.ability_button, controls.fast_forward_button, controls.skip_wait_button, controls.turn_progress, controls.turn_line, controls.objective_panel, run_reactions]:
		if is_instance_valid(node) and (node as Control).is_visible_in_tree(): rects.append(Rect2((node as Control).global_position - hud.global_position, (node as Control).size))
	if _typed_game != null and _typed_game.is_open(): rects.append(Rect2(0, _typed_game.bar.top_edge(), hud.size.x, hud.size.y))
	var labels: Variant = world.get("_bubbles") if is_instance_valid(world) else null
	if labels is Array and world.get("camera") is Camera3D:
		for bubble: Variant in labels:
			if is_instance_valid(bubble) and (bubble as Node3D).visible and bubble.has_method("screen_rect"): rects.append(bubble.screen_rect(world.camera))
	return rects

## Whether this turn is played live in a room that reads quick chat.
func _chat_live() -> bool:
	return mode == "play" and running and "chat_enabled" in sim and bool(sim.chat_enabled)

func _show_chat() -> void:
	if controls.has_method("show_chat"): controls.show_chat(_chat_live(), not QuickChat.enabled(settings))
	if _chat_live() and QuickChat.enabled(settings) and online_session != null and RoomsApi.typed_chat_supported: _typed().arrive()

## The typed chat of this level, made on first use (never while the server's flag is off).
func _typed() -> Node:
	if _typed_game != null: return _typed_game
	var room: Dictionary = journey.snapshot()
	_typed_game = TypedChatGame.new()
	_typed_game.service = online_session.typed_chat()
	_typed_game.room_id = str(room.get("room_id", ""))
	_typed_game.partner = _waiting_partner_name(room)
	_typed_game.settings = settings
	_typed_game.host = {
		"live": _chat_live,
		"supported": func() -> bool: return RoomsApi.typed_chat_supported,
		"hud": func() -> Control: return hud,
		"parent": func() -> Control: return hud,
		"toast": _toast,
		"slots": func() -> Dictionary:
			# The pip this phone moves in this turn, and the friend's replayed one (not the room seat: open turns swap them).
			return {"mine": str(sim.active_slot), "friend": str(sim.memory_slot)},
		"bubbles": func(slot: String, text: String, on_reply: Callable, on_hold: Callable) -> void: _chat().show_text(slot, text, on_reply, on_hold),
		"clear": func(slot: String) -> void: _chat().clear(slot),
		"block": _open_block,
		"place": func() -> Dictionary: return {"revision": int(journey.snapshot().get("revision", 0)), "tick": int(sim.tick)},
		"revision": _typed_replay_revision,
		"answering": func(slot: String, on: bool) -> void: _chat().answering(slot, on),
		"pick": _typed_chip,
		"more": _open_picker,
	}
	add_child(_typed_game)
	return _typed_game

## The room revision of the friend's turn being replayed now: a turn sent from revision R is accepted as R + 1, and the
## friend's replay plays on that room. -1 without one.
func _typed_replay_revision() -> int:
	var revision := int(journey.snapshot().get("revision", 0)) - 1
	return revision if revision >= 0 else -1

## The friend's typed lines of a replayed turn, each on its tick (after the quick lines).
func _typed_note(state: Dictionary) -> void:
	if online_session == null or not RoomsApi.typed_chat_supported or not ("chat_enabled" in sim and bool(sim.chat_enabled)): return
	_typed().note_state(state)

## A quick chip on the typed bar goes the way the picker's lines do (its cooldown and cap say why with a toast).
func _typed_chip(args: Array) -> bool:
	var wait: int = sim.chat_wait()
	if wait < 0:
		_toast(PlayerCopy.QUICK_CHAT_FULL_TOAST)
		return false
	if wait > 0 or _chat_press != null:
		_toast(PlayerCopy.QUICK_CHAT_COOLDOWN_TOAST)
		return false
	_chat_picked(args)
	return true

## The chat button: a toast when it cannot say anything now, else the picker.
func _chat_tapped() -> void:
	if not _chat_live() or is_instance_valid(_chat_picker): return
	if not QuickChat.enabled(settings):
		_toast(PlayerCopy.QUICK_CHAT_OFF_TOAST)
		return
	# With typed chat on, the button opens the one bar (chips and field); a chip's cooldown and cap toast come when it is tapped.
	if online_session != null and RoomsApi.typed_chat_supported:
		_typed().open()
		return
	_open_picker()

## The full list of quick lines: a toast when it cannot say anything now, else the picker.
func _open_picker() -> void:
	var wait: int = sim.chat_wait()
	if wait < 0:
		_toast(PlayerCopy.QUICK_CHAT_FULL_TOAST)
		return
	if wait > 0 or _chat_press != null:
		_toast(PlayerCopy.QUICK_CHAT_COOLDOWN_TOAST)
		return
	_chat_picker = QuickChatPicker.open_over(self, _chat_picked, controls.chat_button)

## The picker chose a line: the next tick carries it.
func _chat_picked(args: Array) -> void:
	if _chat_live() and _chat_press == null: _chat_press = args

## `input` with the line the picker chose on it, once.
func _with_chat(input: Dictionary) -> Dictionary:
	if _chat_press != null:
		input[ChatLines.USE] = _chat_press
		_chat_press = null
	return input

func _chat_close_picker() -> void:
	if _typed_game != null: _typed_game.close()
	if is_instance_valid(_chat_picker): _chat_picker.close(false)
	_chat_picker = null

func _run_player() -> RefCounted:
	run_player.world = world
	run_player.hud = hud
	run_player.soundscape = soundscape
	run_player.settings = settings
	return run_player

## Solo always; in a room only while its server takes them (run_reactions_supported).
func _run_reactions_available() -> bool:
	return online_session == null or (online_session.has_method("run_reactions_supported") and online_session.run_reactions_supported())

## The pill shows while a turn is played live, with its cooldown on this tick.
func _update_run_pill(tick: int) -> void:
	if not is_instance_valid(run_reactions): return
	var shown: bool = mode == "play" and not run_player.live_slot.is_empty()
	if run_reactions.visible != shown: run_reactions.visible = shown
	if shown: run_player.show_pill(run_reactions, tick)

## The player tapped a face: their spirit makes it now, recorded on this tick.
func _react_in_run(face: String) -> void:
	if not running or backgrounded or mode != "play": return
	var tick := Journey.tick_of(sim)
	if run_player.react(tick, face): _update_run_pill(tick)

func _resume_completion() -> void:
	if _completion_is_replay and not _replay_ready(): return
	mode = "bloom"
	running = false
	overlay.visible = false
	hud.visible = true


## A solo journey checks the turn from its own proven checkpoint, and a room's
## coordinator from the room's snapshot; each keeps the result for Save turn.
func _verify_review() -> Dictionary:
	_finish_turn_check()
	if journey != null and journey.has_method("verify_turn") and Canonical.same(checkpoint, journey.checkpoint()) and Canonical.same(prior, journey.prior_recording()):
		return journey.verify_turn(review)
	return _simulation.verify_recording(definition, review, checkpoint, prior)


func _show_review() -> void:
	mode = "review"
	var verified: Dictionary = _verify_review()
	# A hard run ends on a turn it cannot keep (presentation/hard_run_flow.gd).
	if hard_flow.verdict(verified, review): return
	var ending := TurnEndings.of(verified.get("snapshot", {}), online_session == null, world)
	if not ending.is_empty():
		_show_ending_card(ending)
		return
	# Open turns: a pass is saved too, when its check says it may be the friend's memory.
	var can_save := OpenTurns.keepable(verified, review)
	if can_save: _start_prefetch()
	var explanation: String = hard_flow.review_body()
	if not can_save:
		explanation += ("\n\n" if not explanation.is_empty() else "") + PlayerCopy.from_canonical(str(verified.get("snapshot", {}).get("commit_reason", verified.get("error", PlayerCopy.RELAY_PREVIEW_9DDEE52F0B85))), online_session == null)
	var card := _card(PlayerCopy.RELAY_PREVIEW_93772D9A4DA5, explanation)
	EndReactionScreen.attach_ending(_end_reaction_context(), card, review, true)
	# Preview, Retry, then the cream Save turn and Back (owner, 2026-11-15).
	card.add_child(_action_button("preview", _preview_turn))
	card.add_child(_action_button("retry", _retry_review))
	var save := _action_button("save", _accept)
	save.disabled = not can_save or (online_session != null and (not online_session.mutations_enabled() or online_session.busy()))
	card.add_child(save)
	if online_session != null and not online_session.mutations_enabled():
		card.add_child(_label(PlayerCopy.RELAY_PREVIEW_FAF7DFD92132,17))
	elif online_session != null and online_session.busy():
		card.add_child(_label(PlayerCopy.SEND_ROOM_BUSY,17))
	_add_redo_action(card)
	_card_home()


## A turn ending's card (turn_endings.gd) in place of the usual review: its
## line is the title in a teal band beside its badge, then its rows of buttons.
## Nothing on it saves the turn. It rises in with every card (InGameModal.rise_in). `actions` (button id: callback) replace the turn's own Try again and
## Preview, for a card with no turn behind it (an ending scene's fall, show_ending_fall).
func _show_ending_card(ending: Dictionary, actions: Dictionary = {}) -> void:
	var of_turn := actions.is_empty()
	var card := _card("", "")
	for line: Node in card.get_children():
		if line is Label and (line as Label).text.is_empty(): (line as Label).visible = false
	var band := PanelContainer.new()
	band.name = "EndingBand"
	var band_style := ControlTheme.rounded(Color("2b6765"), 16)
	band_style.content_margin_left = 14
	band_style.content_margin_right = 18
	band_style.content_margin_top = 12
	band_style.content_margin_bottom = 12
	band.add_theme_stylebox_override("panel", band_style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	band.add_child(row)
	var badge := EndingBadge.new()
	badge.setup(ending, 118.0)
	row.add_child(badge)
	var title: Label = controls._label(str(ending.line), UiTokens.CARD_TITLE_SIZE)
	title.name = "EndingTitle"
	title.add_theme_font_override("font", controls.title_font)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	card.add_child(band)
	card.move_child(band, 0)
	if of_turn: EndReactionScreen.attach_ending(_end_reaction_context(), card, review, not sim.has_method("keeps_draft") or sim.keeps_draft())
	_card_home()
	if of_turn: actions = {"try_again": _retry_review, "preview": _preview_turn}
	for ids: Array in ending.rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		card.add_child(line)
		for id: String in ids:
			if id == "redo": _add_redo_actions_to(line, RoomActions.TURN_REDO_ACTIONS)
			elif id == "start_over": _add_redo_actions_to(line, RoomActions.START_OVER_ACTIONS)
			elif actions.has(id): line.add_child(_action_button(id, actions[id]))
		for button: Node in line.get_children():
			if button is Control: (button as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if line.get_child_count() == 0: line.queue_free()

## A missed jump in an ending scene (presentation/ending_flow.gd): the fell-in-the-water card (turn_endings.gd) over the world;
## Try again calls `again`, which plays the ending over from its start. Nothing of it is saved or sent.
func show_ending_fall(slot: String, again: Callable) -> void:
	_show_ending_card(TurnEndings.ending_fell(slot), {"try_again": func(_from: String = "") -> void: again.call()})

## From the review card, or (`paused_over`) from the pause card over its Preview.
func _retry_review(paused_over: String = "") -> void:
	var from_pause := mode == "paused" and _previewing_review(paused_over)
	if (mode != "review" and not from_pause) or backgrounded: return
	var verified: Dictionary = _verify_review()
	if not verified.get("valid",false) or not verified.get("snapshot",{}).get("complete",false):
		_begin()
		return
	var recording := review.duplicate(true)
	var start := checkpoint.duplicate(true)
	var first := prior.duplicate(true)
	var saved_journey: RefCounted = journey
	var source_stage: String = journey.stage_id()
	var source_role: String = journey.role()
	var generation := online_request_generation
	mode = "confirm_retry"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_E1352BA6D9BA, "")
	var card_reference: WeakRef = weakref(card)
	var current := func() -> bool:
		var current_card: Variant = card_reference.get_ref()
		return is_instance_valid(current_card) and current_card.is_inside_tree() and mode == "confirm_retry" and not backgrounded and online_request_generation == generation and journey == saved_journey and review == recording and checkpoint == start and prior == first and journey.stage_id() == source_stage and journey.role() == source_role and journey.checkpoint() == start
	card.add_child(_action_button("retry",func():
		if current.call(): _begin()))
	_retry_cancel = func():
		if not current.call(): return
		if from_pause: _show_paused(paused_over)
		else: _show_review()
	card.add_child(_action_button("cancel",_retry_cancel))


func _accept() -> void:
	if online_session != null:
		# The room got busy after this card was drawn: redraw it, Save turn disabled and the line under it.
		if online_session.busy() and online_session.mutations_enabled() and journey.pending().is_empty():
			_show_review()
			return
		if online_session.busy() or not online_session.mutations_enabled() or not journey.pending().is_empty():
			_show_online_waiting()
			return
		mode = "online_request"
		online_request_generation += 1
		var generation := online_request_generation
		_card("Saving your contribution…", PlayerCopy.RELAY_PREVIEW_D30D1660A268)
		var slot := _tries_slot()
		var tries := turn_tries.freeze(slot, str(review.get("recording_hash", "")), not hard_flow.on())
		# Every counted turn sends its count, a first try's 1 too: the server pays
		# the First try bonus on exactly 1 (backend pollen/earn.ts). A turn this
		# phone did not count (0) sends none, and neither does a Hard turn: Hard
		# has no retries, so its one try is no First try.
		var accepted: bool = await journey.commit(review, tries if tries > 0 and not hard_flow.on() and online_session.turn_tries_supported() else 0, EndReactionScreen.face_to_send(_end_reaction_context(), review), _review_track if _run_reactions_available() else [])
		if not is_inside_tree() or generation != online_request_generation:
			return
		if not accepted:
			_show_online_waiting()
			return
		turn_tries.close(slot)
		# A sent turn: the partner's reply is looked for at the base cadence again.
		refresh_schedule.note_activity(Time.get_ticks_msec())
		if is_instance_valid(reaction_photos):
			# Only a validated server acknowledgement reaches this optional card.
			# Native Use and even a failed photo request never recommit the turn.
			reaction_photos.offer(journey.last_receipt(), _after_accept, true)
			return
	else:
		var slot := _tries_slot()
		# A Hard turn has no retries: no First try chip for it.
		turn_tries.freeze(slot, str(review.get("recording_hash", "")), not hard_flow.on())
		if not journey.accept_recording(review):
			_show_save_problem(journey.last_error, "commit")
			return
		turn_tries.close(slot)
		EndReactionScreen.keep_solo(review)
		RunReactionStore.new().keep(str(review.get("recording_hash", "")), _review_track)
	_after_accept()


func _after_accept() -> void:
	if _show_turn_saved(): return
	_after_turn_saved()

## Pollen board 7b's "Turn saved": the card after an online turn whose credit the
## server confirmed, with its rows, before the room goes on. Done (or Wear it,
## after an item bloom) goes on as the flow always did. A turn with no confirmed
## credit yet (still sending, offline, or a credit that comes later) goes on at
## once, and its line shows on the waiting screen when it lands. The turn that
## finished the chapter shows its credit on the end card instead.
func _show_turn_saved() -> bool:
	if online_session == null or journey.chapter_complete(): return false
	var previous := mode
	mode = "turn_saved"
	var holder := VBoxContainer.new()
	_add_pollen_line(holder)
	var receipt: Dictionary = journey.last_receipt()
	var scope: Dictionary = online_session.nickname_scope() if online_session.has_method("nickname_scope") else {}
	var wallet: RefCounted = PollenWallet.shared()
	# Stage pay (services/pollen_wallet.gd stage_pay): every turn gets Turn saved with its summary and partner row and no
	# Pollen lines; the turn that closed a stage gets the stage cleared card with the stage's Pollen instead.
	var stage_pay: bool = not scope.is_empty() and wallet.stage_pay(str(scope.server), str(scope.owner))
	# A turn still sending goes on at once either way: its receipt is not this turn's yet.
	if holder.get_child_count() == 0 and (not stage_pay or (journey.has_method("pending") and not journey.pending().is_empty())):
		holder.free()
		mode = previous
		return false
	var line: Control = holder.get_child(0) if holder.get_child_count() > 0 else null
	if line != null: holder.remove_child(line)
	holder.free()
	var paid: Dictionary = {} if scope.is_empty() else wallet.result_for(str(scope.server), str(scope.owner), str(receipt.get("room_id", "")), str(receipt.get("recording_hash", "")))
	var cleared: bool = line != null and Typed.as_dict(paid.get("turn")).get("stage", false) == true
	var partner := _waiting_partner_name(journey.snapshot())
	var shown_partner := partner if not partner.is_empty() else FriendNicknames.FALLBACK
	# A first turn leaves a path for the friend; a following one is played with them.
	var card := _plain_card(str(chapter.checkpoint_title), str(chapter.checkpoint_text)) if cleared else _plain_card(PlayerCopy.POLLEN_TURN_SAVED, (PlayerCopy.POLLEN_TURN_SAVED_FOR if role == "a" else PlayerCopy.POLLEN_TURN_SAVED_WITH) % [str(chapter.title), int(receipt.get("stage_index", 0)) + 1, shown_partner])
	if line != null: card.add_child(line)
	soundscape.duck(Soundscape.CARD_DUCK)
	var actions := HBoxContainer.new()
	actions.name = "TurnSavedActions"
	actions.add_theme_constant_override("separation", 12)
	card.add_child(actions)
	var dropped := line != null and line.find_child("PollenItemBloom", true, false) != null
	var item := str(PollenResultLine.dropped_item(online_session.nickname_scope(), receipt))
	if dropped and wear_item.is_valid() and wear_available.is_valid() and bool(wear_available.call()) and not item.is_empty():
		var wear := _button(PlayerCopy.POLLEN_WEAR_IT, _wear_dropped.bind(item), false)
		wear.name = "TurnSavedWear"
		# Wearing sounds its own chime once the server confirms it.
		ButtonTicks.quiet(wear)
		wear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(wear)
	var done := _button(PlayerCopy.POLLEN_DONE, func(): if mode == "turn_saved": _after_turn_saved())
	done.name = "TurnSavedDone"
	done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(done)
	_add_partner_strip(card)
	return true

## Turn saved's people strip: your partner with Add friend (Friends once they are) and View, only while the server has
## profiles on and the partner is a person of this room (a public duel's stand-in partner has no room to ask by).
func _add_partner_strip(card: Container) -> void:
	if people_flow == null or not people_flow.profiles_on(): return
	var room: Dictionary = journey.snapshot()
	var id := _partner_id(room)
	var room_id := str(room.get("room_id", ""))
	if id.is_empty() or room_id.is_empty() or not RoomPartnerNames.public_partner(room_id, func(_friend: String) -> String: return "").is_empty(): return
	var seat := "room:%s:%s" % [room_id, "guest" if room.get("player_slot") == "p0" else "host"]
	var person := {"name": _waiting_partner_name(room) if not _waiting_partner_name(room).is_empty() else FriendNicknames.FALLBACK,
		"caption": PlayerCopy.PEOPLE_PARTNER, "look": TurnLooks.shared().member(id), "friend": people_flow.is_friend(id), "sent": _asked_partner}
	var add := func(_who: Dictionary) -> bool:
		var sent: bool = await people_flow.befriend(id)
		_asked_partner = _asked_partner or sent
		return sent
	var view := func(_who: Dictionary) -> void:
		people_flow.show_profile_over(self, id if people_flow.is_friend(id) else seat, 70, id)
	var strip := PeopleStrip.build([person], add, view, 0.0)
	if strip == null: return
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(strip)

## Wear it: the new item goes on (once the server confirms it), then the room goes on.
## A wear that does not go through (offline, busy) says so on the card and
## leaves Done to go on; the item stays in the Wardrobe either way.
func _wear_dropped(item: String) -> void:
	if mode != "turn_saved": return
	mode = "turn_saved_wearing"
	var buttons: Array = ui.find_children("TurnSaved*", "Button", true, false)
	for button: Button in buttons: button.disabled = true
	var worn: bool = await wear_item.call(item)
	if not is_inside_tree() or mode != "turn_saved_wearing": return
	if worn:
		# Main's soundscape is quiet under the room: the room's own says it.
		if is_instance_valid(soundscape): soundscape.play_fixed_cue("ui_worn")
		_after_turn_saved()
		return
	mode = "turn_saved"
	for button: Button in buttons:
		if is_instance_valid(button): button.disabled = button.name == "TurnSavedWear"
	var actions := ui.find_child("TurnSavedActions", true, false) as Control
	if actions != null and actions.get_parent().get_node_or_null("TurnSavedWearFailed") == null:
		var failed := _label(PlayerCopy.POLLEN_WEAR_FAILED, 17)
		failed.name = "TurnSavedWearFailed"
		failed.add_theme_color_override("font_color", MUTED)
		failed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		actions.get_parent().add_child(failed)
		actions.get_parent().move_child(failed, actions.get_index())

## A kept stage heads the next turn's panel (_turn_news), as a saved turn does.
func _after_turn_saved() -> void:
	_after_visible_wait(_show_ready)


## Checking a turn (solo or a room's) and setting up the next one replay saved
## turns. When a check is still on its worker, or the journey's last such work
## was slow enough to notice, a
## card saying so is drawn before the screen holds; quick work runs at once.
## A screen without frames (backgrounded, or driven directly) runs it at once.
func _after_visible_wait(work: Callable) -> void:
	# A next turn prefetched for exactly this state is used at once; one still
	# being set up finishes behind the card, never on this thread.
	var prefetch := _prefetch_state()
	_poll_turn_check()
	# A check this device should finish within the visible-wait budget is
	# taken here, as before; a longer one stays on its worker behind the card.
	if _check_thread != null and journey.expected_check_usec(_check_job.recording) < VISIBLE_WAIT_USEC: _finish_turn_check()
	var slow: bool = _check_thread != null or prefetch == "running" or (prefetch == "none" and journey.has_method("expected_wait_usec") and journey.expected_wait_usec() >= VISIBLE_WAIT_USEC)
	if backgrounded or not is_processing() or not slow:
		work.call()
		return
	mode = "turn_wait"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_DA74C3A728FC, "")
	# A title-only card: no empty body line under it.
	for line: Node in card.get_children():
		if line is Label and (line as Label).text.is_empty(): (line as Label).visible = false
	_wait_then = work
	_wait_frames = 0


## Starts setting up the turn that follows Save turn of this reviewed first
## turn, on a worker. A prefetch for the same inputs is kept.
func _start_prefetch() -> void:
	if online_session != null or journey == null or not journey.has_method("next_turn_job") or review.is_empty(): return
	var job: Dictionary = journey.next_turn_job(review)
	if job.is_empty(): return
	if not _prefetch_job.is_empty() and _same_job(job, _prefetch_job): return
	_prefetch_turn(job)

## Sets up job's turn on a worker; _take_prefetch adopts it only if it equals
## what a setup on this thread would build at that moment.
func _prefetch_turn(job: Dictionary) -> void:
	_drop_prefetch()
	# Joined by _poll_prefetch once it ends, or by the reaper after a leave.
	Reaper.ensure()
	var thread := Thread.new()
	# Bind the journey script's static builder and a private job, never a node.
	if thread.start(Callable(Journey, "build_live").bind(job)) != OK: return
	_prefetch_thread = thread
	_prefetch_job = job

static func _same_job(first: Dictionary, second: Dictionary) -> bool:
	for key: String in ["chapter", "stage", "role", "family"]:
		if first.get(key) != second.get(key): return false
	for key: String in ["level", "checkpoint", "prior", "saved"]:
		if not Canonical.same(first.get(key), second.get(key)): return false
	return true

## Joins a prefetch whose worker has ended. Never blocks.
func _poll_prefetch() -> void:
	if _prefetch_thread == null or _prefetch_thread.is_alive(): return
	_prefetch_built = _prefetch_thread.wait_to_finish()
	_prefetch_thread = null

## "running" or "ready" for a prefetch of the turn a fresh setup would build
## now, else "none".
func _prefetch_state() -> String:
	if _prefetch_job.is_empty() or online_session != null or journey == null or not journey.has_method("next_turn_job"): return "none"
	var now: Dictionary = journey.next_turn_job({}, false)
	if now.is_empty() or not _same_job(now, _prefetch_job): return "none"
	_poll_prefetch()
	return "running" if _prefetch_thread != null else ("ready" if _prefetch_built.get("ok", false) else "none")

## The prefetched turn when it is finished and matches the journey now. A
## prefetch that is not ready is left behind (the reaper joins it) and the
## caller sets the turn up on this thread as before.
func _take_prefetch() -> RefCounted:
	if _prefetch_job.is_empty() or online_session != null or not journey.has_method("adopt_live_simulation"): return null
	_poll_prefetch()
	var live: RefCounted = null
	if _prefetch_thread == null: live = journey.adopt_live_simulation(_prefetch_job, _prefetch_built)
	_drop_prefetch()
	return live

## Checks the turn just finished on a worker, so the review that follows (and
## its Save) finds the check made. Replaying a whole turn took seconds in one
## frame at the end of a long turn; the wait card now stays up meanwhile and
## the frame keeps drawing. A room's coordinator checks its turns the same way.
func _start_turn_check() -> void:
	_drop_turn_check()
	if journey == null or not journey.has_method("turn_check_job") or review.is_empty(): return
	var job: Dictionary = journey.turn_check_job(review)
	if job.is_empty(): return
	# Joined by _poll_turn_check once it ends, or by the reaper after a leave.
	Reaper.ensure()
	var thread := Thread.new()
	# The journey's own static check and a private job, never a node.
	if thread.start(journey.turn_check_runner().bind(job)) != OK: return
	_check_thread = thread
	_check_job = job

## Takes a finished turn check. Never blocks.
func _poll_turn_check() -> void:
	if _check_thread == null or _check_thread.is_alive(): return
	_finish_turn_check()

## Takes the turn check, waiting for it if it still runs, so a review asked for
## early never replays the turn a second time.
func _finish_turn_check() -> void:
	if _check_thread == null: return
	var result: Variant = _check_thread.wait_to_finish()
	_check_thread = null
	if result is Dictionary and journey != null: journey.adopt_turn_check(_check_job, result)
	_check_job = {}

func _drop_turn_check() -> void:
	if _check_thread != null: Reaper.adopt(_check_thread)
	_check_thread = null
	_check_job = {}

func _drop_prefetch() -> void:
	if _prefetch_thread != null: Reaper.adopt(_prefetch_thread)
	_prefetch_thread = null
	_prefetch_job = {}
	_prefetch_built = {}


func _preview_turn() -> void:
	# Open turns: the turn starts where the stage's turns before it left it.
	_replay_stretches = []
	_replay_chain = journey.memory_chain() if journey.has_method("memory_chain") else []
	_start_replay(review, checkpoint, prior)
	_replay_chain = []


func _start_replay(recording: Dictionary, start: Dictionary, source: Dictionary) -> void:
	# A solo replay due while the app is away (its staged open ends, or its
	# next part follows) starts paused: nothing would start it again later.
	var start_paused := backgrounded and online_session == null
	if _room_context_lost or (backgrounded and not start_paused) or _leaving: return
	if _continue_replay_context:
		if not start_paused and not _replay_ready(): return
	else:
		_replay_context = {}
	if online_session != null and not _continue_replay_context:
		if online_session.coordinator != journey or not journey.has_method("playback_context"):
			_retire_replay()
			return
		_replay_context = journey.playback_context()
		if _replay_context.is_empty():
			_retire_replay()
			return
	# A replay from the room panel plays in the play camera.
	_restore_ready_world()
	_clear_reaction_view()
	if not Registry.reset_simulation(sim, chapter_key, definition, str(recording.stage_id), start, source, str(recording.role), recording, _replay_chain):
		_show_error(sim.error)
		return
	_begin_sound_turn()
	_begin_memory_wait(str(recording.role), source)
	_begin_run_reactions(false, recording, source)
	sim.catch_assistance = bool(recording.get("catch_assistance", true))
	checkpoint = start
	_dress([recording, source], true)
	for item: Dictionary in definition.stages:
		if str(item.id) == str(recording.stage_id):
			_present_stage_history(item,start)
	mode = "replay"
	completion_remaining = 0.0
	_completion_is_replay = false
	_replay_runs = [recording, source]
	replay_frames = _simulation.expand_recording_inputs(recording)
	replay_cursor = 0
	memory_wait.begin_replay(replay_frames)
	overlay.visible = false
	hud.visible = true
	world.present(sim.snapshot(), true)
	_update_hud(sim.snapshot())
	running = true
	if start_paused: _pause()


func _replay_ready() -> bool:
	if backgrounded or _leaving or _room_context_lost or not is_inside_tree(): return false
	if online_session == null: return true
	if online_session.coordinator == journey and not _replay_context.is_empty() and Canonical.same(_replay_context,journey.playback_context()): return true
	_retire_replay()
	return false

## The replay's room changed under it: stop and say so. Nothing on this screen
## can act on the old room again.
func _retire_replay() -> void:
	_replay_context = {}
	if is_instance_valid(world): world.set_process(false)
	if is_instance_valid(soundscape): soundscape.stop_reunion()
	_room_context_lost = true
	online_request_generation += 1
	running = false
	action_pressed = false
	_show_error(PlayerCopy.RELAY_PREVIEW_17179ABFBE5C)

func _replay_ended() -> void:
	running = false
	if replay_pair_index >= 0:
		replay_pair_index += 1
		if replay_pair_index < _pairs().size():
			_play_collection_pair(true)
		elif _solo_replay_only:
			_leave()
		else:
			_show_ready()
	else:
		_show_review()


func _play_collection_pair(continue_collection: bool = false) -> void:
	var pairs: Array = _pairs()
	if replay_pair_index < 0 or replay_pair_index >= pairs.size():
		_show_error(PlayerCopy.RELAY_PREVIEW_3DB2A54BEB93)
		return
	var pair: Dictionary = pairs[replay_pair_index]
	# A pair may carry its own start (a kept hard run's slip); otherwise it
	# starts where the pairs before it end.
	var own_start: bool = pair.get("start") is Dictionary
	var start: Dictionary = pair.start if own_start else Registry.initial_checkpoint(chapter_key)
	for index in range(0 if own_start else replay_pair_index):
		var derived: Dictionary = CheckpointPairs.derive(_simulation, definition, start, pairs[index])
		if not derived.get("valid", false):
			_show_error(str(derived.get("error", PlayerCopy.RELAY_PREVIEW_ED3A094D0041)))
			return
		start = derived.checkpoint
	# Keep the existing subclass admission hook and its three-argument API.
	# The continuation flag spans only this synchronous call.
	_continue_replay_context = continue_collection
	# Open turns: the closing turn plays over its stage's last pass, which nests the turns before it.
	var turns := OpenTurns.pair_turns(pair)
	# Carry-over turns: the stage plays straight through its shared timeline.
	_replay_stretches = OpenTurnStore.timeline(turns)
	_replay_turns = turns if not _replay_stretches.is_empty() else []
	_replay_from = start
	_replay_stretch = 0
	if _replay_stretches.is_empty():
		_replay_chain = turns.slice(0, turns.size() - 2)
		_start_replay(pair.b, start, turns[-2])
		_replay_chain = []
	else: _play_stretch()
	_continue_replay_context = false
	_load_replay_photos()

## Carry-over turns: a stage replay's stretches (OpenTurnStore.timeline), the
## stage's turns, the checkpoint it started from and the stretch playing.
var _replay_stretches: Array = []
var _replay_turns: Array = []
var _replay_from: Dictionary = {}
var _replay_stretch := 0

## Plays stretch _replay_stretch: its turn over the one before, from its
## start up to where the next turn takes over (the last to its end).
func _play_stretch() -> void:
	var stretch: Dictionary = _replay_stretches[_replay_stretch]
	var index := int(stretch.turn)
	_replay_chain = _replay_turns.slice(0, index - 1)
	_start_replay(_replay_turns[index], _replay_from, _replay_turns[index - 1])
	_replay_chain = []
	if mode == "replay" and int(stretch.ticks) >= 0:
		replay_frames = replay_frames.slice(0, int(stretch.ticks))
		memory_wait.begin_replay(replay_frames)

## The stretch played out: the next one takes over in the same world. False
## after the last.
func _next_stretch() -> bool:
	if _replay_stretch + 1 >= _replay_stretches.size(): return false
	_replay_stretch += 1
	_continue_replay_context = true
	# Skip to end runs the whole replay: the next stretch goes on skipping.
	var skipping := memory_wait.skipping
	_play_stretch()
	memory_wait.skipping = skipping
	_continue_replay_context = false
	return true


func _load_replay_photos() -> void:
	if not is_instance_valid(reaction_strip) or mode != "replay":
		return
	var pairs: Array = _pairs()
	if replay_pair_index >= 0 and replay_pair_index < pairs.size():
		reaction_strip.show_turns(online_session.replay_photo_turns(replay_pair_index, pairs[replay_pair_index]))


func _position_replay_photos() -> void:
	if not is_instance_valid(reaction_strip):
		return
	if mode != "replay" or backgrounded or not is_instance_valid(world) or not is_instance_valid(controls):
		reaction_strip.hide()
		return
	reaction_strip.show()
	var to_local := reaction_strip.get_global_transform_with_canvas().affine_inverse()
	var exclusions: Array[Rect2] = []
	for control: Control in [stick, action_button, finish_button, timer_label, chapter_label, hint_label, controls.pause_button, controls.objective_panel, controls.turn_progress, presence_hud]:
		if is_instance_valid(control) and control.is_visible_in_tree():
			var transform := to_local * control.get_global_transform_with_canvas()
			exclusions.append(transform * Rect2(Vector2.ZERO, control.size))
	reaction_strip.position_over_spirits(world.camera, world.actors, Rect2(Vector2.ZERO, reaction_strip.size), exclusions)


func _edit_replay_photo(reference: Dictionary) -> void:
	if replay_pair_index < 0 or mode not in ["replay", "paused"] or not is_instance_valid(reaction_photos):
		return
	_clear_reaction_view()
	# _card pauses presentation only. This replay engine is never saved as draft.
	reaction_photos.open_owned(reference, _resume_replay)

func _resume_replay() -> void:
	if not _replay_ready(): return
	mode = "replay"
	overlay.visible = false
	hud.visible = true
	running = true
	_load_replay_photos()

func _add_replay_photo_action(card: VBoxContainer) -> void:
	if online_session == null or not is_instance_valid(reaction_photos): return
	var pairs: Array = _pairs()
	if replay_pair_index < 0 or replay_pair_index >= pairs.size(): return
	for reference: Dictionary in online_session.replay_photo_turns(replay_pair_index, pairs[replay_pair_index]):
		if reference.get("own", false):
			card.add_child(_button("Add or edit your photo", func(): _edit_replay_photo(reference)))


func _clear_reaction_view() -> void:
	if is_instance_valid(reaction_strip):
		reaction_strip.clear()


func _show_completed() -> void:
	_clear_reaction_view()
	# A room the friend finished while this screen had it open finished on this
	# visit too: their closing turn plays back first (when it can), then the
	# ending, as on the phone that played it.
	if online_session != null and _saw_unfinished and not _ending_due and ending_flow.offered():
		_completion_live = true
		_ending_due = true
		if _watch_turn(_closing_playback(), true): return
	# A reopened chapter has no live simulation yet. Rebuild its final scene from
	# the verified recording chain before presenting the completion card.
	var pairs: Array = _pairs()
	if not pairs.is_empty(): _dress([pairs[-1].get("a"), pairs[-1].get("b")], true)
	# Only a chapter finished on this visit (played, or its last turn watched as a
	# memory) rings the worn Bell sound, not one reopened later.
	var finished_now := _completion_live
	if not pairs.is_empty() and _holds_final_turn(pairs[-1], sim) and _started_final_turn(pairs[-1]):
		finished_now = true
		# Right after Save turn the screen's simulation already stands at the end
		# of the accepted last turn, and the journey (or the room) holds its proven checkpoint.
		_scene_built = {}
		_present_stage_history(definition.stages[-1],journey.checkpoint())
		world.present(sim.snapshot(), true)
	elif not pairs.is_empty() and _scene_built.get("ok", false) and (online_session == null or _holds_final_turn(pairs[-1], _scene_built.simulation)):
		# The final turn its worker replayed from the proven checkpoint before it.
		sim = _scene_built.simulation
		_scene_built = {}
		_present_stage_history(definition.stages[-1],journey.checkpoint())
		world.present(sim.snapshot(), true)
	elif not pairs.is_empty() and _start_final_scene():
		# The wait card is up; this runs again once the worker is done.
		return
	elif not pairs.is_empty():
		var start: Dictionary = Registry.initial_checkpoint(chapter_key)
		for pair: Dictionary in pairs:
			# Open turns: the closing turn replays over the turn before it, its passes included.
			var derived: Dictionary = CheckpointPairs.replay_closing(sim, _simulation, chapter_key, definition, start, pair)
			if not derived.get("valid", false):
				_show_error(str(derived.get("error", PlayerCopy.RELAY_PREVIEW_DA6BA2478FE5)))
				return
			start = derived.checkpoint
		_present_stage_history(definition.stages[-1],start)
		world.present(sim.snapshot(), true)
	mode = "complete"
	# A chapter finished just now plays its ending first, then its card.
	if _ending_due and ending_flow.play_once(_draw_completed.bind(true)): return
	_draw_completed(finished_now)

## The finished chapter's card (after its ending scene, when it has one).
func _draw_completed(finished_now: bool) -> void:
	if finished_now:
		if is_instance_valid(soundscape): soundscape.play_fixed_cue("flourish_chapter")
		_ring_bell_sound()
		soundscape.duck(Soundscape.CARD_DUCK)
	# A solo finish is claimed before either card (a Hard run's too), so its XP row fills in as soon as the answer is in.
	if online_session == null and solo_finished.is_valid() and not _finish_claimed:
		_hand_solo_time()
		var kept: Variant = solo_finished.call(chapter_key.get_slice("@", 0), _finish_id)
		_finish_as_chapter = kept is String and str(kept).is_empty()
		_finish_claimed = not _finish_id.is_empty()
	if hard_flow.complete(): return
	# Wide screens: the room page's panel, its heading and line, then the
	# rows; narrow ones keep the centred card, as every turn does.
	var compact := _room_panel_fits()
	var card: VBoxContainer
	var top: VBoxContainer
	# A wide screen draws the end panel in two columns, Pollen beside Fruits and XP, with its buttons pinned under them.
	var wide := false
	var right: VBoxContainer = null
	var below: VBoxContainer = null
	if compact:
		card = _ordinary_room_card("", "")
		wide = _room_ready_panel.widen()
		var lead: Container = card
		if wide:
			# Your friend and the heading share the top row.
			lead = HBoxContainer.new()
			lead.add_theme_constant_override("separation", 20)
			card.add_child(lead)
		# A room's end keeps its friend strip, as every room page does; a solo game has no friend, so no slot is kept for one.
		if online_session != null:
			var friend_box: VBoxContainer = card
			if wide:
				friend_box = VBoxContainer.new()
				friend_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				lead.add_child(friend_box)
			_add_friend_strip(friend_box, journey.snapshot().get("guest_id") != null)
		var news_box: VBoxContainer = card
		if wide:
			news_box = VBoxContainer.new()
			news_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			news_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lead.add_child(news_box)
		top = RoomPageBuilder.group(news_box, 4)
		_add_news(top, {"heading": _end_heading(), "sub": str(chapter.completion_text), "pollen": false})
		if wide and online_session != null:
			var columns := HBoxContainer.new()
			columns.name = "EndPollenColumns"
			columns.add_theme_constant_override("separation", 18)
			card.add_child(columns)
			var left := VBoxContainer.new()
			left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			left.size_flags_stretch_ratio = 1.1
			columns.add_child(left)
			right = VBoxContainer.new()
			right.name = "EndPollenRight"
			right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			right.add_theme_constant_override("separation", 8)
			columns.add_child(right)
			below = RoomPageBuilder.group(card, 4)
			top = left
	else:
		card = _card(_end_heading(), str(chapter.completion_text) + ("\n\n" + PlayerCopy.RELAY_PREVIEW_FF18C2378950 if online_session != null else ""))
		top = card
	# The turn that finished the chapter earned here, with its first clear. A solo card has no friend to share columns with: its Pollen and XP rows take the whole width.
	_add_end_pollen(top, right)
	var rest: VBoxContainer = below if below != null else top
	if online_session != null and board_line.is_valid() and journey != null and journey.has_method("snapshot"):
		var line: Variant = board_line.call(journey.snapshot(), chapter_key)
		if line is Control: rest.add_child(line)
	EndReactionScreen.attach_completed(_end_reaction_context(), rest)
	if compact:
		_set_room_state("complete_panel")
		if wide:
			_room_ready_panel.footer.visible = true
			_add_room_panel_actions(_room_ready_panel.footer, _room_facts())
		else:
			_add_room_panel_actions(card, _room_facts())
		return
	_set_room_state("complete")
	_add_room_actions(card, "complete", "turn", _room_facts())
	_add_chapter_letter(card)

## The end card's heading: a room says its friend carried the path on, a solo game says it is finished.
func _end_heading() -> String:
	return PlayerCopy.RELAY_PREVIEW_8D42D9E99BAF if online_session != null else PlayerCopy.SOLO_CHAPTER_DONE

## The finished chapter's Watch the ending: its scene again, then the card.
func _watch_ending() -> void:
	if mode == "complete": ending_flow.play(_draw_completed.bind(false))

## The player's worn Bell sound (services/outfit.gd bell_sound), once per
## visit to this screen, BELL_AFTER seconds after the end card of a chapter
## finished just now comes up (Hard's too), so it follows the turn's own
## cues instead of crowding them. Fixed cues obey the sound setting and volume
## like every other cue.
func _ring_bell_sound() -> void:
	if _bell_rung or not is_inside_tree(): return
	var cue := Outfit.bell_sound(Outfit.from(OwnLook.outfit()))
	if cue.is_empty(): return
	_bell_rung = true
	get_tree().create_timer(BELL_AFTER).timeout.connect(func() -> void:
		if is_instance_valid(soundscape) and mode == "complete": soundscape.play_fixed_cue(cue, _bell_variant()))

## The worn Bell sound's pitch step for this finish: from the room and chapter,
## so each finish rings a little differently and the same one always the same.
func _bell_variant() -> int:
	var room_id := str(journey.snapshot().get("room_id", "")) if journey != null else ""
	return Soundscape.identity_hash(["bell_sound", chapter_key, room_id]) % BELL_VARIANTS

## True when this screen's simulation finished exactly the accepted turn, so
## its state is the one a rebuild from the chain would reach.
## Reopening a finished solo chapter used to replay every saved stage, and
## prove each again, in one frame (seconds; more for longer chapters). Its
## final scene is now set up from the journey's proven checkpoint before the
## last stage and only that turn replayed, on a worker behind the wait card.
## False when that does not apply; the caller then rebuilds it here as before.
func _start_final_scene() -> bool:
	if not _replay_collection.is_empty() or _scene_thread != null or not _scene_built.is_empty(): return false
	if journey == null or backgrounded or not is_processing(): return false
	var job: Dictionary = {}
	if online_session == null:
		if journey.has_method("final_scene_job"): job = journey.final_scene_job()
	elif journey.chapter_complete():
		# A room's coordinator holds the same verified chain: its final checkpoint
		# proves the last pair, so the scene is set up from the checkpoint before it.
		var pairs: Array = _pairs()
		if not pairs.is_empty(): job = Journey.final_scene_job_for(chapter_key, _simulation, definition, journey.checkpoint(), pairs[-1])
	if job.is_empty(): return false
	# Joined by _poll_final_scene once it ends, or by the reaper after a leave.
	Reaper.ensure()
	var thread := Thread.new()
	if thread.start(Callable(Journey, "build_final_scene").bind(job)) != OK: return false
	_scene_thread = thread
	mode = "turn_wait"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_DA74C3A728FC, "")
	for line: Node in card.get_children():
		if line is Label and (line as Label).text.is_empty(): (line as Label).visible = false
	# A room is checked again from the top (it may have moved on meanwhile).
	_wait_then = _show_completed if online_session == null else _show_ready
	_wait_frames = 0
	return true

## Takes the final scene once its worker ends. Never blocks.
func _poll_final_scene() -> void:
	if _scene_thread == null or _scene_thread.is_alive(): return
	var built: Variant = _scene_thread.wait_to_finish()
	_scene_thread = null
	# A failed setup is rebuilt here the old way; it is never retried.
	_scene_built = built if built is Dictionary and built.get("ok", false) else {"failed": true}

## True when this screen's turn started where the last pair did: from the
## checkpoint the final proof was built from, behind the same first turn. A
## room's snapshot can change under a turn; then the scene is set up anew. A
## solo journey whose checkpoints hold no proof cannot change under its own
## screen, and keeps reusing its turn.
func _started_final_turn(last: Dictionary) -> bool:
	var proof: Variant = journey.checkpoint().get("proof")
	if not proof is Dictionary: return online_session == null
	return Canonical.same(prior, OpenTurns.closing_memory(last).prior) and Canonical.same(checkpoint, proof.get("checkpoint", {}))

func _holds_final_turn(last: Dictionary, simulation: RefCounted) -> bool:
	return simulation != null and str(simulation.get("error")).is_empty() and simulation.get("role") == "b" and Canonical.same(simulation.export_recording(), last.get("b", {})) and str(journey.checkpoint().get("next_stage_id", "x")).is_empty()

func _show_local_replays() -> void:
	if online_session != null: return
	var archives: Array = journey.archived_attempts()
	if archives.is_empty():
		_watch_local_pairs(journey.pairs())
		return
	mode = "replay_collection"
	var card := _card("Replays", PlayerCopy.LIGHTHOUSE_PREVIEW_E569853CE1C8)
	if not journey.pairs().is_empty():
		_add_replay_rows(card, journey.pairs())
	for attempt: Dictionary in archives:
		var saved: Array = journey.archived_pairs(str(attempt.id))
		if saved.is_empty(): _show_error(journey.last_error)
		else: _add_replay_rows(card, saved)
	card.add_child(_action_button("back", _show_ready))

## One row per turn, "Stage N · Turn M" in play order; a row plays its stage
## and the stages after it.
static func replay_row_labels(pairs: Array) -> Array[String]:
	var labels: Array[String] = []
	for stage in range(pairs.size()):
		for turn in range(OpenTurns.pair_turns(pairs[stage]).size()):
			labels.append(PlayerCopy.REPLAY_STAGE_TURN % [stage + 1, turn + 1])
	return labels

func _add_replay_rows(card: Control, pairs: Array) -> void:
	var labels := replay_row_labels(pairs)
	var label := 0
	for stage in range(pairs.size()):
		for turn in range(OpenTurns.pair_turns(pairs[stage]).size()):
			card.add_child(_button(labels[label], func(): _watch_local_pairs(pairs, stage)))
			label += 1

func _watch_local_pairs(pairs: Array, from_stage: int = 0) -> void:
	_replay_collection = pairs.duplicate(true)
	replay_pair_index = from_stage
	_play_collection_pair()

## New room waits in a busy-tap gate, as Begin does, while the finished card's
## room read is out: a room cannot be made while the session is busy, and the
## tap used to land on an error card saying online play was unavailable.
var _new_room_gate: BusyTapGate
var _new_room_button: Button

## A tap still waiting keeps its label on the redrawn New room.
func _track_new_room_button(button: Button) -> void:
	_new_room_button = button
	if _new_room_gate != null: _new_room_gate.follow(button)

func _create_another_room() -> void:
	if online_session == null or mode not in ["complete", "hard_full"]: return
	if _new_room_gate == null: _new_room_gate = BusyTapGate.new(controls)
	var finished := mode
	# Hard mode's room-full card draws its own New room, untracked.
	var tapped: Button = _new_room_button if is_instance_valid(_new_room_button) and mode == "complete" else null
	await _new_room_gate.tap(tapped, PlayerCopy.ROOM_CHECKING,
		func() -> bool: return online_session == null or not online_session.busy(),
		_create_room_now,
		func() -> bool: return mode == finished and not _leaving and online_session != null)

func _create_room_now() -> void:
	if online_session == null or mode not in ["complete", "hard_full"]: return
	var hard_room := _hard_on()
	mode = "creating_room"
	_card("New room", PlayerCopy.RELAY_PREVIEW_AE8554BD7C76)
	var room_id: String = await online_session.create_room(chapter_key, hard_room)
	if not is_inside_tree(): return
	if room_id.is_empty():
		_show_error(online_session.last_error)
		return
	journey = online_session.coordinator
	_show_ready()


# Hard mode: its flow and cards are presentation/hard_run_flow.gd.

func _claim_hard() -> void:
	hard_flow.claim()

## Whether this together room is a duel's room (services/relay_room_coordinator.gd duel_room).
func _duel_room() -> bool:
	return online_session != null and online_session.coordinator != null and online_session.coordinator.duel_room()

func _hard_on() -> bool:
	return hard_flow.on()

## Play Hard again (RoomActions "hard_again").
func _hard_again() -> void:
	hard_flow.again()


func _pause() -> void:
	_hand_solo_time()
	_chat_close_picker()
	if mode == "drowning":
		_end_drown_beat()
		return
	if mode == "play" and not _persist_draft():
		return
	var previous := mode
	# An open throw aim waits under the pause, frozen, for Resume (_start_play).
	if _throw_aiming(): controls.throw_aim.hold(true)
	_show_paused(previous)


## The pause card over `previous`, the mode that was paused.
func _show_paused(previous: String) -> void:
	mode = "paused"
	soundscape.stop_reunion()
	# A hard run's pause says why it has no Try again.
	var card := _card("Take your time.", hard_flow.pause_note())
	if previous == "play":
		card.add_child(_action_button("resume", _start_play))
		card.add_child(_action_button("retry", _begin))
	elif previous == "watch":
		card.add_child(_action_button("resume", _resume_watch))
		card.add_child(_action_button("retry", _begin))
	elif previous == "replay":
		card.add_child(_action_button("resume", _resume_replay))
		_add_preview_retry(card, previous)
		_add_replay_photo_action(card)
	elif previous == "bloom":
		card.add_child(_action_button("resume", _resume_completion))
		_add_preview_retry(card, previous)
	else:
		card.add_child(_action_button("continue", _show_ready))
	_add_safety_flag()
	# Wherever the page offers Play last turn again (never in Hard), whatever was paused.
	if previous in ["play", "watch", "replay", "bloom"]: _add_redo_action(card, RoomActions.TURN_REDO_ACTIONS)
	_card_home()

## Watching this turn back from its review card (Preview), as against a saved
## pair or replay: the turn is still this screen's to keep or retry.
func _previewing_review(previous: String) -> bool:
	return replay_pair_index < 0 and not review.is_empty() and (previous == "replay" or (previous == "bloom" and _completion_is_replay))

## A paused Preview offers the review card's own Retry; its Cancel comes back here.
func _add_preview_retry(card: VBoxContainer, previous: String) -> void:
	if _previewing_review(previous): card.add_child(_action_button("retry", _retry_review.bind(previous)))


func _show_error(message: String) -> void:
	mode = "error"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_CE5202BED332, message)
	if _start_over_offered(): card.add_child(_action_button("start_over", _start_over))
	_card_home()

## Start over, beside Back on a save that could not be verified: a solo
## journal (RelayJourney.can_start_over), or a room this phone holds read only
## (not a duel's, which goes back to its duel).
func _start_over_offered() -> bool:
	if journey == null or _journal_loader != null or not journey.read_only: return false
	if online_session != null: return journey == online_session.coordinator and not _duel_room()
	return journey.has_method("can_start_over") and journey.can_start_over()

## A solo journal moves aside whole and the chapter opens fresh from its first
## stage; a room is left for a new room of its chapter (the hub's Host flow),
## and stays in the room list as it was.
func _start_over() -> void:
	if mode != "error" or _leaving or not _start_over_offered(): return
	if online_session != null:
		new_room_requested.emit(chapter_key)
		_leave()
		return
	if not journey.start_over():
		_show_error(journey.last_error)
		return
	_ability_level_restarted()
	_show_ready()


func _show_save_problem(message: String, after_retry: String) -> void:
	# Keep the live simulation/draft in memory. A transient full disk or I/O
	# failure is recoverable here without discarding the latest contribution.
	mode = "save_error"
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_DC7EDE5D9A53, message + PlayerCopy.RELAY_PREVIEW_761D2317CF80)
	card.add_child(_action_button("retry_save", func():
		if after_retry == "commit":
			_accept()
		elif _persist_draft(after_retry):
			if after_retry == "review" or sim.finished:
				_take_review()
				_show_review()
			else:
				_start_play()
	))
	card.add_child(_action_button("leave_unsaved", func(): _leave(true)))


## Leaves the room as Back does; true once it has left (false while a load,
## a world build or an unsaved turn keeps it here).
func leave() -> bool:
	_leave()
	return _leaving

func _leave(allow_unsaved: bool = false) -> void:
	if _leaving:
		return
	if _journal_loader != null:
		# The worker owns the journal until joined; leave once it ends.
		_leave_after_load = true
		_journal_loader.cancel()
		if is_instance_valid(_loading_label): _loading_label.text = PlayerCopy.LIGHTHOUSE_PREVIEW_28D04CCA22A1
		return
	if _world_building:
		# The world is whole within a moment; this screen leaves then.
		_leave_after_build = true
		return
	# Back on the save-error card keeps it, solo or online: Leave unsaved and
	# Retry save are the only ways on from an unsaved turn.
	if not allow_unsaved and mode == "save_error": return
	# Leaving while a saved turn is played again keeps the saved one.
	if redo_flow.replacing(): journey.end_replace()
	if online_session != null and journey != null:
		var durable: bool = journey.finish_live_draft_save()
		if not allow_unsaved and not durable:
			_show_save_problem(journey.last_error, "play")
			return
	_leaving = true
	running = false
	action_pressed = false
	mode = "leaving"
	online_request_generation += 1
	if is_instance_valid(stick): stick.release()
	if online_session != null:
		# The parent retains the session, including any durable pending request.
		# Leaving the presentation must not wait for a room/photo GET or discard
		# a contribution whose acknowledgement is still in flight.
		if is_instance_valid(reaction_photos):
			reaction_photos.invalidate()
		_clear_reaction_view()
		closed.emit()
	else:
		ScreenSwitch.to_home(get_tree())


func _exit_tree() -> void:
	_hand_solo_time()
	PollenResultLine.unwatch(_pollen_noted)
	# Never wait here for a next turn still being set up, or a turn's check.
	_drop_prefetch()
	_drop_turn_check()
	if _scene_thread != null: Reaper.adopt(_scene_thread)
	_scene_thread = null
	if _journal_loader != null:
		# Leaving with the app (not Back): the loader joins its bounded load.
		_journal_loader.finish()
		_journal_loader = null
	_restore_ready_world()
	if journey != null and journey.has_method("finish_live_draft_save"): journey.finish_live_draft_save()
	if _world_covered:
		_world_covered = false
		get_viewport().disable_3d = false
	_clear_reaction_view()
	if is_instance_valid(reaction_photos):
		reaction_photos.invalidate()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(_redo_screen): return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE and mode == "play":
			_request_action()
		elif event.physical_keycode == KEY_ESCAPE:
			if _photo_back(): return
			if mode == "confirm_retry":
				if _retry_cancel.is_valid(): _retry_cancel.call()
			else: _pause() if running or mode in ["bloom", "drowning"] else _leave()


func _process(delta: float) -> void:
	_advance_ability_bursts(delta)
	if _controls_due: _finish_ready_due()
	_service_world_cover()
	_poll_prefetch()
	_poll_turn_check()
	if mode == "loading":
		_poll_journal_load()
		return
	_probe_chat_room()
	# A periodic write that failed is taken here and play goes on (_persist_draft).
	if journey != null and journey.has_method("poll_live_draft_save"): journey.poll_live_draft_save()
	if mode == "turn_wait":
		# The card has been drawn once; now the held work runs. A next turn
		# still being set up on its worker finishes first, behind the card.
		_wait_frames += 1
		_poll_final_scene()
		if _prefetch_thread != null or _check_thread != null or _scene_thread != null: return
		if _wait_frames >= 2 and _wait_then.is_valid():
			var work := _wait_then
			_wait_then = Callable()
			work.call()
		return
	if (mode == "replay" or (mode == "bloom" and _completion_is_replay)) and not _replay_ready():
		if is_instance_valid(world): world.set_process(false)
		return
	if is_instance_valid(world): world.set_process(not backgrounded and mode in ["play", "watch", "replay", "bloom", "drowning"])
	# The ready and waiting cards hold the world still but let its spirits
	# breathe, a few times a second (island_world.advance_idle).
	if is_instance_valid(world) and not backgrounded and not _world_covered and mode in ["ready", "online_waiting"] and world.has_method("advance_idle"): world.advance_idle(delta)
	# The friend has arrived: the ring follows the startled wake.
	if not backgrounded and mode in ["play", "replay", "bloom"]: memory_wait.advance(delta)
	_service_online_refresh()
	_position_replay_photos()
	if completion_counting():
		completion_remaining -= delta
		if completion_remaining <= 0:
			if _completion_is_replay: _replay_ended()
			else: _after_visible_wait(_show_review)


## The completion bloom counts down toward the review, or a replay's end, from
## the goal's ring (after a wait, the wake comes first). A backgrounded bloom,
## or a replay's still waiting for its frames, holds still.
func completion_counting() -> bool:
	return mode == "bloom" and not backgrounded and not memory_wait.ring_pending() and not (_completion_is_replay and not _replay_ready())


## Safety and Redo requests are opaque full-screen layers: the world behind
## them is not drawn. The 3D pass comes back when they close or this leaves.
var _world_covered := false

func _service_world_cover() -> void:
	var covered := is_instance_valid(_redo_screen)
	if covered == _world_covered: return
	_world_covered = covered
	get_viewport().disable_3d = covered


## How often this chapter needs drawing (services/frame_policy.gd): no cap
## while the world is built a step per frame; full rate while a turn, replay
## or ending moves, or a saved journal loads; calm on every card, where the
## world holds still.
func frame_demand() -> String:
	if _world_building: return Frames.LOADING
	if mode == "loading": return Frames.ACTIVE
	if (running and not backgrounded) or mode in ["play", "watch", "replay", "bloom", "drowning"]: return Frames.ACTIVE
	return Frames.CALM


## Back on the optional photo card is answered by the card and never leaves the room: the
## turn is already saved, and leaving here used to drop the player out of the room.
func _photo_back() -> bool:
	return mode == "photo" and is_instance_valid(reaction_photos) and reaction_photos.back()


## Godot runs `_notification` at every script level, base first, so a subclass
## never calls it again through super. A subclass that is not ready for this
## screen's lifecycle handling (cooperative access still checking) says so here.
func _handles_screen_notifications() -> bool:
	return true


func _notification(what: int) -> void:
	if not _handles_screen_notifications(): return
	if is_instance_valid(_redo_screen) and what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST]: return
	if is_instance_valid(_block_popup) and what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST]:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST: _block_popup.go_back()
		return
	if is_instance_valid(_report_popup) and what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST]:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST: _report_popup.go_back()
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		backgrounded = true
		if is_instance_valid(soundscape):
			soundscape.set_backgrounded(true)
		if is_instance_valid(stick) and (running or mode in ["bloom", "drowning"]):
			_pause()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		var was_backgrounded := backgrounded
		backgrounded = false
		if online_session != null and was_backgrounded:
			online_refresh_queued = true
		if is_instance_valid(soundscape):
			soundscape.set_backgrounded(false)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_WM_CLOSE_REQUEST:
		# Back over a leaderboard celebration closes it, never the room under it.
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_instance_valid(ui) and LeaderboardCelebration.close_over(ui): return
		# Back from the chapter letter returns to the level page.
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and mode == "room_details":
			_show_ready()
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_instance_valid(run_reactions) and run_reactions.faces_open():
			run_reactions.close_faces()
			return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and _photo_back(): return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and ending_flow.back(): return
		_finish_ready_due()
		if is_instance_valid(stick):
			if mode == "confirm_retry":
				if _retry_cancel.is_valid(): _retry_cancel.call()
			else: _pause() if running or mode in ["bloom", "drowning"] else _leave()


func update_notification_offer() -> void:
	if not turn_notification_status.is_valid(): return
	var state: Dictionary = turn_notification_status.call()
	var registered: bool = state.get("registered", false)
	if is_instance_valid(notification_hint):
		notification_hint.text = str(state.get("message", ""))
		# While the offer is shown and nothing is set up, the offer says it all.
		notification_hint.visible = not notification_hint.text.is_empty() and (registered or state.get("enabled", false) or state.get("busy", false))
	if is_instance_valid(notification_offer):
		notification_offer.visible = not registered
		notification_offer.disabled = state.get("busy", false)
	if mode == "online_waiting" and _waiting_notify_section and (not registered) != _waiting_notify_offered:
		_refresh_waiting_panel.call_deferred()

func notification_room_hint(room_id: String) -> void:
	if online_session != null and online_session.last_room() == room_id:
		online_refresh_queued = true

func notification_deferred(message: String) -> void:
	var known := _deferred_notes.find(message)
	if known >= 0: _deferred_notes.remove_at(known)
	_deferred_notes.append(message)
	if _deferred_notes.size() > DEFERRED_NOTES: _deferred_notes.remove_at(0)
	# A centred card grows from its middle, so a new line would move its
	# buttons. There the note waits for the next card; the room panel is
	# top-aligned and takes it at once.
	if is_instance_valid(controls) and not is_instance_valid(controls.modal_stack): _show_deferred_notes()

## The notes share one label at the end of the current card or room panel, so no
## button above them moves, and they never replace a card's controls, recording
## cursor, photo selection or saved rehearsal. During play they wait for the
## next card.
func _show_deferred_notes() -> void:
	if _deferred_notes.is_empty() or running or not is_instance_valid(controls): return
	var stack: VBoxContainer = controls.modal_stack
	if not is_instance_valid(stack) and is_instance_valid(_room_ready_panel): stack = _room_ready_panel.actions
	if not is_instance_valid(stack): return
	var note: Label = stack.get_node_or_null("NotificationDeferredHint")
	if note == null:
		note = _label("", 16)
		note.name = "NotificationDeferredHint"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(note)
	note.text = "\n".join(_deferred_notes)

## Report or block on the pause card: the flag at its top right, when this room offers it.
## A card's way home (ChapterControls.card_home): the Home square at its top
## left, leaving the chapter as Back did.
func _card_home() -> Button:
	return controls.card_home(_leave)

## The room actions' Back on a card: the card's Home square, never a row.
func _add_card_home(_parent: Container, _id: String, _facts: Callable, _look: Dictionary) -> Button:
	_card_home()
	return null

func _add_safety_flag() -> void:
	if RoomActions.applies("safety", _room_facts(), _room_state): controls.card_report(_room_action_handler("safety"))

## This room's partner as services/partner_friends.gd sees them: "" (nothing to
## offer), ADDABLE or REQUESTED. Read from what this phone keeps, never the network.
func _partner_friend_state() -> String:
	if partner_friends == null or online_session == null: return PartnerFriends.HIDDEN
	var room: Dictionary = journey.snapshot()
	return partner_friends.state(_partner_id(room), "relay", str(room.get("room_id", "")))

## Add friend: the ordinary friend request to this room's partner (the one Friends and the overview send). A tap that
## cannot go says why in a toast, and the answer is a toast too: the deferred note sits under the panel, out of sight.
func _add_partner_friend() -> void:
	if OfflineHold.refuse(): return
	if _partner_friend_state() != PartnerFriends.ADDABLE:
		OfflineHold.say_reason(PlayerCopy.ROOM_ADD_FRIEND_FAILED)
		return
	var partner := _partner_id(journey.snapshot())
	var line := PlayerCopy.add_friend_sent(_waiting_partner_name(journey.snapshot()))
	var sent: bool = await partner_friends.send(partner)
	if not is_inside_tree(): return
	var failure: String = people_flow.befriend_failure() if people_flow != null else PlayerCopy.ROOM_ADD_FRIEND_FAILED
	OfflineHold.say_reason(line if sent else failure)
	if sent and not running and mode in ["ready", "online_waiting"]: _show_ready()

func _partner_friend_requested() -> void:
	OfflineHold.say_reason(PlayerCopy.ROOM_FRIEND_REQUESTED)

func _safety_available() -> bool:
	return online_session != null and online_session.has_method("safety_context") and not online_session.safety_context().is_empty()

func _report_partner_photo(reference: Dictionary) -> void:
	_open_report(reference.photo.duplicate(true))

## Report for this room's partner: the shared report pop-up over this screen (a photo's Report adds the photo).
func _open_report(photo: Variant = null) -> void:
	if is_instance_valid(_report_popup): return
	var context := _enter_safety()
	if context.is_empty(): return
	var target := {"name": _waiting_partner_name(journey.snapshot() if journey != null else {}), "client": online_session.safety_client(), "room": context}
	if photo is Dictionary: target["photo"] = photo
	_report_popup = ReportPopup.open(self, target, _toast, _close_report)

func _close_report() -> void:
	_report_popup = null
	controls.visible = true
	_show_ready()

## Block's question for this room's partner: the shared block pop-up over this screen (BlockPopup).
func _open_block() -> void:
	if online_session == null or is_instance_valid(_block_popup): return
	var context := _enter_safety()
	if context.is_empty(): return
	var partner := _waiting_partner_name(journey.snapshot() if journey != null else {})
	_block_popup = BlockPopup.open(self, partner, _block_partner.bind(context), _close_block)

func _close_block() -> void:
	_block_popup = null
	controls.visible = true
	_show_ready()

## Sends the block (the pop-up has closed and the room is back): a blocked partner closes the room, a refusal says why in a toast.
func _block_partner(context: Dictionary) -> void:
	var safety: RefCounted = online_session.safety_client()
	var ok: bool = await safety.block(context)
	if not is_inside_tree(): return
	if ok:
		_blocked_partner()
		return
	_toast(str(safety.last_error))

## Pauses play and clears the room's views for a safety card; returns the room's safety context ({} when it has none).
func _enter_safety() -> Dictionary:
	if online_session == null: return {}
	if mode == "play" and not _persist_draft(): return {}
	var context: Dictionary = online_session.safety_context()
	if context.is_empty(): return {}
	running = false
	mode = "safety"
	_clear_reaction_view()
	controls.visible = false
	return context

func _blocked_partner() -> void:
	running = false
	_clear_reaction_view()
	if is_instance_valid(reaction_photos): reaction_photos.invalidate()
	closed.emit()

func _camera_exploration_active() -> bool:
	return not backgrounded and mode in ["play", "replay", "bloom"] and controls.visible and not controls.overlay.visible

func _camera_exploration_allowed(point: Vector2) -> bool:
	return not world.CameraExploration.ui_blocks(controls, point)

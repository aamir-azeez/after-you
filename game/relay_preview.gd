extends Node3D
const LevelMusicNotice = preload("res://presentation/level_music_notice.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const LevelWords = preload("res://services/level_words.gd")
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
const Journey = preload("res://services/relay_journey.gd")
const Controls = preload("res://presentation/chapter_controls.gd")
const AskElder = preload("res://presentation/ask_elder.gd")
const LevelAccount = preload("res://presentation/level_account.gd")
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
const PictureMode = preload("res://presentation/picture_mode.gd")
const RedoClient = preload("res://services/redo_client.gd")
const RaceGhostView = preload("res://presentation/race_ghost_view.gd")
const RedoScreen = preload("res://presentation/redo_screen.gd")
const RedoFlow = preload("res://presentation/redo_flow.gd")
const AbilityTurn = preload("res://presentation/ability_turn.gd")
const PlayChatFlow = preload("res://presentation/play_chat_flow.gd")
const CastNames = preload("res://services/cast_names.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const RoomPageFlow = preload("res://presentation/room_page_flow.gd")
const PresenceBadge = preload("res://presentation/friend_presence_badge.gd")
const XpLine = preload("res://presentation/xp_line.gd")
const BreakdownView = preload("res://presentation/pollen_breakdown_view.gd")
const RoomActions = preload("res://presentation/room_actions.gd")
const RoomFriendStrip = preload("res://presentation/room_friend_strip.gd")
const RoomPageBuilder = preload("res://presentation/room_page_builder.gd")
const WaitFraming = preload("res://presentation/wait_framing.gd")
## Seconds the room panel's camera takes to ease into a new framing.
const FRAMING_EASE := 0.6
const ControlTheme = preload("res://presentation/control_theme.gd")
const FinishTimeLine = preload("res://presentation/finish_time_line.gd")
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
const PlaybackPace = preload("res://presentation/playback_pace.gd")
const Toast = preload("res://presentation/toast.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const TurnPaths = preload("res://presentation/kit/turn_paths.gd")
const TurnEndings = preload("res://presentation/turn_endings.gd")
const EndingBadge = preload("res://presentation/ending_badge.gd")
const MUTED := Color("afc7bd")
const COMPLETION_DURATION := 3.0
const SoloReplayLaunch = preload("res://services/solo_replay_launch.gd")
const TurnTries = preload("res://services/turn_tries.gd")
const EndReactionScreen = preload("res://presentation/end_reaction_screen.gd")
const RunReactions = preload("res://presentation/run_reactions.gd")
const RunReactionPlayer = preload("res://presentation/run_reaction_player.gd")
const QuickChat = preload("res://services/quick_chat.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const RunReactionStore = preload("res://services/run_reaction_store.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const TurnLine = preload("res://presentation/kit/turn_line.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardRunFlow = preload("res://presentation/hard_run_flow.gd")
const RunReplayFlow = preload("res://presentation/run_replay_flow.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const StampBook = preload("res://services/stamp_book.gd")
const StampLanding = preload("res://presentation/stamp_book/stamp_landing.gd")
const RoomRefreshFlow = preload("res://presentation/room_refresh_flow.gd")
# Short status labels for the shared waiting panel (concept 06).
const WAITING_FOR_FRIEND := "Waiting for friend"
const ROOM_CLOSED := "Room closed"
const WAITING_TURN_SAVED := "Your turn is saved"
const FRIEND_JOINED := "Friend joined"
# Names whose turn is pending once a partner is in the room (concept 06). %s is
# the local nickname, or the partner's short friend code when none is saved.
const WAITING_FOR_PARTNER_TURN := "Waiting for %s's turn"

@export var chapter_key := Registry.RELAY
## Ask Elder Cane (presentation/ask_elder.gd).
var ask_elder := AskElder.new(self)
## Who a level reaches the server through: Main for a room, a solo level's own (player_account()).
var player_host: Node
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
## The recording hash of a turn of this player's still on its way to the room when
## this screen last looked ("" when none, or nothing recorded).
var _unconfirmed_hash := ""
## Besides a running turn, what Back and the app going away pause.
const PAUSED_FROM := ["bloom", "drowning", LevelTalk.MODE, LevelTalk.TAIL_MODE]
var controls: CanvasLayer
## The wait for the friend's memory at the end of a second turn.
var memory_wait := MemoryWait.new()
## Reactions during a run: the React pill and what records and shows them.
var run_reactions: Button
var run_player := RunReactionPlayer.new()
## Quick and typed chat during a level (presentation/play_chat_flow.gd).
var play_chat := PlayChatFlow.new(self)
## The level's characters talking (presentation/level_talk.gd): the level's talk file.
var level_talk := LevelTalk.new(self)
## The finished turn's own reactions, kept with it when it is saved or sent.
var _review_track: Array = []
## What the characters said over it (level_talk.gd said()).
var _review_said: Array = []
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
## Stages the replay passes over: ones the player removed from Replays.
var _replay_skip: Array[int] = []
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
## Watching saved runs: the stage bar, going to a stage and Older runs (presentation/run_replay_flow.gd).
var run_replays: RefCounted = RunReplayFlow.new(self)
## The chapter's ending scene, played before the card of a chapter finished just now.
var ending_flow: RefCounted = EndingFlow.new(self)
var refresh_flow: RefCounted = RoomRefreshFlow.new(self)
## The room page's cards and action rows (presentation/room_page_flow.gd).
var room_page := RoomPageFlow.new(self)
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
var running := false:
	set(value):
		running = value
		if value: LevelMusicNotice.playing(self)
var mode := "ready"
## Picture mode while it is open over the pause card.
var picture: CanvasLayer
var action_pressed := false
## Low gravity: the Jump button went down since the last tick.
var jump_pressed := false
var _toast_line: Toast
## The worn ability on this screen (presentation/ability_turn.gd).
var ability_turn := AbilityTurn.new(self)
## The way the pip last walked, where the Throw's aim opens.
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
## The level's board open over the end card, which Back closes first.
var _board_page: CanvasLayer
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
## And how much longer for one its friend bonked over the side: its hop over (kit/drowning.gd OVER).
const BONKED_BEAT_FRAMES := 18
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
const LeaveRoute = preload("res://services/leave_route.gd")
const OpeningCard = preload("res://presentation/chapter_loading_card.gd")
const Proofs = preload("res://services/journey_proofs.gd")
const Typed = preload("res://services/typed_values.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const CheckpointPairs = preload("res://services/checkpoint_pairs.gd")
const PollenResultLine = preload("res://presentation/pollen_result_line.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const PeopleStrip = preload("res://presentation/kit/people_strip.gd")
const TurnLooks = preload("res://services/turn_looks.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const SoloTally = preload("res://services/solo_tally.gd")
## Live solo ticks are handed to the solo tally in chunks this size (30 s), and when play stops.
const SOLO_TIME_CHUNK := 900
## The screen modes that hold a solo level without a running turn, and still count (counts_solo_time).
const HELD_PLAY_MODES := [LevelTalk.MODE, LevelTalk.TAIL_MODE, EndingFlow.MODE]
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
## The final scene this screen took from it (_take_final_scene).
var _final_scene: RefCounted
var _prefetch_job: Dictionary = {}
var _prefetch_built: Dictionary = {}
var _leaving := false
## A long chapter's solo journal loads on a worker (it replays every saved
## stage the proof cache does not already know); nothing reads it until joined.
var _journal_loader: RefCounted
var _leave_after_load := false
## The Home button's leave, kept for a leave that waits on a load or a build.
var _leave_home := false
## Set by the pause card's way to the lobby: no talk or finale starts by itself until the player goes on from there
## (Play or Resume, or Continue on a finished chapter).
var _talk_waits := false
## Set as this screen closes: where the room lands (services/leave_route.gd), read by Main.
var leave_target := ""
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
	if partner_friends != null: partner_friends.arrived.connect(_friends_arrived)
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
		if AskElder.on(): player_account()
	if chapter.is_empty():
		_build_ui()
		_show_error(PlayerCopy.RELAY_PREVIEW_7D6EECC5B2C3)
		return
	definition = Registry.definition(chapter_key)
	_simulation = Registry.simulation_script(chapter_key)
	sim = _simulation.new()
	# Only an open Main made as a solo replay reads the context; never online.
	var starts: Array = []
	var injected := SoloReplayLaunch.consume(solo_replay_rules(chapter_key, definition, _simulation, starts)) if SoloReplayLaunch.claim(online_session != null) else {"status": "none"}
	if injected.get("status") == "error":
		_solo_replay_context_error = true
	elif injected.get("status") == "consumed":
		_solo_replay_only = true
		_replay_collection = injected.context.accepted_pairs.duplicate(true)
		for skipped: Variant in injected.context.get("skipped_stage_indexes", []): _replay_skip.append(int(skipped))
		replay_pair_index = int(injected.context.get("start_stage_index", injected.context.selected_stage_index))
		run_replays.reset(starts)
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
	if "ghost_name" in world: world.ghost_name = _ghost_badge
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
		if (running and mode == "play") or mode == "drowning" or (mode == "bloom" and not _completion_is_replay): soundscape.haptic(duration_ms, amplitude)
	# The level is this screen's place from the start, so a chapter reopened finished (its card, its ending) has its track and bed too.
	soundscape.listen_to(world, chapter_key)
	world.reduced_motion = bool(settings.get("reduced_motion", false))
	if "hud_in_the_way" in world: world.hud_in_the_way = play_chat.hud_in_the_way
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
	world.configure_camera_exploration(_camera_exploration_active, _camera_exploration_allowed, _view_runs)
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
		_tell_note()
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
		level_talk.warm()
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
		_leave(false, _leave_home)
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
		_leave(false, _leave_home)
		return
	if loaded == null:
		_show_error(PlayerCopy.LIGHTHOUSE_PREVIEW_E51024E31751)
		return
	journey = loaded
	_show_ready()
	_tell_note()

## What a solo replay hand-off must hold for this chapter (services/solo_replay_launch.gd):
## every accepted pair rebuilds its stage's checkpoint from the chapter's start. `starts` takes
## each stage's start as it is rebuilt, so the replay need not work them out again.
static func solo_replay_rules(chapter: String, level: Dictionary, simulation_script: Script, starts: Array = []) -> Dictionary:
	var stage_ids: Array = []
	for stage: Variant in level.get("stages", []):
		stage_ids.append(str(stage.get("id", stage.get("stage_id", ""))) if stage is Dictionary else "")
	return {"chapter_key": chapter, "stage_ids": stage_ids, "pairs_valid": func(pairs: Array) -> bool:
		var checkpoint: Dictionary = Registry.initial_checkpoint(chapter)
		if checkpoint.is_empty(): return false
		for pair: Dictionary in pairs:
			starts.append(checkpoint)
			var derived: Dictionary = CheckpointPairs.derive(simulation_script, level, checkpoint, pair)
			if not derived.get("valid", false) or not derived.get("checkpoint") is Dictionary: return false
			checkpoint = derived.checkpoint
		return true}


func _build_ui() -> void:
	controls=Controls.new()
	controls.settings=settings.duplicate(true)
	controls.clock=Registry.turn_clock(chapter_key)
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
	level_talk.setup()
	controls.action_requested.connect(_request_action)
	controls.finish_requested.connect(_finish)
	controls.skip_wait_requested.connect(_skip_memory_wait)
	controls.jump_requested.connect(_request_jump)
	controls.ability_requested.connect(ability_turn.request_ability)
	controls.chat_requested.connect(play_chat.chat_tapped)
	controls.throw_aim.aimed.connect(ability_turn.throw_aimed)
	controls.throw_aim.cancelled.connect(ability_turn.throw_cancelled)
	controls.throw_aim.sounded.connect(ability_turn.throw_aim_sounded)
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
	_close_picture()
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


## What the shown stage opens with and this phone has not had, its film first, then `then`. False when there is none.
func _play_opening(then: Callable) -> bool:
	if ending_flow.opens():
		ending_flow.opening(_after_film.bind(then))
		return true
	if not level_talk.opens(): return false
	level_talk.opening(then)
	return true

## The opening film is over. The level's opening talk is in it, or comes after it.
func _after_film(then: Callable) -> void:
	if level_talk.opens(): level_talk.opening(_opening_over.bind(then))
	else: _opening_over(then)

func _opening_over(then: Callable) -> void:
	ending_flow.opened()
	then.call()

func _show_ready() -> void:
	refresh_flow.forget_owed_redraw()
	if level_talk.talking(): level_talk.abandon()
	# A scene held for that talk goes with it, and plays from the top when it is due again.
	ending_flow.abandon()
	if _journal_loader != null or _world_building:
		_show_journal_loading()
		return
	_restore_ready_world()
	if _room_context_lost:
		_show_error(PlayerCopy.RELAY_PREVIEW_17179ABFBE5C)
		return
	_clear_reaction_view()
	_replay_collection = []
	_replay_skip.clear()
	run_replays.reset()
	run_replays.forget_older()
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
	# Why a refused turn was put aside, however the room was read.
	if online_session != null: _tell_note()
	if online_session != null and not journey.pending().is_empty():
		_unconfirmed_hash = journey.pending_recording_hash() if journey.has_method("pending_recording_hash") else ""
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
	# This screen may go on to another game (New room, Start over): its stamp is not on that one's card.
	_stamp_here = false
	if online_session != null: StampBook.waiting(_room_id(), chapter_key)
	# An earlier stage's finish is not the chapter's, and nothing sent is still unconfirmed.
	_ending_due = false
	_unconfirmed_hash = ""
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
	# Solo goes straight on from an opening with a talk into the turn; a room comes back to its own card.
	# A talk about the stage before, left in the middle for good, waits for Play like one left for the lobby.
	if not _owed_stage().is_empty(): _talk_waits = true
	if not _talk_waits and _play_opening(_begin if online_session == null and (level_talk.opens() or level_talk.has_opening()) else _show_ready): return
	room_page.ready_card()
	_watch_if_asked.call_deferred()
	# A tap still waiting keeps its label on the redrawn button.
	if _turn_gate != null and _ready_turn_buttons.has(_turn_gate_action): _turn_gate.follow(_ready_turn_buttons[_turn_gate_action])
	if online_session != null:
		redo_flow.start_if_accepted.call_deferred()
		redo_flow.ensure_read.call_deferred()
	redo_flow.offer_owed_alerts.call_deferred()

func _set_room_state(state: String) -> void:
	_room_state = state

## Watch replay on a duel's result (duels_flow.gd): the replays start by themselves on the first card that has them.
## `whole`: only once the level is finished here, as the pair finished it.
var _watch_asked := false
var _watch_whole := false

func watch_replays(whole: bool) -> void:
	_watch_asked = true
	_watch_whole = whole
	# The card may be up already.
	_watch_if_asked.call_deferred()

## Called as a room card is drawn.
func _watch_if_asked() -> void:
	# Away, it waits: nobody tapped, so the app is not known to be in front (_play_replays).
	if backgrounded or not _watch_asked or mode not in ["complete", "ready", "online_waiting"] or (_watch_whole and mode != "complete") or _pairs().is_empty(): return
	_watch_asked = false
	_play_replays()

## The online replays row: the finished pairs from the first.
func _play_replays() -> void:
	# A tap proves the app is in front: a focus-out that never got its focus-in (a system popup over the end card) must not block it.
	backgrounded = false
	var before := mode
	run_replays.reset()
	replay_pair_index = 0
	while replay_pair_index in _replay_skip: replay_pair_index += 1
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

func _turn_title(for_role: String) -> String:
	return "Leave a path" if for_role == "a" else "Follow the recording"

func _room_panel_fits() -> bool:
	# Wide screens use the side panel; narrow ones keep the centred card.
	return ui.size.x >= 880

## A queue-made room becomes a chat room once the second phone has read it, which this phone only hears by asking: the room
## page gets its drawer then, and a turn in play its chat button (the live simulation is told by the coordinator).
func _probe_chat_room() -> void:
	if _chat_probing or online_session == null or journey == null or not journey.has_method("chat_probe_due"): return
	if mode not in ["ready", "online_waiting", "play", "complete"] or not journey.chat_probe_due(): return
	_chat_probing = true
	var found: bool = await journey.probe_chat_room()
	_chat_probing = false
	_wake_review_save()
	if found and mode in ["ready", "online_waiting", "complete"] and is_instance_valid(overlay) and overlay.find_child("TypedChatDrawer", false, false) == null: room_page.add_typed_drawer()

var _chat_probing := false
## The review card's Save turn and its busy line, greyed while a room read was out.
var _held_save: Array[WeakRef] = []

func _wake_review_save() -> void:
	if mode != "review" or _held_save.is_empty() or online_session == null or online_session.busy() or not online_session.mutations_enabled(): return
	var save: Variant = _held_save[0].get_ref()
	var line: Variant = _held_save[1].get_ref()
	_held_save.clear()
	if is_instance_valid(save): save.disabled = false
	if is_instance_valid(line): line.queue_free()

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

## How the partner's pip talks (services/personality.gd of_friend): as the room said, or before the room has heard,
## as their duel did. null while neither has.
func _partner_personality() -> Variant:
	var told: Variant = journey.get("partner_personality")
	return told if told != null else DuelsClient.room_teammate(_room_id()).get("personality")

func _waiting_partner_name(room: Dictionary) -> String:
	# The viewer's slot is p0 when they host and p1 when they joined, so the
	# partner is the other player id. Use the local nickname when one is saved,
	# otherwise "a friend" (as the room hub does). Never the raw id.
	var id := _partner_id(room)
	# A duel's room names nobody until the partner joins; the duel already says who they are.
	if id.is_empty(): id = str(DuelsClient.room_teammate(str(room.get("room_id", ""))).get("id", ""))
	if id.is_empty() and not DuelsClient.public_room(str(room.get("room_id", ""))): return ""
	var scope: Dictionary = online_session.nickname_scope() if online_session != null and online_session.has_method("nickname_scope") else {}
	var names: RefCounted = nickname_store if nickname_store != null else FriendNicknames.new()
	# A public duel's room: the partner as the duel names them, never "a friend" for a stand-in id.
	var public := RoomPartnerNames.public_partner(str(room.get("room_id", "")), func(friend: String) -> String: return names.display_name(str(scope.server), str(scope.owner), friend) if not scope.is_empty() else "")
	if not public.is_empty() and (not id.is_empty() or public != PlayerCopy.PUBLIC_A_PLAYER): return public
	if id.is_empty(): return ""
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
## (level id, finish id, its catches) -> String, the level's own account (presentation/level_account.gd): claims a chapter finished solo at once
## (services/pollen_client.gd note_solo_clear) and returns the run id its XP is kept under ("" for the chapter's first clear, when the server
## does not count finish ids).
var solo_finished: Callable

## The signed-in player of a solo level, or null: made on first use, so a level that asks the server for nothing has none.
func player_account() -> Node:
	if player_host == null and online_session == null: player_host = LevelAccount.take(self)
	return player_host if online_session == null else null

## Whose solo level this is ({server, owner}, {} for nobody), without making that account.
func player_scope() -> Dictionary:
	if online_session != null: return {}
	return player_host._names_scope() if is_instance_valid(player_host) else LevelAccount.handed()

## Whose credits this screen shows: the room's player, or a solo game's signed-in player; {} when there is none.
func _pollen_scope() -> Dictionary:
	if online_session != null: return online_session.nickname_scope() if online_session.has_method("nickname_scope") else {}
	return pollen_scope.call() if pollen_scope.is_valid() else player_scope()
func _add_pollen_line(parent: Container, receipt: Dictionary = {}, whole_game: bool = false) -> void:
	var scope := _pollen_scope()
	if scope.is_empty() or (online_session != null and not journey.pending().is_empty()): return
	# The XP row's beat (presentation/xp_line.gd) plays on the first showing, its low chime when a new level is reached.
	var motion := {"reduced": bool(settings.get("reduced_motion", false)), "on_level": func() -> void: if is_instance_valid(soundscape): soundscape.play_fixed_cue("ui_level_up")}
	# A solo journey keeps no room receipt: with none given there is nothing to show (its finish names its own receipt).
	if receipt.is_empty() and online_session == null: return
	var line := PollenResultLine.once(_pollen_seen, mode, scope, receipt if not receipt.is_empty() else journey.last_receipt(), MUTED, null, motion, whole_game)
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
		_add_pollen_line(_end_pollen, {}, true)
		# Stage pay: the last stage's line for the member who did not close it (the closer's is the line above).
		var stage := _stage_result()
		if not stage.is_empty() and stage.recording_hash != str(journey.last_receipt().get("recording_hash", "")): _add_pollen_line(_end_pollen, stage, true)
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

## A solo finish whose claim has not been answered (offline, or the server refused it for now): it is saved with the claim and
## sent when the phone is next online. Never a silent card, and no amount: what the server pays depends on stages cleared
## in rooms and on its day caps. A repeat may be capped to nothing, so only a first clear names XP and Pollen.
func _add_solo_waiting_line() -> void:
	var scope := _pollen_scope()
	var level := chapter_key.get_slice("@", 0)
	var wallet: RefCounted = PollenWallet.shared()
	if scope.is_empty() or not wallet.clear_waiting(str(scope.server), str(scope.owner), level): return
	var label := Label.new()
	label.name = "SoloXpWaiting"
	label.text = PlayerCopy.SOLO_FIRST_CLEAR_WAITING if wallet.first_clear_waiting(str(scope.server), str(scope.owner), level) else PlayerCopy.SOLO_REPEAT_WAITING
	var fish: int = wallet.fish_waiting(str(scope.server), str(scope.owner), "solo:%s:%s" % [level, _finish_id])
	if fish > 0: label.text += "\n" + PlayerCopy.SOLO_FISH_WAITING % PollenMoney.grouped(fish)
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
		world.wear_slots(SlotLooks.solo(ability_turn.kept_ability()))
		return
	var room: Dictionary = journey.snapshot() if journey != null and journey.has_method("snapshot") else {}
	world.wear_slots(SlotLooks.replay(recordings, null, _unsent_hashes()) if replay else SlotLooks.live(room, recordings, null, ability_turn.kept_ability()))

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
	controls.show_letter(str(chapter.title), chapter_key, back, _letter_names().merged({"called": level_talk.called_here()}))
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
	# Open turns: "Maya's turn", which the turn line chip replaces with the turns left (room_page_flow.gd).
	if not _open_turns_view().is_empty(): whose = PlayerCopy.OPEN_TURNS_PARTNER_TURN % FriendNicknames.sentence_start(partner if not partner.is_empty() else "your friend")
	var heading := WAITING_TURN_SAVED if saved else whose if partner_present else WAITING_FOR_FRIEND
	var subline := whose if saved and partner_present else "" if room.is_empty() else PlayerCopy.RELAY_PREVIEW_06FE980C1040
	# A friend's redo request leads the page (redo_flow.gd): its rows follow.
	if pending.is_empty() and redo_flow.available() and online_session.redo_client().can_accept():
		heading = PlayerCopy.REDO_ASKED_FOR % FriendNicknames.sentence_start(partner)
		subline = redo_flow.asked_turn_line()
	elif pending.is_empty() and redo_flow.can_answer_start_over():
		heading = PlayerCopy.START_OVER_ASKED_FOR % FriendNicknames.sentence_start(partner)
		subline = PlayerCopy.START_OVER_LINE
	# A stage just kept leads the page, with whose turn is next under it.
	elif not saved and partner_present and not room_page.turn_news().is_empty():
		heading = str(room_page.turn_news().heading)
		subline = whose
	notification_hint = null
	notification_offer = null
	_waiting_notify_section = false
	_waiting_notify_offered = false
	room_page.waiting_card(room, heading, subline, whose, partner_present, saved, joined, notices)
	_watch_if_asked.call_deferred()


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
	var facts := room_page.room_facts()
	for id: String in ids: room_page.add_room_action(parent, id, facts)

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
	ability_turn.close_throw_aim()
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
	_resume_draft_reactions()
	_wait().show(sim.snapshot(), true)
	running = false
	_show_paused("play")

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
	room_page.add_room_actions(strip, _room_state, "strip", room_page.room_facts())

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
	if mode == "ready": return _turn_title(role)
	var room: Dictionary = journey.snapshot()
	if room.is_empty() or int(room.get("stage_index", definition.stages.size())) >= definition.stages.size(): return ""
	return _turn_title("a" if _viewer_is_first(room) else "b")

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

static func poll_changed(source: RefCounted, before: Dictionary, before_my_turn: bool, saved_pending: Dictionary, succeeded: bool, redo_changed: bool, told: String = "") -> bool:
	return RoomRefreshFlow.poll_changed(source, before, before_my_turn, saved_pending, succeeded, redo_changed, told)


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
	# What was left for the lobby comes first: what is said about the stage before, then this one's opening.
	var waited := _talk_waits
	_talk_waits = false
	if _have_stage_talk() or (waited and _play_opening(_begin)): return
	_watch = {}
	if not _reset_live():
		return
	# A new try starts with none (a ready card drawn again is not one, and keeps a draft's).
	RunReactionStore.drafts().forget(_draft_track_key())
	review = {}
	replay_pair_index = -1
	# The first start of a turn, each Retry and a restart after a failed ending.
	# A turn's first start is counted at its first tick (advance_input): one
	# stopped before it (a pause, Back or the app sent away during the glance
	# at the goal) is not a try, so a hard run goes on from it. Every later
	# start counts at once.
	# The slot is taken once here: building it copies the turn's recordings.
	ability_turn.note_ability_change()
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

## The stage this player finished whose talk is going on, to be had from the lobby when it was left for that: {"sim" and
## "checkpoint" it ended with, "next" the checkpoint it led to}. Another checkpoint since (a turn taken back, a level started over) ends it.
var _stage_talk: Dictionary = {}

## Its talk, in its own world, then on to the turn waiting in the next one. False when none was left.
func _have_stage_talk() -> bool:
	if _stage_talk.is_empty() and _fetch_stage_talk(): return true
	var left := _stage_talk
	if left.is_empty() or str(journey.checkpoint().get("checkpoint_hash", "")) != left.next:
		_stage_talk = {}
		return false
	var stage_id := str(left.sim.snapshot().stage_id)
	sim = left.sim
	_restore_ready_world()
	_present_stage_history(_simulation.stage_by_id(definition, stage_id), left.checkpoint)
	world.present(sim.snapshot(), true)
	level_talk.stage_over(stage_id, _after_stage_talk)
	return true

## The finished stage whose talk this player is still owed (level_talk.gd owe_stage_talk) while the next one waits, or "".
## Every lobby redraw asks, so it reads no more than the checkpoint. While a turn is played again the checkpoint is an older
## one: nothing is owed then, and what was waits for "Keep it as it is".
func _owed_stage() -> String:
	if redo_flow.replacing() or not level_talk.cues.active() or online_session != null and not journey.pending().is_empty(): return ""
	var now: Dictionary = journey.checkpoint()
	if now.is_empty(): return ""
	var turn := CheckpointPairs.closing_hash(now)
	level_talk.forget_stage_talk(turn)
	var done := int(now.get("stage_index", 0)) - 1
	if done < 0 or done >= definition.stages.size(): return ""
	var stage := str(definition.stages[done].id)
	return stage if level_talk.owes_stage_talk(stage, turn) else ""

## _stage_talk for a screen that has none, the level having been left: the stage's end, replayed from the proof like a
## finished level's last turn. A long turn takes seconds, so it is replayed on the worker behind the wait card; true then,
## and the talk follows.
func _fetch_stage_talk() -> bool:
	if _owed_stage().is_empty(): return false
	var now: Dictionary = _proven_checkpoint()
	var pair := CheckpointPairs.pair(chapter_key, now, int(now.get("stage_index", 0)) - 1, 0)
	var job := Journey.final_scene_job_for(chapter_key, _simulation, definition, now, pair)
	if job.is_empty(): return false
	var next := str(now.checkpoint_hash)
	if _start_scene_job(job, _stage_talk_fetched.bind(job, next)): return true
	_keep_stage_talk(job, next, Journey.build_final_scene(job))
	return false

func _keep_stage_talk(job: Dictionary, next: String, built: Dictionary) -> void:
	# One that cannot be replayed is dropped, so Play goes on to the turn.
	if not built.get("ok", false): level_talk.forget_stage_talk()
	else: _stage_talk = {"sim": built.simulation, "checkpoint": job.checkpoint, "next": next}

func _stage_talk_fetched(job: Dictionary, next: String) -> void:
	var built := _scene_built
	_scene_built = {}
	mode = "ready"
	_keep_stage_talk(job, next, built)
	if _stage_talk.is_empty() or not _have_stage_talk(): _show_ready()

func _after_stage_talk() -> void:
	_stage_talk = {}
	if not _reset_live(): return
	world.present(sim.snapshot(), true)
	if not _play_opening(_begin): _begin()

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
	_hush()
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
	level_talk.watch_began(str(shown.stage_id), watched, _watch_state)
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
	# The camera goes with whatever either pip of the turn shown sets going.
	if "drift_own_only" in world: world.drift_own_only = false
	var before := ability_turn.actor_spots()
	var input: Dictionary = memory_wait.playback_input()
	var state: Dictionary = sim.step(input)
	# Their pip is drawn as it was played; its pushes and wobbles make no sound here.
	_watch_state = _wait().step(_refusals.annotate(state, input), _sounds_of(state), false)
	_run_player().step(int(state.tick))
	ability_turn.ability_effects(state, before)
	ability_turn.note_throw_wind(state)
	ability_turn.note_sleep(state)
	play_chat.chat().note_state(state)
	play_chat.typed_note(state)
	level_talk.watched(state)

## The playback is over: this turn's own live simulation, built at the
## hand-off, takes over in that same world. The friend's pip becomes the
## memory beside this one's, which turns live.
func _hand_off() -> void:
	var closing: bool = _watch.get("closing", false)
	level_talk.watch_over(closing)
	# The last words of a turn are read over its own world, before a card or the next stage takes it.
	if closing or str(_watch.get("stage", "")) != journey.stage_id():
		level_talk.after_bubbles(_stage_watched.bind(closing))
		# The playback's own buttons go while they are read: there is nothing left to skip.
		_update_memory_wait_hud()
	else: _take_over()

## A stage they finished is talked about in its own world, before the next one comes.
func _stage_watched(closing: bool) -> void:
	level_talk.stage_over(str(_watch.stage), _closing_watched if closing else _take_over)

func _take_over() -> void:
	var stage_changed: bool = str(_watch.get("stage", "")) != journey.stage_id()
	sim = _watch.live
	_watch = {}
	_watch_state = {}
	if stage_changed:
		_present_stage_history(_simulation.stage_by_id(definition, journey.stage_id()), journey.checkpoint())
		_hush()
	_begin_sound_turn()
	_begin_memory_wait(journey.role(), journey.prior_recording(), true)
	_begin_run_reactions(true, {}, journey.prior_recording())
	_wait().show(sim.snapshot(), stage_changed)
	_start_play()
	_glance_at_goal()

## A finished room's closing turn has played back: its ending, then the card.
func _closing_watched() -> void:
	ending_flow.owe_turn(false)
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
	var final: Dictionary = _proven_checkpoint()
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
	return mode in [EndingFlow.MODE, LevelTalk.MODE] or (running and mode in ["play", "replay", "watch"])

func _turn_key() -> String:
	var room: Dictionary = journey.snapshot() if online_session != null else {}
	return "%s:%s:%s" % [str(room.get("branch", "")), str(room.get("stage_index", "")), str(room.get("active_role", ""))]

func _reset_live(resume_draft: bool = false) -> bool:
	ability_turn.close_throw_aim()
	ability_turn.reset_turn()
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
	_hush()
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
	ability_turn.ability_press = null
	play_chat.chat_press = null
	if Journey.tick_of(sim) == 0: play_chat.chat().clear()
	# A bar left open by the turn before (a retry) closes with it, with its "Replying to" mark.
	play_chat.close_picker()
	ability_turn.sleep_due = false
	overlay.visible = false
	hud.visible = true
	running = true
	# Resumed from a pause: the same aim, sweeping on from where it stood.
	if ability_turn.throw_aiming(): controls.throw_aim.hold(false)
	_update_hud(sim.snapshot())
	if Journey.tick_of(sim) == 0: level_talk.turn_began(sim.snapshot())
	else: level_talk.turn_goes_on(sim.snapshot())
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
	if "play_cue" in world and is_instance_valid(soundscape): world.play_cue = soundscape.play_fixed_cue
	# The stage's very first turn opens on the whole of it, where the level has such a view.
	if int(journey.open_turns().get("turn", 0)) == 1 and world.has_method("open_wide") and float(world.open_wide()) > 0.0: _glancing = true
	else: _glancing = float(world.glance_at_goal()) > 0.0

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


## Says once why a save or an unfinished turn was put aside (take_note). The
## turn starts again as its first try: an update is no slip of a hard run.
func _tell_note() -> void:
	var line: String = journey.take_note() if is_instance_valid(journey) and journey.has_method("take_note") else ""
	if line.is_empty(): return
	if online_session == null: _restart_tries()
	else: turn_tries.close(_tries_slot())
	_news(line)

func _resume_draft() -> void:
	if _room_context_lost: return
	if online_session != null and online_session.busy(): return
	_talk_waits = false
	var draft: Dictionary = journey.draft()
	# The unfinished turn was put aside: the stage waits on its card, ready to play.
	if draft.is_empty() and not journey.read_only:
		_show_ready()
		_tell_note()
		return
	if not _reset_live(true):
		# A hard draft that cannot go on ends the run (presentation/hard_run_flow.gd).
		hard_flow.resume_failed()
		return
	sim.catch_assistance = bool(draft.get("catch_assistance", true))
	# A resumed draft is the same try, after an app restart too.
	_live_tries = turn_tries.resume(_tries_slot())
	_try_due = false
	_fast_forward(draft)
	_resume_draft_reactions()
	_wait().show(sim.snapshot(), true)
	if sim.finished:
		# No play screen on the way to its review: the talk learns of the turn here.
		level_talk.turn_goes_on(sim.snapshot())
		review = draft
		_review_track = run_player.live.track()
		_review_said = level_talk.said()
		# A finishing turn left on its review card, maybe by closing the app, is still this player's finish.
		if sim.snapshot().get("complete", false): _note_own_finish()
		_show_review()
	else:
		_start_play()


## Whether one physics tick is solo play time (services/solo_tally.gd): a turn being played or the
## other pip's last turn played back (both while running), a story talk, its bubbles or a film
## holding the level (which stop the turn's running). Never a room, the pause card, the app in the
## background, the cards, or the Watch replays opened from a list.
static func counts_solo_time(screen_mode: String, online: bool, in_background: bool, turn_running: bool) -> bool:
	if online or in_background: return false
	if screen_mode == "play" or screen_mode == "watch": return turn_running
	return screen_mode in HELD_PLAY_MODES

func _physics_process(_delta: float) -> void:
	# Every live solo tick is play time, whether the turn is kept or not (services/solo_tally.gd).
	if counts_solo_time(mode, online_session != null, backgrounded, running):
		_solo_ticks += 1
		if _solo_ticks >= SOLO_TIME_CHUNK: _hand_solo_time()
	if mode == "drowning":
		_advance_drown_beat()
		return
	if not running or backgrounded:
		return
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
	# A touch wakes a pip dozing on a ride, whatever is stepping its wait.
	if memory_wait.riding() and (stick.value != Vector2.ZERO or _keyboard_move() != Vector2.ZERO): memory_wait.wake_up()
	if _fast_forward_wait():
		ability_turn.drop_throw_press()
		return
	elif _standing_still():
		# Open turns: the pip ended its turn early and stands still while the memory plays out.
		input = play_chat.with_chat(MemoryWait.STILL_INPUT.duplicate())
		action_pressed = false
		ability_turn.drop_throw_press()
	else:
		var move: Vector2 = stick.value
		var aiming := ability_turn.throw_aiming()
		var keyboard := _keyboard_move()
		if keyboard.length() > 0:
			move = keyboard.limit_length()
		move = ability_turn.throw_still(move)
		if aiming or ability_turn.throw_due():
			# No press while it aims or throws. A started aim always throws: on the turn's last tick
			# it throws along the aim as it stands, so the timer never takes the throw away.
			action_pressed = false
			if int(sim.tick) + 1 >= int(sim.duration_limit()): controls.throw_aim.release()
		var right: Vector3 = world.camera.global_basis.x
		var forward: Vector3 = world.camera.global_basis.z
		var direction := (Vector3(right.x, 0, right.z).normalized() * move.x + Vector3(forward.x, 0, forward.z).normalized() * move.y).limit_length()
		if direction.length() > 0.2: _facing_move = Vector2(direction.x, direction.z)
		input = play_chat.with_chat(ability_turn.with_ability({"move_x": direction.x, "move_z": direction.z, "interact": action_pressed}))
		if jump_pressed: input[LowGravity.PRESS] = true
		action_pressed = false
	jump_pressed = false
	advance_input(input)
	# A turn that ended (a fall, the goal) ends an aim still open; the last tick already threw it.
	if bool(sim.get("finished")): ability_turn.close_throw_aim()
	if ability_turn.sleep_due: ability_turn.begin_sleep()


## The way the arrow or WASD keys held now point.
static func _keyboard_move() -> Vector2:
	return Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))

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
	memory_wait.note_input(input)
	# Both touch/keyboard input and input-driven QA use this single tick path.
	var before := ability_turn.actor_spots()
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
	_note_refusals(state)
	_run_player().step(int(state.tick))
	_update_hud(state)
	ability_turn.ability_effects(state, before)
	ability_turn.note_throw_wind(state)
	ability_turn.note_sleep(state)
	play_chat.chat().note_state(state)
	play_chat.typed_note(state)
	if mode == "replay": level_talk.replayed(int(state.tick))
	elif mode == "play" and not state.finished: level_talk.step(state, input)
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
	_drown_frames = DROWN_BEAT_FRAMES + (BONKED_BEAT_FRAMES if sim.snapshot().get("drowned", {}).has("bonked") else 0) + int(_ending.get("beat", 0))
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
	var parts: Array = TurnEndings.line_parts(str(_ending.line)).map(level_talk.standing)
	for index in range(2):
		if str(parts[index]).is_empty(): continue
		var label: Label = controls._label(str(parts[index]), 60 if index == 0 else 40)
		label.add_theme_font_override("font", controls.title_font)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# A long name wraps rather than running off a narrow screen.
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = maxf(0.0, overlay.size.x - 96.0)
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
		memory_wait.skipped.connect(func() -> void:
			_hush()
			level_talk.clear())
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
	level_talk.read_names_again()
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

## The badge over `slot`'s pip as it walks by itself: its name solo, the plain word in a room.
func _ghost_badge(slot: String) -> String:
	return "Memory" if online_session != null else level_talk.name_of(slot)

## "Waiting for Sam": the friend by this player's nickname for them, or "a
## friend"; solo it is the pip not being played, by name, whose turn plays back
## before this one (watch) and beside it (the wait).
var _memory_wait_text := ""
func _memory_wait_label() -> String:
	if online_session == null: return level_talk.standing(PlayerCopy.MEMORY_WAIT_SOLO)
	if _memory_wait_text.is_empty():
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

## One line in this screen's own toast, made on first use.
func _toast(line: String) -> void:
	_room_toast().say(line)

## A line no tap asked for: it waits its turn.
func _news(line: String) -> void:
	_room_toast().post(line)

func _room_toast() -> Toast:
	if not is_instance_valid(_toast_line):
		_toast_line = Toast.new()
		_toast_line.reduced_motion = func() -> bool: return bool(settings.get("reduced_motion", false))
		add_child(_toast_line)
	return _toast_line

## A push of the live pip the world can explain (a ramp the water spoils) says why in a pop-up: a refused tap
## always shows its reason. Only the player's own turn speaks; the memory and replays stay quiet.
func _note_refusals(state: Dictionary) -> void:
	if mode != "play" or not is_instance_valid(world) or not world.has_method("refusal_note"): return
	for event: Variant in state.get("refused", []):
		if not event is Dictionary or str(event.get("slot", "")) != str(state.get("active_slot", "")): continue
		var line: String = world.refusal_note(state, event)
		if not line.is_empty(): _toast(line)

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
	var title := "%s · %s" % [chapter.title, turn]
	var display := state
	var presentation := _stage_copy(index)
	if not presentation.is_empty():
		var displayed_role := str(state.get("role",role))
		title = "%s · %s" % [presentation.title, turn]
		display = state.duplicate()
		display.message = presentation["hint_"+displayed_role]
	display = _name_goal_place(display)
	display = _name_lever_action(display)
	display = _name_pip_in_message(display)
	display = ability_turn.hold_action_while_aiming(display)
	if is_instance_valid(world) and world.has_method("set_goal_beacon_live"): world.set_goal_beacon_live(mode == "play", hard != null)
	_update_memory_wait_hud()
	if turn.is_empty(): title = title.trim_suffix(" · ")
	if controls.has_method("show_turns"):
		# A friend's turn plays back as the turn before this one.
		var playback := mode == "watch" and online_session != null
		var friend := _turn_line_friend_of() if playback else {}
		controls.show_turns(_open_turns_view(true, 1) if playback else open, str(friend.get("name", "")), str(friend.get("id", "")))
	controls.set("solo", online_session == null)
	controls.update_state(title,(int(state.get("duration_ticks", 600))-int(state.tick))/30.0,display,mode in ["play", "watch", "replay"])
	ask_elder.update()
	# The redo chip belongs to the turn being played (_start_play shows it), never to a replay or the friend's turn.
	if mode != "play": redo_flow.update_hud()
	ability_turn.show_ability(state)
	if LowGravity.jumps(definition): controls.show_jump(mode == "play" and not _standing_still(), sim.holds_item(sim.active_slot))
	play_chat.show_chat()
	_update_run_pill(int(state.tick))
	run_replays.sync()

## The words a stage_copy chapter gives stage `index` (Registry.stage_presentation), {} for any other chapter. They
## never change while a level is played, so they are looked up once a stage.
var _stage_copy_of: Array = []

func _stage_copy(index: int) -> Dictionary:
	if _stage_copy_of.is_empty() or _stage_copy_of[0] != chapter_key or not is_same(_stage_copy_of[1], definition) or _stage_copy_of[2] != index:
		_stage_copy_of = [chapter_key, definition, index, Registry.stage_presentation(chapter_key, definition.stages[index]) if Registry.stage_hud(chapter_key) == "stage_copy" else {}]
	return _stage_copy_of[3]

## A stage_copy chapter may name where a turn ends ("goal_a", "goal_b"): the
## goal card shows it under its count.
func _name_goal_place(display: Dictionary) -> Dictionary:
	if not display.get("objective_display") is Dictionary: return display
	var place := str(_stage_copy(int(checkpoint.stage_index)).get("goal_" + str(display.get("role", role)), ""))
	if place.is_empty(): return display
	var named := display.duplicate()
	named.objective_display = display.objective_display.duplicate()
	named.objective_display.detail = level_talk.standing(LevelWords.line(chapter_key, place, online_session == null))
	return named

## A line of the turn that names a pip's player, with the name in it.
func _name_pip_in_message(display: Dictionary) -> Dictionary:
	var line := PlayerCopy.from_canonical(str(display.get("message", "")), online_session == null)
	if not CastNames.names_pip(line): return display
	var named := display.duplicate()
	named.message = level_talk.standing(line)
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

## Low gravity: the Jump button. When it does nothing it says why.
func _request_jump() -> void:
	if not running or backgrounded or mode != "play" or ability_turn.throw_aiming() or _standing_still(): return
	if sim.holds_item(sim.active_slot): _toast(PlayerCopy.JUMP_HANDS_FULL)
	elif LowGravity.jump_late(sim, sim.active_slot): _toast(PlayerCopy.JUMP_NO_TIME)
	else: jump_pressed = true

## Whether a press on `action` is played: one that works, or one that does nothing but can say why ("why").
static func _takes_press(action: Dictionary) -> bool:
	return bool(action.get("enabled", false)) or action.has("why")

func _request_action() -> void:
	if running and not backgrounded and mode=="play" and not ability_turn.throw_aiming() and _takes_press(sim.context_action()):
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
	if saved: _keep_draft_reactions()
	if saved or periodic:
		return true
	_show_save_problem(journey.last_error, after_retry)
	return false


func _finish() -> void:
	# Greyed while a throw is aimed: the aim always ends in its throw first.
	if mode == "play" and ability_turn.throw_aiming(): return
	if mode == "play" and bool(sim.snapshot().get("lands_first", false)):
		_toast(PlayerCopy.JOURNEY_IN_FLIGHT)
		return
	if mode == "play" and sim.has_method("can_end_early") and sim.can_end_early():
		_end_turn_early()
		return
	_hide_race_ghost()
	# A stage finished on this turn gives the worn ability 1 XP (services/ability_state.gd): counted here, never sent.
	# It goes to the ability this level was played with (kept_ability), never to what is worn now.
	if mode == "play" and bool(sim.snapshot().get("complete", false)): AbilityState.shared().note_stage_finished(str(ability_turn.kept_ability_id()))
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
		level_talk.after_bubbles(_after_visible_wait.bind(_show_review))

## This player's own turn finishes the stage on this visit: the ending is due if it
## is the chapter's last, and a solo finish gets its own id for the reward.
func _note_own_finish() -> void:
	_completion_live = true
	_ending_due = true
	_finish_id = Crypto.new().generate_random_bytes(8).hex_encode()
	_finish_claimed = false
	_finish_as_chapter = false

func _begin_completion(from_replay: bool) -> void:
	# The chapter finishes on this visit, played or watched as a memory: its end card sounds the chapter flourish.
	_completion_live = true
	if not from_replay: _note_own_finish()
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
	_review_said = level_talk.said()

## Reactions during a run (presentation/run_reaction_player.gd): a turn starts
## on tick zero. `live`: the player plays it (their spirit can react); else
## `recording` is replayed. The memory alongside (`source`) plays its own track
## too, captioned as the friend's in a room.
func _begin_run_reactions(live: bool, recording: Dictionary, source: Variant) -> void:
	var player := _run_player()
	if live:
		_review_track = []
		_kept_reactions = []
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

func _run_player() -> RefCounted:
	run_player.world = world
	run_player.hud = hud
	run_player.soundscape = soundscape
	run_player.settings = settings
	run_player.avoid = play_chat.controls_in_the_way
	return run_player

## The faces and chat lines still up over the pips go with their turn: it was skipped, or another one starts.
func _hush() -> void:
	run_player.clear()
	play_chat.chat().clear()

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

## The reactions kept beside the draft so far.
var _kept_reactions: Array = []

## Written with the draft, never at the tap: a resumed draft takes back only the reactions up to its own tick.
func _keep_draft_reactions() -> void:
	var track: Array = run_player.live.track()
	if track == _kept_reactions: return
	RunReactionStore.drafts().keep(_draft_track_key(), track)
	_kept_reactions = track

## Where the reactions of the turn being played are kept, beside its draft: the turn's own slot (services/turn_tries.gd).
func _draft_track_key(slot: String = _tries_slot()) -> String:
	return ("draft|" + slot).sha256_text()

## A saved turn's track is kept by its recording, so the draft's copy goes.
func _forget_draft_reactions(slot: String) -> void:
	RunReactionStore.drafts().forget(_draft_track_key(slot))

## A resumed draft takes back the reactions made before it was left, up to the tick it was kept on.
func _resume_draft_reactions() -> void:
	if not _run_reactions_available(): return
	run_player.live.resume(RunReactionStore.drafts().track(_draft_track_key()), Journey.tick_of(sim))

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


## Whether the turn just finished is saved without asking: the last of a level that ends in its scene at once (a descriptor's
## saves_last_turn).
func _saves_itself() -> bool:
	return online_session == null and Registry.saves_last_turn(chapter_key) and str(review.get("stage_id", "")) == str(definition.stages[-1].id) and sim != null and bool(sim.snapshot().get("complete", false)) and not hard_flow.on()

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
	_held_save.clear()
	if can_save: _start_prefetch()
	if can_save and _saves_itself():
		_accept()
		return
	var explanation: String = hard_flow.review_body()
	if not can_save:
		explanation += ("\n\n" if not explanation.is_empty() else "") + level_talk.standing(PlayerCopy.from_canonical(str(verified.get("snapshot", {}).get("commit_reason", verified.get("error", PlayerCopy.RELAY_PREVIEW_9DDEE52F0B85))), online_session == null))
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
		var line := _label(PlayerCopy.SEND_ROOM_BUSY,17)
		card.add_child(line)
		if can_save: _held_save = [weakref(save), weakref(line)]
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
	var title: Label = controls._label(level_talk.standing(str(ending.line)), UiTokens.CARD_TITLE_SIZE)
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


## The talk about the stage this turn finishes is marked before the turn goes, however late that is confirmed. The last
## stage's is the ending's.
func _owe_stage_talk() -> void:
	if not level_talk.cues.active(): return
	var stage_id := str(review.get("stage_id", ""))
	if bool(sim.snapshot().get("complete", false)) and stage_id != str(definition.stages[-1].id):
		level_talk.owe_stage_talk(stage_id, str(review.get("recording_hash", "")))

func _accept() -> void:
	_owe_stage_talk()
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
			# The room moved on while this turn was played: it opens as it is now by itself.
			if journey.pending().get("error_code") in RoomRefreshFlow.MOVED_ON: await refresh_flow.manual(true)
			return
		turn_tries.close(slot)
		_forget_draft_reactions(slot)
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
		_forget_draft_reactions(slot)
		for whole: bool in [false, true]: FinishTimeLine.keep_solo(journey, chapter_key, hard_flow.on(), whole)
		EndReactionScreen.keep_solo(review)
		RunReactionStore.new().keep(str(review.get("recording_hash", "")), _review_track)
	_after_accept()


func _after_accept() -> void:
	level_talk.keep(str(review.get("recording_hash", "")), _review_said)
	if journey.chapter_complete():
		ending_flow.owe()
		# Solo, the stamp and the reward are kept before any talk: leaving during it loses neither.
		if online_session == null:
			StampBook.finished(chapter_key, _ending_due)
			if _ending_due: _claim_solo_finish()
	elif bool(sim.snapshot().get("complete", false)):
		_stage_talk = {"sim": sim, "checkpoint": checkpoint, "next": str(journey.checkpoint().get("checkpoint_hash", ""))}
	# The turn is saved or sent before anyone talks about it, so the friend never waits for that.
	if bool(sim.snapshot().get("complete", false)): level_talk.stage_over(str(review.get("stage_id", "")), _after_talk)
	else: _after_talk()

func _after_talk() -> void:
	_stage_talk = {}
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
		"caption": PlayerCopy.PEOPLE_PARTNER, "look": TurnLooks.shared().member(id)}
	person.merge(people_flow.friend_fields(id, _asked_partner))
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

## A kept stage heads the next turn's panel (room_page_flow.gd turn_news), as a saved turn does.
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
	_wait_behind_card(work)

func _wait_behind_card(work: Callable) -> void:
	mode = "turn_wait"
	_wait_then = work
	_wait_frames = 0
	# The world goes on and the ending follows: nothing to say about it. Nor after the turn that finished the level.
	if _saves_itself() or (journey != null and journey.chapter_complete() and not review.is_empty()):
		overlay.visible = false
		return
	var card := _card(PlayerCopy.LIGHTHOUSE_PREVIEW_DA74C3A728FC, "")
	# A title-only card: no empty body line under it.
	for line: Node in card.get_children():
		if line is Label and (line as Label).text.is_empty(): (line as Label).visible = false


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
	if not _continue_replay_context: _hush()
	_begin_run_reactions(false, recording, source)
	level_talk.replaying(recording)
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
	if run_replays.standing(): return
	if replay_pair_index >= 0:
		replay_pair_index += 1
		while replay_pair_index in _replay_skip: replay_pair_index += 1
		if replay_pair_index < _pairs().size():
			run_replays.go_to(replay_pair_index, true)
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
	var from: Dictionary = run_replays.start_of(pairs, replay_pair_index)
	if not from.has("start"):
		_show_error(str(from.error) if not str(from.error).is_empty() else PlayerCopy.RELAY_PREVIEW_ED3A094D0041)
		return
	var start: Dictionary = from.start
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
	if mode in ["replay", "paused"]: run_replays.playing(replay_pair_index)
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
	# Between two stages nothing runs until the next one is ready.
	running = not run_replays.standing()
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
	# A finale left for the lobby waits on Continue; a chapter finishing any other way holds nothing back.
	var held := _finale_held()
	if not held: _talk_waits = false
	# Each turn in the look it was played in, before a closing turn plays back as much as before the card.
	var pairs: Array = _pairs()
	if not pairs.is_empty(): _dress([pairs[-1].get("a"), pairs[-1].get("b")], true)
	# A room the friend finished while this screen had it open finished on this
	# visit too: their closing turn plays back first (when it can), then the
	# ending, as on the phone that played it.
	# Its own turn that was still sending when the room opened closed it: no playing it back as theirs.
	# Any other turn still sending then was earlier: the friend closed the room since.
	var unsent := online_session != null and not _unconfirmed_hash.is_empty()
	if not held and unsent and not _ending_due and not pairs.is_empty() and pairs[-1].get("b", {}).get("recording_hash") == _unconfirmed_hash:
		_note_own_finish()
	# Left while it was being watched, it is still to come when the room is opened again.
	elif not held and online_session != null and (_saw_unfinished or unsent or ending_flow.unwatched()) and not _ending_due and ending_flow.offered():
		_completion_live = true
		_ending_due = true
		ending_flow.owe()
		ending_flow.owe_turn()
		if _watch_turn(_closing_playback(), true): return
		ending_flow.owe_turn(false)
	# Due however it came (an own turn confirmed late on this screen too), so Back to the lobby holds it there.
	if _ending_due: ending_flow.owe()
	# A reopened chapter has no live simulation yet. Rebuild its final scene from
	# the verified recording chain before presenting the completion card.
	# Only a chapter finished on this visit (played, or its last turn watched as a
	# memory) sounds the flourish, not one reopened later.
	var finished_now := _completion_live
	if not pairs.is_empty() and _holds_final_turn(pairs[-1], sim) and _started_final_turn(pairs[-1]):
		finished_now = true
		# Right after Save turn the screen's simulation already stands at the end
		# of the accepted last turn, and the journey (or the room) holds its proven checkpoint.
		_scene_built = {}
		_present_stage_history(definition.stages[-1],journey.checkpoint())
		world.present(sim.snapshot(), true)
	elif not pairs.is_empty() and _take_final_scene(pairs[-1]):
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
	# Owed until it is over, so Back to the lobby holds it there and leaving keeps it.
	if level_talk.left_off(StampBook.waits(_room_id())): ending_flow.owe()
	if not _solo_replay_only: StampBook.finished(chapter_key, _ending_due, _room_id())
	# The reward is claimed before the ending, so closing the app during it loses nothing.
	if _ending_due: _claim_solo_finish()
	# A chapter finished just now plays its ending first, then its card.
	# One left in the middle of its ending or its closing talk plays both from the top.
	# What is said about the last stage comes first, for whoever did not see that stage end.
	if held or not (_ending_due or ending_flow.owed()): _draw_completed(finished_now and not held)
	else: level_talk.stage_over(str(definition.stages[-1].id), _start_finale.bind(finished_now))

## A scene with the talk before it in it plays that itself.
func _start_finale(finished_now: bool) -> void:
	if ending_flow.has_talk("before_ending"): _play_ending(finished_now)
	else: level_talk.before_ending(_play_ending.bind(finished_now))

func _play_ending(finished_now: bool) -> void:
	if not ending_flow.play_once(_finish_talk.bind(true)): _finish_talk(finished_now)

## The level's closing talk, then the finished chapter's card.
func _finish_talk(finished_now: bool) -> void:
	level_talk.closing(_finale_over.bind(finished_now))

## The finale has played: it is owed no more, and a redraw of the card plays none of it again.
func _finale_over(finished_now: bool) -> void:
	ending_flow.owe(false)
	_ending_due = false
	_saw_unfinished = false
	_unconfirmed_hash = ""
	_draw_completed(finished_now)

func _finale_held() -> bool:
	return _talk_waits and ending_flow.owed()

## Continue on the lobby of a finished chapter: the finale goes on from where it was due, the last stage's talk first.
func _go_on_to_finale() -> void:
	if mode != "complete" or not _finale_held(): return
	_talk_waits = false
	_leave_room_page()
	for child: Node in overlay.get_children():
		overlay.remove_child(child)
		child.queue_free()
	_show_completed()

## Android Back in a finale still owed: the finished chapter's page, the finale still to come (ending_flow.gd back).
func _hold_finale() -> void:
	_talk_waits = true
	_show_ready()

## A solo finish is claimed before either card (a Hard run's too), so its XP row fills in as soon as the answer is in.
func _claim_solo_finish() -> void:
	if online_session != null or _finish_claimed: return
	# Home is gone once the level is open, so the level's own account keeps and sends it.
	if not solo_finished.is_valid() and player_account() != null: solo_finished = player_host.note_solo_clear
	if not solo_finished.is_valid(): return
	_hand_solo_time()
	var kept: Variant = solo_finished.call(chapter_key.get_slice("@", 0), _finish_id, ability_turn.solo_catches())
	_finish_as_chapter = kept is String and str(kept).is_empty()
	_finish_claimed = not _finish_id.is_empty()

## The finished chapter's card (after its ending scene, when it has one).
func _draw_completed(finished_now: bool) -> void:
	if finished_now:
		if is_instance_valid(soundscape): soundscape.play_fixed_cue("flourish_chapter")
		soundscape.duck(Soundscape.CARD_DUCK)
	_claim_solo_finish()
	_add_stamp.call_deferred()
	_watch_if_asked.call_deferred()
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
		card = room_page.ordinary_card("", "")
		wide = ui.size.x >= 1100.0
		var lead: Container = card
		if wide:
			# Your friend and the heading share the top row.
			if online_session != null: _room_ready_panel.show_results()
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
		room_page.add_news(top, {"heading": _end_heading(), "sub": str(chapter.completion_text), "pollen": false})
		_add_finish_time(top)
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
		_add_finish_time(top)
	# The turn that finished the chapter earned here, with its first clear. A solo card has no friend to share columns with: its Pollen and XP rows take the whole width.
	_add_end_pollen(top, right)
	var rest: VBoxContainer = below if below != null else top
	_add_board_line(rest)
	EndReactionScreen.attach_completed(_end_reaction_context(), rest)
	if compact:
		_set_room_state("complete_panel")
		if wide:
			_room_ready_panel.footer.visible = true
			room_page.add_panel_actions(_room_ready_panel.footer, room_page.room_facts())
		else:
			room_page.add_panel_actions(card, room_page.room_facts())
		return
	_set_room_state("complete")
	room_page.add_room_actions(card, "complete", "turn", room_page.room_facts())
	room_page.add_chapter_letter(card)

## The lobby's line between turns: the level's time so far (presentation/finish_time_line.gd so_far). A turn still on its way is not counted yet.
func _add_stage_time(box: Container) -> void:
	if journey == null or _solo_replay_only or journey.chapter_complete() or redo_flow.replacing(): return
	if online_session != null and not journey.pending().is_empty(): return
	var line := FinishTimeLine.so_far(journey, chapter_key, online_session != null)
	if line != null: box.add_child(line)

## A finished card's time and how it compares (presentation/finish_time_line.gd): the pair's for a
## finished room; solo, the whole chapter's or (`whole` off) the newest kept stage's.
func _add_finish_time(box: Container, whole: bool = true) -> void:
	if journey == null or _solo_replay_only: return
	var line: Control = null
	if online_session == null: line = FinishTimeLine.solo(journey, chapter_key, hard_flow.on(), whole)
	elif whole and journey.has_method("snapshot"): line = FinishTimeLine.build(journey.snapshot(), chapter_key)
	if line != null: box.add_child(line)

## A finished friend room's place on its leaderboard (presentation/board_feedback_flow.gd line_for, which also posts the run).
func _add_board_line(box: Container) -> void:
	if online_session == null or not board_line.is_valid() or journey == null or not journey.has_method("snapshot"): return
	var line: Variant = board_line.call(journey.snapshot(), chapter_key)
	if line is Control: box.add_child(line)

## The end card's heading: a room says its friend carried the path on, a solo game says it is finished.
func _end_heading() -> String:
	return PlayerCopy.RELAY_PREVIEW_8D42D9E99BAF if online_session != null else PlayerCopy.SOLO_CHAPTER_DONE

## The finished chapter's Watch the ending: its scene again, then the card.
func _watch_ending() -> void:
	if mode == "complete": ending_flow.play(_draw_completed.bind(false))

## This screen's friend room, "" solo.
func _room_id() -> String:
	if online_session == null or journey == null or not journey.has_method("snapshot"): return ""
	return str(journey.snapshot().get("room_id", ""))

## Whether this visit's finish card has the level's new picture stamp beside it: once landed, it stays with the card.
var _stamp_here := false

## A card drawn again before the thump starts the landing over, so it is never lost half way.
func _add_stamp() -> void:
	if mode != "complete" or not is_instance_valid(overlay) or _solo_replay_only: return
	var landing := StampLanding.offer(overlay, chapter_key, title_font, bool(settings.get("reduced_motion", false)), soundscape, _stamp_here)
	if landing != null: landing.landed.connect(func() -> void: _stamp_here = true)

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
		if not pairs.is_empty(): job = Journey.final_scene_job_for(chapter_key, _simulation, definition, _proven_checkpoint(), pairs[-1])
	# A room is checked again from the top (it may have moved on meanwhile).
	if job.is_empty() or not _start_scene_job(job, _show_completed if online_session == null else _show_ready): return false
	# The world shows its first state only once the worker is done; its letters still fold with the scenery, as in play.
	world.lay_marks()
	return true

## Replays `job`'s turn (Journey.build_final_scene) on a worker behind the wait card, then `then`, which takes _scene_built.
## False when it cannot wait like that, and the caller does it here.
func _start_scene_job(job: Dictionary, then: Callable) -> bool:
	if _scene_thread != null or backgrounded or not is_processing(): return false
	# Joined by _poll_final_scene once it ends, or by the reaper after a leave.
	Reaper.ensure()
	var thread := Thread.new()
	if thread.start(Callable(Journey, "build_final_scene").bind(job)) != OK: return false
	_scene_thread = thread
	_wait_behind_card(then)
	return true

## Stands this screen on the final turn its worker replayed from the proven checkpoint before it; a card drawn again keeps it.
func _take_final_scene(last: Dictionary) -> bool:
	if _scene_built.get("ok", false) and (online_session == null or _holds_final_turn(last, _scene_built.simulation)):
		_final_scene = _scene_built.simulation
		_scene_built = {}
		sim = _final_scene
		return true
	return sim != null and sim == _final_scene and _holds_final_turn(last, sim)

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
	var proof: Variant = _proven_checkpoint().get("proof")
	if not proof is Dictionary: return online_session == null
	# By hash: a room's turn starts from the server's flat copy, and the proof holds it nested.
	var start := str(proof.get("checkpoint", {}).get("checkpoint_hash", ""))
	return not start.is_empty() and str(checkpoint.get("checkpoint_hash", "")) == start and Canonical.same(prior, OpenTurns.closing_memory(last).prior)

## The journey's checkpoint with its proof: an open turns room keeps checkpoint() flat (its turns by hash) and nests
## it again when asked.
func _proven_checkpoint() -> Dictionary:
	return journey.full_checkpoint() if journey.has_method("full_checkpoint") else journey.checkpoint()

func _holds_final_turn(last: Dictionary, simulation: RefCounted) -> bool:
	return simulation != null and str(simulation.get("error")).is_empty() and simulation.get("role") == "b" and Canonical.same(simulation.export_recording(), last.get("b", {})) and str(journey.checkpoint().get("next_stage_id", "x")).is_empty()

## Replays on a solo card (presentation/run_replay_flow.gd): the run just played, at once.
func _show_local_replays() -> void:
	if online_session == null: run_replays.play_own()

## Plays `pairs` from their first stage, passing over the ones in `skip` (removed parts).
func _watch_local_pairs(pairs: Array, skip: Array = []) -> void:
	_replay_collection = pairs.duplicate(true)
	_replay_skip.assign(skip)
	_play_replays()

## New room waits in a busy-tap gate, as Begin does, while the finished card's
## room read is out: a room cannot be made while the session is busy, and the
## tap used to land on an error card saying online play was unavailable.
var _new_room_gate: BusyTapGate
var _new_room_button: Button

## A tap still waiting keeps its label on the redrawn New room.
func _track_new_room_button(button: Button) -> void:
	_new_room_button = button
	if _new_room_gate != null: _new_room_gate.follow(button)

## The end card's Leaderboards: this level's board over the card (friends_flow.gd open_leaderboard_over).
func _open_leaderboard() -> void:
	# A tap proves the app is in front (see _play_replays).
	backgrounded = false
	var page: CanvasLayer = people_flow.open_leaderboard_over(self, chapter_key)
	if page != null: _board_page = page

## Whether the end card's leaderboard is open.
func _board_up() -> bool:
	return is_instance_valid(_board_page) and not _board_page.is_queued_for_deletion()

func _track_leaderboard_button(button: Button) -> void:
	OfflineHold.hold(button)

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
	play_chat.close_picker()
	if mode == "drowning":
		_end_drown_beat()
		return
	# A talk in the middle of a turn comes back with the turn, so that is kept as it stands too.
	if (mode == "play" or level_talk.in_turn()) and not _persist_draft():
		if level_talk.talking(): level_talk.abandon()
		return
	var previous := mode
	# An open throw aim waits under the pause, frozen, for Resume (_start_play).
	if ability_turn.throw_aiming(): controls.throw_aim.hold(true)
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
		# A finished room's closing turn has no turn of this player's behind it to try again.
		if not _watch.get("closing", false): card.add_child(_action_button("retry", _begin))
	elif previous == "replay":
		card.add_child(_action_button("resume", _resume_replay))
		_add_preview_retry(card, previous)
		_add_replay_photo_action(card)
	elif previous == LevelTalk.MODE:
		level_talk.pause()
		card.add_child(_action_button("resume", level_talk.resume))
	elif previous == LevelTalk.TAIL_MODE:
		card.add_child(_action_button("resume", level_talk.resume_tail))
	elif previous == "bloom":
		card.add_child(_action_button("resume", _resume_completion))
		_add_preview_retry(card, previous)
	else:
		card.add_child(_action_button("continue", _show_ready))
	controls.card_picture(_open_picture)
	_add_safety_flag()
	# Wherever the page offers Play last turn again (never in Hard), whatever was paused.
	if previous in ["play", "watch", "replay", "bloom"]: _add_redo_action(card, RoomActions.TURN_REDO_ACTIONS)
	# Back to the level's lobby (a replay's, to Replays), and the Home square straight Home.
	# Back is the first square on the title line, Home the second, then the title.
	_card_home()
	if _solo_replay_only:
		controls.card_back(_leave, PlayerCopy.CARD_BACK_REPLAYS)
	elif _has_lobby():
		controls.card_back(_to_lobby, PlayerCopy.CARD_BACK_LOBBY)
	# Last: the title centres on the full card width, with the squares (one or two) and any Report flag counted.
	controls.centre_card_title()

## A screen opened only to replay has no page of its level to go to.
func _has_lobby() -> bool:
	return not _solo_replay_only and not _solo_replay_context_error

## Back with nothing in motion (the pause card's square, Android Back, Escape): the pause card
## goes to the level's lobby, and every other page leaves.
func _back_out() -> void:
	if mode == "paused" and _has_lobby(): _to_lobby()
	else: _leave()

## The level's lobby is the page opening the level shows (_show_ready). The turn is kept as
## leaving keeps it, so a turn in progress waits there on Resume.
func _to_lobby() -> void:
	# A second tap on the card's square finds the lobby already up, and leaves nothing.
	if mode != "paused" or _leaving or not _keep_turn(false): return
	_talk_waits = true
	# A friend's closing turn left half watched is watched again before the ending.
	if _watch.get("closing", false):
		sim = _watch.live
		_ending_due = false
	level_talk.watch_over()
	level_talk.clear()
	# A talk or a scene still going is dropped with what was to follow it.
	if level_talk.talking(): level_talk.abandon()
	ending_flow.abandon()
	play_chat.chat().clear()
	_watch = {}
	_watch_state = {}
	review = {}
	_show_ready()

## Before a turn is left, for the lobby or for another screen. A turn being played again keeps
## the saved one. False when a room's draft could not be written: its card is up instead.
func _keep_turn(allow_unsaved: bool, home: bool = false) -> bool:
	if redo_flow.replacing(): journey.end_replace()
	if online_session != null and journey != null:
		var durable: bool = journey.finish_live_draft_save()
		if not allow_unsaved and not durable:
			_show_save_problem(journey.last_error, "play", home)
			return false
	return true

## From the pause card only: the world holds still and the turn's clock with it.
func _open_picture() -> void:
	if mode != "paused" or backgrounded or _picture_open(): return
	if not is_instance_valid(world) or _world_building:
		_toast(PlayerCopy.PICTURE_FAILED)
		return
	picture = PictureMode.new()
	picture.world = world
	picture.reduced_motion = bool(settings.get("reduced_motion", false))
	add_child(picture)

func _picture_open() -> bool:
	return is_instance_valid(picture) and picture.is_open()

## Closes picture mode if it is open; true when it did.
func _close_picture() -> bool:
	if not _picture_open(): return false
	picture.close()
	return true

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
	ability_turn.ability_level_restarted()
	ask_elder.level_restarted()
	_show_ready()


func _show_save_problem(message: String, after_retry: String, leave_home: bool = false) -> void:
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
	card.add_child(_action_button("leave_unsaved", func(): _leave(true, leave_home)))


## The duel this room was for ended under it (duels_flow.gd: your teammate gave up): nothing here counts any
## more, so the room closes into the duel's result.
var _duel_over := false
## Left by another screen's route (leave()), which goes somewhere of its own.
var _routed_away := false

func duel_ended(room_id: String) -> void:
	# A room already played to its end stays for its finale and card; Back leads to the result.
	if room_id.is_empty() or room_id != _room_id() or journey.chapter_complete(): return
	_duel_over = true
	_leave()

## This room's id when it is a duel's, else "".
func duel_room_id() -> String:
	return _room_id() if _duel_room() else ""

## This room's id when it is a duel's with nothing left to play, which Main follows with the duel itself; else "".
func finished_duel_room() -> String:
	if _routed_away or not _duel_room() or not (_duel_over or journey.chapter_complete()): return ""
	return _room_id()

## Leaves the room as Back does; true once it has left (false while a load,
## a world build or an unsaved turn keeps it here).
func leave() -> bool:
	# Set first: leaving tells Main at once. A refused leave routed nowhere.
	_routed_away = true
	_leave()
	_routed_away = _leaving
	return _leaving

func _leave(allow_unsaved: bool = false, home: bool = false) -> void:
	if _leaving:
		return
	if _journal_loader != null:
		# The worker owns the journal until joined; leave once it ends.
		_leave_after_load = true
		_leave_home = home
		_journal_loader.cancel()
		if is_instance_valid(_loading_label): _loading_label.text = PlayerCopy.LIGHTHOUSE_PREVIEW_28D04CCA22A1
		return
	if _world_building:
		# The world is whole within a moment; this screen leaves then.
		_leave_after_build = true
		_leave_home = home
		return
	# Back on the save-error card keeps it, solo or online: Leave unsaved and
	# Retry save are the only ways on from an unsaved turn.
	if not allow_unsaved and mode == "save_error": return
	if not _keep_turn(allow_unsaved, home): return
	_leaving = true
	leave_target = LeaveRoute.target(online_session != null, home, _solo_replay_only or _solo_replay_context_error)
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
		ScreenSwitch.to_home(get_tree(), leave_target)


func _exit_tree() -> void:
	# A search still running must not be joined while the screen is freed.
	run_replays.forget_older()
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


## Back pauses whatever is in motion. A replay held on its last picture for its faces
## (_hold_replay_end) is still the replay: it pauses too, never leaves.
func _back_pauses() -> bool:
	return running or mode == "replay" or mode in PAUSED_FROM

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(_redo_screen): return
	if event is InputEventKey and event.pressed and not event.echo:
		# Over the leaderboard Escape goes back in it, and no other key reaches the room.
		if _board_up():
			if event.physical_keycode == KEY_ESCAPE: BackLayers.close_top(self)
			return
		if event.physical_keycode == KEY_SPACE and mode == "play":
			if LowGravity.jumps(definition): _request_jump()
			else: _request_action()
		elif event.physical_keycode == KEY_E and mode == "play" and LowGravity.jumps(definition): _request_action()
		elif event.physical_keycode == KEY_ESCAPE:
			if _close_picture() or _photo_back(): return
			if mode in ["confirm_retry", RunReplayFlow.MODE]:
				if _retry_cancel.is_valid(): _retry_cancel.call()
			else: _pause() if _back_pauses() else _back_out()


func _process(delta: float) -> void:
	PlaybackPace.hold(world, mode == "paused")
	ability_turn.advance_ability_bursts(delta * PlaybackPace.of(world))
	if _controls_due: _finish_ready_due()
	_service_world_cover()
	_poll_prefetch()
	_poll_turn_check()
	run_replays.service()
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
	if is_instance_valid(world): world.set_process(not backgrounded and not ending_flow.playing() and mode in ["play", "watch", "replay", "bloom", "drowning", LevelTalk.MODE, LevelTalk.TAIL_MODE])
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
			else: level_talk.after_bubbles(_after_visible_wait.bind(_show_review))


## The completion bloom counts down toward the review, or a replay's end, from
## the goal's ring (after a wait, the wake comes first). A backgrounded bloom,
## or a replay's still waiting for its frames, holds still.
func completion_counting() -> bool:
	return mode == "bloom" and not backgrounded and not memory_wait.ring_pending() and not (_completion_is_replay and not _replay_ready())


## Safety, Redo requests and the leaderboard are opaque full-screen layers: the world behind
## them is not drawn. The 3D pass comes back when they close or this leaves.
var _world_covered := false

func _service_world_cover() -> void:
	var covered := is_instance_valid(_redo_screen) or _board_up()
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
	if (running and not backgrounded) or mode in ["play", "watch", "replay", "bloom", "drowning", LevelTalk.MODE, LevelTalk.TAIL_MODE, EndingFlow.MODE]: return Frames.ACTIVE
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
	if what == NOTIFICATION_WM_CLOSE_REQUEST and (is_instance_valid(_redo_screen) or is_instance_valid(_block_popup) or is_instance_valid(_report_popup) or _board_up()): return
	# Back closes what is open over the level first, never the level under it.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not BackLayers.reaches(self): return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		backgrounded = true
		# The phone may kill the app from here, also over an ending or a card that nothing pauses.
		_hand_solo_time()
		if is_instance_valid(soundscape):
			soundscape.set_backgrounded(true)
		if is_instance_valid(stick) and (running or mode in PAUSED_FROM):
			_pause()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		var was_backgrounded := backgrounded
		backgrounded = false
		if online_session != null and was_backgrounded:
			online_refresh_queued = true
		_watch_if_asked.call_deferred()
		if is_instance_valid(soundscape):
			soundscape.set_backgrounded(false)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and _photo_back(): return
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and ending_flow.back(): return
		_finish_ready_due()
		if is_instance_valid(stick):
			if mode in ["confirm_retry", RunReplayFlow.MODE]:
				if _retry_cancel.is_valid(): _retry_cancel.call()
			elif _back_pauses(): _pause()
			elif what == NOTIFICATION_WM_GO_BACK_REQUEST: _back_out()
			else: _leave()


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
## A card's Home square at its top left (ChapterControls.card_home): it goes Home from every
## card; Android Back goes to the page the player came from (services/leave_route.gd).
func _card_home() -> Button:
	return controls.card_home(_leave.bind(false, true))

## The room actions' way out on a card: the card's Home square, never a row.
func _add_card_home(_parent: Container, _id: String, _facts: Callable, _look: Dictionary) -> Button:
	_card_home()
	return null

func _add_safety_flag() -> void:
	if RoomActions.applies("safety", room_page.room_facts(), _room_state): controls.card_report(room_page.action_handler("safety"))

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

## The friends list a room card waited for arrived: the card offers Add friend now.
func _friends_arrived() -> void:
	refresh_flow.owe_redraw()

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

## The friend's turn watched and a fall's own beat are not explored, but what lands in them still sways the view.
func _view_runs() -> bool:
	return not backgrounded and mode in ["watch", "drowning"] and not controls.overlay.visible

func _camera_exploration_allowed(point: Vector2) -> bool:
	return not world.CameraExploration.ui_blocks(controls, point)

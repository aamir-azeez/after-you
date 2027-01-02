extends Node3D
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const SoloTally = preload("res://services/solo_tally.gd")
const Frames = preload("res://services/frame_policy.gd")
const SoloReplayLaunch = preload("res://services/solo_replay_launch.gd")
const DeletedStores = preload("res://services/deleted_identity_stores.gd")

const World = preload("res://presentation/island_world.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const HomeStage = preload("res://presentation/home_stage.gd")
const PictureMode = preload("res://presentation/picture_mode.gd")
const HomeKeepsakeLayer = preload("res://presentation/home_keepsake_layer.gd")
const ScreenSwitch = preload("res://services/screen_switch.gd")
const LeaveRoute = preload("res://services/leave_route.gd")
const HomeKeepsakes = preload("res://services/home_keepsakes.gd")
const ChapterCompletion = preload("res://presentation/chapter_completion.gd")
const StampBook = preload("res://services/stamp_book.gd")
const HomeKeepsakeStates = preload("res://services/home_keepsake_states.gd")
const StampPage = preload("res://presentation/stamp_book/stamp_page.gd")
const StampScene = preload("res://presentation/stamp_book/stamp_scene.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardModeView = preload("res://presentation/hard_mode_view.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const ActionButtons = preload("res://presentation/action_buttons.gd")
const ButtonTicks = preload("res://presentation/button_ticks.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const LocalSave = preload("res://services/local_save.gd")
const Typed = preload("res://services/typed_values.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Personality = preload("res://services/personality.gd")
## The online session (relay_online_session.gd and what it brings, about a tenth of
## the boot script bytes): asked of the loader's queue once Home shows, never with Home.
const RELAY_ONLINE := "res://services/relay_online_session.gd"
## The chapter screen, loaded when a chapter or room opens (behind its card),
## never with Home: it brings most of the chapter code with it.
const RELAY_PREVIEW := "res://relay_preview.gd"
const Purchases = preload("res://services/purchases.gd")
const StoreFlow = preload("res://presentation/store_flow.gd")
const AccountFlow = preload("res://presentation/account_flow.gd")
const ReplaysFlow = preload("res://presentation/replays_flow.gd")
const NotificationFlow = preload("res://presentation/notification_flow.gd")
const RedoHomeCard = preload("res://presentation/redo_home_card.gd")
const RoomHubFlow = preload("res://presentation/room_hub_flow.gd")
const FriendsFlow = preload("res://presentation/friends_flow.gd")
const DuelsFlow = preload("res://presentation/duels/duels_flow.gd")
const RelayLobbyFlow = preload("res://presentation/relay_lobby_flow.gd")
const SettingsFlow = preload("res://presentation/settings_flow.gd")
const ReportWarning = preload("res://services/report_warning.gd")
const ReportWarningCard = preload("res://presentation/report_warning_card.gd")
const ExpiredGames = preload("res://services/expired_games.gd")
const PlatformGamesFlow = preload("res://presentation/platform_games_flow.gd")
const IdentityCreate = preload("res://services/identity_create.gd")
const IdentityWait = preload("res://presentation/identity_wait.gd")
const DisplayNameFlow = preload("res://presentation/display_name_flow.gd")
const FirstOpeningFlow = preload("res://presentation/first_opening_flow.gd")
const LevelAccount = preload("res://presentation/level_account.gd")
const WardrobeFlow = preload("res://presentation/wardrobe_flow.gd")
const PollenPlayFlow = preload("res://presentation/pollen_play_flow.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const Records = preload("res://services/records.gd")
const RecordDownloads = preload("res://services/record_downloads.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const LevelMusicNotice = preload("res://presentation/level_music_notice.gd")
const PollenStoreFlow = preload("res://presentation/pollen_store_flow.gd")
const MenuBack = preload("res://presentation/menu_back.gd")
const BundleClaims = preload("res://services/bundle_claims.gd")
const JourneyFlow = preload("res://presentation/journey_flow.gd")
const PartnerFriends = preload("res://services/partner_friends.gd")
const RoomPartnerNames = preload("res://services/room_partner_names.gd")
const PollenClient = preload("res://services/pollen_client.gd")
const WaitingSaves = preload("res://services/waiting_saves.gd")
const PollenGrant = preload("res://services/pollen_grant.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const OwnProfile = preload("res://services/own_profile.gd")
const PollenGrantCard = preload("res://presentation/pollen_grant_card.gd")
# Fruits page and play.
const FruitsPageFlow = preload("res://presentation/fruits_page_flow.gd")
const FruitSpendFlow = preload("res://presentation/fruit_spend_flow.gd")
const FruitUnlockToasts = preload("res://presentation/fruit_unlock_toasts.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
# End of Fruits page and play.
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const StoreSupport = preload("res://services/store_support.gd")
const ServerSwitches = preload("res://services/server_switches.gd")
const TesterSwitches = preload("res://services/tester_switches.gd")
const Whistles = preload("res://services/whistles.gd")
const RecoveryDetails = preload("res://services/recovery_details.gd")
const Secrets = preload("res://services/secure_store.gd")
const Soundscape = preload("res://services/soundscape.gd")
const TurnNotifications = preload("res://services/turn_notifications.gd")
const HostingNotificationPreferences = preload("res://services/hosting_notification_preferences.gd")
const FriendPresence = preload("res://services/friend_presence.gd")
const FriendRoster = preload("res://services/friend_roster.gd")
const ChangeGate = preload("res://services/change_gate.gd")
const FriendsClient = preload("res://services/friends_client.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const DisplayNames = preload("res://services/display_names.gd")
const FriendRoomEventsClient = preload("res://services/friend_room_events_client.gd")
const RoomSharing = preload("res://services/room_sharing.gd")
const LiveConnection = preload("res://services/live_connection.gd")
const Connectivity = preload("res://services/connectivity.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const ConnectivityProbe = preload("res://services/connectivity_probe.gd")
const AbilityState = preload("res://services/ability_state.gd")
const CapabilitiesRefresh = preload("res://services/capabilities_refresh.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const ChapterThumbnailCatalog = preload("res://services/chapter_thumbnail_catalog.gd")
const RoomChapterTitle = preload("res://services/room_chapter_title.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const LeaderboardCelebration = preload("res://presentation/leaderboard_celebration.gd")
const LeaderboardPlacings = preload("res://services/leaderboard_placings.gd")
const LeaderboardRuns = preload("res://services/leaderboard_runs.gd")
const BoardFeedbackFlow = preload("res://presentation/board_feedback_flow.gd")
## Meta on the control that leaves a screen (see _mark_screen_back).
const SCREEN_BACK := &"screen_back"
const MODE_STAMPS := "stamp_book"
## The icon looks a card button can ask for (_button); no look is the plain one.
const BACK_LOOK := "back"
const DELETE_LOOK := "delete"
const Changelog = preload("res://services/changelog.gd")
const AwardLetter = preload("res://content/award_letter.gd")
const LetterView = preload("res://presentation/letter/letter_view.gd")
const WhatsNewCard = preload("res://presentation/whats_new_card.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const ThumbnailShelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const Toast = preload("res://presentation/toast.gd")
const ToastSpot = preload("res://presentation/toast_spot.gd")
const FriendPlayIcon = preload("res://presentation/friend_play_icon.gd")
const NotificationBridge = preload("res://services/turn_notification_bridge.gd")
const InviteLinkBridge = preload("res://services/invite_link_bridge.gd")
const InviteShare = preload("res://services/invite_share.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const AppStatus = preload("res://services/app_status.gd")
const ClientIdentity = preload("res://services/client_identity.gd")
const CloseX = preload("res://presentation/kit/close_x.gd")
const UpdateGate = preload("res://presentation/update_gate_screen.gd")
## An invite link waits at most this long for a safe moment and a ready identity.
const INVITE_LINK_TTL_MS := 600000
const INVITE_LINK_RETRY_MS := 15000
const INVITE_LINK_ATTEMPTS := 3
# Invite links open Friends by themselves only from these modes, and only when idle.
const INVITE_LINK_MODES := ["home", RoomHubFlow.MODE_ROOMS, FriendsFlow.MODE_FRIENDS]
## Screens a tapped notification may leave to open its room (Friends too, for a hosting alert).
const NOTIFICATION_ROUTE_MODES := ["home", RoomHubFlow.MODE_ROOMS, JourneyFlow.MODE_JOURNEY, ReplaysFlow.MODE_COLLECTION, RelayLobbyFlow.MODE_LOBBY]
const DeletedPhotos = preload("res://services/deleted_identity_photo_cleanup.gd")
## The save's note of a kept identity whose check could not reach the server: its player id.
const KEPT_IDENTITY_UNCHECKED := "kept_identity_unchecked"
const PhotoResumePrompt = preload("res://presentation/photo_resume_prompt.gd")
const NativeFiles = preload("res://services/native_files.gd")
const HistoryStore = preload("res://services/history_store.gd")
const BackupPlan = preload("res://services/backup_plan.gd")
const AuxiliaryContext = preload("res://services/auxiliary_room_context.gd")
const SharedReplays = preload("res://services/shared_replay_collection.gd")
const ChapterLoadingCard = preload("res://presentation/chapter_loading_card.gd")
const ProofWarmup = preload("res://services/journey_proof_warmup.gd")
const GlWarmup = preload("res://services/gl_warmup.gd")
const GraphicsSuggest = preload("res://services/graphics_suggest.gd")
const StartupTrace = preload("res://services/startup_trace.gd")
const WorldPrewarm = preload("res://services/world_prewarm.gd")
const ScenePrewarm = preload("res://services/scene_prewarm.gd")
## Screens Home opens on a tap, loaded then rather than at boot (services/lazy_scripts.gd),
## most likely first: the scene prewarm loads them on its worker once Home is idle.
const LAZY_SCREENS := [RELAY_PREVIEW, RoomHubFlow.ROOM_HUB_SCREEN_PATH, FriendsFlow.FRIENDS_SCREEN_PATH, DuelsFlow.DUELS_SCREEN_PATH,
	WardrobeFlow.PAGE_PATH, PollenStoreFlow.PAGE_PATH, PollenPlayFlow.PAGE_PATH, ReplaysFlow.SharedReplayLaunch.VIEW_PATH]
## What's new: this version's notes have not been opened since an update.
var _whats_new_unseen := false
var _whats_new_card: Control
## The one-time award letter over Home while it is open (_service_award_letter).
var _award_letter: Control
var _whats_new_card_mode := ""
## Home looks once more for a monthly Pollen card to show (presentation/pollen_grant_card.gd).
## Set by tests; the app itself looks whenever the grant store's revision moves.
var grant_card_check := false
## The grant store, its revision and the identity epoch Home last looked at: whichever
## wallet read keeps a new instalment (the Pollen flush, the Wardrobe's read), or
## another player signing in, Home looks once it is free.
var _grant_card_seen: Array = [null, -1, -1]
## The leaderboard celebration Home opened, while it is up.
var _home_celebration: Control
## Tests set this to see a link instead of opening the browser.
var external_link_opener: Callable
var _bounded_card_scroll: ScrollContainer
var _bounded_card_stack: VBoxContainer
## The card an open of a chapter waits behind; one open at a time.
var _chapter_opening: CanvasLayer
## Proves saved solo journeys on a worker while Home is idle.
var _proof_warmup: Node
## Compiles the chapters' GL programs offscreen while Home is idle, once per install.
var _gl_warmup: Node
var _world_prewarm: Node
var _scene_prewarm: Node
const Safety = preload("res://services/safety_client.gd")
const SafetyScreen = preload("res://presentation/safety_screen.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const HomeMenu = preload("res://presentation/home_menu.gd")
const HomeDots = preload("res://presentation/home_dots.gd")
const UnreadMarks = preload("res://services/unread_marks.gd")
const UnreadDot = preload("res://presentation/kit/unread_dot.gd")
const INK := UiTokens.INK
const CREAM := UiTokens.CREAM
const MINT := UiTokens.MINT
const MUTED := UiTokens.MUTED
const GOLD := Color("f1c48a")
enum IdentityReadState { UNCHECKED, LOADING, MISSING, LOADED, FAILED, RECOVERY_PENDING }

var world: Node3D
var _suspended_world_id := 0
## True while Friends or the room hub covers the whole screen: the Home world
## behind them is neither drawn nor run (_service_world_cover).
var _world_covered := false
var _world_was_processing := false
var saves := LocalSave.new()
var home_keepsakes := HomeKeepsakes.new()
var home_stage_view: Control
## Home's menu while Home is up (presentation/home_menu.gd), for its Wardrobe row and Pollen chip.
var home_menu_view: Control
## Picture mode while it is open over Home.
var picture: CanvasLayer
var _keepsake_poll := 0.0
## The frame Home last asked for its keepsake sources to be checked again, or
## -1; the check runs on a later frame (see _show_home).
var _keepsakes_reconcile_frame := -1
var _keepsake_identity: Dictionary = {}
## The Hard marks file's change time and the together Hard switch Home last saw.
var _home_hard_stamp: Array = []
var _home_keepsake_stamp: Array = []
var api: Node
var purchases: Node
var secrets: Node
var soundscape: Node
var config: Dictionary={}
var shared_replays: RefCounted
var friends_client: RefCounted
var friend_nicknames: RefCounted = FriendNicknames.new()
var friend_room_events: RefCounted
var friend_share_target: Dictionary = {}
## Sharing the hosted room with friends and the hosting alert it owes.
var room_sharing: RoomSharing = _host_room_sharing()
## The live socket; the room page, hub and Friends read on its hints.
var live_connection: LiveConnection = _host_live_connection()
var shared_replay_child: Node3D
var photo_transfer_child: Node
var ui: Control
var overlay: Control
var overlay_shade: ColorRect
## The pop-up (presentation/toast.gd), above every screen.
var toast: Toast
var title_font: Font=preload("res://assets/fonts/fredoka.ttf")
var body_font: Font=preload("res://assets/fonts/nunito.ttf")
var mode := "home":
	set(value):
		if mode==ReplaysFlow.MODE_COLLECTION and value!=ReplaysFlow.MODE_COLLECTION:
			replays_flow.cancel_solo_collection_scan()
		var changed := mode!=value
		mode=value
		# Picture mode is Home's alone: every screen Main opens (a pop-up's View, a link, an alert) changes the mode.
		if changed and value!="home": _close_picture()
		if changed: ToastSpot.changed()
		# Home's chosen record plays on Home and in menus by its two switches (services/records.gd).
		if changed and is_instance_valid(soundscape) and soundscape.has_method("refresh_music"): soundscape.refresh_music()
var _retry_cancel: Callable
var identity_request := ""
var recovery_read_request := ""
var pending_recovery: Dictionary = {}
## A saved recovery request was found but is not one the server could accept
## (malformed or from an older format). Settings offers to remove it.
var pending_recovery_unusable := false
## The saved recovery request could not be read this time, so one may still
## wait in storage unseen. No new recovery may start (it would overwrite that
## request) until a read finds it or definitively finds none.
var recovery_read_failed := false
var capture_path := ""
var capture_frames := 0
var ui_theme: Theme
var identity_loading := false
var identity_read_state := IdentityReadState.UNCHECKED
var identity_busy := false
var identity_data: Dictionary = {}
var secret_results: Dictionary = {}
## The store, paywall, purchase and restore flow, with its state.
## Built with Main itself, so harnesses that replace _ready still have it.
var store_flow: StoreFlow = _host_store_flow()
## Account & recovery, identity recovery and deleted-identity cleanup, with their state.
var account_flow: AccountFlow = _host_account_flow()
## Your replays, Shared replays, replay launches and finished-room replay saves, with their state.
var replays_flow: ReplaysFlow = _host_replays_flow()
## Notification settings, alerts while the app is open and opening a tapped alert, with their state.
var notification_flow: NotificationFlow = _host_notification_flow()
## Home's card for a friend's redo request (presentation/redo_home_card.gd).
var redo_home_card := RedoHomeCard.new(self)
var identity_wait := IdentityWait.new(self)
## Play with a friend: the room hub, its taps and its rooms list, with their state.
var room_hub_flow: RoomHubFlow = _host_room_hub_flow()
## Friends: its screen and its Leave, Host, Return and Join taps.
var friends_flow: FriendsFlow = _host_friends_flow()
## Duels: the lobby, its pages and Play into a duel's room.
var duels_flow: DuelsFlow = _host_duels_flow()
## The chapter room lobby: checking rooms, its progress card and its create, join, retry and open steps.
var relay_lobby_flow: RelayLobbyFlow = _host_relay_lobby_flow()
## Settings: one page of categories, and a licence's text.
var settings_flow: SettingsFlow = _host_settings_flow()
## The leaderboard line after a together run and the board watch on Home.
var board_feedback: RefCounted = BoardFeedbackFlow.new(self)
## Play Games / Game Center: Settings' row, the progress choice and Main's side of PlatformGames.
var platform_games_flow: PlatformGamesFlow = _host_platform_games_flow()
## Display names: the first-run prompt, the prompt from Friends and the Friends header chip.
var display_name_flow: DisplayNameFlow = _host_display_name_flow()
## The menu screens' one back history (_make_menu_back), made before the flows that use it.
var menu_back: MenuBack = _make_menu_back()
## The Wardrobe: buying and wearing pip cosmetics with Pollen, opened from Settings.
var wardrobe_flow: WardrobeFlow = _host_wardrobe_flow()
## Pollen from play and Home's Pollen chip (presentation/pollen_play_flow.gd).
var pollen_play_flow: PollenPlayFlow = _host_pollen_play_flow()
## The Pollen store (presentation/pollen_store_flow.gd), opened from the Wardrobe.
var pollen_store_flow: PollenStoreFlow = _host_pollen_store_flow()
# Fruits page and play: Sunshine and Fruits into Pollen (presentation/fruit_spend_flow.gd),
# the Fruits page (presentation/fruits_page_flow.gd) and the goals' toasts (presentation/fruit_unlock_toasts.gd).
var fruit_spend_flow: FruitSpendFlow = _host_fruit_spend_flow()
var fruits_page_flow: FruitsPageFlow = _host_fruits_page_flow()
var fruit_unlock_toasts: FruitUnlockToasts = _host_fruit_unlock_toasts()
# End of Fruits page and play.
## Play Solo: the Chapters page and which chapter a card opens.
var journey_flow: JourneyFlow = _host_journey_flow()
## A brand new player's first opening, before Home.
var first_opening := FirstOpeningFlow.new(self)
## Adding a room partner as a friend (the room list's menu).
var partner_friends: RefCounted = PartnerFriends.new(_names_scope, _friends_client)
## Sends Pollen claims that wait and reads the wallet when this phone has none
## (services/pollen_client.gd): when the server's capabilities are read, and on resume.
var pollen_client: RefCounted
## The launch and resume capabilities read Home's server-backed rows hang on (services/capabilities_refresh.gd).
var capabilities_refresh: CapabilitiesRefresh
var store_view_generation := 0
var identity_restart_required := false
var application_backgrounded := false
var lifecycle_generation := 0
var relay_session: RefCounted
## The online session's script once loaded (_relay_online_script).
var _relay_online: Script
var relay_child: Node3D
var relay_identity_epoch := 0
var deleted_identity_owner := ""
var safety_screen: CanvasLayer
var safety_return := "settings"
## Home prompt for a turn photo that After You closed under (photo_resume_prompt.gd).
var photo_resume_prompt: Node
var _photo_resume_checked := false
## Set once the player is anywhere but Home this session (a room, a card's button, any
## screen): from then on a waiting photo only asks on Home.
var _photo_resume_left_home := false
var turn_notifications: Node
var hosting_notification_preferences := HostingNotificationPreferences.new()
var friend_presence: Node
var invite_link_bridge: Node
## Native inbox override for tests; production uses the native plugin.
var invite_link_native: Object
## Native photo service override for tests; null uses the native plugin.
var photo_native: Object
## In-memory only: one validated friend ID from an invite link, never persisted or auto-added.
var invite_link_pending := ""
var invite_link_expires_ms := 0
var invite_link_retry_ms := 0
var invite_link_attempts := 0
var invite_link_busy := false
var invite_link_notice := false
## Home invite share outputs; empty uses the system share sheet and clipboard fallback.
var invite_share_text: Callable
var invite_clipboard_copy: Callable
## Required-update check (services/app_status.gd). Its answer is kept in memory only.
var app_status: Node
## "Play Solo" on the update screen: Home stops showing it for this session, while
## online features still do.
var update_gate_dismissed := false
## Opens the Update button's store page; empty uses OS.shell_open. Tests replace it.
var update_gate_open_url: Callable

func _init() -> void:
	# main.tscn, its scripts and this node are loaded (services/startup_trace.gd).
	StartupTrace.mark("main_loaded")
	# Home's keepsake builders load on the loader's queue while Main starts (home_keepsake_layer.gd).
	HomeKeepsakeLayer.prefetch_builders()

func _ready() -> void:
	var heading := FontVariation.new()
	heading.base_font=title_font
	heading.variation_opentype={TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	title_font=heading
	var body := FontVariation.new()
	body.base_font=body_font
	body.variation_opentype={TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	body_font=body
	# A replay open that never reached its chapter leaves nothing behind.
	SoloReplayLaunch.discard()
	# Account deletion's store clears that a failed write or a closed app left
	# unfinished go again; one file check when none wait.
	DeletedStores.new().resume(friend_nicknames)
	saves.load_data()
	saves.start_fresh_if_unreadable()
	saves.settle_settings()
	# Kept hard runs name their friend as this phone names them now.
	HardModeView.friend_name = _friend_display_name
	_decide_whats_new()
	StartupTrace.mark("saves")
	home_keepsakes.load_data()
	home_keepsakes.activate()
	first_opening.decide()
	StartupTrace.mark("keepsakes")
	if soundscape==null:
		soundscape=Soundscape.new()
	# Configure before entering the tree: saved mute must also mute startup.
	soundscape.configure(saves.data.settings)
	soundscape.record_source=Records.equipped_music
	soundscape.screen_is_home=func() -> bool: return mode=="home"
	add_child(soundscape)
	# Every button in the app ticks on a press, from one hook that outlives scene changes.
	ButtonTicks.install(get_tree())
	var loaded_config: Variant=LocalSave.parse_json(FileAccess.get_file_as_string("res://app_config.json"))
	config=loaded_config if loaded_config is Dictionary else {}
	api=RoomsApi.new()
	api.base_url=str(config.get("api_base_url",""))
	api.personality_source=func() -> String: return Personality.own(saves.data.settings)
	add_child(api)
	# Every answer, or none, tells the app whether the server is reached (services/connectivity.gd).
	api.connectivity=Connectivity.shared()
	# Greyed buttons say why on a tap through the toast (presentation/offline_hold.gd).
	OfflineHold.say_default=_toast
	var probe := ConnectivityProbe.new()
	probe.base_url=api.base_url
	probe.configured=api.configured()
	add_child(probe,false,Node.INTERNAL_MODE_BACK)
	capabilities_refresh=CapabilitiesRefresh.new()
	capabilities_refresh.read=_read_capabilities_now
	capabilities_refresh.may_read=_capabilities_read_allowed
	add_child(capabilities_refresh,false,Node.INTERNAL_MODE_BACK)
	# Each answer, or a run of failures, redraws Home's rows that wait on it.
	capabilities_refresh.changed.connect(_refresh_home_pollen)
	capabilities_refresh.changed.connect(send_unsent_turns)
	pollen_client=PollenClient.new(api,_names_scope)
	DisplayNames.shared().scope_source=_names_scope
	WaitingSaves.ensure(get_tree())
	# The player's own look follows the signed-in player (services/own_look.gd).
	Wardrobe.shared().scope_source=_names_scope
	# The unread dots follow the signed-in player (and the Reduce motion setting, in _apply_settings), and Home redraws them on any change.
	UnreadMarks.shared().scope_source=_names_scope
	UnreadMarks.shared().changed.connect(_refresh_home_dots)
	# On iPhone, whether the server takes App Store purchases follows the signed-in player (services/store_support.gd).
	StoreSupport.shared().scope_source=_names_scope
	# A tester's own switches follow the signed-in player too, and hear the keepsakes and Hard
	# plays gameplay records, for a fresh view (services/tester_switches.gd).
	TesterSwitches.shared().scope_source=_names_scope
	# So do the whistles blown here and the hints they paid for (services/whistles.gd).
	Whistles.shared().scope_source=_names_scope
	HomeKeepsakes.award_observer=TesterSwitches.shared().note_award
	HomeKeepsakes.unlock_observer=func(_ids: Array) -> void: soundscape.play_fixed_cue("flourish_keepsake")
	HardMode.record_observer=TesterSwitches.shared().note_hard
	# Home's Wardrobe row and Pollen chip follow the server's wardrobe capability and the player's look.
	Wardrobe.shared().changed.connect(_refresh_home_wardrobe)
	# Wearing or taking off an ability changes the back item the same pips show (services/own_look.gd), so it refreshes them too.
	AbilityState.shared().changed.connect(func(_server: String, _owner: String) -> void: _refresh_home_wardrobe())
	Wardrobe.shared().changed.connect(soundscape.refresh_music)
	# Bundle purchases whose claim got no answer go again with each flush (services/bundle_claims.gd).
	BundleClaims.shared().connect_to(api,_names_scope)
	pollen_client.bundle_claims=BundleClaims.shared()
	pollen_client.solo_levels=home_keepsakes.solo_finished_levels
	# Only a phone with Full Journey reads the wallet for the monthly grant (any wallet read may bring a card: _service_grant_card).
	pollen_client.subscribed=_full_journey_access
	pollen_client.purchasing=func() -> bool: return store_flow != null and store_flow.store_action_pending
	# An item bloom's item is owned at once in the wardrobe.
	Wardrobe.shared().follow_drops(PollenWallet.shared().item_dropped)
	_start_downloads()
	# A wallet read that lands while Home shows updates its chip (the gain shows then).
	# Every capabilities read with Pollen on ends in a flush, so the Wardrobe row follows it too.
	pollen_client.settled.connect(_refresh_home_pollen)
	# A pack claim or a Fruit spend changes only the kept Fruits: Home's chip follows them too.
	FruitWallet.shared().changed.connect(func(_server: String, _owner: String) -> void: _refresh_home_pollen())
	# A look put on offline goes with the next flush too (presentation/wardrobe_flow.gd sync_pending).
	pollen_client.settled.connect(func() -> void: wardrobe_flow.sync_pending())
	# Offline and back: the Wardrobe sends what was put on meanwhile, and Home's row follows what it can show.
	Connectivity.shared().changed.connect(_connectivity_changed)
	# Home's Duels row follows the server's public switches as each answer lands (services/server_switches.gd).
	ServerSwitches.shared().changed.connect(_refresh_home_switches)
	# Only a phone with the synced native write that passes its startup check tells
	# the server it keeps room attempts; every other build keeps today's behaviour.
	if NativeFiles.durable_available(): RoomsApi.history_supported = HistoryStore.new().self_test()
	# Keep presence independent of gameplay and alive across solo chapter scenes.
	# Offline/headless builds create no singleton or network work.
	if friend_presence == null and api.configured(): friend_presence = FriendPresence.shared(get_tree())
	if is_instance_valid(friend_presence):
		friend_presence.set_enabled(bool(saves.data.settings.get("share_online_status", true)))
	purchases=Purchases.new()
	add_child(purchases)
	purchases.completed.connect(store_flow.purchase_completed)
	purchases.failed.connect(store_flow.purchase_failed)
	purchases.customer_info_changed.connect(_customer_info_changed)
	secrets=Secrets.new()
	add_child(secrets)
	secrets.completed.connect(_secret_completed)
	secrets.failed.connect(_secret_failed)
	StartupTrace.mark("services")
	_setup_turn_notifications()
	_setup_invite_links()
	_proof_warmup = ProofWarmup.new()
	_proof_warmup.idle = func() -> bool: return mode == "home" and not application_backgrounded and not is_instance_valid(relay_child) and not is_instance_valid(_chapter_opening)
	add_child(_proof_warmup)
	_gl_warmup = GlWarmup.new()
	_gl_warmup.settings = func() -> Dictionary: return saves.data.settings
	_gl_warmup.next_chapter = journey_flow.next_solo_chapter
	_gl_warmup.idle = func() -> bool: return mode in ["home", JourneyFlow.MODE_JOURNEY] and not application_backgrounded and not is_instance_valid(relay_child) and not is_instance_valid(_chapter_opening)
	add_child(_gl_warmup)
	_suggest_graphics()
	# The chapter screen scripts Home never loads, on a worker once Home has
	# settled (services/scene_prewarm.gd).
	_scene_prewarm = ScenePrewarm.new()
	_scene_prewarm.chapters = journey_flow.openable_chapters
	_scene_prewarm.screens = LAZY_SCREENS
	_scene_prewarm.idle = func() -> bool: return mode in ["home", JourneyFlow.MODE_JOURNEY] and not application_backgrounded and not is_instance_valid(relay_child) and not is_instance_valid(_chapter_opening) and _keepsakes_reconcile_frame < 0 and not _home_settling() and not (is_instance_valid(_gl_warmup) and _gl_warmup.running())
	add_child(_scene_prewarm)
	# Heavy chapter worlds, built unseen once Home has settled and nothing
	# else warms (services/world_prewarm.gd).
	_world_prewarm = WorldPrewarm.new()
	_world_prewarm.settings = func() -> Dictionary: return saves.data.settings
	_world_prewarm.chapters = journey_flow.openable_chapters
	_world_prewarm.away = func() -> bool: return is_instance_valid(relay_child) or is_instance_valid(shared_replay_child)
	_world_prewarm.idle = func() -> bool: return mode in ["home", JourneyFlow.MODE_JOURNEY] and not application_backgrounded and not is_instance_valid(relay_child) and not is_instance_valid(_chapter_opening) and _keepsakes_reconcile_frame < 0 and not _home_settling() and not (is_instance_valid(_gl_warmup) and _gl_warmup.running()) and not (is_instance_valid(_scene_prewarm) and _scene_prewarm.running())
	add_child(_world_prewarm)
	var thumbnails := ThumbnailShelf.new()
	thumbnails.idle = func() -> bool: return mode == "home" and not application_backgrounded and not is_instance_valid(relay_child) and not is_instance_valid(_chapter_opening)
	thumbnails.paused = func() -> bool: return application_backgrounded or is_instance_valid(_chapter_opening)
	thumbnails.playing = func() -> bool: return is_instance_valid(relay_child) or is_instance_valid(shared_replay_child)
	thumbnails.warm_paths = journey_flow.thumbnail_paths
	add_child(thumbnails)
	StartupTrace.mark("warmers")
	world=World.new()
	add_child(world)
	_sync_world_processing()
	world.footstep.connect(func(spirit: String, surface: String):
		if mode=="home": soundscape.play_footstep(spirit, surface))
	world.hopped.connect(func(spirit: String, kind: String):
		if mode=="home": soundscape.play_hop(spirit, kind))
	world.teetered.connect(func(_spirit: String):
		if mode=="home": soundscape.play_fixed_cue("spirit_teeter"))
	world.reunion.connect(func():
		if mode=="home": soundscape.play_reunion())
	soundscape.listen_to(world,"home")
	world.big_change_haptic = func(ms: int, amplitude: float):
		if mode=="home": soundscape.haptic(ms, amplitude)
	world.load_level(HomeLayout.LEVEL)
	world.present(HomeLayout.opening(),true)
	StartupTrace.mark("home_world")
	_build_theme()
	# Before any list exists: lists wait for a finger's slop before scrolling.
	TouchInput.install(get_viewport())
	_build_ui()
	StartupTrace.mark("ui")
	SafeArea.watch(self,_refresh_safe_area)
	_refresh_safe_area()
	_refresh_safe_area.call_deferred()
	_apply_settings()
	_show_home()
	StartupTrace.mark("home_shown")
	# Then the online session, which the capabilities read soon after: asked any earlier, its
	# load holds the one loader while Home's own loads wait for it (startup-ab: +1 s to home_shown).
	if DisplayServer.get_name() != "headless": LazyScripts.request(RELAY_ONLINE)
	# Home shows at once; the update screen replaces it if the answer says so.
	app_status = AppStatus.new()
	app_status.base_url = api.base_url
	app_status.configured = api.configured()
	app_status.connectivity = Connectivity.shared()
	add_child(app_status)
	if api.has_signal("update_required"): api.update_required.connect(_on_update_required)
	if api.has_signal("platform_required"): api.platform_required.connect(platform_games_flow.server_refused)
	_check_app_status()
	if not saves.last_error.is_empty():
		_news(saves.last_error)
	if secrets.is_available():
		_load_saved_identity()
	# Back from a solo chapter opens the list it started from (services/leave_route.gd).
	# After the account read starts: Together waits for it and redraws when it ends.
	match ScreenSwitch.take_arrival():
		LeaveRoute.JOURNEY: journey_flow.show_journey()
		LeaveRoute.REPLAYS: replays_flow.show_after_replay()
	platform_games_flow.attach()
	ReportWarning.listener = func(owner: String, warned_at: int) -> void: ReportWarningCard.show_over(ui, owner, warned_at)
	ExpiredGames.listener = _show_expired_game
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_path=arg.trim_prefix("--capture=")
	get_tree().auto_accept_quit=false
	StartupTrace.mark("ready_end")
	StartupTrace.finish(get_tree())

func _build_theme() -> void:
	ui_theme=Theme.new()
	ui_theme.default_font=body_font
	ui_theme.default_font_size=20
	ui_theme.set_color("font_color","Label",CREAM)
	ui_theme.set_color("font_color","Button",INK)
	ui_theme.set_color("font_hover_color","Button",INK)
	ui_theme.set_color("font_pressed_color","Button",INK)
	ui_theme.set_color("font_hover_pressed_color","Button",INK)
	ui_theme.set_color("font_disabled_color","Button",Color("71867b"))
	ui_theme.set_stylebox("normal","Button",_style(CREAM,16))
	ui_theme.set_stylebox("hover","Button",_style(Color("ffffff"),16))
	ui_theme.set_stylebox("pressed","Button",_style(MINT,16))
	ui_theme.set_stylebox("hover_pressed","Button",_style(MINT.lightened(0.08),16))
	ui_theme.set_stylebox("disabled","Button",_style(Color("3e5e55"),16))
	ui_theme.set_stylebox("focus","Button",_style(Color(0,0,0,0),16,MINT))
	ui_theme.set_stylebox("normal","LineEdit",_style(Color("254b45"),12,Color("4e7064")))
	ui_theme.set_color("font_color","LineEdit",CREAM)
	ui_theme.set_color("font_placeholder_color","LineEdit",MUTED)

func _style(color: Color, radius: int=16, border: Color=Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1 if border.a>0 else 0)
	style.border_color=border
	style.content_margin_left=20
	style.content_margin_right=20
	style.content_margin_top=12
	style.content_margin_bottom=12
	return style

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui=Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.theme=ui_theme
	layer.add_child(ui)
	overlay=Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	# A card over Home keeps the mode, and picture mode closes for it too.
	ui.child_entered_tree.connect(func(_card: Node) -> void: _close_picture())
	toast=Toast.new()
	toast.theme=ui_theme
	toast.reduced_motion=func() -> bool: return bool(saves.data.settings.get("reduced_motion",false))
	InGameModal.reduced_motion=func() -> bool: return bool(saves.data.settings.get("reduced_motion",false))
	add_child(toast)
	ToastSpot.set_free_part(get_viewport(),_home_island_area)

func _refresh_safe_area() -> void:
	if not is_instance_valid(ui):
		return
	TouchInput.install(get_viewport())
	_apply_safe_area(SafeArea.rect(get_viewport()))

func _apply_safe_area(safe: Rect2) -> void:
	SafeArea.inset(ui,safe)
	_layout_bounded_card.call_deferred()

func _label(text: String, font_size: int=20, color: Color=CREAM, title: bool=false) -> Label:
	var label := Label.new()
	label.text=text
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	if title:
		label.add_theme_font_override("font",title_font)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return label

func _action_button(action_id: String, callback: Callable) -> Button:
	var button := ActionButtons.create(action_id,callback)
	button.custom_minimum_size.y=54
	# A card's Back is its way back for Android Back too.
	if action_id == "back": _mark_screen_back(button)
	return button

func _button(text: String, callback: Callable, primary: bool=true, look: String="") -> Button:
	var button := Button.new()
	button.text=text
	button.custom_minimum_size=Vector2(0,54)
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	# No callback: the caller connects one that needs the button itself.
	if callback.is_valid(): button.pressed.connect(callback)
	if look == BACK_LOOK:
		ControlTheme.danger(button,preload("res://assets/ui/back.svg"))
	elif look == DELETE_LOOK:
		ControlTheme.danger(button,preload("res://assets/ui/social/trash.svg"))
	elif not primary:
		button.add_theme_stylebox_override("normal",_style(Color("254b45"),14,Color("54766a")))
		button.add_theme_color_override("font_color",CREAM)
	button.focus_mode=Control.FOCUS_ALL
	return button

## Marks the control that leaves the current screen. Android Back presses it
## on a screen with no rule of its own, so Back and the on-screen control agree.
static func _mark_screen_back(button: Button) -> Button:
	button.set_meta(SCREEN_BACK, true)
	return button

## A button that leaves the current screen, marked for Android Back.
func _back_button(text: String, callback: Callable, primary: bool=true, look: String="") -> Button:
	return _mark_screen_back(_button(text,callback,primary,look))

## Android Back where no screen rule applies: the screen's own marked way back
## is pressed. A screen with none (Home) stays as it is, and a chapter being
## opened keeps its loading card.
func _back_on_screen() -> void:
	if is_instance_valid(_chapter_opening): return
	for node: Node in overlay.find_children("*","Button",true,false):
		var button := node as Button
		if button.has_meta(SCREEN_BACK) and button.is_visible_in_tree() and not button.disabled and not button.is_queued_for_deletion():
			button.pressed.emit()
			return

## The topmost card open over the screen (InGameModal, or a leaderboard
## celebration), or null.
func _top_modal() -> Node:
	for index in range(ui.get_child_count()-1,-1,-1):
		var child := ui.get_child(index)
		if (child.get_script() == InGameModal or child.is_in_group(LeaderboardCelebration.GROUP)) and not child.is_queued_for_deletion(): return child
	return null

func _list_button(text: String, callback: Callable, primary: bool=true) -> Button:
	var button := _button(text,callback,primary)
	# Let the scroll container receive a drag that starts on a row. Its built-in
	# scroll notification cancels the pending tap once the gesture starts moving.
	button.mouse_filter=Control.MOUSE_FILTER_PASS
	return button

func _fit_icon_button(button: Button) -> void:
	# Text-button padding would squeeze a 48px icon target down to a few pixels.
	for state: String in ["normal","hover","pressed","disabled"]:
		var source := button.get_theme_stylebox(state) if button.has_theme_stylebox_override(state) else ui.theme.get_stylebox(state,"Button")
		var style := source.duplicate() as StyleBox
		for edge: String in ["left","top","right","bottom"]: style.set("content_margin_"+edge,8)
		button.add_theme_stylebox_override(state,style)
	button.add_theme_color_override("icon_normal_color",CREAM)
	button.add_theme_color_override("icon_hover_color",INK)
	button.add_theme_color_override("icon_pressed_color",INK)
	button.add_theme_color_override("icon_disabled_color",MUTED)

func _clear_overlay() -> void:
	_close_picture()
	room_hub_flow.release()
	store_view_generation += 1
	_bounded_card_scroll=null
	_bounded_card_stack=null
	overlay_shade=null
	for child in overlay.get_children():
		overlay.remove_child(child)
		child.queue_free()
	overlay.visible=true

## Home's look at the stamp book: whether it is there yet, from the marks Home's keepsakes read.
func _refresh_stamp_button() -> void:
	if not StampBook.on() or not is_instance_valid(home_menu_view) or not home_menu_view.is_inside_tree(): return
	StampBook.sync(_cleared_levels())
	if home_menu_view.show_stamps(StampBook.is_open()) and is_instance_valid(home_stage_view): home_stage_view.set_header_actions(home_menu_view.header_actions())
	_offer_stamp_book.call_deferred()

## The first time Home has the book it opens by itself, for the talk that goes with it.
func _offer_stamp_book() -> void:
	if mode != "home" or application_backgrounded or _top_modal() != null or StampScene.new().waiting().is_empty(): return
	if StampBook.offer(): _open_stamp_book()

## The level ids this player has cleared, any way: the keepsake marks, and finished rooms they do not show yet.
func _cleared_levels() -> Array:
	var cleared: Array = []
	for item: Dictionary in HomeKeepsakeStates.states(HomeKeepsakeStates.entries(false), _keepsake_earned(), _hard_marks(), true).items:
		if item.base: cleared.append(item.id)
	if api != null:
		for key: String in room_hub_flow.known_rooms().finished: cleared.append(ChapterIndex.standing(key.get_slice("@", 0)))
	return cleared

## The open stamp book, else null.
var stamp_page: Control
var _stamp_scene: RefCounted

func _open_stamp_book() -> void:
	if mode != "home" or application_backgrounded or _top_modal() != null or not StampBook.is_open(): return
	var cleared := _cleared_levels()
	var levels: Array = []
	var free_only := _paid_content_hidden()
	for key: String in ChapterRegistry.shared_keys():
		var level := key.get_slice("@", 0)
		var chapter: Dictionary = ChapterRegistry.descriptor(key)
		if (free_only and chapter.premium) or levels.any(func(entry: Dictionary) -> bool: return entry.level == level): continue
		levels.append({"level": level, "title": str(chapter.title), "cleared": level in cleared})
	mode = MODE_STAMPS
	_clear_overlay()
	stamp_page = StampPage.new(title_font, levels, _show_home, soundscape)
	overlay.add_child(stamp_page)
	_mark_screen_back(stamp_page.back_button)
	_stamp_scene = StampScene.new()
	_stamp_scene.open(stamp_page, soundscape, bool(saves.data.settings.get("reduced_motion", false)), func() -> Button: return _button(PlayerCopy.TALK_SKIP, Callable(), false), saves.data.settings)

## Picture mode over Home: the island's pips hold still while it is open.
func _open_picture() -> void:
	if mode != "home" or application_backgrounded or _picture_open() or _top_modal() != null or not is_instance_valid(world): return
	picture = PictureMode.new()
	picture.world = world
	picture.reduced_motion = world.reduced_motion
	add_child(picture)

func _picture_open() -> bool:
	return is_instance_valid(picture) and picture.is_open()

## Closes picture mode if it is open; true when it did.
func _close_picture() -> bool:
	if not _picture_open(): return false
	picture.close()
	return true

## `dismiss`: what the card's own way out does (Play Solo, Later). A valid one gives the card the shared top-right X (kit/close_x.gd).
## `rise`: the card rises in like every card (InGameModal.rise_in). The frame is the shared card's (UiTokens CARD_*).
func _card(width: float=560.0, bounded: bool=false, dismiss: Callable=Callable(), rise: bool=false) -> VBoxContainer:
	_clear_overlay()
	var shade := ColorRect.new()
	shade.color=UiTokens.CARD_DIM
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The world and dialog backdrop fill the screen; only interactive UI is inset.
	SafeArea.bleed(shade)
	overlay.add_child(shade)
	overlay_shade=shade
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	if rise: InGameModal.rise_in(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size=Vector2(width,0)
	panel.add_theme_stylebox_override("panel",ControlTheme.card_surface(false))
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left","top","right","bottom"]:
		margin.add_theme_constant_override("margin_"+side,UiTokens.CARD_PAD_X if side in ["left","right"] else UiTokens.CARD_PAD_Y)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",14)
	if bounded:
		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation",14)
		margin.add_child(outer)
		_bounded_card_scroll=ScrollContainer.new()
		_bounded_card_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		_bounded_card_scroll.follow_focus=true
		# Card buttons pass drags to the scroller, like _list_button rows.
		ControlTheme.touch_scroll(_bounded_card_scroll)
		outer.add_child(_bounded_card_scroll)
		_bounded_card_scroll.add_child(stack)
		stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_bounded_card_stack=stack
		stack.minimum_size_changed.connect(_layout_bounded_card.call_deferred)
		_layout_bounded_card.call_deferred()
	else:
		margin.add_child(stack)
	# Last, so the X sits above the card's own rows and takes the tap.
	if dismiss.is_valid(): CloseX.pin(panel,dismiss)
	return stack

func _layout_bounded_card() -> void:
	if not is_instance_valid(_bounded_card_scroll) or not is_instance_valid(_bounded_card_stack): return
	# Leave room for the panel padding and an inset from the safe screen edges.
	_bounded_card_scroll.custom_minimum_size.y=minf(_bounded_card_stack.get_combined_minimum_size().y,maxf(0.0,ui.size.y-100.0))

func _paragraph(text: String, width: float=480) -> Label:
	var result := _label(text,19,MUTED)
	result.custom_minimum_size.x=width
	result.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	return result

func _show_home() -> void:
	mode="home"
	# Home meetups are not recorded, so their chime stays random.
	soundscape.clear_turn()
	world.home_view=true
	_clear_overlay()
	var home_stage := HomeStage.new()
	home_stage_view = home_stage
	home_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Keepsakes already earned (and any award still waiting to be saved) show
	# at once; the check of their sources, which reads and hashes the saves,
	# starts on the next frame (_service_home_keepsakes), not in this one.
	home_keepsakes.advance_backfill(0)
	_keepsakes_reconcile_frame = Engine.get_process_frames()
	var home_active := func() -> bool: return mode=="home" and not application_backgrounded and not is_instance_valid(relay_child) and not _picture_open()
	# A build that sells nothing counts and shows the free chapters' keepsakes alone.
	home_stage.configure(world,home_active,_keepsake_earned(),_paid_content_hidden())
	# A card over Home (What's new) keeps its wheel and pinch for itself.
	home_stage.input_blocked = func() -> bool: return _top_modal() != null
	_set_home_hard(home_stage)
	home_stage.play_cue = soundscape.play_fixed_cue
	home_stage.play_haptic = soundscape.tap_haptic
	home_stage.soundscape = soundscape
	overlay.add_child(home_stage)
	# The menu panel, its actions and Full Journey (presentation/home_menu.gd).
	var menu := HomeMenu.new()
	overlay.add_child(menu)
	# A tap made while the room session is still busy waits on the Play button (RoomHubFlow.open_from_home).
	menu.build({"play":room_hub_flow.open_from_home,"solo":journey_flow.show_journey,"friends":_show_friends,"duels":_show_duels,"replays":replays_flow.show_collection,"wardrobe":_open_wardrobe_from_home,"invite":_share_invite_from_home,"whats_new":_open_whats_new_from_home,"leaderboard":_open_leaderboard_from_home,"profile":_open_profile_from_home,"settings":settings_flow.show_settings,"full_journey":store_flow.show_paywall,"picture":_open_picture,"stamps":_open_stamp_book},title_font)
	home_menu_view = menu
	# A toast up while Home's menu moves, hides or goes is placed again.
	for moved: Signal in [menu.item_rect_changed, menu.visibility_changed, menu.tree_exited]: moved.connect(ToastSpot.hook(&"changed"))
	# Playing with a friend and Duels need the server: greyed while offline or while the platform rule asks
	# for a sign-in, back on their own. Friends opens offline, so only the platform rule greys it.
	OfflineHold.hold_online(menu.play_button)
	OfflineHold.hold_online(menu.duels_button)
	OfflineHold.hold_platform(menu.friends_button)
	OfflineHold.hold_online(menu.leaderboard_button)
	_refresh_stamp_button()
	menu.show_leaderboard(_leaderboards_offered())
	# A tap on the player's own pip opens the Wardrobe too (presentation/home_stage.gd own_pip_tapped).
	home_stage.own_pip_tapped = _open_wardrobe_from_pip
	menu.set_play_icon(FriendPlayIcon.new())
	_refresh_home_pollen()
	# The Duels row shows while the server says duels are on: at once from the last answer kept.
	duels_flow.offer(menu)
	menu.journey_offer.visible = _full_journey_offered()
	if _whats_new_unseen:
		# The dot stays until the card opens; the tip shows once per version (its own saved value).
		var tip_due := not Typed.equal(saves.data.get(Changelog.TIP_KEY), Changelog.current_version())
		menu.mark_whats_new_unseen(Changelog.current_version(), tip_due)
		if tip_due and not saves.read_only: saves.update_values({Changelog.TIP_KEY: Changelog.current_version()})
	home_stage.set_header_actions(menu.header_actions())
	# Reads the screen just left no longer wants stop waiting (RequestQueue.drop_unwanted).
	if api != null and api.has_method("drop_unwanted_requests"): api.drop_unwanted_requests()
	redo_home_card.home_shown()
	first_opening.home_shown()
	_give_level_gifts()

## The gift (a descriptor's gift) of a level finished with its talk skipped, or on another phone.
func _give_level_gifts() -> void:
	if identity_loading: return
	for key: String in ChapterRegistry.offered_keys():
		var gift := ChapterRegistry.gift(key)
		if gift.is_empty() or Whistles.shared().given(gift): continue
		if bool(_chapter_marks().get(key, {}).get("solo", false)): Whistles.shared().give(gift)

## Home's Wardrobe row and the monthly Pollen card: the Wardrobe, whose Back returns to Home.
## Before this run's first capabilities answer the row shows as if it works
## (_wardrobe_offered): a tap waits for that read, then opens it or says the
## phone is offline.
func _open_wardrobe_from_home() -> void:
	if mode != "home" or application_backgrounded or _top_modal() != null: return
	if _names_scope().is_empty() and identity_read_state == IdentityReadState.MISSING:
		_home_wardrobe_identity()
		return
	open_when_answered(_show_wardrobe_from_home)

func _show_wardrobe_from_home() -> bool:
	if not wardrobe_flow.available() or _top_modal() != null: return false
	wardrobe_flow.show_wardrobe("home")
	return true

## The Wardrobe row on a phone with no identity yet (_wardrobe_offered): the first tap makes it the way
## Friends does (_ensure_identity, no platform rule, the toast as report), then the tap goes on to the
## Wardrobe once the first capabilities answer is in. Offline the row is greyed (OfflineHold) and a tap says
## why without asking; taps while the identity is made wait with it, so one tap makes one identity.
var _home_identity_waiting := false

func _home_wardrobe_identity() -> void:
	if _home_identity_waiting or OfflineHold.refuse(): return
	_home_identity_waiting = true
	var screen := mode
	var made: bool = await _ensure_identity(Callable(self, "_toast"), false)
	_home_identity_waiting = false
	if not made or mode != screen or application_backgrounded: return
	open_when_answered(_show_wardrobe_from_home, true)

## A tap on something on Home that needs the server's answer (the Wardrobe row,
## the chips' halves): `open` (true once it opened) runs now; when it cannot
## yet, before this run's first capabilities answer, it waits for that read
## (CapabilitiesRefresh.until_read, briefly) and tries once more, or says the
## phone is offline. Taps while one waits wait with it.
## `say_off`: a tap that waited and then finds the server has the Wardrobe off says why too (the new-player tap).
func open_when_answered(open: Callable, say_off: bool = false) -> void:
	if open.call() == true or _answer_waiting: return
	if capabilities_refresh == null or not capabilities_refresh.pending():
		# Nothing more is coming: the server says it is off, or the phone cannot reach it. Never a silent tap.
		if not OfflineHold.refuse(): OfflineHold.say_reason(PlayerCopy.REFUSED_UNAVAILABLE)
		return
	_answer_waiting = true
	var screen := mode
	await capabilities_refresh.until_read()
	_answer_waiting = false
	if mode != screen or application_backgrounded: return
	if open.call() == true: return
	_refresh_home_pollen()
	if not capabilities_refresh.known(): _toast(PlayerCopy.OFFLINE_NEEDS_CONNECTION)
	elif say_off: OfflineHold.say_reason(PlayerCopy.REFUSED_UNAVAILABLE)

## A tap waiting for the first capabilities answer (open_when_answered).
var _answer_waiting := false

## Whether the server's first answer of this run is still to come for the
## player's part of `store` (Wardrobe, PollenWallet or FruitWallet): before it,
## and with no answer kept for this player, Home's server buttons show as if
## they work (the one rule for the Wardrobe row and the chips).
func awaiting_answer(store: RefCounted) -> bool:
	if capabilities_refresh == null or not capabilities_refresh.pending() or store == null: return false
	var scope := _names_scope()
	return not scope.is_empty() and not store.told(str(scope.server), str(scope.owner))

## Home's Wardrobe row: while the server has it on (offline too, greyed while
## there is nothing kept to show, never gone), or, while its first answer is to
## come (awaiting_answer), wherever this build shows the Wardrobe; only the
## server saying off hides it.
func _wardrobe_offered() -> bool:
	if wardrobe_flow.available(): return true
	if not wardrobe_flow.build_shows(): return false
	# A phone with no identity yet: the row shows, and its tap makes the identity (_home_wardrobe_identity).
	if _names_scope().is_empty() and identity_read_state == IdentityReadState.MISSING: return true
	var scope := _names_scope()
	if not scope.is_empty() and Wardrobe.shared().enabled(str(scope.server), str(scope.owner)): return true
	return awaiting_answer(Wardrobe.shared())

## The launch and resume capabilities read (services/capabilities_refresh.gd):
## true answered, false failed, null not now (no player yet, or the room
## session busy with something else). Its caller always wants it, so Home's
## Play waits for it instead of running out (until_capabilities_read).
func _read_capabilities_now() -> Variant:
	if _names_scope().is_empty(): return null
	# The session's script may still load ahead (services/lazy_scripts.gd): frames keep coming meanwhile.
	if relay_session == null and _relay_online == null:
		var script: Script = await LazyScripts.arrive(RELAY_ONLINE)
		if _relay_online == null: _relay_online = script
		if _names_scope().is_empty(): return null
	ensure_relay_session()
	if relay_session.busy(): return null
	return await relay_session.load_capabilities(func() -> bool: return true)

## A background capabilities read runs only over Home, Settings and the menu
## screens, never under a game, a room, a replay or a chapter on its way in.
func _capabilities_read_allowed() -> bool:
	return not is_instance_valid(relay_child) and not is_instance_valid(_chapter_opening) and mode in ["home", SettingsFlow.MODE_SETTINGS, WardrobeFlow.MODE_WARDROBE, PollenStoreFlow.MODE_POLLEN_STORE, FruitsPageFlow.MODE, PollenPlayFlow.MODE]

## Match found (public Play with a friend) shows as the shared pop-up over these menus, never over a
## level, a room, a replay or a chapter on its way in (presentation/notification_flow.gd match_notice). Your rooms has its own card.
const MATCH_NOTICE_MODES := ["home", SettingsFlow.MODE_SETTINGS, WardrobeFlow.MODE_WARDROBE, PollenStoreFlow.MODE_POLLEN_STORE, FruitsPageFlow.MODE, PollenPlayFlow.MODE, FriendsFlow.MODE_FRIENDS, DuelsFlow.MODE_DUELS]

func _match_notice_free() -> bool:
	return not application_backgrounded and not is_instance_valid(relay_child) and not is_instance_valid(_chapter_opening) and mode in MATCH_NOTICE_MODES

## A tap on the player's own pip on the island: the Wardrobe, only while Home
## is free for a card (nothing over it, no turn, no held finger). False leaves
## the tap to the greeting.
func _open_wardrobe_from_pip() -> bool:
	if not wardrobe_flow.available() or not _home_free_for_card(): return false
	wardrobe_flow.show_wardrobe("home")
	return true

## Home's Wardrobe row and Pollen chip follow what this phone knows now: the
## signed-in player, and what the server last said is on for them. These arrive
## in any order (Home is built before the saved identity is read, and a saved
## wardrobe that was already on announces nothing when it is), so this one hook
## runs on every event that may change them: a wardrobe change, a settled
## Pollen flush (each capabilities read with Pollen on ends in one), the
## identity read or made, a resume, and Home's periodic refresh, which catches
## anything missed while another screen was up. Cheap when nothing changed:
## the row and the chip are made again only when what they show changes. A
## failed read changes nothing kept, so only the server saying off hides them.
func _refresh_home_pollen() -> void:
	if mode != "home" or not is_instance_valid(home_menu_view): return
	home_menu_view.show_wardrobe(_wardrobe_offered())
	# A row shown before the server's first answer greys with Play and Duels once reads keep failing.
	if home_menu_view.wardrobe_button.visible and not wardrobe_flow.available(): OfflineHold.hold(home_menu_view.wardrobe_button)
	_refresh_pollen_chip()
	# The avatar's level ring: the player's level from the shared store, or the saved one, or 1; hidden only when the server counts none.
	var scope := _names_scope()
	home_menu_view.show_level(PlayerLevel.shared(), str(scope.get("server", "")), str(scope.get("owner", "")))
	_refresh_home_dots()

## Home's unread dots (presentation/home_dots.gd): from local data, so no request.
func _refresh_home_dots() -> void:
	if mode != "home" or not is_instance_valid(home_menu_view) or not home_menu_view.is_inside_tree(): return
	home_menu_view.set_dots(HomeDots.new(self).states())

## A public switch changed (services/server_switches.gd): Home's Duels row follows at once.
func _refresh_home_switches() -> void:
	if mode == "home" and is_instance_valid(home_menu_view): duels_flow.offer(home_menu_view)

## The wardrobe changed (services/wardrobe.gd changed): the row and the chip, and the row's pip and the island's pips in the current look.
func _refresh_home_wardrobe() -> void:
	_refresh_home_pollen()
	if mode != "home": return
	if is_instance_valid(home_menu_view): home_menu_view.refresh_wardrobe_look()
	if is_instance_valid(home_stage_view): home_stage_view.refresh_look()

## The identity was read or made: the wardrobe follows the signed-in player
## (their look, and what the catalogue releases), then Home's row and chip.
func _follow_identity() -> void:
	var scope := _names_scope()
	if not scope.is_empty() and capabilities_refresh != null: capabilities_refresh.identity_ready(Wardrobe.scope_key(str(scope.server), str(scope.owner)))
	Wardrobe.shared().follow()
	# Whistles blown before anybody was signed in are this player's, before they are sent.
	if not scope.is_empty(): Whistles.shared().adopt(str(scope.server), str(scope.owner))
	_refresh_home_pollen()
	wardrobe_flow.sync_pending()
	# Home drawn before the identity read ended could not ask for this.
	if mode == "home": _give_level_gifts()

func _share_invite_from_home() -> void:
	if mode != "home" or application_backgrounded: return
	if _online_gated(): return
	# A ready identity's player ID is the friend code. Otherwise the Friends entry
	# creates or checks the identity and shows its existing message, never a dead tap.
	# A short name (friend-aamir) from the loaded Friends page replaces the long code.
	var alias: String = friends_client.friend_alias() if friends_client != null else ""
	if _relay_identity().ready and InviteShare.share(alias if not alias.is_empty() else str(api.player_id),invite_share_text,invite_clipboard_copy): return
	await _show_friends()

func _screen_shell(title: String, back_callback: Callable) -> Dictionary:
	## Full-screen page with the Replays header: a labelled coral Back beside
	## the page title. The caller fills the rest of `outer`. The backdrop is a
	## little denser than a dialog's so the home island cannot show between
	## picture cards and read as part of them.
	_clear_overlay()
	var shade := ColorRect.new()
	shade.color=Color(0.025,0.10,0.10,0.9)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The world and dialog backdrop fill the screen; only interactive UI is inset.
	SafeArea.bleed(shade)
	overlay.add_child(shade)
	overlay_shade=shade
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","top","right","bottom"]:
		margin.add_theme_constant_override("margin_"+side,22)
	overlay.add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",12)
	margin.add_child(outer)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",14)
	var back := _back_button("Back",back_callback,false,BACK_LOOK)
	back.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	back.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	header.add_child(back)
	var heading := _label(title,34,CREAM,true)
	heading.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	header.add_child(heading)
	outer.add_child(header)
	return {"margin":margin,"outer":outer,"header":header}

## Every chapter's hard marks (HardMode.states); together ones only where
## the server has said it hosts hard rooms (`together`, or the relay session
## when null).
func hard_states(together: Variant = null) -> Dictionary:
	return HardMode.new().showing(_hard_marks()).states(_chapter_marks(), hard_together() if together == null else bool(together))

## Hands Home's keepsakes the Hard marks and the together Hard switch, and
## remembers what it handed, so the keepsake poll only hands them on again
## when the marks file or the switch changed.
func _set_home_hard(stage: Control) -> void:
	_home_hard_stamp = _home_hard_now()
	stage.set_hard(_hard_marks(), hard_together(), _full_journey_access())

## What _set_home_hard depends on: the marks file (its write count), the together Hard switch, the tester switches and Full Journey.
func _home_hard_now() -> Array:
	return [HardMode.revision, hard_together(), TesterSwitches.shared().generation, _full_journey_access()]

## The keepsake marks Home, the chapter chain and the Hard picker read: the ledger's, unless a
## tester's switch changed the view (services/tester_switches.gd). Cloud save and Pollen
## first clears read the ledger itself.
func _keepsake_earned() -> Array[Dictionary]:
	return TesterSwitches.shared().earned(home_keepsakes.earned_descriptors())

## The Hard marks, read as _keepsake_earned reads the keepsakes.
func _hard_marks() -> Dictionary:
	return TesterSwitches.shared().hard(HardMode.new().marks())

## Whether a tester's switch has this player treated as without Full Journey (the server's switch).
func _switched_off() -> bool:
	return TesterSwitches.shared().full_journey_off()

## Leaderboard surfaces outside a room (Home's celebration and board watch,
## Settings' name row): this session's capabilities when they say on, else the
## public switch last heard (services/server_switches.gd).
func _leaderboards_offered() -> bool:
	return (relay_session != null and relay_session.leaderboards_supported()) or ServerSwitches.shared().on_for(api, "leaderboards")

## Together Hard on Home and the chapter cards: this session's capabilities
## when they say on, else what the last capabilities read said, kept on disk
## (services/server_switches.gd), so a launch does not wait for an online screen.
func hard_together() -> bool:
	return (relay_session != null and relay_session.hard_mode_supported()) or ServerSwitches.shared().on_for(api, "hard_mode")

func _chapter_marks() -> Dictionary:
	return ChapterCompletion.chapters(_keepsake_earned())

## What the chapter unlock gate answers from (services/chapter_unlocks.gd):
## the marks Home's keepsakes read, the chapters already played or in a room
## (RoomHubFlow.known_rooms) and Full Journey access. Worked out again only
## when one of those changed, so a draw's several asks cost one build. While
## the keepsake ledger is held or still being rebuilt it may be missing marks,
## so every chapter is open and joins say nothing (ChapterUnlocks.unsettled).
var _unlocks_kept: Array = []
func _chapter_unlocks() -> Dictionary:
	return _fruit_prices_free(_unlock_progress())

## A build that sells nothing (_paid_content_hidden) sells no Fruit price either:
## a chapter priced in Fruits is free there (ChapterUnlocks.fruit_locked).
func _fruit_prices_free(state: Dictionary) -> Dictionary:
	if not _paid_content_hidden(): return state
	var levels: Dictionary = (state.get("fruit_levels", {}) as Dictionary).duplicate()
	levels["free"] = true
	var freed := state.duplicate()
	freed["fruit_levels"] = levels
	return freed

func _unlock_progress() -> Dictionary:
	# A tester's switched view (services/tester_switches.gd) does not wait on the ledger.
	var view: String = TesterSwitches.shared().keepsakes()
	var fruit_levels := _fruit_levels()
	if view.is_empty() and (home_keepsakes.read_only or home_keepsakes.backfill_pending()): return ChapterUnlocks.unsettled(_full_journey_access(), fruit_levels)
	var earned := _keepsake_earned()
	var rooms: Dictionary = room_hub_flow.known_rooms()
	# Rooms from before are read by player id: the record of what was open waits for it (ChapterUnlocks.keep).
	var known := identity_read_state in [IdentityReadState.MISSING, IdentityReadState.LOADED]
	var stamp := [hash(earned), FileAccess.get_modified_time(HardMode.MARKS_PATH), hash(rooms), _full_journey_access(), TesterSwitches.shared().generation, hash(fruit_levels), known, FileAccess.get_modified_time(ChapterUnlocks.KEPT_PATH)]
	if _unlocks_kept.size() == 2 and _unlocks_kept[0] == stamp: return _unlocks_kept[1]
	# A fresh view opens what its own marks open, and the chapters of rooms and duels the player
	# is in, so a friend waiting on a turn is never locked out. Journals and finished rooms from
	# before open nothing more.
	var fresh: bool = view == TesterSwitches.FRESH
	# A duel's room is an ordinary room, so a duel's clear is among rooms.finished.
	var progress := ChapterUnlocks.progress(earned, _hard_marks(), ChapterUnlocks.touched(rooms.chapters, not fresh), stamp[3], [] if fresh else rooms.finished, fruit_levels)
	progress = ChapterUnlocks.keep(progress, view, known)
	_unlocks_kept = [stamp, progress]
	return progress

## hard: a hard open for the scene (HardMode.hand_over), or {}.
func _open_premium_chapter(scene: String, replay_context: Dictionary = {}, hard: Dictionary = {}) -> void:
	if identity_restart_required or identity_loading or identity_busy:
		_toast(PlayerCopy.MAIN_FCB8424B7F88)
		return
	var levels: Array = ChapterLoadingCard.chapters_opening(scene)
	var chapter_key: String = "" if levels.is_empty() else str(levels[0])
	if not _store_owned():
		store_flow.show_paywall(false,chapter_key)
		return
	if not store_flow.identity_ready():
		# An offline SDK setup can fail after cached customer information arrives.
		# Re-enter the retryable store flow instead of waiting for a callback that
		# has already failed. This does not grant access from the cached label.
		store_flow.show_paywall(false,chapter_key)
		return
	await _open_chapter_preview(scene,replay_context,hard)

## A chapter or a room screen is about to build: Home's keepsake check stops
## after its current stage, so it does not compete with the build, and its
## source is checked again later (HomeKeepsakes.stop_worker).
func _yield_keepsake_check() -> void:
	home_keepsakes.stop_worker()

func _open_chapter_preview(scene: String, replay_context: Dictionary = {}, hard: Dictionary = {}) -> void:
	if is_instance_valid(_chapter_opening): return
	# The chapter's own open proves what the warm-up has not reached yet.
	if is_instance_valid(_proof_warmup): _proof_warmup.stop()
	if is_instance_valid(_gl_warmup): _gl_warmup.stop()
	if is_instance_valid(_world_prewarm): _world_prewarm.stop()
	if is_instance_valid(_scene_prewarm): _scene_prewarm.stop()
	if _chapter_open_busy():
		_toast(PlayerCopy.MAIN_A776CD47C8D9)
		return
	_yield_keepsake_check()
	# The chapter builds in one frame after the scene change; its card is
	# drawn first. Nothing changes until it is up.
	var opening := ChapterLoadingCard.new()
	_chapter_opening = opening
	var view := mode
	opening.start(get_tree(), scene, bool(saves.data.settings.get("reduced_motion", false)))
	await opening.drawn()
	# Never waits for Home's keepsake check: leaving Home hands it to the reaper.
	await opening.prepare(scene, replay_context.is_empty(), self)
	# A capabilities read out (a tap during Home's launch read) lands first, on the card.
	if not is_inside_tree() or not await until_capabilities_read() or mode != view or _chapter_open_busy():
		opening.cancel()
		# Still on the screen of the tap: say why nothing opened.
		if is_inside_tree() and mode == view and not application_backgrounded: _toast(PlayerCopy.MAIN_A776CD47C8D9)
		return
	if is_instance_valid(friend_presence): friend_presence.monitor_room("", "")
	_presence_gate.reset()
	if not replay_context.is_empty() and not _write_solo_replay_context(replay_context):
		opening.cancel()
		_toast(PlayerCopy.REPLAY_COULD_NOT_OPEN)
		return
	var relay_preview: GDScript = LazyScripts.fetch(RELAY_PREVIEW)
	relay_preview.request_staged_build(scene)
	relay_preview.request_letter_unlocks(_chapter_unlocks)
	# A level replaces Main: what it needs of the server it asks as this player.
	LevelAccount.hand_over(self)
	# Every open says whether it is a hard one, so none is left for a later open.
	HardMode.hand_over(hard)
	if opening.change_scene(scene) != OK:
		relay_preview.request_staged_build("")
		relay_preview.request_letter_unlocks(Callable())
		LevelAccount.hand_over(null)
		HardMode.drop()
		opening.cancel()
		if not replay_context.is_empty(): SoloReplayLaunch.discard()
		_toast(PlayerCopy.MAIN_EB8856600899)
		return
	opening.follow_scene_change(self)

func _chapter_open_busy() -> bool:
	return identity_loading or identity_busy or session_holds_tap()

static func _write_solo_replay_context(context: Dictionary) -> bool:
	return SoloReplayLaunch.write(context)

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(relay_child) or is_instance_valid(shared_replay_child):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_ESCAPE:
			if _close_picture(): return
			if account_flow.holds_back() or mode == "update_gate":
				get_viewport().set_input_as_handled()
				return
			if mode == ReplaysFlow.MODE_CONFIRM_DELETE:
				if _retry_cancel.is_valid(): _retry_cancel.call()
			elif mode == RelayLobbyFlow.MODE_LOBBY: _return_to_room_hub()
			elif mode == RoomHubFlow.MODE_ROOMS and room_hub_flow.is_open(): room_hub_flow.go_back()
			elif friends_flow.is_open() or duels_flow.is_open(): return
			else: _show_home()

func _replay_preview_thumb(key: String, min_size: Vector2, radius: int) -> Control:
	# One framed picture for every chapter view; chapter_art.gd owns it.
	return ChapterArt.thumbnail(key,min_size,radius)

func _open_photo_transfer() -> void:
	if _online_gated() or _offline_blocked(): return
	if not await until_capabilities_read(): return
	if not _relay_identity().ready:
		_toast(PlayerCopy.MAIN_2BCA37F28163)
		return
	if session_holds_tap():
		_toast(PlayerCopy.MAIN_27C2299C47EE)
		return
	if is_instance_valid(photo_transfer_child): return
	var screen: Script=LazyScripts.fetch("res://presentation/photo_transfer_screen.gd")
	if screen==null: _toast(PlayerCopy.MAIN_E595640A21FC); return
	lifecycle_generation+=1
	mode="photo_transfer"
	_set_world_visible(false)
	ui.visible=false
	soundscape.set_covered(true, false)
	photo_transfer_child=screen.new(api,_relay_identity,_leave_photo_transfer)
	add_child(photo_transfer_child)

func _leave_photo_transfer() -> void:
	if is_instance_valid(photo_transfer_child):
		remove_child(photo_transfer_child)
		photo_transfer_child.queue_free()
	photo_transfer_child=null
	_set_world_visible(true)
	ui.visible=true
	soundscape.set_covered(false)
	lifecycle_generation+=1
	settings_flow.show_settings(SettingsFlow.ACCOUNT)

## At launch, before anything writes the save: after an update this version's
## notes wait to be opened; a fresh install or a downgrade only records the
## version, in memory, so the next ordinary save keeps it.
func _decide_whats_new() -> void:
	var current := Changelog.current_version()
	var decision := Changelog.decide(saves.data.get(Changelog.SAVE_KEY), not saves.loaded_from.is_empty(), saves.read_only, current)
	if decision.remember: saves.data[Changelog.SAVE_KEY] = current
	_whats_new_unseen = decision.unseen

## True after an update until the player opens this version's notes.
func whats_new_unseen() -> bool:
	return _whats_new_unseen

## Opening the card or the full page counts as seeing this version's notes.
func _remember_whats_new() -> void:
	_whats_new_unseen = false
	var current := Changelog.current_version()
	if saves.read_only or Typed.equal(saves.data.get(Changelog.SAVE_KEY), current): return
	saves.update_values({Changelog.SAVE_KEY: current})

## A notification or link that changes the screen takes an open card away with it.
func _service_whats_new() -> void:
	if is_instance_valid(_whats_new_card) and mode != _whats_new_card_mode: _whats_new_card.close(false)

## This version's card, opened from the Home button or the Settings row. It never
## opens on its own.
func _open_whats_new_card(opener: Control = null) -> void:
	if mode not in ["home", SettingsFlow.MODE_SETTINGS] or is_instance_valid(_whats_new_card): return
	# A build that sells nothing leaves out the lines about Full Journey (Changelog.without_paid).
	var paid_hidden := _paid_content_hidden()
	var entries := Changelog.load_entries(Changelog.channel(config),Changelog.PATH,paid_hidden)
	if entries.is_empty() or entries[0].version != Changelog.current_version(): return
	_remember_whats_new()
	if is_instance_valid(overlay): WhatsNewCard.clear_unseen(overlay.find_child("HomeWhatsNew",true,false))
	var see_all: Callable = _open_release_notes if Changelog.releases_link_offered() else Callable()
	# Earlier versions reads the archive only when the player opens that list.
	var earlier: Callable = (func() -> Array: return Changelog.earlier_entries(entries[0].version,Changelog.PATH,Changelog.ARCHIVE_PATH,paid_hidden)) if Changelog.has_earlier(entries) else Callable()
	_whats_new_card = WhatsNewCard.open(ui,entries[0],earlier,see_all,opener)
	_whats_new_card_mode = mode

func _open_whats_new_from_home() -> void:
	_open_whats_new_card(overlay.find_child("HomeWhatsNew",true,false) as Control)

## Every release's full notes, on GitHub.
func _open_release_notes() -> void:
	if is_instance_valid(_whats_new_card): _whats_new_card.close(false)
	_open_external_link(Changelog.RELEASES_URL)

func _open_external_link(url: String) -> void:
	if external_link_opener.is_valid(): external_link_opener.call(url)
	else: OS.shell_open(url)

## Solo time from before every solo second was counted: the saved solo turns' time, added once
## (services/solo_tally.gd carry_saved). A brand new install's journals can only be a restore, so it adds none.
func _carry_solo_time() -> void:
	var tally: RefCounted = SoloTally.shared()
	if tally.carried() or saves.read_only: return
	var paths: Array[String] = []
	for key: String in ChapterRegistry.keys():
		var path := ChapterRegistry.local_path(key)
		if not path.is_empty() and not path in paths: paths.append(path)
	tally.carry_saved(not saves.fresh, paths)

## A brand new install settles the Look suggestion once (services/graphics_suggest.gd).
func _suggest_graphics() -> void:
	if not saves.fresh or saves.read_only or DisplayServer.get_name() == "headless": return
	if saves.data.settings.has(GraphicsSuggest.KEY): return
	var suggest := GraphicsSuggest.new()
	add_child(suggest)
	suggest.settled.connect(func(id: String) -> void:
		suggest.queue_free()
		if saves.update_values({"settings": GraphicsSuggest.settle(saves.data.settings, id)}): _apply_settings())
	suggest.start()

func _apply_settings() -> void:
	GraphicsPolicy.apply(world,saves.data.settings)
	if is_instance_valid(friend_presence): friend_presence.set_enabled(bool(saves.data.settings.get("share_online_status", true)))
	soundscape.configure(saves.data.settings)
	world.reduced_motion=bool(saves.data.settings.get("reduced_motion",false))
	UnreadDot.reduced_motion=world.reduced_motion
	world.big_change_shake=bool(saves.data.settings.get("haptics",true))

## An internal child: it leaves Main's own child order alone.
func _host_store_flow() -> StoreFlow:
	var flow := StoreFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.settings_requested.connect(func(): settings_flow.show_settings(SettingsFlow.ACCOUNT))
	flow.chapters_requested.connect(func(): journey_flow.show_journey())
	flow.rooms_requested.connect(func(): room_hub_flow.show_rooms())
	flow.level_requested.connect(func(key: String): journey_flow.open_solo_chapter(key))
	flow.google_play_requested.connect(_open_google_play)
	return flow

## An internal child, like StoreFlow.
func _host_account_flow() -> AccountFlow:
	var flow := AccountFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.settings_requested.connect(func(): settings_flow.show_settings(SettingsFlow.ACCOUNT))
	flow.photo_transfer_requested.connect(_open_photo_transfer)
	flow.safety_requested.connect(func(): _open_safety("account"))
	return flow

## An internal child, like StoreFlow.
func _host_replays_flow() -> ReplaysFlow:
	var flow := _new_replays_flow()
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.home_requested.connect(_show_home)
	flow.account_requested.connect(func(): settings_flow.show_settings(SettingsFlow.ACCOUNT))
	return flow

## The flow Main hosts and wires; a subclass may return its own ReplaysFlow.
func _new_replays_flow() -> ReplaysFlow:
	return ReplaysFlow.new(self)

## An internal child, like StoreFlow.
func _host_notification_flow() -> NotificationFlow:
	var flow := _new_notification_flow()
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	live_connection.friends_changed.connect(flow.friends_hint)
	return flow

## The flow Main hosts and wires; a subclass may return its own NotificationFlow.
func _new_notification_flow() -> NotificationFlow:
	return NotificationFlow.new(self)

## An internal child, like StoreFlow.
func _host_room_hub_flow() -> RoomHubFlow:
	var flow := RoomHubFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.home_requested.connect(_show_home)
	flow.journey_requested.connect(func(): journey_flow.show_journey())
	flow.hosting_locked_requested.connect(func(chapter_key: String): store_flow.show_hosting_locked(chapter_key))
	flow.shared_replay_requested.connect(func(room_id: String): replays_flow.open_shared_replay_room(room_id))
	return flow

## An internal child, so a quiet alert retry ends with Main.
func _host_room_sharing() -> RoomSharing:
	var sharing := RoomSharing.new(_friends_client, _friend_events, _relay_identity, _identity_context, _current_room_share_allowed, _friends_route_context, _friends_route_current, _room_share_changed)
	add_child(sharing,false,Node.INTERNAL_MODE_BACK)
	return sharing

## An internal child, so the socket closes with Main. It opens once an online
## screen is up (the hub, a room, Friends or Duels) and reuses the capability answer
## the relay session already holds.
func _host_live_connection() -> LiveConnection:
	var live := LiveConnection.new()
	live.capabilities = func() -> Dictionary: return relay_session.capabilities if relay_session != null else {}
	live.wanted = func() -> bool: return mode in [RoomHubFlow.MODE_ROOMS, FriendsFlow.MODE_FRIENDS, DuelsFlow.MODE_DUELS, "relay_online"] or is_instance_valid(relay_child) or duels_flow.duel_going()
	# The socket opening is the server answering: the app reads as online at once.
	live.health_changed.connect(_live_health_changed)
	add_child(live,false,Node.INTERNAL_MODE_BACK)
	return live

## An internal child, like StoreFlow.
func _host_duels_flow() -> DuelsFlow:
	var flow := DuelsFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.home_requested.connect(_show_home)
	return flow

## An internal child, like StoreFlow.
func _host_friends_flow() -> FriendsFlow:
	var flow := FriendsFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.home_requested.connect(_show_home)
	flow.rooms_requested.connect(func(): room_hub_flow.show_rooms())
	flow.hosting_view_ready.connect(func(events: Array): notification_flow.hosting_view_ready(events))
	return flow

## An internal child, like StoreFlow.
func _host_relay_lobby_flow() -> RelayLobbyFlow:
	var flow := _new_relay_lobby_flow()
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	return flow

## The flow Main hosts; a test harness may return its own RelayLobbyFlow.
func _new_relay_lobby_flow() -> RelayLobbyFlow:
	return RelayLobbyFlow.new(self)

## An internal child, like StoreFlow.
func _host_platform_games_flow() -> PlatformGamesFlow:
	var flow := PlatformGamesFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	return flow

## An internal child, like StoreFlow.
func _host_display_name_flow() -> DisplayNameFlow:
	var flow := DisplayNameFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	return flow

## An internal child, like StoreFlow. Its Back goes through the menu back history (menu_back).
func _host_wardrobe_flow() -> WardrobeFlow:
	var flow := _new_wardrobe_flow()
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.back_requested.connect(menu_back.back.bind(MenuBack.WARDROBE))
	flow.store_requested.connect(func(): pollen_store_flow.show_store("wardrobe"))
	flow.pollen_requested.connect(func(): pollen_play_flow.open_from_wardrobe())
	flow.fruits_requested.connect(func(): open_fruits_page("wardrobe"))
	# The Orchard's Fruit short card: the store, for its Fruit packs (it opens only while they sell).
	flow.fruits_store_requested.connect(func(): pollen_store_flow.show_store("wardrobe", "fruits"))
	return flow

## An internal child, like StoreFlow. Its Back goes through the menu back
## history (menu_back); its receipt's Open the Wardrobe opens the Wardrobe (where
## the player left it for Get Fruits), or Home while the Wardrobe is off.
func _host_pollen_store_flow() -> PollenStoreFlow:
	var flow := _new_pollen_store_flow()
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.back_requested.connect(menu_back.back.bind(MenuBack.STORE))
	flow.wardrobe_requested.connect(func():
		if wardrobe_flow.available(): wardrobe_flow.reopen(MenuBack.STORE)
		if not wardrobe_flow.is_open(): menu_back.home())
	return flow

## An internal child, like StoreFlow. Its Back goes through the menu back
## history (menu_back). The plus on its chips opens the Pollen store while it sells.
func _host_pollen_play_flow() -> PollenPlayFlow:
	var flow := _new_pollen_play_flow()
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.back_requested.connect(menu_back.back.bind(MenuBack.POLLEN))
	# Read at call time: the Pollen store is made after this flow.
	flow.store_route = func(from: String): pollen_store_flow.show_store(from, "fruits" if from == PollenPlayFlow.FROM_FRUITS else "pollen")
	flow.store_sells = func() -> bool: return is_instance_valid(pollen_store_flow) and pollen_store_flow.available()
	flow.fruits_route = open_fruits_page
	return flow

## The Fruits page (presentation/fruits_page_flow.gd, show_fruits_page) from a
## chip's Fruit half or the store, over the screen `from` ("home", "pollen",
## "wardrobe" or "store"): the one route every Fruit half and store button
## takes. True once the Fruits page is open.
func open_fruits_page(from: String) -> bool:
	show_fruits_page(from)
	return fruits_page_flow.is_open()

## The convert card (show_fruit_convert) from the store's "Turn Fruits into Pollen".
func open_fruit_convert() -> bool:
	show_fruit_convert()
	return true

## The menu screens' one back history (presentation/menu_back.gd): Home,
## Settings, the room hub, the Wardrobe and its Orchard, the store, the Fruits
## page and the Pollen page. Each flow says when it opened (menu_opened); Back and the Home
## square go through it. Its routes open a screen again, read at call time.
func _make_menu_back() -> MenuBack:
	var history := MenuBack.new()
	history.routes = {
		MenuBack.HOME: func() -> bool:
			_show_home()
			return true,
		MenuBack.SETTINGS: func() -> bool:
			settings_flow.show_settings()
			return true,
		MenuBack.FRIENDS: _reopen_layer.bind(MenuBack.FRIENDS),
		MenuBack.DUELS: _reopen_layer.bind(MenuBack.DUELS),
		MenuBack.PROFILE: func() -> bool:
			_show_home()
			_open_own_profile(true)
			return true,
		MenuBack.ROOMS: func() -> bool:
			_clear_overlay()
			room_hub_flow.open_hub()
			return room_hub_flow.is_open(),
		MenuBack.WARDROBE: func() -> bool:
			if wardrobe_flow.available(): wardrobe_flow.reopen()
			return wardrobe_flow.is_open(),
		MenuBack.STORE: func() -> bool:
			pollen_store_flow.reopen()
			return pollen_store_flow.is_open(),
		MenuBack.FRUITS: func() -> bool:
			fruits_page_flow.reopen()
			return fruits_page_flow.is_open(),
		MenuBack.POLLEN: func() -> bool:
			pollen_play_flow.reopen()
			return pollen_play_flow.is_open(),
	}
	return history

## The menu flows Main hosts; a test harness may return its own (test_menu_back.gd).
func _new_wardrobe_flow() -> WardrobeFlow: return WardrobeFlow.new(self)
func _new_pollen_store_flow() -> PollenStoreFlow: return PollenStoreFlow.new(self)
func _new_pollen_play_flow() -> PollenPlayFlow: return PollenPlayFlow.new(self)
func _new_fruits_page_flow() -> FruitsPageFlow: return FruitsPageFlow.new(self)

## A menu screen opened over `from` (presentation/menu_back.gd opened), its Back beside the Home square.
func menu_opened(screen: String, from: String, back: Button) -> void:
	menu_back.opened(screen, from, back)

# Fruits page and play ------------------------------------------------------

## The one wardrobe client (services/wardrobe_client.gd) the Wardrobe, the
## Orchard and the Fruit spends share, so one request at a time holds across
## Orchard buys, converting and Sunshine. Made on first use, once api is set.
var _wardrobe_client: RefCounted
## Whether the Friends the Store opened over had been opened from the rooms page.
var _friends_over_rooms := false
func wardrobe_client() -> RefCounted:
	if _wardrobe_client == null: _wardrobe_client = WardrobeClient.new(api, _names_scope)
	return _wardrobe_client

## An internal child, like StoreFlow: Sunshine and Fruits into Pollen from every
## screen that offers them. The Pollen page's Sunshine card goes through it.
func _host_fruit_spend_flow() -> FruitSpendFlow:
	var flow := FruitSpendFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	# Read at call time: the short card's Get Fruits opens the store on its Fruits tab, Back
	# coming to the screen it was on. Over the store's own Fruits tab the packs are already
	# there: the card just closes.
	flow.get_fruits = func() -> void: if not pollen_store_flow.is_open(): open_store("fruits")
	pollen_play_flow.fruit_spends = flow
	flow.spent.connect(_fruit_spent)
	return flow

## A Fruit spend went through: a chapter it opened draws the cards that show it again.
func _fruit_spent(kind: String) -> void:
	if kind != WardrobeClient.LEVEL: return
	journey_flow.levels_changed()
	if room_hub_flow.is_open(): room_hub_flow.redraw_locks()

## An internal child, like StoreFlow. Its Back goes through the menu back history (menu_back).
func _host_fruits_page_flow() -> FruitsPageFlow:
	var flow := _new_fruits_page_flow()
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.spend = fruit_spend_flow
	flow.back_requested.connect(menu_back.back.bind(MenuBack.FRUITS))
	flow.chip_source = func() -> Control: return pollen_play_flow.chip(PollenPlayFlow.FROM_FRUITS)
	flow.chip_state = pollen_play_flow.chip_state
	flow.store_route = func(from: String) -> void: pollen_store_flow.show_store(from, "fruits")
	flow.items_route = func(from: String) -> void: pollen_store_flow.show_store(from, "items")
	flow.items_ready = func() -> bool: return pollen_store_flow.available() and pollen_store_flow.items_shown()
	flow.pollen_route = func(_from: String) -> void: pollen_play_flow.open_from_fruits()
	flow.pollen_ready = func() -> bool: return pollen_play_flow.available()
	return flow

## An internal child: each Fruit goal paid away from its result card, said once (service in _process).
## Its View opens the Fruits page over the screen up, once the player is on one
## it opens over (fruits_view_ready); a capabilities read out lands first.
func _host_fruit_unlock_toasts() -> FruitUnlockToasts:
	var flow := FruitUnlockToasts.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.open_page = func(_from: String) -> void:
		if await until_capabilities_read(): show_fruits_page(_fruit_screen())
	flow.open_ready = fruits_view_ready
	return flow

## Something plays over Main's screens: a room, a shared replay, photo transfer
## or a chapter on its way in. No pop-up's View leaves it (presentation/toast.gd when_free).
func in_play() -> bool:
	return is_instance_valid(relay_child) or is_instance_valid(shared_replay_child) or is_instance_valid(photo_transfer_child) or is_instance_valid(_chapter_opening)

## The screens the Fruits page opens over from a pop-up: each one is in the back
## history, so the page's Back comes to it.
const FRUIT_VIEW_MODES := ["home", SettingsFlow.MODE_SETTINGS, RoomHubFlow.MODE_ROOMS, WardrobeFlow.MODE_WARDROBE, PollenStoreFlow.MODE_POLLEN_STORE, FruitsPageFlow.MODE, PollenPlayFlow.MODE]

## Whether a pop-up's View may open the Fruits page now: nothing played, no
## card or Friends over the screen, no room tap on its way, the app in front,
## no identity work and the room session free (a capabilities read alone is
## waited for), on one of FRUIT_VIEW_MODES.
func fruits_view_ready() -> bool:
	if application_backgrounded or identity_loading or identity_busy or in_play() or session_busy(): return false
	if friends_flow.is_open() or _top_modal() != null or mode not in FRUIT_VIEW_MODES: return false
	return mode != RoomHubFlow.MODE_ROOMS or (room_hub_flow.is_open() and not room_hub_flow.tap_pending())

## The screen up now, as the back history names it: the Fruits page, the
## Pollen page, the Wardrobe, the store, Settings, the room hub, or Home.
func _fruit_screen() -> String:
	if fruits_page_flow.is_open(): return MenuBack.FRUITS
	if pollen_play_flow.is_open(): return MenuBack.POLLEN
	if wardrobe_flow.is_open(): return MenuBack.WARDROBE
	if pollen_store_flow.is_open(): return MenuBack.STORE
	if mode == SettingsFlow.MODE_SETTINGS: return MenuBack.SETTINGS
	if mode == RoomHubFlow.MODE_ROOMS and room_hub_flow.is_open(): return MenuBack.ROOMS
	return MenuBack.HOME

## The Fruits page over the screen `from` ("home", "pollen", "wardrobe",
## "store" or "rooms"); the back history keeps Back from looping. Never over play.
func show_fruits_page(from: String) -> void:
	if in_play(): return
	fruits_page_flow.open(from)

## Turn Fruits into Pollen over the screen up now (the store's Fruits tab).
func show_fruit_convert() -> void:
	fruit_spend_flow.convert(overlay)

# End of Fruits page and play -----------------------------------------------

## The Pollen store's "Earn Pollen free by playing" (presentation/pollen_store_flow.gd):
## true once Pollen from play is open.
func show_pollen_from_play() -> bool:
	pollen_play_flow.open_from_store()
	return pollen_play_flow.is_open()

## Home's Pollen chip, left of Full Journey: shown once the server has Pollen on
## and a balance is known (presentation/pollen_play_flow.gd chip).
## A new chip only when what it shows changed, so a refresh never replaces one under a finger.
func _refresh_pollen_chip() -> void:
	if mode != "home" or not is_instance_valid(home_menu_view) or not home_menu_view.is_inside_tree(): return
	if not home_menu_view.show_pollen(pollen_play_flow.chip_state(), pollen_play_flow.chip): return
	if is_instance_valid(home_stage_view): home_stage_view.set_header_actions(home_menu_view.header_actions())

## An internal child, like StoreFlow.
func _host_journey_flow() -> JourneyFlow:
	var flow := JourneyFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	return flow

## Levels opened with Fruits for services/chapter_unlocks.gd progress: {"on":
## the server sells them now, "open": the level ids paid for}, from the Fruits
## this phone keeps (services/fruit_wallet.gd); {} while signed out.
func _fruit_levels() -> Dictionary:
	var scope := _names_scope()
	if scope.is_empty(): return {}
	var fruits: RefCounted = wardrobe_client().fruits
	return {"on": fruits.level_unlocks_on(scope.server, scope.owner), "open": fruits.opened_levels(scope.server, scope.owner)}

## The server and player that key the names and friends this phone keeps, or {}.
func _names_scope() -> Dictionary:
	if api == null or not _relay_identity().ready: return {}
	return {"server": str(api.base_url), "owner": str(api.player_id)}

## An internal child, like StoreFlow.
func _host_settings_flow() -> SettingsFlow:
	var flow := SettingsFlow.new(self)
	add_child(flow,false,Node.INTERNAL_MODE_BACK)
	flow.home_requested.connect(_show_home)
	return flow

func _play_store_enabled() -> bool:
	return Purchases.store_enabled(config)

func _open_google_play() -> void:
	OS.shell_open(UpdateGate.PLAY_LISTING_URL)

func _hosting_entitled() -> bool:
	return _hosting_lock_reason().is_empty()

## Why hosting a Full Journey chapter is locked, from the one shared rule
## (Purchases.hosting_lock_reason). Reads cached entitlement only, never a per-screen store query.
func _hosting_lock_reason() -> String:
	return Purchases.hosting_lock_reason(_store_owned())

## The identity half of the store's readiness: a saved identity that no load,
## recovery, restart or deletion holds.
func _store_identity_settled() -> bool:
	return not api.device_token.is_empty() and not identity_loading and not identity_busy and not identity_restart_required and pending_recovery.is_empty() and deleted_identity_owner.is_empty() and not saves.data.has(DeletedPhotos.MARKER_KEY)

## A loaded identity that purchases may bind their session to.
func _purchase_session_identity() -> bool:
	return identity_read_state == IdentityReadState.LOADED and not identity_restart_required and not identity_loading and not identity_busy and pending_recovery.is_empty() and not saves.data.has(DeletedPhotos.MARKER_KEY)

## Full Journey access at the last store report, so the day it ends is said once.
var _full_journey_was_owned := false

func _customer_info_changed(_payload: Dictionary) -> void:
	# The store's own word: a Tester switching Full Journey off is not the store ending it.
	var owned: bool = purchases.has_entitlement()
	if _full_journey_was_owned and not owned: toast.post(PlayerCopy.FULL_JOURNEY_ENDED)
	_full_journey_was_owned = owned
	# Full Journey's music starts coming now, not at the downloader's next look.
	if is_instance_valid(FileDownloads.current): FileDownloads.current.scan()
	# The store often reports Full Journey after launch's first flush: the grant's wallet read then goes now, not on the next resume.
	if pollen_client != null and _full_journey_access(): pollen_client.flush()
	# The store may finish loading after the grid opens. Refresh the locks here;
	# button callbacks still check the current entitlement when pressed. The
	# store reports on every launch and resume, mostly with nothing new, and a
	# redraw frees the card under a finger, so only a change in access redraws,
	# after any tap in progress.
	if mode==JourneyFlow.MODE_JOURNEY:
		await journey_flow.access_changed()
	elif mode==RoomHubFlow.MODE_ROOMS and room_hub_flow.is_open():
		room_hub_flow.redraw_chapters()

func _load_saved_identity() -> void:
	if identity_loading or identity_busy or identity_restart_required:
		return
	_invalidate_relay_identity(false)
	identity_read_state=IdentityReadState.LOADING
	identity_loading=true
	pending_recovery_unusable=false
	recovery_read_failed=false
	# A saved rotation takes precedence over possibly revoked device credentials.
	recovery_read_request=secrets.get_secret("recovery_pending")

func _secret_completed(id: String, operation: String, payload: Dictionary) -> void:
	secret_results[id]={"ok":true,"payload":payload}
	if id==recovery_read_request and operation=="get":
		secret_results.erase(id)
		if payload.get("found") is bool and payload.found==false and payload.get("value")==null:
			identity_request=secrets.get_secret("player_identity")
			return
		identity_loading=false
		identity_read_state=IdentityReadState.FAILED
		if payload.get("found") is bool and payload.found==true and payload.get("value") is String:
			var saved: Variant=LocalSave.parse_json(payload.value)
			if RecoveryDetails.valid_pending(saved):
				pending_recovery=saved
				identity_read_state=IdentityReadState.RECOVERY_PENDING
				identity_restart_required=true
				_news(PlayerCopy.MAIN_B3B03D36065F)
			else:
				# The server accepts only the formats valid_pending checks, so
				# this request never rotated anything and holds no live credentials.
				pending_recovery_unusable=true
		else:
			recovery_read_failed=true
	elif id==identity_request and operation=="get":
		identity_loading=false
		# Only an explicit not-found response permits a new identity. Failed
		# decryption or malformed stored data must never become a fresh install.
		identity_read_state=IdentityReadState.FAILED
		if payload.get("found") is bool and payload.found==false and payload.get("value")==null:
			identity_read_state=IdentityReadState.MISSING
		elif payload.get("found") is bool and payload.found==true and payload.get("value") is String:
			var identity: Variant=LocalSave.parse_json(payload.value)
			if identity is Dictionary and identity.get("player_id") is String and identity.get("device_token") is String and not identity.player_id.is_empty() and not identity.device_token.is_empty() and _kept_identity_unchecked(payload,identity):
				# An iPhone reinstall kept it in the Keychain: the server says it still exists first.
				secret_results.erase(id)
				_check_kept_identity(identity)
				return
			if identity is Dictionary and identity.get("player_id") is String and identity.get("device_token") is String and not identity.player_id.is_empty() and not identity.device_token.is_empty():
				identity_read_state=IdentityReadState.LOADED
				identity_data=identity
				api.player_id=identity.player_id
				api.device_token=identity.device_token
				if saves.data.has(DeletedPhotos.MARKER_KEY):
					identity_restart_required=true
					deleted_identity_owner=DeletedPhotos.marker_owner(saves.data[DeletedPhotos.MARKER_KEY])
				store_flow.configure_purchases()
		if saves.data.has(DeletedPhotos.MARKER_KEY):
			identity_restart_required=true
			deleted_identity_owner=DeletedPhotos.marker_owner(saves.data[DeletedPhotos.MARKER_KEY])
		secret_results.erase(id)
	# Settings' Account & recovery shows rows by identity state, and Home's Pollen surfaces follow it.
	if id in [identity_request,recovery_read_request]:
		settings_flow.refresh()
		_follow_identity()

## An identity an earlier install left in the iPhone Keychain (the store reads it "kept"), or one
## whose check could not reach the server last time, is checked once before it is used.
func _kept_identity_unchecked(payload: Dictionary, identity: Dictionary) -> bool:
	return Typed.equal(payload.get("kept"), true) or Typed.equal(saves.data.get(KEPT_IDENTITY_UNCHECKED), identity.player_id)

## One GET /v1/identity with the kept credentials, before anything else uses them. Still there:
## used as it is. Gone (erased from another phone or the web): forgotten here, so this phone starts
## as a fresh install and the platform restore or a new friend code follows. No answer: used, and
## checked again on the next launch.
func _check_kept_identity(identity: Dictionary) -> void:
	identity_loading=true
	identity_read_state=IdentityReadState.LOADING
	api.player_id=identity.player_id
	api.device_token=identity.device_token
	var response: Dictionary={"ok":false,"status":0}
	if api.configured(): response=await api.request_json(HTTPClient.METHOD_GET,"/v1/identity")
	if not response.get("ok",false) and int(response.get("status",0))==401:
		var removed: Dictionary=await _await_secret(secrets.remove_secret("player_identity"))
		api.player_id=""
		api.device_token=""
		identity_loading=false
		identity_read_state=IdentityReadState.MISSING if removed.get("ok",false) and Typed.equal(removed.get("payload",{}).get("removed"),true) else IdentityReadState.FAILED
		if saves.data.has(KEPT_IDENTITY_UNCHECKED): saves.update_values({},[KEPT_IDENTITY_UNCHECKED])
	else:
		var checked: bool=response.get("ok",false) and response.get("data") is Dictionary and Typed.equal(response.data.get("player_id"),identity.player_id)
		if checked and saves.data.has(KEPT_IDENTITY_UNCHECKED): saves.update_values({},[KEPT_IDENTITY_UNCHECKED])
		elif not checked and not Typed.equal(saves.data.get(KEPT_IDENTITY_UNCHECKED),identity.player_id): saves.update_values({KEPT_IDENTITY_UNCHECKED:identity.player_id})
		identity_loading=false
		identity_read_state=IdentityReadState.LOADED
		identity_data=identity
		if saves.data.has(DeletedPhotos.MARKER_KEY):
			identity_restart_required=true
			deleted_identity_owner=DeletedPhotos.marker_owner(saves.data[DeletedPhotos.MARKER_KEY])
		store_flow.configure_purchases()
	settings_flow.refresh()
	_follow_identity()

func _secret_failed(id: String, _operation: String, code: String) -> void:
	secret_results[id]={"ok":false,"code":code}
	if id==identity_request or id==recovery_read_request:
		if id==recovery_read_request: recovery_read_failed=true
		identity_loading=false
		identity_read_state=IdentityReadState.FAILED
		secret_results.erase(id)
		settings_flow.refresh()

func _await_secret(id: String, wait_ms: int = 10000) -> Dictionary:
	var deadline := Time.get_ticks_msec()+wait_ms
	while not secret_results.has(id) and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	var result: Dictionary=secret_results.get(id,{"ok":false,"code":"storage_timeout"})
	secret_results.erase(id)
	return result

## Leaving a room or a failed room request lands on the hub. When the hub
## cannot open (no service or identity), Home is the safe place instead.
func _return_to_room_hub(notice: String = "", refresh: bool = true) -> void:
	relay_lobby_flow.cancel()
	if not api.configured() or not _relay_identity().ready:
		_show_home()
		if not notice.is_empty(): _toast(notice)
		return
	# A duel's Play goes back to its duel, never to the hub (presentation/duels/duels_flow.gd).
	if duels_flow.return_instead(notice): return
	room_hub_flow.open_hub(notice,refresh)

## The server removed a room from the hub: this device forgets its share and its alert.
func forget_removed_room(version: int, room_id: String) -> void:
	if friend_room_events != null: friend_room_events.forget({"api_version":version,"room_id":room_id})
	if friend_share_target.get("api_version") == version and friend_share_target.get("room_id") == room_id: friend_share_target = {}
	_friends_client(true).unshare_closed(version, room_id)

func _friend_display_name(friend: String) -> String:
	## One place to turn a friend's or room partner's player id into the name
	## shown on screen (FriendNicknames.display_name): their local nickname, then
	## the name they chose, then their anonymous name while names are on, else
	## "a friend". Never the raw id.
	if friend.is_empty(): return ""
	if friend_nicknames == null: return FriendNicknames.FALLBACK
	return friend_nicknames.display_name(str(api.base_url),str(api.player_id),friend)

## Lets a tap for another room (`wanted`) go on while the turn of the room just
## left is still on its way (services/relay_online_session.gd let_turn_go).
func let_turn_go(wanted: String = "") -> void:
	if relay_session != null and relay_session.has_method("let_turn_go"): relay_session.let_turn_go(wanted)

## Turns finished in rooms that are not open go out again (services/unsent_turns.gd):
## after the launch and resume read, back online, and on the rooms page.
func send_unsent_turns(back_online: bool = false) -> void:
	if relay_session != null and relay_session.has_method("unsent") and not application_backgrounded: relay_session.unsent().send(back_online)

## What a hub tap that opens or makes a chapter room waits for: the room session.
func _room_session_idle(wanted: String = "") -> bool:
	let_turn_go(wanted)
	return relay_session == null or not relay_session.busy()

## Duels from Home's row, while the server has them on (presentation/duels/duels_flow.gd).
## The row can show from the public switch alone, so the tap reads this
## session's capabilities first when they are missing or say off (a newer
## public answer may have said on); the lobby opens only on them, and an
## answer that says off hides the row (services/server_switches.gd).
func _show_duels(report: Callable = Callable()) -> void:
	if _online_gated() or _offline_blocked(report): return
	var view := store_view_generation
	var lifecycle := lifecycle_generation
	var current := func() -> bool: return view == store_view_generation and lifecycle == lifecycle_generation and not application_backgrounded and not duels_flow.is_open() and not friends_flow.is_open()
	if not await _ensure_identity(report): return
	if not current.call(): return
	ensure_relay_session()
	let_turn_go()
	if relay_session.capabilities.is_empty() or not duels_flow.supported():
		# A busy session would refuse the read and drop what it knows: the tap says so instead.
		# A capabilities read out (Home's launch read) is no refusal: the read below takes its answer.
		if session_busy():
			_report(report,PlayerCopy.ROOMS_API_DA75E6F7A674)
			return
		var session: RefCounted = relay_session
		var loaded: bool = await session.load_capabilities()
		if not current.call() or relay_session != session: return
		if not loaded:
			_report(report,session.last_error if not session.last_error.is_empty() else PlayerCopy.RELAY_ONLINE_SESSION_268ED4C8A12F)
			return
	if not duels_flow.supported():
		_refresh_home_switches()
		_report(report,PlayerCopy.REFUSED_DUELS_OFF)
		return
	room_hub_flow.drop()
	duels_flow.open()

## A game ran out of time (services/expired_games.gd): the shared toast with its case line and one button going to
## where the player starts the next one, Duels for a duel, the rooms page for a friend queue or a room invite.
## With Duels already up, the button closes what is over the lobby and starts a duel there; Friends closes first.
## Several at once wait their turn in the toast's queue. The button runs once nothing is playing (Toast.when_free).
func _show_expired_game(kind: String, extra: Dictionary) -> void:
	var to_rooms: bool = kind in [ExpiredGames.QUEUE_FRIEND, ExpiredGames.INVITE]
	var words := ExpiredGames.words(kind, extra)
	toast.post(words.line, Toast.CLOCK_ICON, words.go, func() -> void:
		if friends_flow.is_open():
			_leave_layers()
			_show_home()
		if to_rooms: room_hub_flow.show_rooms()
		elif duels_flow.is_open(): duels_flow.start_new()
		else: _show_duels(), func() -> bool: return not in_play() and not identity_busy and _top_modal() == null, Callable(), "", str(extra.get("about", "")))

func _show_friends(report: Callable = Callable(), platform: bool = true, overview_host: bool = false) -> void:
	if _online_gated(): return
	var from_home := mode == "home"
	var view := store_view_generation
	var lifecycle := lifecycle_generation
	if not await _ensure_identity(report, platform): return
	if view != store_view_generation or lifecycle != lifecycle_generation or application_backgrounded or friends_flow.is_open(): return
	# Friends is a full-screen takeover. Release the room hub so it cannot sit
	# behind the Friends layer and intercept input while Friends is open.
	room_hub_flow.drop()
	friends_flow.open(from_home, overview_host)

## Friends leads to Play with a friend or a room: the hub's mode is set before
## the Friends layer closes, so its close callback does not navigate again.
func _friends_to_rooms() -> void:
	mode = RoomHubFlow.MODE_ROOMS
	ui.visible = true

func _current_room_share_allowed(target: Dictionary) -> bool:
	if application_backgrounded or not _relay_identity().ready or not FriendsClient._room(target): return false
	var room := {}
	if target.api_version == 2:
		if mode != "relay_online" or not is_instance_valid(relay_child) or relay_session == null or relay_session.coordinator == null or relay_child.journey != relay_session.coordinator: return false
		room = relay_session.coordinator.snapshot()
	return room.get("room_id") == target.room_id and room.get("host_id") == api.player_id

func _room_share_changed(target: Dictionary) -> void:
	if target.get("api_version") == 2 and is_instance_valid(relay_child) and relay_child.has_method("update_share_controls"): relay_child.update_share_controls()

func _friends_route_context() -> Dictionary:
	return {"view":store_view_generation,"lifecycle":lifecycle_generation,"identity":_identity_context(),"mode":mode}

func _friends_route_current(context: Dictionary) -> bool:
	return not application_backgrounded and _relay_identity().ready and context == _friends_route_context()

func _relay_identity() -> Dictionary:
	return {"ready": api != null and not identity_loading and not identity_busy and not identity_restart_required and pending_recovery.is_empty() and identity_read_state==IdentityReadState.LOADED and not api.player_id.is_empty() and not api.device_token.is_empty(), "player_id": str(api.player_id) if api != null else "", "epoch": relay_identity_epoch}

func _new_relay_session() -> RefCounted:
	if shared_replays == null: shared_replays = SharedReplays.new(api,_relay_identity)
	_wire_shared_history()
	if _relay_online == null: _relay_online = LazyScripts.take(RELAY_ONLINE)
	var session: RefCounted = _relay_online.new(api,_relay_identity)
	# A join carries the chapters open to this player (services/chapter_unlocks.gd).
	session.join_unlocks = _chapter_unlocks
	session.accepted_pair_cache = shared_replays.cache_accepted_receipt
	if pollen_client != null: session.pollen_flush = pollen_client.flush
	session.replay_archive_cache = shared_replays.cache_transferred_entries
	session.replay_history_cache = shared_replays.cache_history_pairs
	# The player's Photos switch (Settings, off by default), which the session follows with the server's own photo switches.
	session.photos_setting = func() -> bool: return bool(saves.data.settings.get("photos", false))
	session.room_on_screen = func() -> bool: return is_instance_valid(relay_child) or mode == RelayLobbyFlow.MODE_LOBBY
	session.unsent().changed.connect(room_hub_flow.unsent_changed)
	session.unsent().wait_over.connect(send_unsent_turns)
	return session

## Android backs up when the phone is idle; the list it follows is refreshed whenever
## the app goes to the background, so it names the files saved since.
func _write_backup_plan() -> void:
	if OS.get_name() == "Android": BackupPlan.write()

## Replays plays a part the server let go from this phone's copy of its attempt.
func _wire_shared_history() -> void:
	shared_replays.history_pair = _history_pair
	shared_replays.ask_for_attempt = _ask_for_attempt
	shared_replays.turn_tries_supported = _turn_tries_supported
	shared_replays.end_reactions_supported = _end_reactions_supported

func _history_pair(room_id: String, chapter_key: String, pair_id: String) -> Dictionary:
	ensure_relay_session()
	return relay_session.history_pair(room_id, chapter_key, pair_id)

func _ask_for_attempt(room_id: String, position: int) -> void:
	ensure_relay_session()
	if relay_session.capabilities.is_empty(): await relay_session.load_capabilities()
	await relay_session.want_room_attempt(room_id, position)

func _turn_tries_supported() -> bool:
	ensure_relay_session()
	if relay_session.capabilities.is_empty(): await relay_session.load_capabilities()
	return relay_session.turn_tries_supported()

func _end_reactions_supported() -> bool:
	ensure_relay_session()
	if relay_session.capabilities.is_empty(): await relay_session.load_capabilities()
	return relay_session.end_reactions_supported()

func _invalidate_relay_identity(clear_notifications: bool = true) -> void:
	replays_flow.invalidate_identity()
	# A returning Main re-reads the same credentials before reusing its session.
	# Recovery/deletion clear authority; ordinary identity loading only holds it.
	Purchases.suspend_session(clear_notifications)
	friend_share_target = {}
	_keepsake_identity.clear()
	if friends_client != null: friends_client.invalidate()
	if friend_room_events != null: friend_room_events.invalidate()
	notification_flow.forget_friends_news()
	room_hub_flow.drop()
	if friends_flow.is_open():
		if mode == FriendsFlow.MODE_FRIENDS: mode = RoomHubFlow.MODE_ROOMS
		friends_flow.close()
		ui.visible = true
	if duels_flow.is_open():
		if mode == DuelsFlow.MODE_DUELS: mode = RoomHubFlow.MODE_ROOMS
		duels_flow.close()
		ui.visible = true
	if is_instance_valid(friend_presence): friend_presence.set_identity({})
	_presence_gate.reset()
	if purchases is Purchases: purchases.invalidate_review_access()
	if clear_notifications and is_instance_valid(turn_notifications):
		turn_notifications.invalidate_identity()
	# Recovery or deletion drops an unopened invite link with the old account.
	if clear_notifications: invite_link_pending = ""
	lifecycle_generation += 1
	relay_identity_epoch += 1
	relay_lobby_flow.cancel()
	if relay_session != null:
		relay_session.invalidate_identity()
	if is_instance_valid(relay_child):
		relay_child.identity_invalidated()
	if is_instance_valid(safety_screen):
		safety_screen.client.invalidate()
		safety_screen.queue_free()
		safety_screen = null
		ui.visible = true
	if shared_replays!=null: shared_replays.invalidate_identity()
	if is_instance_valid(shared_replay_child): shared_replay_child.identity_invalidated()
	if is_instance_valid(photo_transfer_child):
		if photo_transfer_child.has_method("identity_invalidated"): photo_transfer_child.identity_invalidated()
		elif photo_transfer_child.has_method("invalidate"): photo_transfer_child.invalidate()

## A room flow that stopped before drawing anything (the caller already left
## the hub or Friends) returns to the hub instead of leaving a bare screen.
func _settle_room_flow() -> void:
	# The reason moves from the pop-up into the hub's notice, where it stays.
	if mode in [RoomHubFlow.MODE_ROOMS, RelayLobbyFlow.MODE_LOBBY] and not room_hub_flow.is_open(): _return_to_room_hub(toast.take_plain())

## The Friends client; made here on first use when create is set.
func _friends_client(create: bool) -> RefCounted:
	if create and friends_client == null:
		friends_client = FriendsClient.new(api,_relay_identity)
		friends_client.live_health(live_connection.healthy())
	return friends_client

func _friend_events() -> FriendRoomEventsClient:
	if friend_room_events == null: friend_room_events = FriendRoomEventsClient.new(api,_relay_identity)
	return friend_room_events as FriendRoomEventsClient

func _enter_online_relay() -> void:
	if relay_session == null or relay_session.coordinator == null or relay_session.busy() or is_instance_valid(relay_child):
		return
	lifecycle_generation += 1
	_yield_keepsake_check()
	room_hub_flow.release()
	mode = "relay_online"
	# A duel's room is never offered to friends: only its pair may join it.
	friend_share_target = {} if relay_session.coordinator.duel_room() else {"api_version":2,"room_id":relay_session.coordinator.snapshot().room_id}
	_set_world_visible(false)
	ui.visible = false
	soundscape.set_covered(true)
	relay_child = LazyScripts.fetch(RELAY_PREVIEW).new()
	relay_child.chapter_key = relay_session.chapter_key()
	relay_child.online_session = relay_session
	relay_child.letter_unlocks = _chapter_unlocks
	# The room's world builds over frames behind its loading card, not in this frame.
	relay_child.staged_room_open = true
	relay_child.photo_native = photo_native
	relay_child.friend_presence = friend_presence
	relay_child.live_connection = live_connection
	relay_child.settings = saves.data.settings.duplicate(true)
	relay_child.save_photo_prompt_preference = settings_flow.save_photo_prompt_preference
	relay_child.turn_notification_status = notification_flow.status
	relay_child.enable_turn_notifications = notification_flow.enable
	relay_child.offer_redo_alerts = notification_flow.offer_redo_alerts
	relay_child.share_current_room = room_sharing.share
	relay_child.room_share_state = room_sharing.view
	relay_child.partner_friends = partner_friends
	# An item bloom's Wear it, offered while the Wardrobe is on (presentation/wardrobe_flow.gd).
	if is_instance_valid(wardrobe_flow):
		relay_child.wear_item = wardrobe_flow.wear_item
		relay_child.wear_available = wardrobe_flow.available
	relay_child.board_line = board_feedback.line_for
	relay_child.pollen_scope = _names_scope
	relay_child.player_host = self
	if pollen_client != null: relay_child.solo_finished = pollen_client.note_solo_clear
	relay_child.people_flow = friends_flow
	relay_child.closed.connect(_leave_online_relay)
	relay_child.new_room_requested.connect(func(key: String) -> void: _new_room_after_leave = key)
	add_child(relay_child)
	duels_flow.room_opened()
	_sync_presence()

## Start over on a room this phone could not verify (relay_preview.gd): the
## chapter whose new room is hosted once the room screen has closed.
var _new_room_after_leave := ""

func _leave_online_relay() -> void:
	var new_room := _new_room_after_leave
	_new_room_after_leave = ""
	var landing: String = str(relay_child.leave_target) if is_instance_valid(relay_child) else LeaveRoute.ROOMS
	# A duel's room with nothing left to play goes on to its duel, not the hub.
	var duel_room: String = relay_child.finished_duel_room() if is_instance_valid(relay_child) and new_room.is_empty() else ""
	if is_instance_valid(relay_child):
		remove_child(relay_child)
		relay_child.queue_free()
	relay_child = null
	_set_world_visible(true)
	ui.visible = true
	soundscape.set_covered(false)
	lifecycle_generation += 1
	_sync_presence()
	if new_room.is_empty() and landing == LeaveRoute.HOME:
		# The Home button: the same leave as Back, landing on Home.
		relay_lobby_flow.cancel()
		_show_home()
		if relay_session != null and not str(relay_session.last_error).is_empty(): _toast(str(relay_session.last_error))
	elif not duel_room.is_empty():
		relay_lobby_flow.cancel()
		duels_flow.show_room_result(duel_room)
	else:
		_return_to_room_hub("" if not new_room.is_empty() else relay_session.last_error if relay_session != null else "",false)
	_deliver_then_refresh_hub.call_deferred()
	if not new_room.is_empty(): room_hub_flow.host_again(new_room)

## The one replay delivery after leaving play goes first; the hub reads its
## rooms after, so neither request finds the API busy and gives up.
func _deliver_then_refresh_hub() -> void:
	await replays_flow.deliver_completed_replay()
	if room_hub_flow.is_open() and mode == RoomHubFlow.MODE_ROOMS: room_hub_flow.refresh()
	else: send_unsent_turns()

## A friend code on this phone, made or brought back if needed. `platform`: also the server's
## platform account rule (platform_games_flow.gd require_platform) for an online tap; the identity's
## own screens and the Full Journey store pass false (the server never gates them).
## `always`: Restore purchases, which must always work, still offers the Play Games / Game Center
## friend code first, but a "Not now" (or none to bring back) makes a new one instead of stopping.
func _ensure_identity(report: Callable = Callable(), platform: bool = true, always: bool = false) -> bool:
	if not await _ensure_friend_code(report, always): return false
	return not platform or await platform_games_flow.require_platform(report)

func _ensure_friend_code(report: Callable = Callable(), always: bool = false) -> bool:
	if saves.data.has(DeletedPhotos.MARKER_KEY) or not deleted_identity_owner.is_empty():
		_report(report,PlayerCopy.MAIN_A9AD59F7E952)
		return false
	if not pending_recovery.is_empty():
		_report(report,PlayerCopy.MAIN_0F8B4A22AEFC)
		return false
	if identity_restart_required:
		_report(report,PlayerCopy.MAIN_5BC549F4B951)
		return false
	if identity_loading:
		var deadline := Time.get_ticks_msec()+10000
		while identity_loading and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
		if identity_loading:
			_report(report,PlayerCopy.MAIN_29B12DE56EEF)
			return false
	if not api.player_id.is_empty() and not api.device_token.is_empty():
		return true
	if identity_busy:
		_report(report,PlayerCopy.MAIN_21155817127A)
		return false
	if not secrets.is_available():
		_report(report,PlayerCopy.for_platform(PlayerCopy.MAIN_3E8E7DA4CEE6,PlayerCopy.MAIN_3E8E7DA4CEE6_IOS))
		return false
	if identity_read_state!=IdentityReadState.MISSING:
		_report(report,PlayerCopy.MAIN_F0A53024D858)
		return false
	# A friend code this Play Games or Game Center account already has comes back first; no new one
	# is made while it could (presentation/platform_games_flow.gd before_new_identity).
	var quiet: Callable = func(_text: String) -> void: pass
	var before: String = await platform_games_flow.before_new_identity(quiet if always else report)
	if before == "stop" and not always: return false
	# Another tap made or brought one meanwhile: it is the one, never a second.
	var wait_until := Time.get_ticks_msec()+10000
	while identity_busy and Time.get_ticks_msec()<wait_until:
		await get_tree().process_frame
	if not api.player_id.is_empty() and not api.device_token.is_empty():
		return true
	if before == "restored" or identity_busy or identity_restart_required or identity_read_state!=IdentityReadState.MISSING:
		_report(report,PlayerCopy.MAIN_21155817127A)
		return false
	if identity_wait.holding():
		_report(report,PlayerCopy.IDENTITY_TOO_MANY_NEW)
		return false
	return (await _create_identity(report)).ok

## Whether a solo level, which this is about to hand over to, may make the friend code by itself
## (presentation/level_account.gd): only a phone known to have none, with nothing about one waiting.
func quiet_identity_allowed() -> bool:
	return api.configured() and secrets.is_available() and identity_read_state==IdentityReadState.MISSING and not identity_loading and not identity_busy and not identity_restart_required \
		and pending_recovery.is_empty() and deleted_identity_owner.is_empty() and not saves.data.has(DeletedPhotos.MARKER_KEY) and not identity_wait.holding()

## Asks the server for a new friend code and keeps it: the reply, ok once it is in secure storage.
## Too many new players at this address starts the saved wait (presentation/identity_wait.gd). The
## callers have checked that one may be made now.
func _create_identity(report: Callable = func(_text: String) -> void: pass) -> Dictionary:
	identity_busy=true
	var response: Dictionary=await IdentityCreate.make(api,func(value: String) -> Dictionary: return await _await_secret(secrets.put_secret("player_identity",value)))
	identity_busy=false
	if not response.ok:
		if str(response.get("code",""))==IdentityCreate.NOT_STORED:
			identity_read_state=IdentityReadState.FAILED
			_report(report,PlayerCopy.MAIN_71B742112D9F)
		elif str(response.get("code",""))==IdentityWait.CODE:
			identity_wait.start(int(response.get("retry_after_ms",0)))
			_report(report,PlayerCopy.IDENTITY_TOO_MANY_NEW)
		else: _report(report,response.error)
		return response
	identity_wait.clear()
	identity_read_state=IdentityReadState.LOADED
	identity_data=response.data.duplicate(true)
	store_flow.configure_purchases()
	settings_flow.refresh()
	_follow_identity()
	return response

func _scroll_list(card: VBoxContainer, scrolling: bool=true) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",10)
	if scrolling:
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size=Vector2(600,270)
		# Every row passes drags up, including plain _button links.
		ControlTheme.touch_scroll(scroll)
		card.add_child(scroll)
		scroll.add_child(list)
	else:
		card.add_child(list)
	return list

func _set_world_visible(value: bool) -> void:
	if is_instance_valid(world):
		world.visible = value
	_sync_world_processing()

func _sync_world_processing() -> void:
	if not is_instance_valid(world):
		_suspended_world_id = 0
		return
	var world_id := world.get_instance_id()
	if application_backgrounded or not world.visible or _world_covered:
		if _suspended_world_id != world_id:
			_suspended_world_id = world_id
			_world_was_processing = world.is_processing()
		world.set_process(false)
	elif _suspended_world_id == world_id:
		world.set_process(_world_was_processing)
		_suspended_world_id = 0
	else:
		_suspended_world_id = 0

## Friends, the room hub and Safety are opaque full-screen layers, and full pages
## (chapters, Replays, Together, the Wardrobe, the Pollen store) sit behind a
## shade of 0.9 or more. Behind all of them the
## 3D Home world was still drawn (some 400 draw calls) and run every frame.
## Behind an opaque layer it is simply not drawn or run. Behind a page shade a
## still of it (one render through its own camera) takes its place under the
## shade, so the page looks the same. The live world returns when they close;
## its own visibility is left to its owners.
## The still lives while the world is frozen behind it: a page that redraws
## behind a new shade gets the same still back, with no new render or readback
## and the 3D pass left off. It is retaken when the world, its camera, the
## screen size or the render scale changed, and let go once the live world shows.
const FROZEN_SHADE_ALPHA := 0.85
var _backdrop_view: SubViewport
var _backdrop_shade_id := 0
var _backdrop_frames := 0
var _backdrop_ready := false
var _backdrop_still: Texture2D
var _backdrop_key: Array = []
## Reads the rendered still from its view; a test stands in here for a
## renderer that gives no image (headless).
var backdrop_reader: Callable

func _service_world_cover() -> void:
	var shade: ColorRect = overlay_shade if is_instance_valid(overlay_shade) and overlay_shade.color.a >= FROZEN_SHADE_ALPHA and overlay.visible and is_instance_valid(world) and world.visible and not application_backgrounded else null
	var shade_id := shade.get_instance_id() if shade != null else 0
	if shade_id != _backdrop_shade_id: _start_backdrop(shade)
	elif shade != null and not _backdrop_ready and is_instance_valid(_backdrop_view): _finish_backdrop(shade)
	# A shared replay draws its own world, even over Friends (a leaderboard run) or Duels (the other pair's run).
	var covered := not is_instance_valid(shared_replay_child) and (is_instance_valid(stamp_page) and stamp_page.is_inside_tree() or friends_flow.is_open() or duels_flow.is_open() or room_hub_flow.is_open() or settings_flow.is_open() or is_instance_valid(safety_screen) or (shade != null and _backdrop_ready))
	if not covered and _backdrop_still != null:
		_backdrop_still = null
		_backdrop_key = []
	if covered == _world_covered: return
	_world_covered = covered
	get_viewport().disable_3d = covered
	_sync_world_processing()

## How often this screen needs drawing (services/frame_policy.gd): chapters
## and replays answer for themselves; a chapter's loading card needs full
## rate; every menu, card and page is calm
## (touching the screen, Home's camera included, brings full rate back).
func frame_demand() -> String:
	if not capture_path.is_empty(): return Frames.ACTIVE
	if is_instance_valid(relay_child): return relay_child.frame_demand() if relay_child.has_method("frame_demand") else Frames.ACTIVE
	if is_instance_valid(_chapter_opening): return Frames.ACTIVE
	if is_instance_valid(shared_replay_child): return Frames.ACTIVE if shared_replay_child.get("mode") in ["replay", "bloom"] else Frames.CALM
	# A keepsake playing its tap at Home moves for a few seconds, then settles.
	if mode == "home" and is_instance_valid(home_stage_view) and home_stage_view.keepsake_playing(): return Frames.ACTIVE
	return Frames.CALM

## Renders the world once, through a copy of its camera, for the page shade.
func _start_backdrop(shade: ColorRect) -> void:
	if is_instance_valid(_backdrop_view): _backdrop_view.queue_free()
	_backdrop_view = null
	_backdrop_shade_id = shade.get_instance_id() if shade != null else 0
	_backdrop_ready = false
	_backdrop_frames = 0
	if shade == null or not is_instance_valid(world.get("camera")): return
	var source: Camera3D = world.camera
	if _backdrop_still != null and _backdrop_key_for(source) == _backdrop_key:
		_place_still(shade, _backdrop_still)
		return
	_backdrop_still = null
	_backdrop_key = []
	var view := SubViewport.new()
	view.size = get_viewport().size
	view.world_3d = get_viewport().world_3d
	# The same render scale as the live world (GraphicsPolicy), not native.
	view.scaling_3d_mode = get_viewport().scaling_3d_mode
	view.scaling_3d_scale = get_viewport().scaling_3d_scale
	view.msaa_3d = get_viewport().msaa_3d
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var lens := Camera3D.new()
	lens.projection = source.projection
	lens.keep_aspect = source.keep_aspect
	lens.fov = source.fov
	lens.size = source.size
	lens.near = source.near
	lens.far = source.far
	lens.h_offset = source.h_offset
	lens.v_offset = source.v_offset
	lens.cull_mask = source.cull_mask
	lens.environment = source.environment
	view.add_child(lens)
	add_child(view)
	lens.global_transform = source.global_transform
	lens.current = true
	_backdrop_view = view

## What a still shows: this world through this camera, at this size, scale and
## quality. Low and Balanced share a scale, so the quality tells their
## backdrop detail and lighting apart.
func _backdrop_key_for(source: Camera3D) -> Array:
	var root := get_viewport()
	return [world.get_instance_id(), source.get_instance_id(), source.global_transform, source.fov, source.size,
		source.h_offset, source.v_offset, root.size, root.scaling_3d_scale, root.msaa_3d, GraphicsPolicy.signature(saves.data.settings.get("graphics_quality"))]

## Puts the still under the shade once it is rendered. A renderer that gives
## no image (headless) keeps the live world.
func _finish_backdrop(shade: ColorRect) -> void:
	_backdrop_frames += 1
	if _backdrop_frames < 2: return
	var image: Image = null
	if backdrop_reader.is_valid(): image = backdrop_reader.call(_backdrop_view)
	else:
		# A view with no texture (headless) has no picture to read.
		var texture := _backdrop_view.get_texture()
		if texture != null: image = texture.get_image()
	_backdrop_view.queue_free()
	_backdrop_view = null
	if image == null or image.is_empty(): return
	_backdrop_still = ImageTexture.create_from_image(image)
	# Keyed on the camera as the still freezes it: the live world ran on while
	# the still rendered and stops from here, so a redraw finds it unchanged.
	if is_instance_valid(world.get("camera")): _backdrop_key = _backdrop_key_for(world.camera)
	_place_still(shade, _backdrop_still)

func _place_still(shade: ColorRect, texture: Texture2D) -> void:
	var still := TextureRect.new()
	still.name = "FrozenWorld"
	still.texture = texture
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_SCALE
	still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	still.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SafeArea.bleed(still)
	shade.get_parent().add_child(still)
	shade.get_parent().move_child(still, shade.get_index())
	_backdrop_ready = true

func _background_application() -> void:
	if application_backgrounded:
		return
	application_backgrounded=true
	_sync_world_processing()
	if is_instance_valid(soundscape):
		soundscape.set_backgrounded(true)
	lifecycle_generation+=1

func _resume_application() -> void:
	# Android may deliver more than one resume/focus notification. A single
	# background-to-foreground transition schedules only one refresh.
	if not application_backgrounded:
		return
	application_backgrounded=false
	_sync_world_processing()
	store_flow.resume_purchase_access()
	if is_instance_valid(soundscape):
		# A full-screen child that covers Home (a room, a Together replay, Photo
		# transfer) keeps it covered: that is set_covered's, not this.
		soundscape.set_backgrounded(false)
	lifecycle_generation+=1
	if app_status != null and app_status.due(): _check_app_status()
	if pollen_client != null: pollen_client.flush()
	_refresh_home_pollen()
	# Do not resume the simulation automatically. The player explicitly presses
	# Continue on the pause card, keeping the recording clock under their control.

## Asks whether this build must update before playing online: at launch, and on a
## resume once the last answer is six hours old. A later answer replaces an earlier
## one, so "off" or any error lifts a block. The same answer brings Home's public
## switches; one without them (offline, a 429, an older server) keeps those known.
func _check_app_status() -> void:
	if app_status == null or app_status.busy: return
	await app_status.check()
	# Kept for the server that answered.
	if not app_status.switches.is_empty(): ServerSwitches.shared().note(app_status.base_url, app_status.switches)
	if _update_gate_active(): return
	update_gate_dismissed = false
	if mode == "update_gate": _show_home()

## Entry points that need the server ask too: while the phone is offline
## (services/connectivity.gd) they say why and ask the server once, instead of
## trying. Their buttons are greyed already (presentation/offline_hold.gd); this
## covers routes with no button (a notification, a link).
func _offline_blocked(report: Callable = Callable()) -> bool:
	return OfflineHold.refuse(func(text: String) -> void: _report(report,text))

## The music that is not in the app (services/file_downloads.gd): the owned records' as soon as
## the wardrobe says they are owned, and the Full Journey levels' as soon as there is access.
func _start_downloads() -> void:
	var downloads := FileDownloads.shared(get_tree())
	downloads.base_url = api.base_url
	downloads.wanted.clear()
	RecordDownloads.attach(downloads, func() -> Array: return (Wardrobe.shared().active_view().get("items", []) as Array).filter(Records.is_record))
	downloads.busy = func() -> bool: return is_instance_valid(relay_child) or is_instance_valid(shared_replay_child) or is_instance_valid(_chapter_opening)
	downloads.arrived.connect(_download_arrived)
	if not Wardrobe.shared().changed.is_connected(downloads.scan): Wardrobe.shared().changed.connect(downloads.scan)
	# Its node goes in this frame after Main: the notice joins it there.
	_start_level_music.call_deferred(downloads)

## The notice this Main lent its toast to; it outlives Main, so _exit_tree tells it.
var _level_music_notice: Node

func _start_level_music(downloads: Node) -> void:
	if not is_inside_tree(): return
	var notice := LevelMusicNotice.attach(downloads, toast, _full_journey_access)
	_level_music_notice = notice
	notice.reduced = _reduce_motion_on
	notice.said = wardrobe_flow.record_failed
	downloads.scan()

## A method, never a lambda: the notice outlives this Main, and only a method can be asked
## safely whether its owner is still there.
func _reduce_motion_on() -> bool:
	return bool(saves.data.settings.get("reduced_motion", false))

## Home's island side, the part of Home toasts centre in (presentation/toast_spot.gd).
## Empty on any other screen.
func _home_island_area() -> Rect2:
	if mode != "home" or not is_instance_valid(home_menu_view) or not home_menu_view.is_visible_in_tree(): return Rect2()
	var safe := SafeArea.rect(get_viewport())
	var left: float = home_menu_view.global_position.x + UiTokens.HOME_PANEL_WIDTH
	return Rect2(left, safe.position.y, safe.end.x - left, safe.size.y)

func _download_arrived(id: String) -> void:
	soundscape.refresh_music()
	wardrobe_flow.record_arrived(id)

func _connectivity_changed(online: bool) -> void:
	wardrobe_flow.connectivity_changed(online)
	_refresh_home_pollen()
	# A bundle claim that failed offline is resent now, not at the next resume.
	if online and pollen_client != null: pollen_client.flush()
	if online: send_unsent_turns(true)

func _live_health_changed(healthy: bool) -> void:
	if healthy: Connectivity.shared().note_reached()
	if friends_client != null: friends_client.live_health(healthy)

## True while online play needs a newer build and there is a store page to get it from.
func _update_gate_active() -> bool:
	return app_status != null and app_status.required() and not UpdateGate.target(ClientIdentity.channel(), config).is_empty()

## Online entry points ask first: while gated they show the update screen instead.
func _online_gated() -> bool:
	if not _update_gate_active(): return false
	# A full-screen child (a room, a replay, Photo transfer, Safety)
	# keeps its own Back; the screen then waits for Home instead of drawing beneath it.
	if is_instance_valid(relay_child) or is_instance_valid(shared_replay_child) or is_instance_valid(photo_transfer_child) or is_instance_valid(safety_screen):
		_toast(PlayerCopy.UPDATE_REQUIRED_ERROR)
		_request_update_gate()
		return true
	_show_update_gate()
	return true

## A notification or invite link that would open an online screen: the update screen
## shows on Home instead, once Home is free.
func _request_update_gate() -> void:
	update_gate_dismissed = false

## Replaces Home with the update screen when an answer says so. A turn, a chapter or
## any other screen is never interrupted; the screen waits for Home, and for a finger
## on a Home button to lift so that tap is not lost.
func _service_update_gate() -> void:
	if update_gate_dismissed or not _update_gate_active() or not _home_free_for_card(): return
	_show_update_gate()

## Whether Home is free for a screen or card to come up of its own accord (the
## update screen, the Pollen card, a leaderboard celebration, the names page): Home is up with
## nothing over it, no turn, chapter or other screen, no card (What's new, a
## confirmation, a celebration) waiting to be read and closed, no finger held on
## a Home button, and no walk or pinch on the island in Explore. Online entries
## still ask _online_gated, which shows the update screen at once.
func _home_free_for_card() -> bool:
	if mode != "home" or application_backgrounded or _picture_open() or is_instance_valid(relay_child) or is_instance_valid(_chapter_opening) or friends_flow.is_open() or room_hub_flow.is_open(): return false
	if is_instance_valid(shared_replay_child) or is_instance_valid(photo_transfer_child) or is_instance_valid(safety_screen): return false
	if is_instance_valid(_whats_new_card) or is_instance_valid(_award_letter) or _top_modal() != null or TouchInput.press_held(overlay): return false
	return not (is_instance_valid(home_stage_view) and home_stage_view.is_exploring())

## "Your monthly Pollen arrived", once per instalment, on Home only and only
## when nothing else is up: never over a turn, a card or a held finger. Home
## looks at launch (a card kept from before shows once) and again each time the
## grant store keeps a new instalment, from whichever wallet read brought it.
func _service_grant_card() -> void:
	var grant := PollenGrant.shared()
	if not grant_card_check and _grant_card_seen[0]==grant and _grant_card_seen[1]==grant.revision and _grant_card_seen[2]==relay_identity_epoch: return
	if _update_gate_active() or not _home_free_for_card(): return
	# No player yet: looked at again once there is one (a card kept from before still shows).
	var scope := _names_scope()
	if scope.is_empty(): return
	grant_card_check=false
	_grant_card_seen=[grant,grant.revision,relay_identity_epoch]
	# A build that names no Full Journey never shows it; asked last, as it is the costly check.
	if not _grant_card_allowed(): return
	var card: Dictionary = grant.pending(str(scope.server),str(scope.owner))
	if card.is_empty(): return
	# Marked before it opens, so it never shows twice; the card says which month (or months) arrived.
	grant.mark_shown(str(scope.server),str(scope.owner),str(card.key))
	PollenGrantCard.open(ui,card,world.actors.values() if is_instance_valid(world) else [],_open_wardrobe_from_home if wardrobe_flow.available() else Callable(),null,_grant_card_fruits(scope,card))
	soundscape.play_fixed_cue("ui_pollen")

## The one-time thank-you letter (content/award_letter.gd), on Home only, once per
## player: after the Pollen card, a level-up moment and a leaderboard celebration have had
## their turn, and never while Home is busy (_home_free_for_card). The flag is saved when it
## opens, so a restart never brings it back; a save that cannot be written never shows it.
func _service_award_letter() -> void:
	if not AwardLetter.due(saves.data) or saves.read_only or mode != "home": return
	if _update_gate_active() or _home_settling() or not _home_free_for_card(): return
	if is_instance_valid(home_stage_view) and home_stage_view.moment_running(): return
	if api != null and LeaderboardPlacings.shared().has_pending(str(api.player_id)): return
	var scope := _names_scope()
	if not scope.is_empty() and _grant_card_allowed() and not PollenGrant.shared().pending(str(scope.server), str(scope.owner)).is_empty(): return
	if not saves.update_values({AwardLetter.SAVE_KEY: true}): return
	_award_letter = LetterView.new()
	_award_letter.name = "AwardLetter"
	ui.add_child(_award_letter)
	_award_letter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var letter := _award_letter
	_award_letter.configure(AwardLetter.TITLE, AwardLetter.LETTER, title_font, bool(saves.data.settings.get("reduced_motion", false)), ActionButtons.create("back", func() -> void: letter.queue_free()))

## The Fruits the monthly card names beside the Pollen (presentation/pollen_grant_card.gd open):
## {} while Fruits do not show or this instalment brought none, else what it
## paid (services/fruit_wallet.gd grant_paid) with next month's Fruits.
func _grant_card_fruits(scope: Dictionary, card: Dictionary) -> Dictionary:
	var fruits := FruitWallet.shared()
	if not PollenSurfaces.shared().fruits_visible(fruits,scope): return {}
	var paid: Dictionary = fruits.grant_paid(str(scope.server),str(scope.owner),int(card.get("at",-1)))
	if paid.is_empty(): return {}
	var grant: Dictionary = fruits.part(str(scope.server),str(scope.owner)).get("grant",{})
	return {"amount": int(paid.amount), "welcome": int(paid.welcome), "next": int(grant.get("next",0)), "top": int(grant.get("top",0))}

## A run of this player's that a board confirmed in its top 10
## (services/leaderboard_placings.gd) is celebrated once on Home, when Home is
## free: never over a turn, a chapter, another screen or card, or a held
## finger, and only while the server has leaderboards on. On the board itself
## the leaderboard screen celebrates it. Home left another way (a notification,
## a link) takes the celebration with it: it was already marked shown.
func _service_leaderboard_celebration() -> void:
	if is_instance_valid(_home_celebration) and (mode != "home" or not ui.visible): _home_celebration.close()
	if api == null or is_instance_valid(_home_celebration): return
	var owner := str(api.player_id)
	if owner.is_empty() or not LeaderboardPlacings.shared().has_pending(owner): return
	if not _leaderboards_offered(): return
	if _home_settling() or _update_gate_active() or not _home_free_for_card(): return
	_home_celebration = LeaderboardCelebration.show_next(ui, owner, bool(saves.data.settings.get("reduced_motion", false)))
	if _home_celebration != null:
		_home_celebration.view_board.connect(_view_leaderboard)
		soundscape.play_fixed_cue(_home_celebration.cue())

## Home's podium: the leaderboards over Friends, Back going straight Home.
func _open_leaderboard_from_home() -> void:
	await _show_friends()
	if friends_flow.is_open(): friends_flow.open_leaderboards("", true)

## Home's avatar: your profile over Friends, Back going straight Home. Nothing happens unless the server has profiles on.
func _open_profile_from_home() -> void:
	if mode != "home" or application_backgrounded: return
	_open_own_profile()

## Your own overview always opens: from what this phone keeps (services/own_profile.gd), with the server's
## numbers added when profiles are on and it answers. It asks for no platform account, as Friends' own tap does.
## Friends under it only backs the page (overview_host): it reads nothing, so the open sends one cached profile read.
func _open_own_profile(on_outfit := false) -> void:
	await _show_friends(Callable(), false, true)
	if not friends_flow.is_open(): return
	var page := friends_flow.open_profile("me", true)
	if page != null and on_outfit: page.call("show_tab", "outfit")

## Your own overview from what this phone keeps (ProfilePage.local_profile).
func _own_profile_local() -> Dictionary:
	var scope := _names_scope()
	return OwnProfile.build(str(scope.get("server", "")), str(scope.get("owner", "")))

## Change outfit on your own profile: the Wardrobe, with Friends and the profile gone behind it.
func _change_outfit_from_profile() -> void:
	if not wardrobe_flow.available(): return
	_leave_layers()
	wardrobe_flow.show_wardrobe(MenuBack.PROFILE)

## Closes Friends or Duels, layers above ui, before a screen Main draws: they close without navigating once
## Main's mode is not theirs. Returns the back history's name for the one that was up, "" for neither.
func _leave_layers() -> String:
	var left := MenuBack.FRIENDS if friends_flow.is_open() else MenuBack.DUELS if duels_flow.is_open() else ""
	if left.is_empty(): return left
	mode = "home"
	if left == MenuBack.FRIENDS: friends_flow.close()
	else: duels_flow.close()
	ui.visible = true
	return left

## The one way a card opens the Store (Get Fruits, See bundles), from any screen: on top, with Back coming to where
## the player was. A Store that can not open leaves the screen as it is and says why.
func open_store(tab: String) -> void:
	if pollen_store_flow.is_open():
		pollen_store_flow.set_tab(tab)
		return
	if not pollen_store_flow.available() or OfflineHold.refuse(_toast): return
	# Friends opened from the rooms page goes back there from its own Back, so it is reopened the same way.
	if friends_flow.is_open(): _friends_over_rooms = not friends_flow.returns_home()
	var from := _leave_layers()
	pollen_store_flow.show_store(from if not from.is_empty() else _fruit_screen(), tab)

## Back from the Store to Friends or Duels: Home (or the rooms page) under it, then the layer again.
func _reopen_layer(screen: String) -> bool:
	_show_home()
	if screen == MenuBack.DUELS:
		_show_duels()
		return true
	if _friends_over_rooms: mode = RoomHubFlow.MODE_ROOMS
	_show_friends()
	return true

## Shows Home's podium while the server has leaderboards on (and drops it if it stops).
func _service_home_leaderboard() -> void:
	if mode == "home" and is_instance_valid(home_menu_view): home_menu_view.show_leaderboard(_leaderboards_offered())

## A celebration's View board on Home: Friends' leaderboards, on that board's chapter.
func _view_leaderboard(board: String) -> void:
	await _show_friends()
	if friends_flow.is_open(): friends_flow.open_leaderboards(LeaderboardRuns.chapter_of(board))

func _show_update_gate() -> void:
	mode="update_gate"
	# Friends is a layer above the overlay: close it so the screen is never hidden.
	friends_flow.close()
	ui.visible=true
	var view := UpdateGate.view(str(app_status.result.get("min_version","")))
	var card := _card(600,false,_play_solo_from_update_gate,true)
	card.add_child(_label(view.title,UiTokens.CARD_TITLE_SIZE,CREAM,true))
	card.add_child(_paragraph(view.body,560))
	var update := _button(view.update,_open_update_target)
	update.name = "UpdateGateUpdate"
	card.add_child(update)
	var solo := _button(view.solo,_play_solo_from_update_gate,false)
	solo.name = "UpdateGateSolo"
	card.add_child(solo)

func _open_update_target() -> void:
	var target := UpdateGate.target(ClientIdentity.channel(), config)
	if target.is_empty(): return
	if update_gate_open_url.is_valid(): update_gate_open_url.call(target)
	else: OS.shell_open(target)

func _play_solo_from_update_gate() -> void:
	update_gate_dismissed = true
	journey_flow.show_journey()

## A route refused this build as too old: ask again, at most once a minute.
func _on_update_required() -> void:
	if app_status == null or app_status.busy: return
	if app_status.checked_at >= 0.0 and absf(app_status.now() - app_status.checked_at) < 60.0: return
	_request_update_gate()
	_check_app_status()

## A flow's reason for stopping goes where its caller shows reasons: Home's
## toast by default, the hub's notice (RoomHubFlow.message) for a hub tap.
func _report(report: Callable, text: String) -> void:
	if report.is_valid(): report.call(text)
	else: _toast(text)

## The answer to a tap (why it was refused): ahead of anything waiting for the spot.
func _toast(text: String) -> void:
	toast.say(text)

## How a purchase or restore ended: shown at once, and never dropped unread by a later answer.
func _result(text: String) -> void:
	toast.say(text, true)

## A line no tap asked for (a background read, a result that arrived): it waits its turn.
func _news(text: String) -> void:
	toast.post(text)

func _process(delta: float) -> void:
	_service_world_cover()
	replays_flow.service_solo_collection()
	replays_flow.service_shared_replays()
	_service_home_keepsakes(delta)
	_sync_presence()
	_sync_live()
	if is_instance_valid(turn_notifications):
		turn_notifications.service(Time.get_ticks_msec(), not application_backgrounded, (relay_session == null or not relay_session.busy()))
		notification_flow.service_route()
	_service_invite_link()
	notification_flow.service_friends()
	notification_flow.service_notices()
	_service_whats_new()
	_service_update_gate()
	_service_grant_card()
	if not _update_gate_active(): display_name_flow.home_offer()
	_service_award_letter()
	fruit_unlock_toasts.service()
	_service_leaderboard_celebration()
	_service_home_leaderboard()
	board_feedback.service_home()
	_service_photo_resume()
	identity_wait.service()
	if not capture_path.is_empty():
		capture_frames+=1
		if capture_frames==90:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(capture_path)
			get_tree().quit()

## Home has just opened: its island still folds, or the screen before it is
## still being freed (services/screen_switch.gd).
func _home_settling() -> bool:
	return (is_instance_valid(home_stage_view) and home_stage_view.folding()) or ScreenSwitch.pending_count() > 0

func _service_home_keepsakes(delta: float) -> void:
	if application_backgrounded or is_instance_valid(relay_child) or is_instance_valid(_chapter_opening): return
	if mode == RoomHubFlow.MODE_ROOMS:
		_service_hub_keepsakes(delta)
		return
	if mode not in ["home",JourneyFlow.MODE_JOURNEY]: return
	# In a frame of its own: after Home's island has folded and the screen
	# before it has been freed, which both take the first frames.
	if _keepsakes_reconcile_frame >= 0 and Engine.get_process_frames() > _keepsakes_reconcile_frame and not _home_settling():
		_keepsakes_reconcile_frame = -1
		home_keepsakes.reconcile_solo()
		_carry_solo_time()
		if shared_replays != null: home_keepsakes.reconcile_friend(shared_replays)
	_keepsake_poll += delta
	if _keepsake_poll < 0.15: return
	_keepsake_poll = 0.0
	_keepsake_friend_pass()
	if home_keepsakes.backfill_pending(): home_keepsakes.advance_backfill(1)
	if mode == JourneyFlow.MODE_JOURNEY:
		journey_flow.refresh_marks()
	elif is_instance_valid(home_stage_view):
		# The ledger is read and compared only after it, a view or a tester's switch changed.
		var keepsake_stamp := [home_stage_view.get_instance_id(), home_keepsakes.revision, TesterSwitches.shared().generation, TesterSwitches.shared().keepsakes(), str(api.player_id) if api != null else ""]
		if keepsake_stamp != _home_keepsake_stamp:
			_home_keepsake_stamp = keepsake_stamp
			home_stage_view.set_keepsakes(_keepsake_earned())
			_refresh_stamp_button()
		if _home_hard_now() != _home_hard_stamp: _set_home_hard(home_stage_view)
		var offer := overlay.get_node_or_null("HomeFullJourney") as Button
		if offer != null: offer.visible = _full_journey_offered()
		# The Duels row follows this session's capabilities or the public switch last heard; it asks nothing itself.
		duels_flow.offer(overlay.get_node_or_null("HomeMenu"))
		# So do the Wardrobe row and the Pollen chip; the wardrobe first follows an identity that became ready meanwhile.
		Wardrobe.shared().follow()
		_refresh_home_pollen()

## The friend keepsake pass, once per ready identity (owner and epoch). The
## cached index is enough here. Loading every saved room would replay its full
## proof on the home thread; verification is queued by the service.
func _keepsake_friend_pass() -> void:
	var identity := _relay_identity()
	if not identity.ready or identity == _keepsake_identity: return
	_keepsake_identity = identity.duplicate()
	if shared_replays == null: shared_replays = SharedReplays.new(api,_relay_identity)
	home_keepsakes.reconcile_friend(shared_replays)

## The room hub finishes a keepsake check Home started and starts none of its
## own. While a check runs the chapter chain stays open (_chapter_unlocks), so
## without this a hub opened during one kept every chapter open, and its joins
## unchecked, until the player went back Home. An identity that became ready
## meanwhile joins its friend pass to the check, so the chain never settles
## without it. The cards are drawn again with their locks once the check ends.
func _service_hub_keepsakes(delta: float) -> void:
	if not home_keepsakes.backfill_pending(): return
	_keepsake_poll += delta
	if _keepsake_poll < 0.15: return
	_keepsake_poll = 0.0
	_keepsake_friend_pass()
	home_keepsakes.advance_backfill(1)
	if not home_keepsakes.backfill_pending() and room_hub_flow.is_open(): room_hub_flow.redraw_locks()

func _notification(what: int) -> void:
	# The retained parent owns services, while the child owns its active draft,
	# input and Back/close behavior. Never let both screens process Back.
	# Checks what first: other notifications arrive before the flows exist and after they are freed.
	if what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST] and (is_instance_valid(relay_child) or is_instance_valid(shared_replay_child) or is_instance_valid(photo_transfer_child) or friends_flow.is_open() or duels_flow.is_open()):
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(safety_screen): return
	if what==NOTIFICATION_APPLICATION_PAUSED:
		# Before anything else: shown recovery details hide before the app switcher's picture.
		if is_instance_valid(account_flow): account_flow.application_paused()
		_background_application()
		_write_backup_plan()
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		if is_instance_valid(turn_notifications): turn_notifications.queue_reconcile()
		_resume_application()
		if is_instance_valid(account_flow): account_flow.application_resumed()
		redo_home_card.read_soon()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		# The update screen has no Back: the player updates or picks Play Solo.
		if account_flow.holds_back() or mode == "update_gate": return
		if not BackLayers.reaches(self): return
		if mode == ReplaysFlow.MODE_CONFIRM_DELETE:
			if _retry_cancel.is_valid(): _retry_cancel.call()
		# Together replays: Android Back goes where their on-screen Back goes.
		elif mode in [ReplaysFlow.MODE_SHARED_REPLAYS, ReplaysFlow.MODE_SHARED_MEMORIES] and not is_instance_valid(shared_replay_child): _show_home()
		elif mode==SettingsFlow.MODE_LICENSE_TEXT:
			settings_flow.show_licenses()
		elif mode == StoreFlow.MODE_TESTER_SWITCHES:
			settings_flow.show_settings(SettingsFlow.ACCOUNT)
		elif mode==RelayLobbyFlow.MODE_LOBBY:
			_return_to_room_hub()
		elif mode==RoomHubFlow.MODE_ROOMS and room_hub_flow.is_open():
			room_hub_flow.go_back()
		elif mode==RoomHubFlow.MODE_ROOMS:
			# A room flow that left no hub behind: Back still goes Home.
			room_hub_flow.close()
		else:
			_back_on_screen()
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()

func _setup_turn_notifications() -> void:
	var native := NotificationBridge.new()
	add_child(native)
	turn_notifications = TurnNotifications.new()
	notification_flow.configure_service(turn_notifications, native)
	add_child(turn_notifications)

## The device token's SHA-256, kept until the token changes: several services
## build identity keys from it every frame.
var _digested_token := ""
var _token_sha := ""
func _token_digest() -> String:
	if api.device_token != _digested_token:
		_digested_token = api.device_token
		_token_sha = _digested_token.sha256_text()
	return _token_sha

## The online session, created on first use.
func ensure_relay_session() -> void:
	if relay_session == null: relay_session = _new_relay_session()

## Once a session, on Home: a turn that still waits for its photo because After You closed
## while the camera was open. Its room offers that photo again. When the camera closed it
## just now and this start went nowhere else first, the room opens at once, so the player is
## back where they took the picture. Otherwise, or when the room cannot open now, Home asks.
func _service_photo_resume() -> void:
	if mode != "home": _photo_resume_left_home = true
	if _photo_resume_checked or not _photo_resume_safe(): return
	_photo_resume_checked = true
	if not is_instance_valid(photo_resume_prompt):
		photo_resume_prompt = PhotoResumePrompt.new()
		photo_resume_prompt.native_override = photo_native
		photo_resume_prompt.open_requested.connect(_open_photo_resume_room)
		add_child(photo_resume_prompt)
	var owner := str(_relay_identity().player_id)
	var context := _photo_resume_context()
	var entry: Dictionary = await photo_resume_prompt.check(owner)
	if entry.is_empty(): return
	if not _photo_resume_safe() or str(_relay_identity().player_id) != owner:
		_photo_resume_later()
		return
	if context == _photo_resume_context() and not _photo_resume_tapped() and _photo_resume_returns(entry) and await _open_photo_resume_room(str(entry.room_id), true): return
	# A Play tap the player made meanwhile goes on; the room offers the photo when it opens.
	if _photo_resume_tapped(): return
	if not _photo_resume_safe() or str(_relay_identity().player_id) != owner:
		_photo_resume_later()
		return
	photo_resume_prompt.show_prompt(ui, entry)

## Home was held up for a moment (a card the app showed, a busy session, a new identity):
## the waiting photo is looked at again once Home is free.
func _photo_resume_later() -> void:
	if mode == "home" and not _photo_resume_tapped(): _photo_resume_checked = false

## Whether this start goes straight back to the entry's room: its camera opened just now, no
## room was opened yet, and no tapped alert or invite link waits to take the player elsewhere.
func _photo_resume_returns(entry: Dictionary) -> bool:
	if _photo_resume_left_home or not invite_link_pending.is_empty(): return false
	if is_instance_valid(turn_notifications) and not turn_notifications.pending_route().is_empty(): return false
	return photo_resume_prompt.resume_store.just_closed(entry)

## The player tapped Play on Home, and that tap waits for the busy session or runs.
func _photo_resume_tapped() -> bool:
	return room_hub_flow.tap_pending()

## Any navigation, identity change or trip to the background changes this.
func _photo_resume_context() -> Array:
	return [str(_relay_identity().player_id), relay_identity_epoch, lifecycle_generation, store_view_generation]

func _photo_resume_safe() -> bool:
	if mode != "home" or application_backgrounded or identity_loading or identity_busy or is_instance_valid(relay_child) or saves.read_only: return false
	if is_instance_valid(_whats_new_card) or _top_modal() != null: return false # One Home card at a time; this one waits.
	if _update_gate_active(): return false # The room cannot open until this build is updated.
	if not _relay_identity().ready: return false
	return relay_session == null or not (relay_session.busy() or not relay_session.can_leave() or relay_session.turn_in_play())

## True once the room is open. `automatic`: no tap asked for it, so a refusal says nothing,
## the caller asks on Home instead, and anything the player did meanwhile wins.
func _open_photo_resume_room(room_id: String, automatic: bool = false) -> bool:
	if _online_gated(): return false
	# A tap during a capabilities read waits for it; an automatic open asks on Home instead.
	if not automatic and not await until_capabilities_read(): return false
	if not _photo_resume_safe():
		if not automatic: _toast(PlayerCopy.MAIN_BE8E691311EE)
		return false
	var context := _photo_resume_context()
	var current := func() -> bool: return _photo_resume_safe() and (not automatic or (context == _photo_resume_context() and not _photo_resume_tapped()))
	ensure_relay_session()
	if relay_session.capabilities.is_empty():
		if not await relay_session.load_lobby():
			if not automatic: _toast(PlayerCopy.MAIN_571E92F64ED1)
			return false
		if not current.call(): return false
	if not await relay_session.open_room(room_id):
		if not automatic: _toast(PlayerCopy.MAIN_BE8E691311EE)
		return false
	# The room's first view finds the waiting photo and opens its card (relay_preview.gd).
	if not current.call(): return false
	_enter_online_relay()
	return is_instance_valid(relay_child)

func _setup_invite_links() -> void:
	invite_link_bridge = InviteLinkBridge.new()
	invite_link_bridge._native = invite_link_native
	invite_link_bridge.received.connect(_invite_link_received)
	add_child(invite_link_bridge)
	# A link the last Main was holding when a solo chapter replaced it.
	var held := InviteLinkBridge.take_held()
	# An expired one still goes pending; the first service pass drops it with the note.
	if not held.is_empty():
		invite_link_pending = str(held.id)
		invite_link_expires_ms = int(held.expires_ms)

func _invite_link_received(result: Dictionary) -> void:
	if not result.get("ok", false) or result.get("type") != ShareCodes.FRIEND:
		if is_instance_valid(toast): _toast(PlayerCopy.FRIEND_CODE_INVALID)
		return
	# A newer link replaces one that has not been shown yet.
	invite_link_pending = str(result.id)
	invite_link_expires_ms = Time.get_ticks_msec() + INVITE_LINK_TTL_MS
	invite_link_retry_ms = 0
	invite_link_attempts = 0
	invite_link_notice = false

## True while the player is in the middle of something a link must not interrupt.
func _invite_link_occupied() -> bool:
	if mode not in INVITE_LINK_MODES: return true
	if is_instance_valid(relay_child) or is_instance_valid(shared_replay_child) or is_instance_valid(photo_transfer_child) or is_instance_valid(safety_screen): return true
	return relay_session != null and relay_session.turn_in_play()

## Short-lived work (requests, refreshes, identity reads) that only delays the link.
func _invite_link_settling() -> bool:
	if application_backgrounded or identity_loading or identity_busy: return true
	if identity_read_state in [IdentityReadState.UNCHECKED, IdentityReadState.LOADING]: return true
	return not _room_session_idle()

## At least as strict as NotificationFlow.route_safe. A link never creates an identity:
## without one it waits until the player opens Friends themselves.
func _invite_link_safe() -> bool:
	if saves.read_only or _invite_link_settling() or _invite_link_occupied(): return false
	if not _relay_identity().ready: return false
	if mode == FriendsFlow.MODE_FRIENDS and not friends_flow.is_open(): return false
	return relay_session == null or relay_session.can_leave()

func _service_invite_link() -> void:
	if invite_link_pending.is_empty(): return
	var now := Time.get_ticks_msec()
	if now >= invite_link_expires_ms:
		_drop_invite_link()
		return
	if invite_link_busy or now < invite_link_retry_ms: return
	if saves.read_only:
		# Friends cannot open with read-only saves. The launch warning already says why
		# while it shows; later links get their own note.
		_drop_invite_link(PlayerCopy.INVITE_LINK_LOCKED)
		return
	if _update_gate_active():
		# Friends is online: the link is dropped at once (it could never open while
		# gated) and Home shows the update screen.
		invite_link_pending = ""
		_request_update_gate()
		return
	if not _invite_link_safe():
		# Brief work waits quietly. Real activity, or no identity yet, gets one short note.
		if not invite_link_notice and not _invite_link_settling():
			if _invite_link_occupied():
				invite_link_notice = true
				_news(PlayerCopy.INVITE_LINK_WAITING)
			elif not _relay_identity().ready:
				invite_link_notice = true
				_news(PlayerCopy.INVITE_LINK_SAVED)
		return
	invite_link_busy = true
	var friend := invite_link_pending
	# Same authenticated entry as the Home Friends button; identity is already loaded here.
	if mode != FriendsFlow.MODE_FRIENDS or not friends_flow.is_open(): await _show_friends()
	invite_link_busy = false
	if friend != invite_link_pending: return
	if mode == FriendsFlow.MODE_FRIENDS and friends_flow.is_open():
		invite_link_pending = ""
		friends_flow.confirm_invite_link(friend)
		return
	# _show_friends already showed the existing identity or availability message.
	invite_link_attempts += 1
	invite_link_retry_ms = Time.get_ticks_msec() + INVITE_LINK_RETRY_MS
	if invite_link_attempts >= INVITE_LINK_ATTEMPTS: _drop_invite_link(PlayerCopy.INVITE_LINK_FAILED)

## A link that ran out, could not open or failed too often: cleared with one note.
## A line already showing (the real reason, such as the launch save warning) is kept.
func _drop_invite_link(line: String = PlayerCopy.INVITE_LINK_RAN_OUT) -> void:
	invite_link_pending = ""
	if is_instance_valid(toast) and not (line != PlayerCopy.INVITE_LINK_RAN_OUT and toast.showing()): _news(line)

func _open_safety(return_to: String = "settings") -> void:
	if is_instance_valid(safety_screen) or not await until_capabilities_read() or is_instance_valid(safety_screen): return
	if session_holds_tap():
		_toast(PlayerCopy.MAIN_8D6F750820DC)
		return
	lifecycle_generation += 1
	safety_return = return_to
	mode = "safety"
	ui.visible = false
	safety_screen = SafetyScreen.new(Safety.new(api, _relay_identity, null, Callable(), _room_context_factory()), _close_safety)
	add_child(safety_screen)

func _close_safety() -> void:
	safety_screen = null
	ui.visible = true
	if safety_return == "account": settings_flow.show_settings(SettingsFlow.ACCOUNT)
	else: settings_flow.show_settings(SettingsFlow.ABOUT)

func _identity_context() -> String:
	if not _relay_identity().ready: return ""
	return JSON.stringify([api.base_url, api.player_id, _token_digest(), relay_identity_epoch])

func _full_journey_access() -> bool:
	return _store_owned()

## A store purchase that opens Full Journey, unless the tester switched it off. The purchase itself stays.
func _store_owned() -> bool:
	return purchases.has_entitlement() and not _switched_off()

## True on an iOS build that sells nothing: every paid surface (chapter cards,
## the Full Journey offer, hosting access) is left out, never
## shown locked. The one rule is Purchases.paid_content_hidden, and on an
## iPhone that sells, the server saying it takes no App Store purchases
## (services/store_support.gd hides_paid), read when each screen is drawn.
func _paid_content_hidden() -> bool:
	return Purchases.paid_content_hidden(config) or StoreSupport.shared().hides_paid()

## Before an iPhone purchase sheet opens: one capabilities read in this run of
## the app, then whether it said the server takes App Store purchases
## (StoreSupport.may_buy). Every other build answers true at once.
func _read_store_support() -> bool:
	if not PlatformSupport.is_ios(): return true
	var scope := _names_scope()
	if scope.is_empty(): return false
	if not StoreSupport.shared().read_this_session(str(scope.server), str(scope.owner)):
		ensure_relay_session()
		await relay_session.load_capabilities()
	return StoreSupport.shared().may_buy()

## The monthly grant card names Full Journey, so this build's configuration
## decides it the way every Pollen surface does (services/pollen_surfaces.gd).
func _grant_card_allowed() -> bool:
	return PollenSurfaces.for_configuration(config).full_journey_visible()

## Home's Full Journey offer: shown while there is something to unlock and buy.
func _full_journey_offered() -> bool:
	return not _full_journey_access() and not _paid_content_hidden()

## The identity presence and the live socket follow.
func _online_identity() -> Dictionary:
	var identity := _relay_identity()
	identity["base_url"] = api.base_url
	identity["device_token"] = api.device_token
	# A pending account deletion cannot republish an old credential.
	if saves.data.has(DeletedPhotos.MARKER_KEY) or not deleted_identity_owner.is_empty(): identity.ready = false
	return identity

func _sync_live() -> void:
	live_connection.api = api
	live_connection.set_identity(_online_identity())

var _presence_gate := ChangeGate.new()
var _friends_asked_for := ""

## Whether anyone could see this player online: a friend, an online room or a queue.
## True whenever that cannot be told yet.
func _presence_audience() -> bool:
	var scope := _names_scope()
	if scope.is_empty() or relay_session == null: return true
	var roster: RefCounted = FriendRoster.shared()
	if not roster.known(scope.server, scope.owner):
		# The friends list was never read on this phone: read it once, on a menu screen.
		var asked := "%s|%s" % [scope.server, scope.owner]
		if _friends_asked_for != asked and _capabilities_read_allowed():
			_friends_asked_for = asked
			partner_friends.known()
		return true
	return roster.may_be_seen(scope.server, scope.owner) or relay_session.may_have_room() or room_hub_flow.rooms_client().has_rooms() or RoomHubFlow.QueueClient.any_waiting()

func _sync_presence() -> void:
	if not is_instance_valid(friend_presence): return
	var identity := _online_identity()
	var room := ""
	if is_instance_valid(relay_child) and relay_session != null: room = relay_session.last_room()
	var shown := room.is_empty() or RoomPartnerNames.presence_shown(room)
	# The binding (a room context, hashed) is rebuilt only when one of its inputs changes, never every frame.
	var inputs := [friend_presence.get_instance_id(), identity, api.get_instance_id() if api != null else 0, room, shown, relay_session.get_instance_id() if relay_session != null else 0, relay_session.context_revision() if relay_session != null else [], shared_replays.get_instance_id() if shared_replays != null else 0]
	if not _presence_gate.changed(inputs): return
	friend_presence.audience_source = _presence_audience
	friend_presence.set_identity(identity)
	var family := ""
	if not room.is_empty(): family = "v2"
	if family == "v2" and not shown:
		# A public duel's room never shows its partner's presence, so it reads none (the server answers it unread too).
		friend_presence.monitor_room("", "")
	elif family == "v2":
		var factory := _room_context_factory()
		var context: RefCounted = factory.for_room(room,"presence")
		friend_presence.monitor_room(family,room,context,true)
	else:
		friend_presence.monitor_room(family,room)

func _exit_tree() -> void:
	# A level replaces Main: the downloads carry on under the root, the records' waiting as they did.
	if is_instance_valid(FileDownloads.current): FileDownloads.current.busy = FileDownloads.in_level
	# The warning listener is a static that captures this node.
	ReportWarning.listener = Callable()
	ExpiredGames.listener = Callable()
	InGameModal.reduced_motion = Callable()
	# The toast spot outlives Main; only the Main that set its free part lets it go.
	if ToastSpot.free_part(get_viewport()) == Callable(_home_island_area): ToastSpot.set_free_part(get_viewport(), Callable())
	if is_instance_valid(_level_music_notice): _level_music_notice.main_left(toast)
	# The next scene draws 3D in this same root viewport.
	if is_instance_valid(_backdrop_view): _backdrop_view.queue_free()
	if _world_covered:
		_world_covered = false
		get_viewport().disable_3d = false
	replays_flow.release_workers()
	# No unsent turn goes on without this screen; each stays for the next one.
	if relay_session != null and relay_session.has_method("unsent"): relay_session.unsent().reset()
	platform_games_flow.detach()
	home_keepsakes.deactivate()
	# A static Callable that captures this node would outlive it, and the engine frees the script after the servers stop.
	HomeKeepsakes.unlock_observer = Callable()
	# A waiting invite link outlives a scene change (a solo chapter); it never reaches disk.
	InviteLinkBridge.hold(invite_link_pending, invite_link_expires_ms)
	# The wardrobe keeps whoever is signed in as Main leaves (services/wardrobe.gd
	# follow), so a solo chapter's pips wear that player's look, never an earlier one's.
	Wardrobe.shared().follow()
	# The room view ends here; foreground presence continues in standalone scenes.
	if is_instance_valid(friend_presence): friend_presence.monitor_room("", "")

## The identity-bound factory for chapter-room photo, presence, safety and
## replay requests. Without an online identity every target it gives is held.
## Shared replays always use the current one.
func _room_context_factory() -> RefCounted:
	if not _relay_identity().ready: return AuxiliaryContext.new(null,{})
	ensure_relay_session()
	var factory: RefCounted = relay_session.auxiliary_context_factory()
	if shared_replays != null: shared_replays.configure_context_factory(factory)
	return factory

## The room session busy with more than a capabilities read: what a tap refuses
## on. A read alone (Home's launch or resume read, services/capabilities_refresh.gd,
## or a screen's) is waited for instead (until_capabilities_read).
func session_busy() -> bool:
	return relay_session != null and relay_session.busy() and not (relay_session.has_method("reading_capabilities_only") and relay_session.reading_capabilities_only())

## Whether a tap that leaves the last room alone (or goes for `wanted`) must be
## refused: the turn of a room already left goes on by itself and holds nothing.
func session_holds_tap(wanted: String = "") -> bool:
	let_turn_go(wanted)
	return session_busy()

## A tap that finds a capabilities read out, even from a screen already left,
## waits for it to land and then goes on, so first taps register. False when the
## player moved on or the session changed meanwhile.
func until_capabilities_read() -> bool:
	var session: RefCounted = relay_session
	if session == null or not session.has_method("until_capabilities_read"): return true
	var asked := [store_view_generation, lifecycle_generation, mode]
	await session.until_capabilities_read()
	return relay_session == session and not application_backgrounded and asked == [store_view_generation, lifecycle_generation, mode]

func _prepare_ordinary_navigation(report: Callable = Callable()) -> bool:
	if _relay_identity().ready: _room_context_factory()
	if relay_session == null:
		_report(report,PlayerCopy.MAIN_21155817127A)
		return false
	let_turn_go()
	var session: RefCounted = relay_session
	if not await until_capabilities_read(): return false
	# The session refuses while busy (a replay save can outlive its screen) and has no reason of its own to give.
	if session.busy():
		_report(report,PlayerCopy.ROOMS_API_DA75E6F7A674)
		return false
	var context := {"view":store_view_generation,"lifecycle":lifecycle_generation,"identity":_identity_context(),"mode":mode}
	var prepared: bool = await session.prepare_archived_navigation()
	# The player moved on meanwhile: nothing to say on a screen they left.
	if relay_session != session or application_backgrounded or context != {"view":store_view_generation,"lifecycle":lifecycle_generation,"identity":_identity_context(),"mode":mode}: return false
	# The session also refuses, without a reason, an identity that is not ready (or changed).
	if not prepared or not _relay_identity().ready:
		_report(report,session.last_error if _relay_identity().ready and not session.last_error.is_empty() else PlayerCopy.MAIN_21155817127A)
		return false
	# The last room was found gone with a request still held for it.
	var note: String = session.take_released_room_note()
	if not note.is_empty(): _report(report,note)
	return true

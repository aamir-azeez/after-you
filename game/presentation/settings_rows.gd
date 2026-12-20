extends RefCounted
const Typed = preload("res://services/typed_values.gd")
## Everything Settings holds, as data: the categories in the rail and one row
## per setting. presentation/settings_flow.gd draws a category's rows with the
## shared builders in presentation/settings_kit.gd and saves through Main.
##
## A new setting is one row here (and, for a runtime effect, a line in Main's
## _apply_settings). A new category is one entry in categories(); its rows
## name it. The rail's live summaries come from the same rows.
##
## A row:
## - id: unique; the name of its control on the page.
## - category: a category id.
## - kind: TOGGLE (on/off, drawn as a tile with its "icon" in a two-column
##   grid above the category's other rows), CHOICE (one of "options": [[value, label], ...]),
##   LINK (opens another screen: "open"), ACTION (acts in place: "run", or
##   "inline" which gets the row's Detail box and the row) or INFO (text only).
## - label, note: PlayerCopy text, or a Callable for text that changes.
## - key: the saved setting it reads and writes (host.saves settings), or
##   "get" and "set" (returns whether it was kept) for a value of its own.
## - visible_if, enabled_if: Callables; shown and enabled when absent.
## - on_change: called with the new value once it is saved.
## - confirm_on: {title, body, accept} for a TOGGLE that asks before it turns
##   on (presentation/settings_flow.gd); Cancel or Back leaves it off.
## - summary: the name it goes by in its category's summary ("Notifications").
## - danger: a destructive action, drawn apart in coral.
## - expand: a Callable returning more rows to draw in its place (licences).
## - featured: a LINK drawn on the gold tinted surface (pollen board 1's row).
## - pollen_value: a Callable giving the Pollen balance a LINK shows with its grain (-1 for none).
## - online: needs the server; greyed while the phone is offline (presentation/offline_hold.gd).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const TesterSwitches = preload("res://services/tester_switches.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const GraphicsSuggest = preload("res://services/graphics_suggest.gd")
const Licenses = preload("res://services/licenses.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const HistoryStore = preload("res://services/history_store.gd")
const Changelog = preload("res://services/changelog.gd")
const LeaderboardClient = preload("res://services/leaderboard_client.gd")
const Icons = preload("res://presentation/kit/icons.gd")
const PollenOdds = preload("res://presentation/pollen_odds.gd")

const EVERYDAY := "everyday"
const PLAY := "play"
const GRAPHICS := "graphics"
const FRIENDS := "friends"
const ACCOUNT := "account"
const ABOUT := "about"

const TOGGLE := "toggle"
const CHOICE := "choice"
const LINK := "link"
const ACTION := "action"
const INFO := "info"
## A level from 0 to 1 (a volume), saved when the finger lets go.
const SLIDER := "slider"
## The Look cards: one of "cards" (see look_cards), saved as the graphics quality,
## with the frame rate it sets (presentation/settings_flow.gd choose_look).
const LOOK := "look"
## An on/off row inside a list of other rows (Custom's knobs), drawn as a label
## and a switch; "get" and "set" like a toggle's.
const KNOB := "knob"

## The rail, top to bottom. summary: a fixed line, or summary_rows: the rows
## whose values make it ("Balanced · 60 fps"). reset: rows the title row's
## Reset puts back to their defaults. on_open: called when the category shows.
static func categories(host: Node) -> Array[Dictionary]:
	return [
		{"id": EVERYDAY, "title": PlayerCopy.SETTINGS_EVERYDAY, "icon": preload("res://assets/ui/whats_new/leaf.svg"), "summary": PlayerCopy.SETTINGS_EVERYDAY_SUMMARY},
		{"id": PLAY, "title": PlayerCopy.SETTINGS_PLAY, "icon": preload("res://assets/ui/settings/play.svg"), "summary": PlayerCopy.photo_words(PlayerCopy.SETTINGS_PLAY_SUMMARY, PlayerCopy.SETTINGS_PLAY_SUMMARY_NO_PHOTOS)},
		{"id": GRAPHICS, "title": PlayerCopy.SETTINGS_GRAPHICS, "icon": preload("res://assets/ui/settings/monitor.svg"), "summary_rows": ["graphics_quality", "frame_rate"],
			"reset": {"rows": ["graphics_quality", "frame_rate"], "label": PlayerCopy.SETTINGS_RESET_GRAPHICS, "confirm": PlayerCopy.SETTINGS_RESET_GRAPHICS_CONFIRM,
				"target": func() -> Dictionary: return graphics_target(host.saves.data.settings)}},
		{"id": FRIENDS, "title": PlayerCopy.SETTINGS_FRIENDS, "icon": preload("res://assets/ui/whats_new/people.svg"), "summary_rows": ["turn_notifications"],
			"on_open": func(): host.notification_flow.reconcile()},
		{"id": ACCOUNT, "title": PlayerCopy.SETTINGS_ACCOUNT, "icon": preload("res://assets/ui/settings/user.svg"), "summary": PlayerCopy.SETTINGS_ACCOUNT_SUMMARY_FREE if host._paid_content_hidden() else PlayerCopy.SETTINGS_ACCOUNT_SUMMARY},
		{"id": ABOUT, "title": PlayerCopy.SETTINGS_ABOUT, "icon": preload("res://assets/ui/settings/info.svg"), "summary": PlayerCopy.SETTINGS_ABOUT_SUMMARY},
	]

## Every row, in order. Callables read Main through `host` when they run.
static func rows(host: Node) -> Array[Dictionary]:
	var notices: Node = host.notification_flow
	var account: Node = host.account_flow
	var games: Node = host.platform_games_flow
	var state := func(names: Array) -> Callable: return func() -> bool: return account.panel_state() in names
	return [
		# The three levels; 0 is silent. Saved when the finger lets go.
		{"id": "music_volume", "category": EVERYDAY, "kind": SLIDER, "label": PlayerCopy.SETTINGS_MUSIC_VOLUME, "note": PlayerCopy.SETTINGS_MUSIC_VOLUME_NOTE, "key": "music_volume"},
		{"id": "sound_volume", "category": EVERYDAY, "kind": SLIDER, "label": PlayerCopy.SETTINGS_SOUND_VOLUME, "note": PlayerCopy.SETTINGS_SOUND_VOLUME_NOTE, "key": "sound_volume"},
		{"id": "ambience_volume", "category": EVERYDAY, "kind": SLIDER, "label": PlayerCopy.SETTINGS_AMBIENCE_VOLUME, "note": PlayerCopy.SETTINGS_AMBIENCE_VOLUME_NOTE, "key": "ambience_volume"},
		{"id": "haptics", "icon": preload("res://assets/ui/settings/haptics.svg"), "category": EVERYDAY, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_HAPTICS, "note": PlayerCopy.SETTINGS_HAPTICS_NOTE, "key": "haptics"},
		{"id": "skip_waits", "icon": preload("res://assets/ui/settings/skip.svg"), "category": EVERYDAY, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_SKIP_WAITS, "note": PlayerCopy.SETTINGS_SKIP_WAITS_NOTE, "key": "skip_waits"},
		{"id": "reduced_motion", "icon": preload("res://assets/ui/settings/calm.svg"), "category": EVERYDAY, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_REDUCED_MOTION, "note": PlayerCopy.SETTINGS_REDUCED_MOTION_NOTE, "key": "reduced_motion"},

		{"id": "assistance", "icon": preload("res://assets/ui/settings/catch.svg"), "category": PLAY, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_ASSISTANCE, "note": PlayerCopy.SETTINGS_ASSISTANCE_NOTE, "key": "assistance",
			"confirm_on": {"title": PlayerCopy.SETTINGS_ASSISTANCE_CONFIRM_TITLE, "body": PlayerCopy.SETTINGS_ASSISTANCE_CONFIRM_BODY, "accept": PlayerCopy.SETTINGS_ASSISTANCE_CONFIRM_ACCEPT}},
		{"id": "left_handed", "icon": preload("res://assets/ui/settings/swap.svg"), "category": PLAY, "kind": TOGGLE, "label": PlayerCopy.MAIN_A1E007823FF0, "note": PlayerCopy.SETTINGS_LEFT_HANDED_NOTE, "key": "left_handed"},
		{"id": "photo_prompts", "icon": preload("res://assets/ui/settings/camera.svg"), "category": PLAY, "kind": TOGGLE, "label": PlayerCopy.MAIN_289D745F1246, "note": PlayerCopy.SETTINGS_PHOTO_PROMPTS_NOTE, "key": "photo_prompts",
			"visible_if": func() -> bool: return host.relay_session != null and host.relay_session.photos_on()},
		# Photos (backend src/v2/photo-gate.ts): off by default; a photo goes only between friends who both have it on. Shown while the server has photos on.
		{"id": "photos", "online": true, "icon": preload("res://assets/ui/settings/camera.svg"), "category": FRIENDS, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_PHOTOS, "note": PlayerCopy.SETTINGS_PHOTOS_NOTE, "key": "photos",
			"get": func() -> bool: return bool(host.saves.data.settings.get("photos", false)),
			"set": func(on: bool) -> bool: return host.settings_flow.choose_photos(on),
			"visible_if": func() -> bool: return host.relay_session != null and host.relay_session.photos_available() and host.relay_session.photos_setting_supported()},
		# Quick chat (services/quick_chat.gd): lines over a pip and the chat button.
		{"id": "quick_chat", "icon": preload("res://assets/ui/chat.svg"), "category": FRIENDS, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_QUICK_CHAT, "note": PlayerCopy.SETTINGS_QUICK_CHAT_NOTE, "key": "quick_chat"},
		# The race ghost (presentation/race_ghost_view.gd), on by default; shown while the server has it on.
		{"id": "race_ghost", "icon": preload("res://assets/ui/settings/race-ghost.svg"), "category": PLAY, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_RACE_GHOST, "note": PlayerCopy.SETTINGS_RACE_GHOST_NOTE, "key": "race_ghost",
			"visible_if": func() -> bool: return host.relay_session != null and host.relay_session.race_ghost_supported()},

		# Look: the cards set the saved quality and the frame rate together; Custom opens the knobs below.
		{"id": "graphics_quality", "category": GRAPHICS, "kind": LOOK, "label": PlayerCopy.SETTINGS_LOOK, "note": PlayerCopy.SETTINGS_LOOK_NOTE, "key": "graphics_quality",
			"set": func(value: Variant) -> bool: return host.settings_flow.choose_look(str(value)),
			"cards": look_cards(), "suggested": func() -> String: return GraphicsPolicy.preset(GraphicsSuggest.saved(host.saves.data.settings)).quality,
			"options": look_cards().map(func(card: Dictionary) -> Array: return [card.value, card.title])},
		{"id": "look_full_size", "category": GRAPHICS, "kind": CHOICE, "label": PlayerCopy.SETTINGS_KNOB_FULL_SIZE, "note": PlayerCopy.SETTINGS_KNOB_FULL_SIZE_NOTE,
			"options": [["standard", PlayerCopy.SETTINGS_KNOB_STANDARD], ["full", PlayerCopy.SETTINGS_KNOB_FULL]],
			"get": func() -> String: return "full" if GraphicsPolicy.custom_knobs(host.saves.data.settings).full_size else "standard",
			"set": func(value: Variant) -> bool: return host.settings_flow.set_knob("full_size", str(value) == "full"),
			"visible_if": func() -> bool: return custom_open(host)},
		{"id": "look_edges", "category": GRAPHICS, "kind": KNOB, "label": PlayerCopy.SETTINGS_KNOB_EDGES,
			"get": func() -> bool: return GraphicsPolicy.custom_knobs(host.saves.data.settings).edges,
			"set": func(value: Variant) -> bool: return host.settings_flow.set_knob("edges", bool(value)),
			"visible_if": func() -> bool: return custom_open(host)},
		{"id": "look_shadows", "category": GRAPHICS, "kind": KNOB, "label": PlayerCopy.SETTINGS_KNOB_SHADOWS,
			"get": func() -> bool: return GraphicsPolicy.custom_knobs(host.saves.data.settings).shadows,
			"set": func(value: Variant) -> bool: return host.settings_flow.set_knob("shadows", bool(value)),
			"visible_if": func() -> bool: return custom_open(host)},
		{"id": "look_water", "category": GRAPHICS, "kind": KNOB, "label": PlayerCopy.SETTINGS_KNOB_WATER,
			"get": func() -> bool: return GraphicsPolicy.custom_knobs(host.saves.data.settings).water,
			"set": func(value: Variant) -> bool: return host.settings_flow.set_knob("water", bool(value)),
			"visible_if": func() -> bool: return custom_open(host)},
		{"id": "look_trails", "category": GRAPHICS, "kind": KNOB, "label": PlayerCopy.SETTINGS_KNOB_TRAILS,
			"get": func() -> bool: return GraphicsPolicy.custom_knobs(host.saves.data.settings).trails,
			"set": func(value: Variant) -> bool: return host.settings_flow.set_knob("trails", bool(value)),
			"visible_if": func() -> bool: return custom_open(host)},
		{"id": "look_lights", "category": GRAPHICS, "kind": KNOB, "label": PlayerCopy.SETTINGS_KNOB_LIGHTS,
			"get": func() -> bool: return GraphicsPolicy.custom_knobs(host.saves.data.settings).lights,
			"set": func(value: Variant) -> bool: return host.settings_flow.set_knob("lights", bool(value)),
			"visible_if": func() -> bool: return custom_open(host)},
		{"id": "frame_rate", "category": GRAPHICS, "kind": CHOICE, "label": PlayerCopy.SETTINGS_FRAME_RATE, "note": PlayerCopy.SETTINGS_FRAME_RATE_NOTE, "key": "frame_rate",
			"options": [["30", PlayerCopy.SETTINGS_FPS_30], ["60", PlayerCopy.SETTINGS_FPS_60], ["unlimited", PlayerCopy.SETTINGS_FPS_UNLIMITED]]},

		{"id": "share_online_status", "icon": preload("res://assets/ui/whats_new/people.svg"), "category": FRIENDS, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_ONLINE_STATUS, "note": PlayerCopy.SETTINGS_ONLINE_STATUS_NOTE, "key": "share_online_status"},
		# Public duels (board 6.1): on by default, as the server keeps it (services/duels_client.gd public_on), and off here,
		# for example on a child's phone; on again goes through the community rules first (presentation/duels/public_duels_flow.gd).
		{"id": "public_duels", "online": true, "icon": preload("res://assets/ui/social/users.svg"), "category": FRIENDS, "kind": TOGGLE, "label": PlayerCopy.SETTINGS_PUBLIC_DUELS, "note": PlayerCopy.SETTINGS_PUBLIC_DUELS_NOTE,
			"get": func() -> bool: return host.duels_flow.public_switch(),
			"set": func(on: bool) -> bool: return host.duels_flow.public_choose(on),
			"visible_if": func() -> bool: return host.duels_flow != null and host.duels_flow.public_offered() and not str(host.api.player_id).is_empty()},
		# Shown while the server has leaderboards open (presentation/leaderboard_screen.gd, Main._leaderboards_offered); on by default (services/leaderboard_client.gd).
		# While public duels are open the same choice also names you to players you don't know there, and its words say so.
		{"id": "leaderboard_name", "online": true, "icon": Icons.LEADERBOARD, "category": FRIENDS, "kind": TOGGLE,
			"label": func() -> String: return PlayerCopy.SETTINGS_SHOW_NAME_STRANGERS if host.duels_flow != null and host.duels_flow.public_offered() else PlayerCopy.SETTINGS_LEADERBOARD_NAME,
			"note": func() -> String: return PlayerCopy.SETTINGS_SHOW_NAME_STRANGERS_NOTE if host.duels_flow != null and host.duels_flow.public_offered() else PlayerCopy.SETTINGS_LEADERBOARD_NAME_NOTE,
			"get": func() -> bool: return LeaderboardClient.shared(host.api, str(host.api.player_id)).show_name(),
			"set": func(on: bool) -> bool:
				var client := LeaderboardClient.shared(host.api, str(host.api.player_id))
				# A choice the server will not take is told here too, once connected (the board tells it there).
				if not client.sync_gave_up.is_connected(host._toast): client.sync_gave_up.connect(host._toast)
				return client.set_show_name(on),
			"visible_if": func() -> bool: return host._leaderboards_offered() and not str(host.api.player_id).is_empty()},
		{"id": "notifications_about", "category": FRIENDS, "kind": INFO, "label": PlayerCopy.SETTINGS_NOTIFICATIONS,
			"note": PlayerCopy.for_platform(PlayerCopy.MAIN_EF43E19393E4, PlayerCopy.MAIN_EF43E19393E4_IOS)},
		{"id": "turn_notifications", "icon": preload("res://assets/ui/whats_new/bell.svg"), "category": FRIENDS, "kind": TOGGLE, "label": PlayerCopy.MAIN_C4B947AAAE59, "note": notices.status_line,
			"get": notices.turn_notifications_on, "set": notices.set_turn_notifications, "summary": PlayerCopy.SETTINGS_NOTIFICATIONS},
		{"id": "turn_requests", "icon": preload("res://assets/ui/settings/reset.svg"), "category": FRIENDS, "kind": TOGGLE, "label": PlayerCopy.TURN_REQUEST_NOTIFICATIONS,
			"note": func() -> String: return "" if notices.turn_notifications_on() else PlayerCopy.TURN_REQUEST_NOTIFICATIONS_NEEDS_TURNS,
			"get": notices.turn_requests_on, "set": notices.set_turn_requests, "enabled_if": notices.turn_notifications_on},
		{"id": "notifications_off", "category": FRIENDS, "kind": ACTION, "label": PlayerCopy.SETTINGS_TURN_OFF, "run": notices.turn_off, "enabled_if": notices.turn_notifications_on},

		{"id": "account_intro", "category": ACCOUNT, "kind": INFO, "label": "", "visible_if": state.call(["pending", "restart", "ready", "missing", "unread", "offline"]),
			"note": PlayerCopy.for_platform(PlayerCopy.MAIN_F890477C65DE, PlayerCopy.MAIN_F890477C65DE_IOS)},
		{"id": "cleanup_note", "category": ACCOUNT, "kind": INFO, "label": "", "note": PlayerCopy.MAIN_EC79109D7607, "visible_if": state.call(["cleanup"])},
		# Pollen board 1's row: the balance, the turn bank and first clears (presentation/pollen_play_flow.gd).
		# Receipts live behind the Pollen store's Previous purchases.
		{"id": "pollen", "category": ACCOUNT, "kind": LINK, "featured": true, "label": PlayerCopy.SETTINGS_POLLEN, "note": PlayerCopy.SETTINGS_POLLEN_NOTE,
			"open": func() -> void: host.pollen_play_flow.open_from_settings(), "pollen_value": func() -> int: return host.pollen_play_flow.balance(),
			"visible_if": func() -> bool: return host.get("pollen_play_flow") != null and host.pollen_play_flow.available()},
		{"id": "retry_cleanup", "online": true, "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_RETRY_CLEANUP, "run": account.clear_deleted_identity, "visible_if": state.call(["cleanup"])},
		{"id": "check_deleted_identity", "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_CHECK_IDENTITY, "run": account.retry_deleted_identity_read,
			"visible_if": func() -> bool: return account.panel_state() == "cleanup" and account.identity_unread()},
		{"id": "pending_note", "category": ACCOUNT, "kind": INFO, "label": "", "note": PlayerCopy.MAIN_93BF3A28C6F9, "visible_if": state.call(["pending"])},
		{"id": "finish_recovery", "online": true, "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_FINISH_RECOVERY, "run": account.resume_pending_recovery, "visible_if": state.call(["pending"])},
		{"id": "restart_note", "category": ACCOUNT, "kind": INFO, "label": "", "note": PlayerCopy.MAIN_5BC549F4B951, "visible_if": state.call(["restart"])},
		{"id": "recovery_details", "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_RECOVERY_DETAILS, "note": PlayerCopy.SETTINGS_RECOVERY_DETAILS_NOTE,
			"inline": account.toggle_recovery_details, "visible_if": func() -> bool: return account.panel_state() == "ready" or (account.panel_state() == "restart" and not host.identity_data.is_empty())},
		# Play Games on Android, Game Center on iOS: shown only while the server offers it.
		{"id": "platform_games", "category": ACCOUNT, "kind": ACTION, "label": games.label, "note": games.status_line,
			"inline": games.toggle_detail, "visible_if": func() -> bool: return games.offered() and account.panel_state() in ["ready", "missing"], "enabled_if": games.enabled},
		{"id": "close_app", "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_CLOSE_APP, "run": func(): host.get_tree().quit(), "visible_if": state.call(["restart"])},
		{"id": "hosting_access", "online": true, "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_HOSTING_ACCESS, "note": PlayerCopy.SETTINGS_HOSTING_ACCESS_NOTE,
			"inline": func(detail: VBoxContainer, _row: Control): account.check_hosting_access(detail),
			"visible_if": func() -> bool: return account.panel_state() == "ready" and not host._paid_content_hidden(),
			"enabled_if": func() -> bool: return not account.hosting_check_busy},
		{"id": "restore_purchases", "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_RESTORE, "note": PlayerCopy.SETTINGS_RESTORE_NOTE,
			"run": host.store_flow.restore_purchases, "visible_if": func() -> bool: return account.panel_state() == "ready" and host._play_store_enabled() and not host._paid_content_hidden()},
		{"id": "tester_switches", "category": ACCOUNT, "kind": LINK, "label": PlayerCopy.SETTINGS_TESTER, "note": PlayerCopy.SETTINGS_TESTER_NOTE,
			"open": host.store_flow.show_tester_switches, "visible_if": func() -> bool: return TesterSwitches.shared().tester()},
		# Subscribers reach Manage subscription and Restore here once Home hides the offer.
		{"id": "full_journey", "category": ACCOUNT, "kind": LINK, "label": PlayerCopy.SETTINGS_FULL_JOURNEY, "note": PlayerCopy.SETTINGS_FULL_JOURNEY_NOTE,
			"open": host.store_flow.show_store_from_settings, "visible_if": func() -> bool: return host._play_store_enabled() and not host._paid_content_hidden()},
		{"id": "photo_transfer", "online": true, "category": ACCOUNT, "kind": LINK, "label": PlayerCopy.SETTINGS_PHOTO_TRANSFER, "note": PlayerCopy.SETTINGS_PHOTO_TRANSFER_NOTE,
			"open": account.open_photo_transfer, "visible_if": func() -> bool: return account.panel_state() == "ready" and host.relay_session != null and host.relay_session.photo_transfer_available()},
		# Room history is never removed automatically, so show what it takes.
		{"id": "room_history", "category": ACCOUNT, "kind": INFO, "note": "",
			"label": func() -> String: return PlayerCopy.MAIN_ROOM_HISTORY_SPACE % HistoryStore.size_text(HistoryStore.new().usage_bytes()),
			"visible_if": func() -> bool: return account.panel_state() == "ready" and RoomsApi.history_supported},
		{"id": "safety_reports", "online": true, "category": ACCOUNT, "kind": LINK, "label": PlayerCopy.SETTINGS_REPORTS, "note": PlayerCopy.SETTINGS_REPORTS_NOTE,
			"open": account.open_safety, "visible_if": state.call(["ready"])},
		# No new friend code is offered while this account's own waits to come back (the Play Games / Game Center row above).
		{"id": "create_identity", "online": true, "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_CREATE_IDENTITY, "run": account.create_identity, "visible_if": func() -> bool: return account.panel_state() == "missing" and not games.offer_waiting()},
		{"id": "unread_note", "category": ACCOUNT, "kind": INFO, "label": "", "visible_if": state.call(["unread"]),
			"note": func() -> String: return PlayerCopy.MAIN_3E50EF2B7ECB if account.recovery_start_allowed() else PlayerCopy.UNREAD_CHECK_AGAIN},
		{"id": "check_identity", "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_CHECK_IDENTITY, "run": account.retry_saved_identity, "visible_if": state.call(["unread"])},
		# A saved recovery the server refused for good, or one it could never accept
		# (then reading again finds the same one): the way out without a code.
		{"id": "discard_recovery", "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.RECOVERY_DISCARD,
			"note": func() -> String: return PlayerCopy.RECOVERY_DISCARD_UNUSABLE_NOTE if account.panel_state() == "unread" else "",
			"run": account.confirm_discard_recovery, "visible_if": func() -> bool: return account.panel_state() in ["pending", "unread"] and account.can_discard_recovery()},
		{"id": "offline_note", "category": ACCOUNT, "kind": INFO, "label": "", "visible_if": state.call(["offline"]),
			"note": PlayerCopy.for_platform(PlayerCopy.MAIN_570EC629872D, PlayerCopy.MAIN_570EC629872D_IOS)},
		{"id": "recover_identity", "online": true, "category": ACCOUNT, "kind": LINK, "label": PlayerCopy.SETTINGS_RECOVER, "note": PlayerCopy.SETTINGS_RECOVER_NOTE,
			"open": account.show_recovery_form, "visible_if": func() -> bool: return account.panel_state() in ["ready", "missing", "unread"] and host.api.configured() and host.secrets.is_available() and account.recovery_start_allowed()},
		{"id": "delete_identity", "online": true, "category": ACCOUNT, "kind": ACTION, "label": PlayerCopy.SETTINGS_DELETE_IDENTITY, "danger": true,
			"run": func(): account.confirm_delete_identity(), "visible_if": state.call(["ready"])},

		{"id": "community", "category": ABOUT, "kind": LINK, "label": PlayerCopy.SETTINGS_COMMUNITY, "note": PlayerCopy.SETTINGS_COMMUNITY_NOTE, "open": func(): host._open_safety()},
		{"id": "whats_new", "category": ABOUT, "kind": LINK, "label": PlayerCopy.WHATS_NEW, "note": PlayerCopy.WHATS_NEW_VERSION % Changelog.current_version(),
			"open": func(): host._open_whats_new_card()},
		{"id": "pollen_odds", "category": ABOUT, "kind": INFO, "label": PlayerCopy.POLLEN_ODDS_TITLE, "note": func() -> String: return PollenOdds.note(host._names_scope()),
			"visible_if": func() -> bool: return PollenOdds.shown(host._names_scope())},
		{"id": "licenses", "category": ABOUT, "kind": INFO, "label": PlayerCopy.SETTINGS_LICENSES, "note": PlayerCopy.MAIN_0A022EF54291, "expand": func() -> Array: return license_rows(host)},
	]

## Whether Look is on Custom, which shows the knobs.
static func custom_open(host: Node) -> bool:
	return GraphicsPolicy.normalize(host.saves.data.settings.get("graphics_quality")) == GraphicsPolicy.CUSTOM

## The Look cards, in order: a saved quality each (Custom last, with no picture).
static func look_cards() -> Array[Dictionary]:
	return [
		{"value": "low", "title": PlayerCopy.SETTINGS_LOOK_BATTERY, "note": PlayerCopy.SETTINGS_LOOK_BATTERY_NOTE, "icon": preload("res://assets/ui/whats_new/leaf.svg"),
			"zoom": preload("res://assets/ui/graphics/closeup_battery.png"), "zoom_label": PlayerCopy.SETTINGS_LOOK_BATTERY_ZOOM},
		{"value": "balanced", "title": PlayerCopy.SETTINGS_LOOK_BALANCED, "note": PlayerCopy.SETTINGS_LOOK_BALANCED_NOTE, "icon": preload("res://assets/ui/whats_new/sun.svg"),
			"zoom": preload("res://assets/ui/graphics/closeup_balanced.png"), "zoom_label": PlayerCopy.SETTINGS_LOOK_BALANCED_ZOOM},
		{"value": "high", "title": PlayerCopy.SETTINGS_LOOK_PRETTY, "note": PlayerCopy.SETTINGS_LOOK_PRETTY_NOTE, "icon": preload("res://assets/ui/whats_new/spark.svg"),
			"zoom": preload("res://assets/ui/graphics/closeup_pretty.png"), "zoom_label": PlayerCopy.SETTINGS_LOOK_PRETTY_ZOOM},
		{"value": GraphicsPolicy.CUSTOM, "title": PlayerCopy.SETTINGS_LOOK_CUSTOM, "note": PlayerCopy.SETTINGS_LOOK_CUSTOM_NOTE, "ratio": 0.8},
	]

## What Reset graphics puts back: the Look card suggested for this phone, with its frame rate.
static func graphics_target(settings: Dictionary) -> Dictionary:
	var preset := GraphicsPolicy.preset(GraphicsSuggest.saved(settings))
	return {"graphics_quality": preset.quality, "frame_rate": preset.fps}

## One row per bundled licence; each opens its full text.
static func license_rows(host: Node) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var entries: Array[Dictionary] = Licenses.entries()
	for index: int in range(entries.size()):
		var entry: Dictionary = entries[index]
		result.append({"id": license_id(index), "category": ABOUT, "kind": LINK, "label": str(entry.title), "open": func(): host.settings_flow.show_license(entry, license_id(index))})
	return result

static func license_id(index: int) -> String:
	return "license_%d" % index

## What a row's value reads as in a summary: On or Off, or the option's label.
static func value_text(row: Dictionary, value: Variant) -> String:
	if row.kind == SLIDER: return "%d%%" % roundi(float(value) * 100.0)
	if row.kind == CHOICE or row.kind == LOOK:
		for option: Array in row.options:
			if str(option[0]) == str(value): return str(option[1])
		return ""
	var text := PlayerCopy.SETTINGS_ON if Typed.equal(value, true) else PlayerCopy.SETTINGS_OFF
	return PlayerCopy.SETTINGS_SUMMARY_NAMED % [row.summary, text] if row.has("summary") else text

## A category's line under its name in the rail. value_of reads a row's value.
static func summary(category: Dictionary, all_rows: Array[Dictionary], value_of: Callable) -> String:
	if not category.has("summary_rows"): return str(category.get("summary", ""))
	var parts: PackedStringArray = []
	for id: String in category.summary_rows:
		var row := find(all_rows, id)
		if not row.is_empty(): parts.append(value_text(row, value_of.call(row)))
	return " · ".join(parts)

static func find(all_rows: Array[Dictionary], id: String) -> Dictionary:
	for row: Dictionary in all_rows:
		if row.id == id: return row
	return {}

static func category(all_categories: Array[Dictionary], id: String) -> Dictionary:
	for entry: Dictionary in all_categories:
		if entry.id == id: return entry
	return {}

## A row's text that may change: a Callable is read now.
static func text(value: Variant) -> String:
	return str(value.call()) if value is Callable else str(value)

static func shown(row: Dictionary) -> bool:
	return not row.has("visible_if") or bool(row.visible_if.call())

static func enabled(row: Dictionary) -> bool:
	return not row.has("enabled_if") or bool(row.enabled_if.call())

## The rows a category draws, in order, with expanded rows in place.
static func in_category(all_rows: Array[Dictionary], id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in all_rows:
		if row.category != id or not shown(row): continue
		result.append(row)
		if row.has("expand"): result.append_array(row.expand.call())
	return result

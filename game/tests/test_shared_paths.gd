extends SceneTree
## Each cross-cutting concern has one shared path, and every surface that
## touches the concern goes through it. A feature built on one screen and missed
## on the next (a pip without its look, a wallet read that dropped its grant, a
## Home row waiting on a read nobody made, a server button live while offline)
## fails here, at the new surface, before a player sees it.
##
## The scans read every game script with its comment lines taken out, so a
## comment naming the shared path never counts as using it:
## (a) pips: PipAvatar with `own`, or a look source (a plain item pip wears Outfit.of(item) alone: never OwnLook.with_pack, so only the full-outfit pips show the worn ability pack); worlds through wear_slots;
## (b) wallet replies, spend receipts and duel start replies: services/wallet_reply.gd alone feeds the
##     stores, the Fruit store and the duel energy meter too;
## (c) feature switches: capability fields are read in relay_online_session.gd;
## (d) offline: a screen that reaches the server holds its buttons (offline_hold.gd);
## (e) names: FriendNicknames.display_name, the leaderboard pair title, and in a public
##     duel's room services/room_partner_names.gd (its partner id is a stand-in, and it gates partner presence);
## (f) Pollen and Fruit amounts: PollenMoney.grouped beside every amount;
## (g) saves: services/atomic_file.gd writes every file;
## (h) server writes: each one is classed, keyed or safe to repeat;
## (i) button ticks and first taps: button_ticks.gd and touch_input.gd alone;
## (j) cutout bleed: test_full_screen_bleed.gd, which must stay in CI;
## (k) the recovery code: services/recovery_guard.gd alone copies it and works the screen
##     lock and private screen; each screen that reads it is in RECOVERY_SURFACES;
## (l) the leaderboard icon: presentation/kit/icons.gd LEADERBOARD alone names the
##     podium, and each screen that shows a leaderboard icon is in LEADERBOARD_ICON_SURFACES;
## (m) duel times: services/duel_model.gd lane() alone gives a duel lane its time and dots (the
##     pair ahead set beside the pair behind after as many turns), and each screen that shows a
##     duel time is in DUEL_TIME_SURFACES;
## (n) cosmetic prices: only services/wardrobe.gd reads an item's tier price
##     (services/cosmetic_catalog.gd price), through sale and set_cost, which give
##     each price in the currency it is charged in (Pollen or Fruits); each screen
##     that shows an item or set price is in COSMETIC_PRICE_SURFACES.
## (o) Fruits: every screen that reads the kept Fruits (services/fruit_wallet.gd:
##     it preloads the store, or calls one of its reads on any Fruit receiver,
##     `client.fruits.balance(`, `spend.fruits().part(`) hides them while Fruits do
##     not show, through services/pollen_surfaces.gd fruits_visible; each one that
##     asks the gate another way is in FRUIT_GATED with the call it asks through.
## (p) Fruit marks: kit/currency_mark.gd alone makes a Fruit mark for a screen
##     (no FruitMark.make or beside anywhere else), and each screen that takes a
##     mark from it is in CURRENCY_MARK_SURFACES with where. Older Pollen-only
##     screens still take the grain from kit/pollen_mark.gd (test_pollen_mark.gd).
## (ad) other players: every screen that shows another player's pip or name opens that player's overview on a
##     tap, through friends_flow.gd (show_profile_over, show_room_partner, show_room_of, open_profile). Each
##     script that builds a player widget (a friend pip, the friend strip, the people strip, duel pips and seats,
##     a ProfileTap) is in PLAYER_SURFACES with where, and reaches one of PLAYER_ROUTES, or is in PLAYER_EXEMPT
##     with why it has no tap; test_overview_taps.gd presses the widgets.
## (q) duel energy: kit/energy_chip.gd alone makes the cost chip and kit/sprout_mark.gd
##     alone draws a sprout (the plan's greens appear nowhere else); each screen
##     that wears the chip is in ENERGY_CHIP_SURFACES and each that shows the meter
##     (presentation/duels/energy_meter.gd) in ENERGY_METER_SURFACES, with where.
## (r) chapter lists: presentation/world_picker.gd is the only chapter picker. Each screen that
##     lets the player choose a chapter builds it from a WorldPickerConfig and is in
##     CHAPTER_PICKER_SURFACES; no second picker (a chapter_picker.gd, a card grid of chapters,
##     a second "more chapters" line) exists, and the chapter pictures and entries come from
##     presentation/chapter_art.gd.
## (s) falling wear effects: presentation/kit/fall_effect.gd alone names its shader, sets its
##     clock and seed and builds a falling mesh; no wear art places its own geometry by a shader
##     (custom bounds or instance uniforms) unless SHADER_PLACED_ALLOWED says why, no other shader
##     declares the fall's clock or seed, and
##     each script that uses the kit is in FALL_EFFECT_SURFACES with what it falls.
## (t) level hints: presentation/kit/owner_mark.gd alone draws an ownership mark (the gold
##     diamond and the teal ring), and presentation/kit/pair_tags.gd alone draws the pair
##     tags, working the pairs out from each stage's control-to-gate wiring; a world only
##     overrides it (pair_tags.skip() or tag()), and each world that does is in
##     PAIR_TAG_OVERRIDES with why. Ownership marks come from each stage's owner_slots the
##     same way; each script that overrides them is in OWNER_MARK_OVERRIDES with why,
##     and any other flat diamond (a thin square box turned 45 degrees) is in FLAT_DIAMONDS
##     with why it is no ownership mark; test_owner_marks.gd and test_pair_tags.gd, which
##     must stay in CI, check every built stage's marks and pair tags.
##     presentation/kit/control_links.gd alone lays the pipe from each control to what it
##     moves (island_world keeps and builds it; test_control_links*.gd sweep every latest chapter).
## (t) route barriers: presentation/kit/route_barriers.gd alone draws the gates, stair
##     chains, zone ropes and locks, from each stage's owned crossings, stairs, zones and
##     controls, kept by island_world alone with the stage's ownership marks and pair
##     tags (_build_stage_marks: every world's stage build ends in it); a chapter whose
##     world draws closed
##     stairs itself says so in its descriptor ("stair_gates": false), the look is the
##     dressing's "barrier" slot, and a world that skips a stair itself
##     (route_barriers.skip()) or picks the look in code (_barrier_style) is in
##     ROUTE_BARRIER_OVERRIDES with why. Every script that works out a chapter turn's
##     sounds (ChapterSoundMap.cues) first runs the tick through its refusal finder
##     (presentation/barrier_refusals.gd, annotate()), so a push rattles alike live,
##     as the memory and in replays.
## (u) piece styles: a pad, lever, selector or goal looks the way
##     content/dressing/piece_styles.gd resolves it (a pin, the dressing, its
##     theme, the default) and is built by its kit under presentation/kit/pieces/.
##     Only the scripts in PIECE_BUILDERS preload a piece kit, only those in
##     PIN_READERS read the descriptor's pins, a world that extends a piece
##     builder is in PIECE_OVERRIDES with what it adds, and no script keeps the
##     old per-world switches ("lever_looks", "stand_spots"). test_piece_styles.gd,
##     which must stay in CI, builds every style once.
## (v) UI icons: every svg under assets/ui imports as a DPITexture (importer "svg"),
##     which keeps its logical size and rasterises at the viewport's oversampling,
##     so an icon is sharp on a phone with no per-control sizing (an svg/scale
##     import grows the texture and every control that sizes from it). 2D draws
##     use mipmaps by default (project.godot canvas_textures/default_texture_filter)
##     and no control sets its own mipmap filter. claude-20261010/tools/ui-icon-import.py
##     converts a newly added svg. An icon the 3D world draws (WORLD_ICONS) keeps the
##     texture importer with mipmaps: a DPITexture only oversamples 2D draws, and the
##     world must never change because a UI import did.
## (w) turn guides: on open turns nothing says a turn's part is done. No script
##     reads a "part_done" key, and only cooperative_world
##     builds presentation/kit/goal_beacon.gd, the late guide every open turns chapter
##     gets with no code of its own. test_open_hints.gd, which must stay in CI, checks
##     them on every open turns chapter.
## (y) water worlds and losses: presentation/cooperative_world.gd alone holds
##     presentation/kit/drowning.gd (the one drown and fall, a fall away into the
##     sky included) and presentation/kit/closing_warning.gd (the one blinking
##     fade of a closing crossing, over what the host's closing_parts() names);
##     presentation/water_world.gd alone floats boats by the float rule
##     (kit/floats.gd keel, the dressing's "moored_boats" and every "boat"
##     prop over water) and sinks stepping stones under the water. No other
##     world reads the snapshot's "drowned" (the water world's stones aside),
##     builds a drowning or a closing warning, fades a closing crossing of its
##     own, floats a boat or reads "moored_boats".
##     Nothing changes size with the water but the water: no function a water
##     body's ride() calls sets a scale or a mesh, and in the water world, its
##     worlds and the water kits every scale or mesh set from a level, a lift, a
##     fall or the shown water is the water's own (WATER_SCALES). A piece that
##     must reach the water is built once tall enough for every level and only
##     moves; test_level_view measures the sizes on every water stage.
## (z) contact shadows: presentation/kit/contact_shadows.gd alone draws the soft
##     shadow where things meet the ground (its shader is preloaded nowhere
##     else; the pip's shadow takes its look from it), island_world alone makes
##     a world's shadow layer, and they come by default: every piece kit makes
##     its root through piece.gd `_root()`, which marks it unless the kit passes
##     `false` and is in NO_CONTACT_SHADOW with why, and kit/props.gd build()
##     marks every dressing prop (ContactShadows.PROP_NONE lists the kinds that
##     get none). The floor builders (FLOOR_GROUNDS) register every floor top
##     as a ground, so what stands still on it is baked into its shade (both
##     shaders are preloaded by the kit alone). test_contact_shadows.gd, which
##     must stay in CI, builds every style and kind; test_world_looks checks
##     every chapter stage bakes them and that every floor is a ground.
## (aa) thrown things: presentation/kit/throw_look.gd alone draws a flight (it
##     alone makes the path blur, seed_motion_trail.gd; services/gl_warmup.gd
##     only warms its shader), island_world alone makes the looks (throw_look,
##     its blurs kept with the world's others), and the journey world gives
##     every item it can throw one. test_throw_look.gd, which must stay in CI,
##     flies every item kind with it and keeps First Steps @1's look.
## (ab) a finished stage's turns: under open turns a stage keeps every turn
##     (its first, its passes, its closing turn), carried over at each hand-off,
##     so core/physical/open_turns.gd alone reads a stage pair as turns
##     (record_valid, pair_turns, closing_memory, proof_turns). No script
##     checks a pair's shape by its size, lists its turns as [a, b], plays its
##     closing turn over its first turn alone, or reads only its first and
##     closing turns; and every script that reads a pair's turns goes through
##     open_turns.gd or a service built on it (STAGE_TURN_READERS), unless
##     RAW_PAIR_ALLOWED says why. tests/open_turns_surfaces.gd (test_open_turns_replays_<n>
##     and test_open_turns_rooms_<n>), which must stay in CI, opens every surface on every
##     open level.
## (ac) playback controls: every screen that plays a recorded turn (the Preview of a turn, a
##     saved replay, a friend's turn before the hand-off, a shared replay) gives it the doze
##     wait's Fast-forward and Skip to end: it starts the stepper with MemoryWait begin_replay or
##     begin_playback, steps through memory_wait.gd playback_tick (Skip, Hold to fast-forward or
##     one tick, one path), shows the wait row with the controls' show_playback and takes the
##     Skip button's skip_wait_requested. Each such screen is in PLAYBACK_SURFACES.
##     test_preview_skip.gd, which must stay in CI, plays a turn every way and compares them.
## (ai) loads: services/lazy_scripts.gd alone loads a resource by path once the game runs
##     (fetch, and request for background loads), one load at a time, so two threads never load at once
##     (overlapping loads deadlock in Godot 4.7.2). No other game script calls load(),
##     ResourceLoader.load, the threaded loading calls (load_threaded_request, _get,
##     _get_status), change_scene_to_file or get_cached_ref (what it shows may be half loaded), so a worker loads through it too; preload()
##     stays free. test_lazy_scripts.gd, which must stay in CI, drives
##     overlapping loads through it.
## (ak) what happens to a pip: presentation/kit/pip_life.gd alone runs everything show-only that happens to the pips and
##     round them (steps, teeters, bonks, impacts, butterflies, what notices them), the same list for the levels' worlds
##     and for Home. The scripts of those effects (PIP_EFFECTS) are used through it, a pip's frame and its moments
##     (PIP_MOMENTS) are asked of it, and a surface with pips of its own, with no world, is in PIP_MOMENT_SURFACES with why.
##     test_pip_life.gd, which must stay in CI, drives both worlds through it.
##
## Every allow-list entry says why. An entry that no longer matches anything
## fails, so the lists shrink as code moves. KNOWN_FAILURES holds the checks
## that fail on main today, each with the branch or audit item that fixes it; a
## known check that passes fails too ("delete it from KNOWN_FAILURES"), so the
## guard tightens as each fix lands.

## Check id -> who fixes it and what is wrong.
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const KNOWN_FAILURES := {
	"capabilities:res://presentation/reaction_photo_flow.gd": "unowned (shared-paths audit): photo_uploads_enabled is read raw; give it an accessor",
	"capabilities:res://presentation/replays_flow.gd": "unowned (shared-paths audit): replay_transfer_version is read raw; give it an accessor",
	"offline:res://presentation/room_hub_screen.gd": "unowned (shared-paths audit): greys from its own list state, a second offline system",
	"offline:res://presentation/photo_transfer_screen.gd": "unowned (shared-paths audit): the transfer screen's buttons stay live offline",
	"offline:res://presentation/platform_games_flow.gd": "unowned (shared-paths audit): the Settings row and its link and restore buttons never grey",
	"offline:res://presentation/account_flow.gd": "unowned (shared-paths audit): recovery and delete confirmations stay live offline",
	"offline:res://presentation/shared_replay_view.gd": "unowned (shared-paths audit): report and block in a replay stay live offline",
	"offline:res://presentation/notification_flow.gd": "unowned (shared-paths audit): a room alert tapped offline says the room could not be opened on every retry",
}

## (a) The scripts that draw a pip.
const PIP_SCRIPTS := ["res://presentation/kit/pip_avatar.gd", "res://presentation/kit/spirit_preview.gd", "res://presentation/spirit_visual.gd", "res://presentation/kit/pip_stage.gd"]
## Every script that makes a pip, and how it is dressed:
## own: each pip it makes is the player's own (PipAvatar's `own` argument);
## dressed: it reads a look (OwnLook, TurnLooks, SlotLooks, an outfit it is given);
## kit: the shared pip itself; preview: a plain pip showing an item, on purpose;
## unshown: never on a player's screen.
const PIP_MAKERS := {
	"res://presentation/kit/pip_avatar.gd": ["kit", "the one pip for screens"],
	"res://presentation/kit/spirit_preview.gd": ["kit", "PipAvatar's live view"],
	"res://presentation/kit/pip_stage.gd": ["kit", "the studio every pip view shares"],
	"res://presentation/kit/pip_snapshots.gd": ["kit", "PipAvatar's still renderer, drawing the outfit it is asked for"],
	"res://presentation/island_world.gd": ["dressed", "each slot's pip wears slot_looks (wear_slots)"],
	"res://presentation/settings_spirit.gd": ["own", "the Settings header pip"],
	"res://presentation/display_name_chip.gd": ["own", "the name chip's pip"],
	"res://presentation/display_name_prompt.gd": ["own", "the name prompt's pip"],
	"res://presentation/home_menu.gd": ["own", "the Wardrobe row's pip"],
	"res://presentation/home_avatar.gd": ["own", "the Home avatar beside the title"],
	"res://presentation/profile_page.gd": ["dressed", "the big pip wears the look the profile read sent (your own wardrobe on your page)"],
	"res://presentation/pollen_play_spare.gd": ["own", "the Pollen from play page's pip"],
	"res://presentation/leaderboard_rows.gd": ["dressed", "the player's own pip and the partner's look from the run"],
	"res://presentation/leaderboard_celebration.gd": ["dressed", "OwnLook beside the partner's TurnLooks"],
	"res://presentation/duels/duel_kit.gd": ["dressed", "both pairs in every duel page"],
	"res://presentation/race_ghost_view.gd": ["dressed", "the raced player in the look the race kept, on the turn and its timer"],
	"res://presentation/kit/turn_line.gd": ["dressed", "the turn line chip: the player's own look in their room slot's colour (OwnLook.outfit), the friend's through FriendPip"],
	"res://presentation/kit/friend_pip.gd": ["dressed", "a room friend's pip in the look TurnLooks last heard (redo requests, the room's friend strip)"],
	"res://presentation/wardrobe_page.gd": ["preview", "shows each item on the plain pip"],
	"res://presentation/wardrobe_sheets.gd": ["preview", "the buy sheet shows the item on the plain pip"],
	"res://presentation/wardrobe_talk.gd": ["preview", "the way of talking shows on a plain pip's face, as drawn on the board"],
	"res://presentation/pollen_result_line.gd": ["preview", "owner 2026-11-02: the dropped item shows alone on a plain pip"],
}
## A script that reads a player's look.
const LOOK_SOURCE := "OwnLook\\.|TurnLooks|SlotLooks|slot_looks|Outfit\\.from\\(|\\.wear\\(|\\.outfit\\s*="
## Scripts that build a chapter world: shown worlds dress their pips (wear_slots).
const WORLD_RUNNERS := {
	"res://main.gd": "home",
	"res://relay_preview.gd": "dressed",
	"res://presentation/shared_replay_view.gd": "dressed",
	"res://services/world_prewarm.gd": "unseen: built off screen to warm a chapter, never shown",
}

## (b) The wallet reply.
const WALLET_REPLY := "res://services/wallet_reply.gd"

## (c) The one reader of capability fields.
const SWITCH_READER := "res://services/relay_online_session.gd"

## (d) Online clients: a screen that preloads one reaches the server.
const ONLINE_CLIENTS := ["duels_client", "queue_client", "public_duels_client", "friends_client", "leaderboard_client", "wardrobe_client", "pollen_client", "safety_client", "display_name_client", "bundle_claims", "redo_client", "hard_room_client", "photo_transfer_client", "platform_link_client", "friend_room_events_client", "replay_transfer", "history_sync", "turn_photo_controller", "rooms_api", "relay_online_session", "room_inbox_client"]
## Screens that reach the server without holding a button, and why that is fine.
const OFFLINE_EXEMPT := {
	"res://presentation/board_feedback_flow.gd": "no button: Home's background board watch",
	"res://presentation/level_account.gd": "no button: a talk asks, goes on without an answer offline, and Home asks again",
	"res://presentation/bundle_purchase.gd": "refuses offline itself before a purchase starts; the store page holds its buttons",
	"res://presentation/play_chat_flow.gd": "no server button: it reads the typed chat switch; typed_chat_game.gd sends",
	"res://presentation/room_page_flow.gd": "reads the typed chat switch; its rows run the screen's handlers, held there (relay_preview.gd)",
	"res://presentation/settings_rows.gd": "declares rows online: true; settings_flow.gd holds each one",
}

## (e) The name resolver and the scripts allowed under it.
const NAME_EXEMPT := {
	"res://services/friend_nicknames.gd": "the one resolver",
	"res://services/display_names.gd": "the name store",
	"res://presentation/friends_screen.gd": "edits nicknames and shows a friend's chosen name under one",
	"res://presentation/display_name_flow.gd": "the player's own anonymous name",
}

## The room surfaces that name a room's partner: each asks room_partner_names.gd first.
const ROOM_NAME_SURFACES := ["res://relay_preview.gd", "res://presentation/room_hub_flow.gd", "res://presentation/replays_flow.gd"]
## The room surfaces that read or show a partner's presence: each asks room_partner_names.gd presence_shown first, so a
## public duel's room neither shows it nor spends a read on it.
const ROOM_PRESENCE_SURFACES := ["res://main.gd", "res://relay_preview.gd"]
## The scripts that draw the room screen's presence badge.
const PRESENCE_BADGE_SCREENS := ["res://relay_preview.gd", "res://presentation/room_page_flow.gd"]

## (f) Constants holding a count that is never Pollen, though they read like an amount.
const POLLEN_COUNTS := {"POLLEN_BANK_REFILL": "turns the bank gains each Monday"}
## Constants holding a Pollen amount that the "%s Pollen" or "+%s" shape misses.
const POLLEN_AMOUNTS := ["POLLEN_TAIL_FIRST", "POLLEN_TAIL_STEP"]

## (g) Scripts that write a file without AtomicFile, and why.
const SAVE_EXEMPT := {
	"res://services/atomic_file.gd": "the shared path",
	"res://services/gl_warmup.gd": "a stamp: a torn one only warms the shaders again",
	"res://presentation/chapter_loading_card.gd": "a timing cache: a torn one is read as empty",
	"res://services/backup_plan.gd": "the backup agent's list, written again on every call",
	"res://main.gd": "the capture tool's png",
}

## (h) Every script that sends a server write: [how many, why each is safe].
## A reason starting "keyed" means the script sends idempotency keys.
const WRITES := {
	"res://presentation/account_flow.gd": [2, "keyed: identity recovery; DELETE /v1/identity removes one thing"],
	"res://presentation/display_name_flow.gd": [1, "unkeyed: PUT /v1/profile/username sets the whole name; a repeat of the name held changes nothing and is never charged"],
	"res://presentation/store_flow.gd": [1, "unkeyed: PUT sets the tester's Full Journey switch; the same answer again changes nothing"],
	"res://presentation/room_hub_flow.gd": [5, "unkeyed: close, leave and invite lookups end in the same state when repeated"],
	"res://services/bundle_claims.gd": [1, "unkeyed: claims every purchase the store reports; each purchase token pays once"],
	"res://services/deleted_identity_ack.gd": [1, "unkeyed: an acknowledgement"],
	"res://services/display_name_client.gd": [2, "unkeyed: PUT sets the whole name"],
	"res://services/identity_create.gd": [1, "unkeyed: POST /v1/identity (audit: check one lost answer never makes two identities)"],
	"res://services/queue_client.gd": [3, "keyed: a join carries its level set's idempotency key until the server answers; a leave names its queue and ends the same when repeated; an accept names its entry and counts once when repeated"],
	"res://services/duels_client.gd": [6, "keyed: challenge and ghost race, one key per tap; answers, acks and party moves name what they change; give up and keep playing name the ask they answer"],
	"res://services/public_duels_client.gd": [2, "keyed: a report carries its attempt's key; the switch sets a state; block and Add friend name a seat and end the same when repeated"],
	"res://services/friend_presence.gd": [2, "unkeyed: sets online or offline"],
	"res://services/friend_room_events_client.gd": [3, "unkeyed: the publication keeps its own id across launches; acks and alert switches set a state"],
	"res://services/friends_client.gd": [5, "unkeyed: each names the request or friend code it acts on"],
	"res://services/profile_client.gd": [2, "unkeyed: the profile read repeats safely, and a repeated Add friend from an overview is one request (the server accepts a request already waiting)"],
	"res://services/hard_room_client.gd": [1, "keyed: the hard reset"],
	"res://services/history_sync.gd": [6, "unkeyed: parts go by room and position; acks, wants and send-backs of turn copies name the hashes they carry and repeat safely"],
	"res://services/leaderboard_client.gd": [2, "unkeyed: a report names its entry; a room's run post names its room and the board takes a run once (known)"],
	"res://services/photo_transfer_client.gd": [3, "keyed: sessions and restore acks"],
	"res://services/platform_games/platform_link_client.gd": [5, "keyed: link and restore; unlink sets a state"],
	"res://services/typed_chat.gd": [4, "keyed: a message carries its client id and a report its idempotency_key; the age answer keeps the first answer and ready sets a state"],
	"res://services/pollen_client.gd": [2, "unkeyed: each claim names its room and recording, which pay once"],
	"res://services/redo_client.gd": [3, "keyed: fork and redo; Cancel request withdraws its own request by source, which repeats safely"],
	"res://services/relay_online_session.gd": [3, "keyed: room create and duel rooms, a saved turn sent again; the Photos switch PUT sets a state"],
	"res://services/relay_room_coordinator.gd": [4, "keyed: turns and stage moves; open turns copies (want, send back, ack) are keyed by recording hash and repeat safely"],
	"res://services/replay_transfer.gd": [2, "unkeyed: ack and restore name their manifest"],
	"res://services/safety_client.gd": [6, "keyed: reports; terms, room block, Friends row block, unblock and a public duel unblock set a state"],
	"res://services/turn_notifications.gd": [4, "unkeyed: registration and categories carry a binding epoch"],
	"res://services/turn_photo_controller.gd": [2, "keyed: photo upload and delete"],
	"res://services/wardrobe_client.gd": [1, "keyed: spend and equip, the same key on a retry"],
}
const SEND := "(?:request_json(?:_with_headers)?|_request|_net|_call|_mutation|_transport\\.call)(?:\\.bind)?\\(\\s*(?:[\\w.]+,\\s*)?HTTPClient\\.METHOD_(?:POST|PUT|PATCH|DELETE)"

## (k) The one gate in front of the recovery code, and each screen that reads the code with
## how it goes through that gate.
const RECOVERY_GUARD := "res://services/recovery_guard.gd"
const RECOVERY_SURFACES := {
	"res://presentation/account_flow.gd": "shows, copies and imports it through its guard",
	"res://presentation/platform_games_flow.gd": "copies it through account_flow.keep_recovery_details (copy_recovery_details)",
}

## (l) The one leaderboard icon, and each screen that shows it with where.
const ICONS := "res://presentation/kit/icons.gd"
const LEADERBOARD_ICON_FILE := "podium.svg"
## The star leaderboards wore before the owner picked the podium (2026-11-03); What's new loads it by name only.
const OLD_LEADERBOARD_ICON := "whats_new/star.svg"
const LEADERBOARD_ICON_SURFACES := {
	"res://presentation/home_menu.gd": "the Leaderboards button left of the settings cog",
	"res://presentation/duels/duels_screen.gd": "the lobby's Race a recorded run row, which picks from the board",
	"res://presentation/duels/duel_ghost_page.gd": "each chapter's Top 10 button",
	"res://presentation/duels/duel_race_picker.gd": "the top 10 picker's heading",
	"res://presentation/whats_new_kit.gd": "What's new highlights about the board (icon podium)",
	"res://presentation/room_actions.gd": "a finished room's Leaderboards row",
	"res://presentation/duels/duel_result_page.gd": "the result's Leaderboards button, top right",
}

## (m) The one path to a duel lane's time and dots, and the screens that show one.
const DUEL_MODEL := "res://services/duel_model.gd"
const DUEL_TIME_SURFACES := {
	"res://presentation/duels/duels_screen.gd": "the lobby tile's two lanes",
	"res://presentation/duels/duel_page.gd": "the duel page's two side cards",
	"res://presentation/duels/duel_result_page.gd": "the result page's two side cards",
}
## Scripts that read a duel view's or list row's steps or ticks for something other than a lane's time and dots.
const RAW_DUEL_TIME_EXEMPT := {
	"res://services/duel_model.gd": "the shared path itself (lane, steps, ticks)",
}
## A side's or the ghost's time or steps read straight off a duel view.
const RAW_DUEL_TIME := "\\.(?:sides\\[[^\\]]+\\]|ghost)\\.(?:ticks|steps)\\b|\\.(?:sides\\[[^\\]]+\\]|ghost)\\.get\\(\"(?:ticks|steps|splits)\""

## (n) The one reader of a cosmetic's tier price, and the screens that show item prices through it.
const COSMETIC_PRICE_READER := "res://services/wardrobe.gd"
const COSMETIC_PRICE_SURFACES := {
	"res://presentation/wardrobe_flow.gd": "the Wardrobe (Fruits board 4b): every entry and set offer priced through Wardrobe.sale and set_cost",
}

## (o) The one Fruits gate, the store's reads on any receiver named for Fruits,
## and the screens that ask the gate through another call: [that call, why].
const FRUIT_GATE := "fruits_visible("
const FRUIT_STORE := "res://services/fruit_wallet.gd"
const FRUIT_READS := "(?i)\\b\\w*fruit\\w*(?:\\.shared)?(?:\\(\\))?\\.(?:balance|part|sunshine|offer|unlocks|convert_rules|sunshine_buyable|convert_valid|convert_pollen|grant_paid|blocked)\\("
const FRUIT_GATED := {
	"res://presentation/fruits_page_flow.gd": ["spend.visible()", "the Fruits page opens and stays only while presentation/fruit_spend_flow.gd visible() asks the gate"],
	"res://presentation/pollen_play_flow.gd": ["fruit_spends.visible()", "the Sunshine card shows only while presentation/fruit_spend_flow.gd visible() asks the gate"],
}

## (p) The one maker of a currency's mark, and the screens that show one through it.
const CURRENCY_MARK := "res://presentation/kit/currency_mark.gd"
const CURRENCY_MARK_SURFACES := {
	"res://presentation/kit/shop_kit.gd": "every amount on the Wardrobe, the store, its cards and Previous purchases (ShopKit.amount)",
	"res://presentation/kit/pollen_chip.gd": "the money chip's Pollen and Fruit halves (Fruits board 2)",
	"res://presentation/pollen_store_page.gd": "the store's tabs and its first pack card (Fruits boards 3 and 9)",
	"res://presentation/kit/benefit_panel.gd": "the Full Journey card's Pollen and Fruit tiles (Fruits board 5a)",
	"res://presentation/pollen_grant_card.gd": "the monthly card's Pollen and Fruits (Fruits board 5b)",
	"res://presentation/pollen_breakdown_view.gd": "the result rows' amounts",
	"res://presentation/wardrobe_sheets.gd": "the Wardrobe's confirm and short cards",
	"res://presentation/fruit_convert_sheet.gd": "Fruits into Pollen (Fruits board 8)",
	"res://presentation/fruit_wallet_view.gd": "the Fruits page's balance (Fruits board 6a)",
	"res://presentation/toast.gd": "a currency line's mark in the pop-up's disc (a Fruit goal's +10 Fruits)",
	"res://presentation/sunshine_card.gd": "the Sunshine card's price (Fruits board 7)",
}

## (q) The one cost chip, the one sprout and its colours, the one meter, and the screens that show them.
const ENERGY_CHIP := "res://presentation/kit/energy_chip.gd"
const SPROUT_MARK := "res://presentation/kit/sprout_mark.gd"
const SPROUT_COLOURS := ["d9f59d", "8fca5c", "7fae55", "5f8478", "f2ffd8", "e9ffc4"]
const ENERGY_CHIP_SURFACES := {
	"res://presentation/duels/duels_screen.gd": "Start a duel, Accept and the Race a recorded run row (board-10-energy-lobby)",
	"res://presentation/duels/duel_challenge_page.gd": "Send challenge",
	"res://presentation/duels/duel_ghost_page.gd": "Race against our run",
	"res://presentation/duels/duel_race_picker.gd": "the top 10 picker's Race and Our run",
	"res://presentation/world_picker_multi.gd": "the queue's level pick: the Queue button (the sprout is spent when a queue is joined)",
}
const ENERGY_METER := "res://presentation/duels/energy_meter.gd"
const ENERGY_METER_SURFACES := {
	"res://presentation/duels/duel_energy_flow.gd": "the Duels lobby header's pill (meter())",
	"res://presentation/duels/energy_out_card.gd": "the out-of-energy card's meter",
	"res://presentation/room_hub_flow.gd": "Play with a friend's Public side, at the header's right (the same pill)",
}
## (r) The one chapter picker, and each screen that builds one with where.
const CHAPTER_PICKER := "res://presentation/world_picker.gd"
const CHAPTER_PICKER_SURFACES := {
	"res://presentation/journey_flow.gd": "Play Solo's chapters, Hard chip included",
	"res://presentation/room_hub_screen.gd": "Play with a friend's Start another journey",
	"res://presentation/duels/duel_challenge_page.gd": "Start a duel's Pick a chapter, no Hard",
	"res://presentation/duels/duels_flow.gd": "Start a duel's level pick while the queue is open (QUEUE mode: many levels, no Hard)",
}
## Names only a second chapter picker would use.
const SECOND_PICKER_MARKERS := ["res://presentation/chapter_picker.gd", "JourneyChapters", "FreeChapter_", "ChapterOpen"]
## The closing line only the picker shows, and where it is written.
const COMING_SOON_COPY := "CHAPTERS_COMING_SOON"
const PLAYER_COPY := "res://presentation/player_copy.gd"
## (t) The ownership mark and gate tag kits, and the scripts that place them with what they mark.
const OWNER_MARK := "res://presentation/kit/owner_mark.gd"
const PAIR_TAGS := "res://presentation/kit/pair_tags.gd"
## The one kit that lays a pipe from each control to what it moves, and the one
## script that keeps and builds it for every world.
const CONTROL_LINKS := "res://presentation/kit/control_links.gd"
const CONTROL_LINKS_OWNER := "res://presentation/island_world.gd"
## The one script that keeps a world's pair tags (pair_tags) and ownership
## marks (owner_marks), and builds them for every stage (_build_stage_marks).
const PAIR_TAGS_OWNER := "res://presentation/island_world.gd"
## Ownership marks come from each stage's owner_slots (owner_marks.build); the
## scripts that override them, with why: a mark drawn by hand (mark, record,
## keep_clear) or a world hook (_mark_stair, _marks_goal).
const OWNER_MARK_OVERRIDES := {
	"res://presentation/island_world.gd": "builds every stage's marks (build) and holds the default hooks (_mark_stair, _marks_goal)",
	"res://presentation/light_world.gd": "a goal whose style wears a mark carries its owner's (_marks_goal)",
	"res://presentation/wishing_well_v2_world.gd": "folding stairs and the rope ladder have their own feet, from the well's scenery (_mark_stair)",
	"res://presentation/wishing_well_scenery.gd": "the bucket's mark rides the bucket (mark); the ladder top's mark steps east of a bell frame that hides it (_mark_stair's feet); marks keep off the notch (keep_clear)",
}
const PAIR_TAG_OVERRIDES := {
	"res://presentation/cooperative_world.gd": "a swing span's tiller stands on the span it turns (skip)",
	"res://presentation/tide_world.gd": "no letters where the water opens a crossing (skip); the sea key's tile stands on its sign (tag); gate tiles start at a stub's mouth and keep clear of the gauges and mouth marks (hooks)",
	"res://presentation/journey_world.gd": "a control without a floor of its own stands on the highest island under it (_pair_control_anchor)",
	"res://presentation/island_world.gd": "hangs letters on the posts a piece offers (hang_letters: hoists, sluices, wheel rides, cranes, the well's windlass)",
}
## The scripts that leave a control's letters out (pair_tags.skip()), with why. The true reasons are a control that
## stands on the very thing it moves and a crossing the water itself opens; everything else moved is lettered (test_pair_tags.gd).
const LETTER_SKIPS := {
	"res://presentation/cooperative_world.gd": "a swing span's tiller stands on the span it turns",
	"res://presentation/tide_world.gd": "the water itself is the visible cause of a crossing the tide opens",
}
## (t) The route barriers kit and the base worlds that keep it: island_world
## keeps and builds every world's, cooperative_world skips the closed stairs a
## chapter's descriptor says its world draws ("stair_gates").
const ROUTE_BARRIERS := "res://presentation/kit/route_barriers.gd"
const ROUTE_BARRIERS_OWNERS := ["res://presentation/island_world.gd", "res://presentation/cooperative_world.gd"]
## Worlds that leave a closed stair's chain out themselves (route_barriers.skip();
## a whole chapter says it in its descriptor's "stair_gates" instead) or pick
## the "barrier" look in code rather than in their dressing (_barrier_style), with why.
const ROUTE_BARRIER_OVERRIDES := {}
## Scripts that work out a chapter turn's sounds, which run each tick through
## the refusal finder first.
const TURN_SOUND_SCREENS := ["res://relay_preview.gd", "res://presentation/shared_replay_view.gd"]
## Flat diamonds drawn outside the kit: how many, and why each is no ownership mark.
const FLAT_DIAMONDS := {
	"res://presentation/island_world.gd": [1, "the first island's plate glyph: a plate either spirit presses"],
	"res://presentation/light_world.gd": [2, "the emitter pad's glyph and the path selector's pointer"],
	"res://presentation/kit/pieces/selector.gd": [1, "a valve wheel's pointer head"],
}
## Rings the size of the second spirit's mark drawn outside the kit: how many, and why.
const MARK_SIZED_RINGS := {}

## (s) The one falling effect kit, its shader, and each script that uses it with what for.
const FALL_EFFECT := "res://presentation/kit/fall_effect.gd"
## The cliff's back part carries moss drapes: only props.gd stretches it (falls_back_across,
## which lays the moss again unstretched), so a drape never turns into a flat blade.
const FALLS_BACK_PART := "\"falls_back\""
const FALLS_BACK_KIT := "res://presentation/kit/props.gd"
const FALL_SHADER := "fall_effect.gdshader"
const FALL_EFFECT_SURFACES := {
	"res://presentation/pip_wear/orchard_skin.gd": "the Orchard skin's falling petals",
	"res://services/gl_warmup.gd": "warms the kit's shader (FallEffect.SHADER) with the others",
	"res://presentation/kit/fade.gd": "fades a part with a veil uniform through the kit's own instance uniform name (FallEffect.VEIL_META)",
	"res://presentation/kit/trail_kit.gd": "falls nothing: a trail mark takes its look from the kit's integer hash (fall_draws), so a turn's marks match in every replay",
}
## The kit's instance uniforms, which only the kit sets and only its shader declares.
const FALL_UNIFORMS := "\\b(?:fall_clock|fall_seed)\\b"
## Wear art that places geometry by its own shader: custom bounds or instance uniforms.
const WEAR_ART := "res://presentation/pip_wear/"
const SHADER_PLACED := "\\bcustom_aabb\\b|\\bset_instance_shader_parameter\\("
## Wear art allowed to place geometry by its own shader (an effect the fall kit
## can't express), and why. Empty: every one today is a fall.
const SHADER_PLACED_ALLOWED := {}

## (u) The piece style resolver, the piece kits, and who uses them.
const PIECE_STYLES := "res://content/dressing/piece_styles.gd"
const PIECE_KITS := "res://presentation/kit/pieces/"
## Scripts that preload a piece kit, with why.
const PIECE_BUILDERS := {
	"res://presentation/keepsakes/slipway.gd": "builds no piece: stands the pier goal's harbour lantern on the Slipway's wall (Goal.harbour_post)",
	"res://presentation/wishing_well_scenery.gd": "hangs the bucket piece at the bottom of the well, and lays the way out of the well as the shared rope deck and taut bridge pieces along its sloped climb (island_world lays level crossings only), registered with the world crossings",
	"res://presentation/cooperative_world.gd": "builds every pad, lever, selector and pulley post in the style its piece resolves to",
	"res://presentation/island_world.gd": "builds every island world's pads from its family's layout in the style each resolves to (_build_pad), every goal in the style it resolves to (_build_goal), and its crossings as the bridge kit draws them (_build_crossings)",
	"res://presentation/keepsakes/rolling_rail.gd": "builds nothing: paints its coaster car the pulley's red",
	"res://presentation/keepsakes/home_bridges.gd": "lays Home's bridges as the shared rope deck and taut bridge pieces (one rule for the level's gap and every keepsake isle)",
	"res://presentation/kit/new_pieces.gd": "builds the new pieces' decks, moving platforms, rope ladders and swings (rules 20) in the styles they resolve to, for cooperative_world",
	"res://presentation/kit/drowning.gd": "builds nothing: reads how high a crossing's hand ropes stand (RAIL_HEIGHT), so a pip bonked off goes over them",
	"res://presentation/kit/prop_rules.gd": "builds nothing: reads how wide each pad and goal style is drawn (drawn_radius), so the level checker keeps pieces apart as drawn",
	"res://presentation/kit/goal_needs.gd": "builds the small copy of a lever, selector or pad on a goal's need sign, by the kit and style the world resolves for that piece",
	"res://presentation/tide_world.gd": "lays its stepping stone crossings through the deck kit (kit/pieces/deck.gd), in the hop look the dressing names, so a level's rows are drawn by one rule",
	"res://presentation/control_feels.gd": "builds nothing: asks the pad kit whether a pip stands on a pad as drawn (PadKit.covers), so a goal's half buzzes where it is drawn",
}
## Scripts that read a descriptor's pins themselves, with why.
const PIN_READERS := {
	"res://content/blocks/defaults.gd": "fills the pins from the styles a chapter's blocks name",
}
## Worlds that extend a piece builder, with what they add, or why they still
## draw one piece themselves.
const PIECE_OVERRIDES := {
	"res://presentation/wishing_well_v2_world.gd": "the well floor's pad is the bucket at the bottom (_build_physical_pad, wishing_well_scenery.gd's kit/pieces/bucket_pad.gd); every other pad comes from the kit",
	"res://presentation/journey_world.gd": "a selector's value bubble over its lever (_build_selector)",
	"res://presentation/tide_world.gd": "a valve's water sign (_build_selector)",
	"res://presentation/long_way_home_world.gd": "the porch and garden pads' word labels and the cables to the greeting window (_build_physical_pad)",
}
## The base builders the overrides extend.
const PIECE_BASES := ["res://presentation/island_world.gd", "res://presentation/light_world.gd", "res://presentation/cooperative_world.gd"]

## (x) The one builder of a world's Environment and its space backdrop sky.
const SPACE_BACKDROP := "res://presentation/kit/space_backdrop.gd"
## Scripts that build an Environment themselves, with why.
const OWN_ENVIRONMENTS := {
	"res://presentation/kit/crossed_item.gd": "a carried item shown alone on a clear background, as a sign's picture",
	"res://presentation/kit/pip_stage.gd": "a pip shown alone on a clear background, no world behind it",
}

## Suites that guard a shared path on their own and must stay in CI.
## (ab) Raw readings of a stage pair as two turns.
const RAW_PAIR_TURNS := {
	"a pair's shape checked by its size": "\\b\\w*pair\\w*\\.size\\(\\)\\s*[!=]=\\s*2\\b",
	"its turns listed as [a, b]": "\\[\\s*(\\w*pair\\w*)\\.a\\s*,\\s*\\1\\.b\\s*\\]",
	"its closing turn played over its first turn alone": "\\b\\w*pair\\w*\\.a\\s+if\\s+role\\b",
	"only its first and closing turns read": "for\\s+role\\b[^\\n]*in\\s*\\[\\s*\"a\"\\s*,\\s*\"b\"\\s*\\]\\s*:\\s*\\n[^\\n]*\\b\\w*pair\\w*\\[role\\]",
}
## A script reading a pair's turns: its first or closing turn by name.
const PAIR_TURN_READ := "\\b\\w*pair\\w*(?:\\.(?:a|b)\\b|\\.get\\(\"(?:a|b)\"\\)|\\[role\\])"
## The one reader of a stage's turns and the services built on it.
const STAGE_TURN_READERS := ["res://core/physical/open_turns.gd", "res://services/checkpoint_pairs.gd", "res://services/open_turn_store.gd"]
## Scripts that read a pair's turns raw on purpose, or whose pairs are no stage's, with why.
const RAW_PAIR_ALLOWED := {
	"res://services/replay_transfer.gd": "fills a pair's first and closing turns from full copies; its passes come back inside the nested checkpoint (OpenTurnStore.nested)",
	"res://services/sound_cues.gd": "its pairs are a look's pulled and let-go cues, no stage's turns",
}
const HopPathScript = preload("res://core/physical/hop_path.gd")
const CarriedItemsScript = preload("res://core/physical/carried_items.gd")
const HandsSignsScript = preload("res://presentation/kit/hands_signs.gd")
const GUARD_SUITES := ["shared_paths", "full_screen_bleed", "pollen_mark", "connectivity", "owner_marks", "pair_tags", "fall_effect", "piece_styles", "open_hints", "contact_shadows", "pip_life", "throw_look", "open_turns_replays_1", "open_turns_rooms_1", "hop_path", "hop_row", "preview_skip", "duel_keepsakes"]
## (ac) The screens that play a recorded turn, each with the controls' Fast-forward and Skip to end.
const PLAYBACK_SURFACES := ["res://relay_preview.gd", "res://presentation/shared_replay_view.gd"]
const PLAYBACK_STARTS := "\\.(?:begin_replay|begin_playback)\\("
const PLAYBACK_PARTS := {
	"MemoryWait playback_tick (Skip, Hold to fast-forward or one tick)": "\\.playback_tick\\(",
	"the controls' show_playback (the wait row, Fast-forward and Skip)": "\\.show_playback\\(",
	"the Skip button's skip_wait_requested": "\\.skip_wait_requested\\.connect\\(",
}
## (w) The one builder of the goal beacon.
const GOAL_BEACON := "res://presentation/kit/goal_beacon.gd"
const GOAL_BEACON_BUILDER := "res://presentation/cooperative_world.gd"
## (ak) The one list of what happens to a pip, who runs it, its effects and the calls only it makes.
const PIP_LIFE := "res://presentation/kit/pip_life.gd"
const PIP_LIFE_WORLDS := ["res://presentation/island_world.gd", "res://presentation/home_stage.gd"]
const PIP_EFFECTS := ["pip_bonk", "edge_teeter", "butterflies"]
const PIP_MOMENTS := "\\.(?:play_teeter|play_bonk|play_bump|advance_motion|advance_carried)\\(|\\bLively\\.(?:advance|still)\\(|\\bimpacts\\.advance\\("
const PIP_EFFECT_USERS := {
	"res://presentation/barrier_refusals.gd edge_teeter": "finds a level's teeters in the recorded ticks, the same live and in a replay; pip_life plays them",
	"res://presentation/kit/school_set.gd butterflies": "the school's own butterflies wear the same model",
}
const PIP_MOMENT_SURFACES := {
	"res://presentation/ability_turn.gd": "an ability's push, told by the turn's events",
	"res://presentation/ending_player.gd": "a scene moves the pips itself",
	"res://presentation/island_world.gd": "poses still pips for a picture (pose_actors)",
	"res://presentation/kit/drowning.gd": "a pip pulled under, inside its own moment",
	"res://presentation/kit/pip_bonk.gd": "the bonk itself, which pip_life holds",
	"res://presentation/kit/pip_snapshots.gd": "a pip's picture, no world",
	"res://presentation/kit/spirit_preview.gd": "a pip on a card, no world",
	"res://presentation/leaderboard_celebration.gd": "the pips on a celebration card, no world",
	"res://presentation/race_ghost_view.gd": "a ghost nothing touches",
}
## (z) The contact shadow kit, its look, and the piece kits that make no shadow, with why.
const CONTACT_SHADOWS := "res://presentation/kit/contact_shadows.gd"
const CONTACT_SHADOW_SHADERS := ["res://presentation/kit/contact_shadow.gdshader", "res://presentation/kit/ground_shade.gdshader"]
## (z) The shared floor builders, each registering the floor tops it lays as
## grounds (ContactShadows.ground, or ground_cm for a floor drawn in pieces),
## with what they lay.
const GROUND_CALL := "\\bContactShadows\\.ground(_cm)?\\("
const FLOOR_GROUNDS := {
	"res://presentation/kit/surfaces.gd": "every ground style's floor",
	"res://presentation/island_world.gd": "the floating grass shell (plain floors, Home's isles)",
	"res://presentation/light_world.gd": "the plain stone floors of the light worlds",
	"res://presentation/house_world.gd": "A House for Two's timber rooms",
	"res://presentation/wishing_well_scenery.gd": "the Wishing Well's stone tiers",
	"res://presentation/kit/props.gd": "a bank, which is ground itself",
}
const CONTACT_SHADOW_LAYER := "res://presentation/island_world.gd"
const PIECE_KIT_BASE := "res://presentation/kit/pieces/piece.gd"
const NO_CONTACT_SHADOW := {
	"res://presentation/kit/pieces/fold_table.gd": "its table is a crossing's deck, ground itself, and it marks that deck as what stands on the floor below",
	"res://presentation/kit/pieces/cart.gd": "its deck is a floor that rolls and tips, and the cart runs on a bed below the floors",
	"res://presentation/kit/pieces/dip.gd": "water in a dip of a cart's track, below the floors",
	"res://presentation/kit/pieces/edge_rail.gd": "a rail along a floor's very edge, its thin posts on the floor's lip",
	"res://presentation/kit/pieces/current.gd": "chevrons and ripples drawn on the water, and a hoist whose bucket hangs off the floor while it runs",
	"res://presentation/kit/pieces/lift.gd": "its deck is a floor that rides up and down",
	"res://presentation/kit/pieces/pad.gd": "a board lies flat on the floor and sinks into it, and a goal's two pads stand on the goal's own disc, which casts its shadow",
	"res://presentation/kit/pieces/raft.gd": "rides the water (the water's rings show it)",
	"res://presentation/kit/pieces/rim_wheel.gd": "its cabins are floors that ride a wheel, and the wheel stands off every floor",
	"res://presentation/kit/pieces/rope_ladder.gd": "a stair is ground itself",
	"res://presentation/kit/pieces/ladder.gd": "a ladder is ground itself, like the rope ladder: it lies along a stair",
	"res://presentation/kit/pieces/taut_bridge.gd": "a crossing's deck is ground itself, slack or taut",
	"res://presentation/kit/pieces/swing_span.gd": "its deck is a floor that turns on its post, and the drum stands in its own turntable",
	"res://presentation/kit/pieces/selector.gd": "a swing span's tiller draws nothing: the span's capstan is it (the span stands in the drum's own footprint)",
}

## Scripts that name the wallet read only to add request headers, never reading its reply:
## rooms_api.gd adds the face version header (backend v2/face-packs.ts), so a wardrobe read
## carries the resting face and the reaction slots.
const WALLET_PATH_HEADERS_ONLY := ["res://services/rooms_api.gd"]

var checks := 0
var failures := 0
var known := 0
var _known_seen := {}
var _sources := {}

func _initialize() -> void:
	_self_checks()
	var paths := _scripts("res://")
	_check(paths.size() > 300 and paths.has("res://main.gd") and paths.has("res://relay_preview.gd") and paths.has("res://presentation/home_menu.gd"), "The scan reads the game's scripts: %d" % paths.size())
	for path: String in paths: _sources[path] = _code(FileAccess.get_file_as_string(path))
	_pips()
	_wallet()
	_switches()
	_offline()
	_names()
	_pollen()
	_saves()
	_solo_bests()
	_writes()
	_taps()
	_recovery()
	_leaderboard_icon()
	_close_x()
	_page_colors()
	_report_popup()
	_block_popup()
	_card_frame()
	_duel_times()
	_cosmetic_prices()
	_fruits()
	_currency_marks()
	_energy()
	_players()
	_chapter_lists()
	_falls()
	_level_hints()
	_route_barriers()
	_piece_styles()
	_ui_icons()
	_turn_guides()
	_space_backdrop()
	_water_worlds()
	_hops()
	_hands()
	_unread_dots()
	_check_cross()
	_contact_shadows()
	_pip_life()
	_fades()
	_music()
	_mix()
	_thrown()
	_stage_turns()
	_coop_keepsakes()
	_playback_controls()
	_suites()
	_loads()
	_back()
	for id: String in KNOWN_FAILURES:
		_check(_known_seen.has(id), "KNOWN_FAILURES names '%s', which no check reached: delete it" % id)
	print("SHARED PATHS: %d checks, %d failures, %d known (KNOWN_FAILURES)" % [checks, failures, known])
	quit(1 if failures else 0)

## The scans find what they should in small sources first.
func _self_checks() -> void:
	_check(_alias("const Icons = preload(\"res://presentation/kit/icons.gd\")\n", ICONS) == "Icons" and _found("\\bIcons\\.LEADERBOARD\\b", "x.icon = Icons.LEADERBOARD\n") == 1, "A leaderboard icon through the shared module is found")
	_check(_code("a\n\t## OwnLook.color()\n# x\nb") == "a\n\n\nb", "Comment lines are taken out, line numbers kept")
	_check(_makers("const P = preload(\"res://presentation/kit/pip_avatar.gd\")\nvar p := P.new(true, P.PEACH, S, true, true)\n").size() == 1, "A pip made through an alias is found")
	_check(_makers("var x := SpiritVisual.GREETING\n").is_empty(), "A pip script's constant is no pip")
	_check(_own_args("P.new(true, C, Vector2(1, 2), true, true)", "P.new(") == [true], "A pip made with own is own")
	_check(_own_args("P.new(true, C, Vector2(1, 2), true)", "P.new(") == [false], "A pip made without own is not")
	_check(_own_args("P.new(true, C, S, true, own and i == 0)", "P.new(") == [true], "A pip whose own is decided by the caller counts as own")
	_check(_found(SEND, "await _api.request_json(HTTPClient.METHOD_POST, PATH, body)") == 1 and _found(SEND, "await _net(ticket, HTTPClient.METHOD_DELETE, p)") == 1, "Sends are found, with a leading ticket too")
	_check(_found(SEND, "if method == HTTPClient.METHOD_POST and path in []") == 0 and _found(SEND, "request_json(HTTPClient.METHOD_GET, p)") == 0, "A method test or a read is no send")
	_check(_found(_capability_read(), "capabilities.get(\"x\")") == 1 and _found(_capability_read(), "if session.capabilities.is_empty(): await session.load_capabilities()") == 0, "A raw capability read is found; an emptiness test is not")
	_check(_found(RAW_DUEL_TIME, "Kit.text(time_text(view.sides[index].ticks))") == 1 and _found(RAW_DUEL_TIME, "var t := view.ghost.get(\"splits\")") == 1 and _found(RAW_DUEL_TIME, "row.sides[side].seats") == 0, "A duel time read off the view is found; a seat is not")
	_check(_flat_diamonds("box(Vector3(0.2, 0.02, 0.2), C, p, t).rotation.y = PI / 4\n") == 1 and _flat_diamonds("var g := box(Vector3(0.18, 0.025, 0.18), GOLD, at, t)\n\tg.rotation.y = PI / 4\n") == 1 and _flat_diamonds("var g := box(Vector3(0.1, 0.4, 0.1), C, p, t)\ng.rotation.y = PI / 4\n") == 0, "A flat diamond is found on one line or two; a post is not")
	_check(_flat_diamonds("\tvar d: MeshInstance3D = box(Vector3(SIDE, THICK, SIDE), GOLD, at, p)\n\td.rotate_y(PI / 4.0)\n") == 1 and _flat_diamonds("\tm = mesh_node(Primitives.cached_box(Vector3(0.17, 0.018, 0.17)), look, at, p)\n\tm.rotation = Vector3(0, PI / 4, 0)\n") == 1, "A named or cached flat diamond is found, turned any way")
	_check(_flat_diamonds("func a() -> void:\n\tvar g := box(Vector3(0.2, 0.02, 0.2), C, p, t)\nfunc b() -> void:\n\tg.rotation.y = PI / 4\n") == 0, "A turn in another function is no diamond")
	_check(_found(MARK_RING, "ring(0.13, TEAL, at, terrain)\nPrimitives.ring_mesh(0.13)\nring(0.135, C, a, b)\n") == 2, "A ring the size of the second spirit's mark is found")
	_check(_found(RAW_PAIR_TURNS["a pair's shape checked by its size"], "if pair.size() != 2: return\n") == 1 and _found(RAW_PAIR_TURNS["its closing turn played over its first turn alone"], "var prior := pair.a if role == \"b\" else {}\n") == 1 and _found(RAW_PAIR_TURNS["only its first and closing turns read"], "for role: String in [\"a\", \"b\"]:\n\tvar r: Dictionary = entry.pair[role]\n") == 1, "Raw two-turn pair readings are found")
	_check(_found(RAW_PAIR_TURNS["a pair's shape checked by its size"], "if names.size() == 2: pass\n") == 0 and _found(PAIR_TURN_READ, "var turn: Dictionary = pair.b\n") == 1 and _found(PAIR_TURN_READ, "var t := OpenTurns.pair_turns(pair)\n") == 0, "A size that is no pair is no reading; a pair's closing turn read by name is")
	_check(_writers("var c := ConfigFile.new()\nc.save(PATH)\n") == [2] and _writers("var c := ConfigFile.new()\nAtomicFile.write_text(PATH, c.encode_to_text())\n").is_empty(), "A ConfigFile saved by itself is a write; one through AtomicFile is not")

## Every report goes through the one shared pop-up (presentation/report_popup.gd): each entry point opens it, and no other
## script builds reason buttons, owns the reason codes or calls the safety client's report_friend and report_seat.
## The old full-page report (safety_screen.gd) is gone: that screen only rules, blocks and Settings.
const REPORT_ENTRIES := {
	"res://presentation/room_hub_flow.gd": "the room list's Report",
	"res://presentation/friends_flow.gd": "a profile's Report, for friends and duel strangers",
	"res://presentation/shared_replay_view.gd": "a replay's Report and a photo's Report",
	"res://relay_preview.gd": "a room's Report and a photo's Report",
	"res://presentation/duels/public_duels_flow.gd": "the duel stranger card's Report",
}
const REPORT_CODE_HOMES := ["res://presentation/report_popup.gd", "res://services/safety_store.gd", "res://services/public_duels_client.gd"]
func _report_popup() -> void:
	for path: String in REPORT_ENTRIES:
		_check(_found("ReportPopup\\.open\\(", str(_sources.get(path, ""))) >= 1, "%s (%s) opens the shared ReportPopup" % [path, REPORT_ENTRIES[path]])
	for path: String in _sources:
		var source: String = _sources[path]
		if path != "res://presentation/report_popup.gd":
			_check(_found("\\.report_friend\\(|\\.report_seat\\(", source) == 0 or path == "res://services/safety_client.gd", "%s sends a report itself: open ReportPopup with the target" % path)
			_check(not source.contains("\"Reason_"), "%s builds its own reason buttons: they are ReportPopup's" % path)
		if path not in REPORT_CODE_HOMES: _check(not source.contains("\"child_safety\""), "%s names the report reason codes: they live in ReportPopup.REASONS" % path)
		_check(not source.contains("Other inappropriate content") and not source.contains("SAFETY_SCREEN_25F225BDB8EB"), "%s keeps the old report page's words: the pop-up says Something else" % path)
		if path != "res://presentation/safety_screen.gd": _check(_found("open_on\\s*=\\s*\"report\"|\\.friend_id\\s*=\\s*friend\\b|\\.seat_report\\s*=", source) == 0 or path == "res://presentation/chapter_controls.gd", "%s opens the old report page: use ReportPopup" % path)

## Every block of a room partner or a friend goes through the one shared pop-up (presentation/block_popup.gd): each entry
## point opens it, and no other script words its question. The old block page (safety_screen.gd) is gone.
const BLOCK_ENTRIES := {
	"res://presentation/profile_page.gd": "a friend's or stranger's overview Block",
	"res://relay_preview.gd": "a room panel's Block",
	"res://presentation/friends_screen.gd": "a friend's remove card Block",
	"res://presentation/duels/public_duels_flow.gd": "a duel stranger's card Block",
}
func _block_popup() -> void:
	for path: String in BLOCK_ENTRIES:
		_check(_found("BlockPopup\\.open\\(", str(_sources.get(path, ""))) >= 1, "%s (%s) opens the shared BlockPopup" % [path, BLOCK_ENTRIES[path]])
	for path: String in _sources:
		if path == "res://presentation/block_popup.gd": continue
		var source: String = _sources[path]
		_check(not source.contains("PROFILE_BLOCK_TITLE") or path == "res://presentation/player_copy.gd", "%s words the block question itself: it is BlockPopup's" % path)
		_check(not source.contains("PublicBlockCard") and not source.contains("PublicBlockConfirm"), "%s has its own block card: BlockPopup asks" % path)
		_check(_found("open_on\\s*=\\s*\"block\"", source) == 0, "%s opens the old block page: use BlockPopup" % path)

## Every card the player can dismiss wears the one shared top-right X (kit/close_x.gd): the modal builds it
## in, and the cards built another way pin it. No other script draws its own ModalClose.
func _close_x() -> void:
	for path: String in ["res://presentation/in_game_modal.gd", "res://main.gd", "res://presentation/leaderboard_celebration.gd", "res://presentation/letter/letter_view.gd"]:
		_check(str(_sources.get(path, "")).contains("CloseX."), "%s gets its X from the shared CloseX" % path)
	for path: String in _sources:
		if path != "res://presentation/kit/close_x.gd" and str(_sources[path]).contains("name = \"ModalClose\""):
			_check(false, "%s draws its own ModalClose: use CloseX.make or CloseX.pin" % path)

## The page colour and the ink on cream are named once (UiTokens PAGE and INK).
func _page_colors() -> void:
	for path: String in _sources:
		if path == "res://presentation/ui_tokens.gd" or path.begins_with("res://tests/") or path.begins_with("res://addons/"): continue
		var source := str(_sources[path]).to_lower()
		_check(not source.contains("123936") and not source.contains("193d39"), "%s types a shared colour: use UiTokens.PAGE or UiTokens.INK" % path)

## Every card wears the one shared frame (UiTokens CARD_*): the card builders read the tokens and keep no
## radius, fill, border, dim or title size of their own. Cancel is the quiet teal; coral Cancel or coral
## action exists only on a card opened with the destructive flag.
const CARD_BUILDERS := ["res://presentation/in_game_modal.gd", "res://main.gd", "res://presentation/chapter_controls.gd", "res://presentation/chapter_loading_card.gd", "res://presentation/letter/letter_view.gd"]
const CARD_OWN_VALUES := ["Color(\"163c36\")", "Color(\"1d4a44\")", "Color(\"3f6b61\")", "Color(\"51786a\")", "Color(0.025, 0.10, 0.10, 0.73)", "Color(0.025,0.10,0.10,0.68)", "Color(0.02,0.08,0.08,0.74)"]
func _card_frame() -> void:
	for path: String in CARD_BUILDERS:
		var source: String = _sources.get(path, "")
		_check(source.contains("UiTokens.CARD_") or source.contains("card_surface("), "%s builds a card without the shared frame tokens (UiTokens CARD_*, ControlTheme.card_surface)" % path)
		for own: String in CARD_OWN_VALUES:
			_check(not source.contains(own), "%s hard-codes %s: a card reads UiTokens CARD_*" % [path, own])
	var modal_source: String = _sources.get("res://presentation/in_game_modal.gd", "")
	for line: String in modal_source.split("\n"):
		if line.contains(".danger("): _check(line.contains("destructive"), "in_game_modal.gd colours coral with no destructive flag: %s" % line.strip_edges())
	var parent := Control.new()
	root.add_child(parent)
	var coral: Color = ControlTheme.DANGER_FILL
	for destructive: bool in [false, true]:
		var modal: Control = InGameModal.open(parent, "FrameProbe", "Title")
		modal.add_actions("Go", func() -> void: pass, "Cancel", destructive)
		var cancel_fill: Color = (modal.find_child("ModalCancel", true, false).get_theme_stylebox("normal") as StyleBoxFlat).bg_color
		var confirm_fill: Color = (modal.find_child("ModalConfirm", true, false).get_theme_stylebox("normal") as StyleBoxFlat).bg_color
		_check((cancel_fill == coral) == false, "Cancel is never coral (destructive %s)" % destructive)
		_check((confirm_fill == coral) == destructive, "coral is the action of a destructive card and no other (destructive %s)" % destructive)
		_check(destructive or cancel_fill == UiTokens.SECONDARY, "a plain Cancel is the quiet teal")
		var panel: PanelContainer = modal.find_child("ModalPanel", true, false)
		var surface := panel.get_theme_stylebox("panel") as StyleBoxFlat
		_check(surface.bg_color == UiTokens.CARD_FILL and surface.border_color == UiTokens.CARD_BORDER and surface.corner_radius_top_left == UiTokens.CARD_RADIUS, "the modal's frame is the shared tokens")
		modal.free()
	parent.free()

# (a) Pips -------------------------------------------------------------------

func _pips() -> void:
	var reached := {}
	for path: String in _sources:
		var made := _makers(_sources[path])
		if made.is_empty(): continue
		reached[path] = true
		if not PIP_MAKERS.has(path):
			_check(false, "%s makes a pip (line %d): dress it (PipAvatar own, or a look from OwnLook, TurnLooks or SlotLooks) and add it to PIP_MAKERS" % [path, made[0].line])
			continue
		var kind: String = PIP_MAKERS[path][0]
		if kind == "own":
			var all_own := true
			for at: Dictionary in made:
				if not at.own: all_own = false
			_rule("pips:" + path, all_own, "%s makes a pip that is not the player's own: pass own (PipAvatar's fifth argument)" % path)
		elif kind == "dressed":
			_rule("pips:" + path, _found(LOOK_SOURCE, _sources[path]) > 0, "%s makes pips but reads no look (OwnLook, TurnLooks, SlotLooks or a given outfit)" % path)
		elif kind == "preview":
			_rule("pips:" + path, _found("OwnLook\\.with_pack\\(", _sources[path]) == 0, "%s shows an item on a plain pip with the worn ability pack: an item preview carries only that item (Outfit.of), so drop OwnLook.with_pack" % path)
	# The wardrobe has one try-on (_selected): an ability card picks through select() like any item, never its own pick or preview state.
	var wardrobe_flow: String = _sources.get("res://presentation/wardrobe_flow.gd", "")
	_rule("tryon:wardrobe_flow", not wardrobe_flow.is_empty() and _found("\\b(_ability_pick|_ability_back|pick_ability)\\b", wardrobe_flow) == 0, "presentation/wardrobe_flow.gd keeps an ability try-on of its own: an ability is picked through select() into _selected, so one try-on rule covers items, sets and abilities")
	for path: String in PIP_MAKERS:
		_check(reached.has(path), "PIP_MAKERS names %s, which makes no pip now: delete it" % path)
	var worlds := {}
	var made_world := RegEx.create_from_string("\\b\\w*World\\.new\\(\\)|world_script\\([^)]*\\)\\.new\\(\\)")
	for path: String in _sources:
		if made_world.search(_sources[path]) == null: continue
		worlds[path] = true
		if not WORLD_RUNNERS.has(path):
			_check(false, "%s builds a chapter world: dress its pips with wear_slots (presentation/slot_looks.gd) and add it to WORLD_RUNNERS" % path)
			continue
		var kind: String = WORLD_RUNNERS[path]
		if kind == "dressed": _check(_sources[path].contains("wear_slots("), "%s builds a world but never calls wear_slots: its pips miss the players' looks" % path)
		elif kind == "home": _rule("home_pips_dressed", _sources[path].contains("wear_slots(") or str(_sources.get("res://presentation/home_stage.gd", "")).contains("wear_slots("), "Home's world pips never wear the player's look (wear_slots)")
	for path: String in WORLD_RUNNERS:
		_check(worlds.has(path), "WORLD_RUNNERS names %s, which builds no world now: delete it" % path)

## Each pip `source` makes: [{line, own}].
func _makers(source: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var aliases := RegEx.create_from_string("(?m)^const\\s+(\\w+)\\s*:?=\\s*preload\\(\"(res://[\\w/]+\\.gd)\"\\)")
	# The names the game gives the pip scripts, which a script also inherits from its base.
	var calls: Array[String] = ["PipAvatar.new(", "SpiritVisual.new("]
	for match: RegExMatch in aliases.search_all(source):
		var script := match.get_string(2)
		if script not in PIP_SCRIPTS: continue
		var call := match.get_string(1) + (".pip(" if script.ends_with("pip_stage.gd") else ".new(")
		if call not in calls: calls.append(call)
	for call: String in calls:
		var own := _own_args(source, call)
		var at := 0
		for index in range(own.size()):
			at = _call_at(source, call, at)
			found.append({"line": source.substr(0, at).count("\n") + 1, "own": own[index]})
			at += call.length()
	var extended := RegEx.create_from_string("(?m)^extends\\s+\"(res://[\\w/]+\\.gd)\"").search(source)
	if extended != null and extended.get_string(1) in PIP_SCRIPTS:
		found.append({"line": 1, "own": _own_args(source, "super(").all(func(value: bool) -> bool: return value) and source.contains("super(")})
	return found

## For each `call` in `source` (a name followed by "("), whether its fifth argument says own.
func _own_args(source: String, call: String) -> Array[bool]:
	var result: Array[bool] = []
	var at := _call_at(source, call, 0)
	while at >= 0:
		var args := _arguments(source, at + call.length())
		result.append(args.size() >= 5 and args[4] != "false")
		at = _call_at(source, call, at + call.length())
	return result

## The next `call` at or after `from` that is not part of a longer name.
static func _call_at(source: String, call: String, from: int) -> int:
	var at := source.find(call, from)
	while at > 0 and (source[at - 1] == "_" or source[at - 1].is_valid_identifier() or source[at - 1].is_valid_int()):
		at = source.find(call, at + 1)
	return at

## The top-level arguments of a call whose "(" ends just before `start`.
static func _arguments(source: String, start: int) -> Array[String]:
	var args: Array[String] = []
	var depth := 0
	var current := ""
	for index in range(start, source.length()):
		var c := source[index]
		if c in ["(", "[", "{"]: depth += 1
		elif c in [")", "]", "}"]:
			if depth == 0:
				if not current.strip_edges().is_empty(): args.append(current.strip_edges())
				return args
			depth -= 1
		elif c == "," and depth == 0:
			args.append(current.strip_edges())
			current = ""
			continue
		current += c
	return args

# (b) Wallet replies ---------------------------------------------------------

func _wallet() -> void:
	var readers := 0
	for path: String in _sources:
		var source: String = _sources[path]
		var alias := _alias(source, WALLET_REPLY)
		if path != WALLET_REPLY:
			_check(_found("\\.note_wallet\\(", source) == 0, "%s keeps a wallet answer itself: go through services/wallet_reply.gd, which feeds the wallet, wardrobe, grant and Fruits together" % path)
			_check(_found("\\.note_view\\(", source) == 0, "%s keeps a wardrobe, grant or Fruits part of a wallet answer itself: go through services/wallet_reply.gd" % path)
			var through := 0 if alias.is_empty() else _found("\\b" + alias + "\\.note_spend\\(", source)
			_check(_found("\\.note_spend\\(", source) == through, "%s keeps a spend receipt itself: go through services/wallet_reply.gd note_spend, which feeds the wardrobe and both balances" % path)
			var duel_through := 0 if alias.is_empty() else _found("\\b" + alias + "\\.note_duel\\(", source)
			_check(_found("\\.note_duel\\(", source) == duel_through, "%s keeps a duel reply's energy itself: go through services/wallet_reply.gd note_duel" % path)
		# Every wallet reply and spend receipt names the Fruit store, the energy meter and the level store too (its last
		# arguments), so no read drops the Fruits or the energy part; a duel reply names the meter.
		if not alias.is_empty():
			for call: String in [alias + ".note(", alias + ".note_spend(", alias + ".note_duel("]:
				var at := _call_at(source, call, 0)
				var wanted := 10 if call.ends_with(".note(") else 8 if call.ends_with(".note_spend(") else 4
				while at >= 0:
					var args := _arguments(source, at + call.length())
					var stores_named: bool = args.size() == wanted and args.back() != "null" and (wanted == 4 or (args[wanted - 2] != "null" and args[wanted - 3] != "null"))
					_check(stores_named, "%s calls %s without the Fruit store, the energy meter, the abilities store and the player level (services/fruit_wallet.gd, services/duel_energy.gd, services/ability_state.gd, services/player_level.gd) as its last arguments: %s" % [path, call, args])
					at = _call_at(source, call, at + call.length())
		if not source.contains("\"/v1/pollen\"") or path in WALLET_PATH_HEADERS_ONLY: continue
		readers += 1
		_check(not alias.is_empty() and source.contains(alias + ".note("), "%s reads the wallet (GET /v1/pollen) without services/wallet_reply.gd note()" % path)
	_check(readers >= 2, "The wallet readers are found: %d" % readers)

# (c) Feature switches -------------------------------------------------------

func _switches() -> void:
	for path: String in _sources:
		if path == SWITCH_READER: continue
		var count := _found(_capability_read(), _sources[path])
		_rule("capabilities:" + path, count == 0, "%s reads a capability field itself: add an accessor in relay_online_session.gd (the *_supported() functions) and call that" % path)
	var duels: String = _sources.get("res://presentation/duels/duels_flow.gd", "")
	var board: String = _sources.get("res://presentation/board_feedback_flow.gd", "")
	_rule("home_switches", duels.contains("ServerSwitches") and board.contains("ServerSwitches"), "Home's Duels row and board watch follow the switches kept from launch (services/server_switches.gd)")

static func _capability_read() -> String:
	return "capabilities(?:\\.get\\(|\\[|\\.(?!is_empty\\(|duplicate\\(|clear\\(|is_valid\\(|call\\()\\w)"

# (d) Offline ----------------------------------------------------------------

func _offline() -> void:
	var anchors := 0
	var exempt_seen := {}
	var clients := RegEx.create_from_string("preload\\(\"res://services/(?:\\w+/)?(" + "|".join(ONLINE_CLIENTS) + ")\\.gd\"\\)")
	for path: String in _sources:
		if not (path.begins_with("res://presentation/") or path in ["res://main.gd", "res://relay_preview.gd"]): continue
		var source: String = _sources[path]
		if clients.search(source) == null and _found(SEND, source) == 0: continue
		anchors += 1
		var held := source.contains("OfflineHold.")
		if OFFLINE_EXEMPT.has(path):
			exempt_seen[path] = true
			_check(not held, "%s holds its buttons now: delete it from OFFLINE_EXEMPT" % path)
			continue
		_rule("offline:" + path, held, "%s reaches the server from the screen but greys nothing offline: OfflineHold.hold its server buttons (presentation/offline_hold.gd), or OfflineHold.refuse a route with no button" % path)
	_check(anchors >= 15, "The screens that reach the server are found: %d" % anchors)
	for path: String in OFFLINE_EXEMPT:
		_check(exempt_seen.has(path), "OFFLINE_EXEMPT names %s, which no longer reaches the server: delete it" % path)

# (e) Names ------------------------------------------------------------------

func _names() -> void:
	for path: String in _sources:
		if NAME_EXEMPT.has(path) or path == "res://presentation/player_copy.gd": continue
		var source: String = _sources[path]
		_check(_found("\\.nickname\\(", source) == 0, "%s names a friend by their nickname alone: use FriendNicknames.display_name (nickname, then chosen name, then 'a friend')" % path)
		var names := _alias(source, "res://services/display_names.gd")
		if not names.is_empty():
			_check(_found(names + "\\.shared\\(\\)\\.(?:shown|chosen)\\(", source) == 0, "%s reads another player's name from DisplayNames: use FriendNicknames.display_name" % path)
			_check(_found(names + "\\.anonymous_name\\(", source) == 0, "%s makes an anonymous name itself: use FriendNicknames.display_name" % path)
		_check(not source.contains("\"a friend\"") and not source.contains("\"A friend\""), "%s writes the friend fallback itself: use FriendNicknames.FALLBACK or sentence_start" % path)
		_check(not source.contains("\"A pair\""), "%s writes 'A pair' itself: use PlayerCopy.LEADERBOARD_A_PAIR through leaderboard_rows.gd pair_title" % path)
		if path != "res://presentation/leaderboard_rows.gd":
			_check(_found("LEADERBOARD_A_PAIR|LEADERBOARD_NAMES\\b", source) == 0, "%s builds a leaderboard pair's name itself: use leaderboard_rows.gd pair_title" % path)
	for path: String in NAME_EXEMPT:
		_check(_sources.has(path), "NAME_EXEMPT names %s, which is gone: delete it" % path)
	for path: String in ROOM_NAME_SURFACES:
		_check(str(_sources.get(path, "")).contains("RoomPartnerNames.public_partner("), "%s names a room's partner without services/room_partner_names.gd: in a public duel's room it would call a stranger 'a friend'" % path)
	for path: String in ROOM_PRESENCE_SURFACES:
		_check(str(_sources.get(path, "")).contains("RoomPartnerNames.presence_shown("), "%s reads or shows a room partner's presence without services/room_partner_names.gd presence_shown: a public duel's room would read a stranger's" % path)
	# Every presence badge the room screen builds is behind its gate, on the same line or the one before.
	for path: String in PRESENCE_BADGE_SCREENS:
		var lines: PackedStringArray = str(_sources.get(path, "")).split("\n")
		for index in lines.size():
			if lines[index].contains("_presence_badge()") and not lines[index].strip_edges().begins_with("func "):
				_check(lines[index].contains("_presence_available()") or (index > 0 and lines[index - 1].contains("_presence_available()")), "%s builds a presence badge without _presence_available(): a public duel's room would show a stranger's status (line %d)" % [path, index + 1])

# (f) Pollen amounts ---------------------------------------------------------

func _pollen() -> void:
	var copy: String = _sources.get("res://presentation/player_copy.gd", "")
	var amounts: Array[String] = []
	var counted := {}
	for match: RegExMatch in RegEx.create_from_string("(?m)^const (\\w+)\\s*:?=\\s*\"([^\"\\n]*)\"").search_all(copy):
		var name := match.get_string(1)
		var text := match.get_string(2)
		if _found("%d (?:Pollen|Fruits)|\\+%d(?!%)", text) > 0:
			if POLLEN_COUNTS.has(name):
				counted[name] = true
				continue
			_check(false, "PlayerCopy.%s puts a Pollen or Fruit amount in with %%d: use %%s and PollenMoney.grouped (\"24,000\")" % name)
		if _found("%s (?:Pollen|Fruits)|\\+%s", text) > 0: amounts.append(name)
	_check(amounts.size() >= 10, "The Pollen amount lines are found: %d" % amounts.size())
	for name: String in POLLEN_COUNTS:
		_check(counted.has(name), "POLLEN_COUNTS names %s, which holds no %%d now: delete it" % name)
	for name: String in POLLEN_AMOUNTS:
		_check(copy.contains("const " + name + " "), "POLLEN_AMOUNTS names %s, which PlayerCopy no longer has: delete it" % name)
		if name not in amounts: amounts.append(name)
	# Each constant on its own, so a second one on the same line is checked too.
	var used := RegEx.create_from_string("PlayerCopy\\.(" + "|".join(amounts) + ")\\b")
	for path: String in _sources:
		if path == "res://presentation/player_copy.gd": continue
		var source: String = _sources[path]
		for match: RegExMatch in used.search_all(source):
			var start := source.rfind("\n", match.get_start()) + 1
			var end := source.find("\n", match.get_end())
			if end < 0: end = source.length()
			if not source.substr(match.get_end(), end - match.get_end()).contains("%"): continue
			var line := source.substr(start, end - start)
			_check(line.contains("grouped("), "%s fills PlayerCopy.%s without PollenMoney.grouped: %s" % [path, match.get_string(1), line.strip_edges().left(120)])

# (n) Cosmetic prices --------------------------------------------------------

func _cosmetic_prices() -> void:
	for path: String in _sources:
		var alias := _alias(_sources[path], "res://services/cosmetic_catalog.gd")
		if alias.is_empty() or path == COSMETIC_PRICE_READER: continue
		_check(_found("\\b" + alias + "\\.price\\(", _sources[path]) == 0, "%s reads a cosmetic's tier price itself: price it through services/wardrobe.gd sale or set_cost, which keep Pollen and Fruit prices apart" % path)
	_check(str(_sources.get(COSMETIC_PRICE_READER, "")).contains("Catalog.price("), "services/wardrobe.gd is the one reader of the tier price")
	for path: String in COSMETIC_PRICE_SURFACES:
		var source: String = _sources.get(path, "")
		var wardrobe := _alias(source, COSMETIC_PRICE_READER)
		_check(not wardrobe.is_empty() and (source.contains(wardrobe + ".sale(") or source.contains(wardrobe + ".set_cost(")), "%s shows item prices without services/wardrobe.gd sale or set_cost" % path)

# (g) Saves ------------------------------------------------------------------

func _saves() -> void:
	var seen := {}
	for path: String in _sources:
		var lines := _writers(_sources[path])
		if lines.is_empty(): continue
		if SAVE_EXEMPT.has(path):
			seen[path] = true
			continue
		_check(false, "%s writes a file itself (line %d): write it through services/atomic_file.gd (write_text, or ConfigFile.encode_to_text into write_text)" % [path, lines[0]])
	for path: String in SAVE_EXEMPT:
		_check(seen.has(path), "SAVE_EXEMPT names %s, which writes nothing itself now: delete it" % path)

## Solo best times stay on the phone: only the finish card's line reads them, so no request,
## cloud save bundle or profile can carry one (services/solo_bests.gd).
func _solo_bests() -> void:
	var users: Array = _sources.keys().filter(func(path: String) -> bool: return path != "res://services/solo_bests.gd" and (_sources[path].contains("solo_bests") or _sources[path].contains("solo-bests")))
	_check(users == ["res://presentation/finish_time_line.gd"], "Only the finish time line reaches the solo best times: %s" % [users])

## Lines where `source` writes a file without AtomicFile.
static func _writers(source: String) -> Array[int]:
	var found: Array[int] = []
	var patterns := ["FileAccess\\.open\\([^\\n]*FileAccess\\.(?:WRITE|READ_WRITE|WRITE_READ)", "\\.save_(?:png|jpg|webp|exr)\\(", "ResourceSaver\\.save\\(", "\\.store_(?:string|buffer|line|var)\\("]
	for match: RegExMatch in RegEx.create_from_string("var (\\w+)\\s*:?=\\s*ConfigFile\\.new\\(\\)").search_all(source):
		patterns.append("\\b" + match.get_string(1) + "\\.save\\(")
	for pattern: String in patterns:
		for match: RegExMatch in RegEx.create_from_string(pattern).search_all(source):
			var line := source.substr(0, match.get_start()).count("\n") + 1
			if line not in found: found.append(line)
	found.sort()
	return found

# (h) Server writes ----------------------------------------------------------

func _writes() -> void:
	var seen := {}
	for path: String in _sources:
		var count := _found(SEND, _sources[path])
		if count == 0: continue
		seen[path] = true
		if not WRITES.has(path):
			_check(false, "%s sends %d server write(s): add it to WRITES with why each is safe to retry (an idempotency key, or a write that repeats safely)" % [path, count])
			continue
		_check(int(WRITES[path][0]) == count, "%s sends %d server write(s), WRITES says %d: class the new one (idempotency key, or why it repeats safely) and update the count" % [path, count, int(WRITES[path][0])])
		if str(WRITES[path][1]).begins_with("keyed"): _check(_sources[path].contains("idempotency_key"), "%s is keyed in WRITES but sends no idempotency_key" % path)
	for path: String in WRITES:
		_check(seen.has(path), "WRITES names %s, which sends nothing now: delete it" % path)

# (i) Button ticks and first taps ------------------------------------------

func _taps() -> void:
	for path: String in _sources:
		var source: String = _sources[path]
		if path not in ["res://presentation/button_ticks.gd", "res://services/sound_cues.gd"]:
			_check(not source.contains("\"ui_tap\""), "%s plays the button tick itself: presentation/button_ticks.gd ticks every button once (quiet() a button with its own sound)" % path)
		if path != "res://main.gd": _check(_found("ButtonTicks\\.install\\(", source) == 0, "%s installs the button ticks again: Main installs them once" % path)
		if path != "res://presentation/touch_input.gd": _check(_found("scroll_deadzone\\s*=[^=]", source) == 0, "%s sets a list's scroll slop itself: presentation/touch_input.gd gives every list the same slop, so a first tap registers" % path)
	_check(str(_sources.get("res://main.gd", "")).contains("ButtonTicks.install(") and str(_sources.get("res://main.gd", "")).contains("TouchInput.install("), "Main installs the button ticks and the touch slop")

# (k) The recovery code ------------------------------------------------------

func _recovery() -> void:
	var seen := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if path != RECOVERY_GUARD:
			_check(_found("\\.copy_recovery\\(|\\.confirm_device\\(|\\.set_private_screen\\(", source) == 0, "%s copies the recovery code or works the screen lock itself: go through services/recovery_guard.gd" % path)
		if not path.begins_with("res://presentation/") or not source.contains("\"recovery_code\""): continue
		if not RECOVERY_SURFACES.has(path):
			_check(false, "%s reads the recovery code on a screen: show and copy it through account_flow's guard (services/recovery_guard.gd), then add it to RECOVERY_SURFACES" % path)
			continue
		seen[path] = true
		_check(source.contains("guard.") or source.contains("copy_recovery_details(") or source.contains("keep_recovery_details("), "%s is in RECOVERY_SURFACES but goes through no guard" % path)
	for path: String in RECOVERY_SURFACES:
		_check(seen.has(path), "RECOVERY_SURFACES names %s, which no longer reads the code: delete it" % path)

# (l) The leaderboard icon ----------------------------------------------------

func _leaderboard_icon() -> void:
	var seen := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if path != ICONS: _check(not source.contains(LEADERBOARD_ICON_FILE), "%s names the leaderboard podium itself: use presentation/kit/icons.gd LEADERBOARD, so every screen shows the same icon" % path)
		_check(not source.contains(OLD_LEADERBOARD_ICON), "%s loads the old leaderboard star: a leaderboard shows presentation/kit/icons.gd LEADERBOARD (the podium)" % path)
		var alias := _alias(source, ICONS)
		if alias.is_empty() or _found("\\b" + alias + "\\.LEADERBOARD\\b", source) == 0: continue
		seen[path] = true
		_check(LEADERBOARD_ICON_SURFACES.has(path), "%s shows the leaderboard icon: add it to LEADERBOARD_ICON_SURFACES with where" % path)
	for path: String in LEADERBOARD_ICON_SURFACES:
		_check(seen.has(path), "LEADERBOARD_ICON_SURFACES names %s, which shows no leaderboard icon through presentation/kit/icons.gd now" % path)
	_check(str(_sources.get(ICONS, "")).contains("const LEADERBOARD = preload(\"res://assets/ui/social/" + LEADERBOARD_ICON_FILE + "\")"), "presentation/kit/icons.gd LEADERBOARD is the podium")

# (m) Duel times --------------------------------------------------------------

func _duel_times() -> void:
	var seen := {}
	var raw := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if _found(RAW_DUEL_TIME, source) > 0:
			raw[path] = true
			_check(RAW_DUEL_TIME_EXEMPT.has(path), "%s reads a duel time or steps off a view: show it through DuelModel.lane(), or add it to RAW_DUEL_TIME_EXEMPT with why" % path)
		if path == DUEL_MODEL: continue
		var alias := _alias(source, DUEL_MODEL)
		if alias.is_empty(): continue
		_check(_found("\\b" + alias + "\\.(?:ticks|steps)\\(", source) == 0, "%s reads a duel side's time or steps itself: show them through DuelModel.lane(), which sets the pair ahead beside the pair behind" % path)
		if _found("\\b" + alias + "\\.lane\\(", source) == 0: continue
		seen[path] = true
		_check(DUEL_TIME_SURFACES.has(path), "%s shows a duel time: add it to DUEL_TIME_SURFACES with where" % path)
	for path: String in DUEL_TIME_SURFACES:
		_check(seen.has(path), "DUEL_TIME_SURFACES names %s, which shows no duel time through DuelModel.lane() now: delete it" % path)
	for path: String in RAW_DUEL_TIME_EXEMPT:
		_check(raw.has(path), "RAW_DUEL_TIME_EXEMPT names %s, which reads no duel time off a view now: delete it" % path)

# (o) Fruits -----------------------------------------------------------------

func _fruits() -> void:
	_check(_found(FRUIT_READS, "var n: int = _client().fruits.balance(s, o)\n") == 1 and _found(FRUIT_READS, "spend.fruits().part(s, o)\n") == 1 and _found(FRUIT_READS, "FruitWallet.shared().sunshine(s, o)\n") == 1, "A read of the kept Fruits is found on any receiver")
	_check(_found(FRUIT_READS, "surfaces.fruits_visible(store, scope)\nwallet.balance(s, o)\n") == 0, "The gate itself and a Pollen read are no Fruit read")
	var gated_seen := {}
	var readers := 0
	for path: String in _sources:
		if not (path.begins_with("res://presentation/") or not path.trim_prefix("res://").contains("/")): continue
		var source: String = _sources[path]
		if not source.contains("preload(\"" + FRUIT_STORE + "\")") and _found(FRUIT_READS, source) == 0: continue
		readers += 1
		if FRUIT_GATED.has(path):
			gated_seen[path] = true
			var asks: String = FRUIT_GATED[path][0]
			_check(source.contains(asks) or source.contains(FRUIT_GATE), "%s reads the kept Fruits but no longer asks %s (FRUIT_GATED: %s)" % [path, asks, FRUIT_GATED[path][1]])
			continue
		_check(source.contains(FRUIT_GATE), "%s reads the kept Fruits but never asks services/pollen_surfaces.gd fruits_visible: hide it while Fruits do not show, or add it to FRUIT_GATED with the call it asks through" % path)
	_check(readers >= 8, "The screens that read the kept Fruits are found: %d" % readers)
	for path: String in FRUIT_GATED:
		_check(gated_seen.has(path), "FRUIT_GATED names %s, which no longer reads the kept Fruits: delete it" % path)
	_check(str(_sources.get("res://presentation/fruit_spend_flow.gd", "")).contains(FRUIT_GATE), "presentation/fruit_spend_flow.gd visible() asks the Fruits gate")
# (r) Chapter lists ------------------------------------------------------------

func _chapter_lists() -> void:
	var seen := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if path == CHAPTER_PICKER: continue
		_check(path == PLAYER_COPY or not source.contains(COMING_SOON_COPY), "%s shows the more chapters line itself: build presentation/world_picker.gd, which closes every chapter list with it" % path)
		var alias := _alias(source, CHAPTER_PICKER)
		if alias.is_empty() or _found("\\b" + alias + "\\.new\\(", source) == 0: continue
		seen[path] = true
		_check(CHAPTER_PICKER_SURFACES.has(path), "%s builds a chapter picker: add it to CHAPTER_PICKER_SURFACES with where" % path)
	for path: String in CHAPTER_PICKER_SURFACES:
		_check(seen.has(path), "CHAPTER_PICKER_SURFACES names %s, which builds no chapter picker now: delete it" % path)
	_check(_found("\\bPlayerCopy\\." + COMING_SOON_COPY + "\\b", str(_sources.get(CHAPTER_PICKER, ""))) == 1, "presentation/world_picker.gd closes its list with PlayerCopy." + COMING_SOON_COPY)
	_check(not _sources.has("res://presentation/chapter_picker.gd"), "presentation/chapter_picker.gd is gone: the world picker is the only chapter picker")
	for path: String in _sources:
		if path == "res://tests/test_shared_paths.gd": continue
		for marker: String in SECOND_PICKER_MARKERS:
			_check(not str(_sources[path]).contains(marker), "%s names %s, which only a second chapter picker used: use presentation/world_picker.gd" % [path, marker])

# (s) Falling wear effects ---------------------------------------------------

func _falls() -> void:
	for path: String in _sources:
		if path == FALLS_BACK_KIT: continue
		_check(not (_sources[path] as String).contains(FALLS_BACK_PART), "%s places the cliff's back part itself: stretch it through presentation/kit/props.gd falls_back_across, so its moss stays soft" % path)
	var seen := {}
	var placed := {}
	for path: String in _sources:
		if path == FALL_EFFECT: continue
		var source: String = _sources[path]
		_check(not source.contains(FALL_SHADER), "%s names the falling effect's shader: wear it through presentation/kit/fall_effect.gd" % path)
		_check(_found(FALL_UNIFORMS, source) == 0, "%s sets a falling effect's clock or seed itself: presentation/kit/fall_effect.gd wear() does" % path)
		if path.begins_with(WEAR_ART) and _found(SHADER_PLACED, source) > 0:
			placed[path] = true
			_check(SHADER_PLACED_ALLOWED.has(path), "%s places its own geometry by a shader: make a falling effect a recipe for presentation/kit/fall_effect.gd, or add another kind to SHADER_PLACED_ALLOWED with why" % path)
		if _alias(source, FALL_EFFECT).is_empty(): continue
		seen[path] = true
		_check(FALL_EFFECT_SURFACES.has(path), "%s uses the falling effect kit: add it to FALL_EFFECT_SURFACES with what it falls" % path)
	for path: String in FALL_EFFECT_SURFACES:
		_check(seen.has(path), "FALL_EFFECT_SURFACES names %s, which uses no presentation/kit/fall_effect.gd now: delete it" % path)
	for path: String in SHADER_PLACED_ALLOWED:
		_check(placed.has(path), "SHADER_PLACED_ALLOWED names %s, which places nothing by its own shader now: delete it" % path)
	var shaders := _scripts("res://", ".gdshader")
	_check(shaders.has("res://presentation/kit/" + FALL_SHADER), "The shader scan finds the kit's shader")
	for path: String in shaders:
		if path.get_file() == FALL_SHADER: continue
		_check(_found(FALL_UNIFORMS, FileAccess.get_file_as_string(path)) == 0, "%s declares a falling effect's clock or seed: build the fall as a recipe for presentation/kit/fall_effect.gd" % path)

# (u) Piece styles -------------------------------------------------------------

func _piece_styles() -> void:
	var builders := {}
	var readers := {}
	var overrides := {}
	for path: String in _sources:
		if path.begins_with("res://tests/") or path.begins_with(PIECE_KITS) or path == PIECE_STYLES: continue
		var source: String = _sources[path]
		_check(_found("\"(?:lever_looks|stand_spots)\"|\\.(?:lever_looks|stand_spots)\\b|kit/lever_looks\\.gd", source) == 0, "%s keeps a per-world piece switch: pin or pick a piece style (content/dressing/piece_styles.gd)" % path)
		if _found("(?:pre)?load\\(\\s*\"" + PIECE_KITS + "(?:lever|selector|pad|goal|lift|bridge|deck|raft|rope_ladder|pulley)\\.gd\"", source) > 0:
			builders[path] = true
			_check(PIECE_BUILDERS.has(path), "%s builds a piece itself: worlds build pieces through island_world, cooperative_world and light_world, or add it to PIECE_BUILDERS with why" % path)
		if _found("\\.get\\(\\s*\"piece_styles\"|\\[\"piece_styles\"\\]|\\.piece_styles\\b|\\bPieceStyles\\.PINS\\b", source) > 0:
			readers[path] = true
			_check(PIN_READERS.has(path), "%s reads piece pins itself: ask content/dressing/piece_styles.gd style(), or add it to PIN_READERS with why" % path)
		# A lever, winch or bolt shows its own state by its pose, so no world dresses one with a lamp.
		_check(path in PIECE_BASES or _found("\\bfunc\\s+_build_lever\\(", source) == 0, "%s overrides _build_lever: a lever shows its own state, so a world adds no lamp or mark to it (pick a lever style in content/dressing/piece_styles.gd)" % path)
		if path not in PIECE_BASES and _found("\\bfunc\\s+_(?:build_bell|build_selector|build_physical_pad|build_pad)\\(", source) > 0:
			overrides[path] = true
			_check(PIECE_OVERRIDES.has(path), "%s extends a piece builder: style the piece through content/dressing/piece_styles.gd, or add it to PIECE_OVERRIDES with what it adds" % path)
	for path: String in PIECE_BUILDERS:
		_check(builders.has(path), "PIECE_BUILDERS names %s, which preloads no piece kit now: delete it" % path)
	for path: String in PIN_READERS:
		_check(readers.has(path), "PIN_READERS names %s, which reads no pins now: delete it" % path)
	for path: String in PIECE_OVERRIDES:
		_check(overrides.has(path), "PIECE_OVERRIDES names %s, which extends no piece builder now: delete it" % path)

# (t) Level hints --------------------------------------------------------------

## (t) Route barriers: one kit, one keeper, overrides listed, and every turn's
## sounds go through the refusal finder.
func _route_barriers() -> void:
	var overrides := {}
	var screens := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if path == ROUTE_BARRIERS: continue
		var alias := _alias(source, ROUTE_BARRIERS)
		_check(path in ROUTE_BARRIERS_OWNERS or _found("\\b(?:RouteBarriers" + ("|" + alias if not alias.is_empty() else "") + ")\\.new\\(", source) == 0, "%s keeps route barriers of its own: worlds share island_world's route_barriers" % path)
		if path not in ROUTE_BARRIERS_OWNERS and (_found("\\broute_barriers\\.skip\\(", source) > 0 or _found("\\bfunc\\s+_barrier_style\\(", source) > 0):
			overrides[path] = true
			_check(ROUTE_BARRIER_OVERRIDES.has(path), "%s overrides the route barriers its stage gives: add it to ROUTE_BARRIER_OVERRIDES with why" % path)
		if path.begins_with("res://tests/") or path.begins_with("res://services/"): continue
		if _found("\\bChapterSoundMap\\.cues\\(", source) > 0:
			screens[path] = true
			_check(_found("\\.annotate\\(", source) > 0 and _found("BarrierRefusals\\.new\\(", source) > 0, "%s works out a chapter turn's sounds without its refusal finder: run each tick through presentation/barrier_refusals.gd's annotate() first" % path)
	for path: String in ROUTE_BARRIER_OVERRIDES:
		_check(overrides.has(path), "ROUTE_BARRIER_OVERRIDES names %s, which overrides no route barrier now: delete it" % path)
	for path: String in TURN_SOUND_SCREENS:
		_check(screens.has(path), "TURN_SOUND_SCREENS names %s, which works out no chapter turn's sounds now" % path)
	_check(screens.size() == TURN_SOUND_SCREENS.size(), "Every script that works out a chapter turn's sounds is a known screen: %s" % [screens.keys()])

func _level_hints() -> void:
	var marks := {}
	var tags := {}
	var unlettered := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if path == OWNER_MARK or path == PAIR_TAGS or path == CONTROL_LINKS: continue
		_check(_found("\\bfunc\\s+_(?:route_color|gate_link_color|build_floor_links)\\(", source) == 0, "%s draws a control's cable itself: every control's pipe comes from the stage's wiring through presentation/kit/control_links.gd" % path)
		var links_alias := _alias(source, CONTROL_LINKS)
		_check(path == CONTROL_LINKS_OWNER or _found("\\b(?:ControlLinks" + ("|" + links_alias if not links_alias.is_empty() else "") + ")\\.new\\(", source) == 0, "%s keeps control links of its own: worlds share island_world's control_links" % path)
		_check(_found("\\bfunc\\s+_(?:ownership_mark|link_tag|crest_glyph|route_crest|route_symbol)\\(", source) == 0, "%s draws ownership marks or pair tags itself: marks come from presentation/kit/owner_mark.gd, pair tags from the stage's wiring through presentation/kit/pair_tags.gd" % path)
		var diamonds := _flat_diamonds(source)
		var allowed: Array = FLAT_DIAMONDS.get(path, [0, ""])
		_check(diamonds == int(allowed[0]), "%s draws %d flat diamonds (FLAT_DIAMONDS allows %d): an ownership mark comes from presentation/kit/owner_mark.gd; anything else goes in FLAT_DIAMONDS with why" % [path, diamonds, int(allowed[0])])
		var rings := _found(MARK_RING, source)
		_check(rings == int(MARK_SIZED_RINGS.get(path, [0, ""])[0]), "%s draws %d rings the size of the second spirit's mark (MARK_SIZED_RINGS allows %d): an ownership mark comes from presentation/kit/owner_mark.gd; anything else goes in MARK_SIZED_RINGS with why" % [path, rings, int(MARK_SIZED_RINGS.get(path, [0, ""])[0])])
		var mark_alias := _alias(source, OWNER_MARK)
		if _found("\\bowner_marks\\.(?:mark|record|keep_clear|build)\\(", source) > 0 or _found("\\bfunc\\s+_(?:mark_stair|marks_goal)\\(", source) > 0 or (not mark_alias.is_empty() and _found("\\b" + mark_alias + "\\.(?:shape|spot|diamond)\\(", source) > 0):
			marks[path] = true
			_check(OWNER_MARK_OVERRIDES.has(path), "%s overrides the ownership marks its stage's owner_slots give: add it to OWNER_MARK_OVERRIDES with why" % path)
		var tags_alias := _alias(source, PAIR_TAGS)
		# A world inherits its parent's alias, so the kit's usual name counts too.
		_check(_found("\\.tally\\(", source) == 0, "%s draws a tally tag: pair tags come from the stage's wiring through presentation/kit/pair_tags.gd" % path)
		_check(path == PAIR_TAGS_OWNER or _found("\\b(?:PairTags" + ("|" + tags_alias if not tags_alias.is_empty() else "") + ")\\.new\\(", source) == 0, "%s keeps pair tags of its own: worlds share island_world's pair_tags, which the sweep checks" % path)
		if _found("\\bpair_tags\\.(?:skip|tag|post)\\(", source) > 0 or (path != PAIR_TAGS_OWNER and _found("\\bfunc\\s+_pair_(?:control_anchor|gate_anchors|keep_clear)\\(", source) > 0):
			tags[path] = true
			_check(PAIR_TAG_OVERRIDES.has(path), "%s overrides the pair tags its wiring gives: add it to PAIR_TAG_OVERRIDES with why" % path)
		if _found("\\bpair_tags\\.skip\\(", source) > 0:
			unlettered[path] = true
			_check(LETTER_SKIPS.has(path), "%s leaves a control's letters out: only a control that stands on what it moves, or the water's own, may, named in LETTER_SKIPS (a pipe is left out with control_links.skip)" % path)
	for path: String in OWNER_MARK_OVERRIDES:
		_check(marks.has(path), "OWNER_MARK_OVERRIDES names %s, which overrides no ownership mark now: delete it" % path)
	for path: String in PAIR_TAG_OVERRIDES:
		_check(tags.has(path), "PAIR_TAG_OVERRIDES names %s, which overrides no pair tag now: delete it" % path)
	for path: String in LETTER_SKIPS:
		_check(unlettered.has(path), "LETTER_SKIPS names %s, which leaves no letter out now: delete it" % path)
	for path: String in FLAT_DIAMONDS:
		_check(_flat_diamonds(str(_sources.get(path, ""))) > 0, "FLAT_DIAMONDS names %s, which draws no flat diamond now: delete it" % path)
	for path: String in MARK_SIZED_RINGS:
		_check(_found(MARK_RING, str(_sources.get(path, ""))) > 0, "MARK_SIZED_RINGS names %s, which draws no such ring now: delete it" % path)
	_check(marks.size() >= 3 and tags.size() >= 1, "The scripts that mark owners and override pair tags are found: %d, %d" % [marks.size(), tags.size()])

## A ring the size of the second spirit's mark: a world ring() or a kit ring mesh of 13 cm.
const MARK_RING := "\\b(?:ring|ring_mesh)\\(\\s*0\\.13\\b"

## Thin square boxes turned 45 degrees in `source`: built and turned in one
## statement, or built into a variable that the same function turns later
## (rotation.y, rotate_y or a rotation vector). Sizes may be numbers or names.
static func _flat_diamonds(source: String) -> int:
	var count := 0
	var token := "([A-Za-z_][\\w.]*|-?[0-9.]+)"
	var size := "(?:_?box|box_mesh|cached_box)\\(\\s*Vector3\\(\\s*" + token + "\\s*,\\s*" + token + "\\s*,\\s*" + token + "\\s*\\)"
	var turned := "(?:\\.rotation\\.y\\s*=\\s*-?PI\\s*/\\s*4|\\.rotate_y\\(\\s*-?PI\\s*/\\s*4|\\.rotation\\s*=\\s*Vector3\\(\\s*0(?:\\.0)?\\s*,\\s*-?PI\\s*/\\s*4)"
	for found: RegExMatch in RegEx.create_from_string(size + "[^\\n]*\\)" + turned).search_all(source):
		if _flat(found, 0): count += 1
	for found: RegExMatch in RegEx.create_from_string("(?m)^\\s*(?:var\\s+)?(\\w+)(?:\\s*:\\s*\\w+)?\\s*:?=\\s*[^\\n]*?" + size).search_all(source):
		if not _flat(found, 1): continue
		var rest := source.substr(found.get_end())
		var next := RegEx.create_from_string("\\n(?:static\\s+)?func\\s").search(rest)
		if next != null: rest = rest.substr(0, next.get_start())
		if _found("\\b" + found.get_string(1) + turned, rest) > 0: count += 1
	return count

## Whether a matched box size is square across and thin (a named thickness counts as thin).
static func _flat(found: RegExMatch, first: int) -> bool:
	var across := found.get_string(first + 1)
	var deep := found.get_string(first + 3)
	var high := found.get_string(first + 2)
	var square := across == deep or (across.is_valid_float() and deep.is_valid_float() and is_equal_approx(float(across), float(deep)))
	return square and (not high.is_valid_float() or float(high) <= 0.05)

# (j) and the guard suites ---------------------------------------------------

# (p) Currency marks ---------------------------------------------------------

func _currency_marks() -> void:
	var seen := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if path != CURRENCY_MARK and path != "res://presentation/kit/fruit_mark.gd":
			_check(_found("\\bFruitMark\\.(?:make|beside)\\(", source) == 0, "%s makes a Fruit mark itself: take it from presentation/kit/currency_mark.gd" % path)
		if path == CURRENCY_MARK or _found("\\bCurrencyMark\\.(?:make|beside)\\(", source) == 0: continue
		seen[path] = true
		_check(CURRENCY_MARK_SURFACES.has(path), "%s shows a currency mark: add it to CURRENCY_MARK_SURFACES with where" % path)
	for path: String in CURRENCY_MARK_SURFACES:
		_check(seen.has(path), "CURRENCY_MARK_SURFACES names %s, which shows no mark through presentation/kit/currency_mark.gd now: delete it" % path)

# (q) Duel energy -------------------------------------------------------------

func _energy() -> void:
	var chips := {}
	var meters := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if path != SPROUT_MARK:
			for colour: String in SPROUT_COLOURS:
				_check(not source.to_lower().contains(colour), "%s draws the sprout's colour %s itself: draw it through presentation/kit/sprout_mark.gd" % [path, colour])
		if path != ENERGY_CHIP and _found("\\bEnergyChip\\.(?:on_button|make)\\(", source) > 0:
			chips[path] = true
			_check(ENERGY_CHIP_SURFACES.has(path), "%s wears the energy cost chip: add it to ENERGY_CHIP_SURFACES with where" % path)
		if path != ENERGY_METER and _found("\\bEnergyMeter\\.(?:pill|card)\\(", source) > 0:
			meters[path] = true
			_check(ENERGY_METER_SURFACES.has(path), "%s shows the energy meter: add it to ENERGY_METER_SURFACES with where" % path)
	for path: String in ENERGY_CHIP_SURFACES:
		_check(chips.has(path), "ENERGY_CHIP_SURFACES names %s, which wears no chip through presentation/kit/energy_chip.gd now: delete it" % path)
	for path: String in ENERGY_METER_SURFACES:
		_check(meters.has(path), "ENERGY_METER_SURFACES names %s, which shows no meter through presentation/duels/energy_meter.gd now: delete it" % path)

# (ad) Other players ----------------------------------------------------------------

## A script that builds a widget showing another player: a friend's pip, the room's friend strip, the people strip,
## duel pips and seats, a quiet tap over a player, or a Friends row's View.
const PLAYER_WIDGET := "FriendPip\\.make\\(|RoomFriendStrip\\.build\\(|PeopleStrip\\.build\\(|\\bKit\\.pips?\\(|Seats\\.seat\\(|ProfileTap\\.over\\(|TurnLooks\\.shared\\(\\)\\.member\\(|\\bview_profile\\b"
## What a tap on such a widget calls: the one open-overview path.
const PLAYER_ROUTES := ["show_profile_over(", "show_room_partner(", "show_room_of(", "open_profile(", "_partner_view(", "view_player", "view_friend", "view_profile", "person_view", "partner_profile", "view_partner"]
const PLAYER_SURFACES := {
	"res://relay_preview.gd": "the room panel's friend strip (pip and name) and Turn saved's people strip",
	"res://presentation/room_friend_strip.gd": "the friend strip's pip and name taps",
	"res://presentation/redo_flow.gd": "the redo nudge's friend pip",
	"res://presentation/redo_home_card.gd": "Home's asked-you card and duel invite card",
	"res://presentation/room_hub_flow.gd": "Match found for a room, and Your rooms' partner rows",
	"res://presentation/room_hub_screen.gd": "a room row's partner name",
	"res://presentation/replays_flow.gd": "the shared replays header's partner name",
	"res://presentation/friends_screen.gd": "Friends rows (View) and request rows",
	"res://presentation/duels/duels_flow.gd": "Match found for a duel, the lobby's tiles, party and queue strip",
	"res://presentation/duels/duels_screen.gd": "the lobby's tiles' pips and the party partner",
	"res://presentation/duels/duel_party_page.gd": "the party page's partner and friend rows",
	"res://presentation/duels/duel_page.gd": "a running duel's seats and pips",
	"res://presentation/duels/duel_result_page.gd": "the result page's people strip and pip cards (another session owns its taps)",
	"res://presentation/queue_pick.gd": "the queue pick's party strip",
	"res://presentation/friends_flow.gd": "the opener itself: Friends rows, the overview over any page, Home's own overview",
}
const PLAYER_EXEMPT := {
	"res://presentation/kit/turn_line.gd": "the in-level turn chip over play: it never takes a tap, the room panel carries the partner",
	"res://presentation/kit/friend_pip.gd": "the pip maker; each surface adds the tap",
	"res://presentation/kit/rules_card.gd": "an illustration of two pips, nobody in particular",
	"res://presentation/duels/duel_kit.gd": "the pip maker",
	"res://presentation/duels/duel_challenge_page.gd": "a pick row: the tap chooses the friend to challenge",
	"res://presentation/duels/public_seats.gd": "the seat maker; its callers pass the tap",
	"res://presentation/duels/public_sheets.gd": "the stranger's own card (Report, Block, Add friend)",
	"res://presentation/leaderboard_rows.gd": "the leaderboard: another session owns its taps",
	"res://presentation/leaderboard_celebration.gd": "the leaderboard celebration: another session owns its taps",
}

func _players() -> void:
	var seen := {}
	for path: String in _sources:
		var source: String = _sources[path]
		if _found(PLAYER_WIDGET, source) == 0: continue
		seen[path] = true
		_check(PLAYER_SURFACES.has(path) or PLAYER_EXEMPT.has(path), "%s shows another player: add it to PLAYER_SURFACES (a tap opens their overview through friends_flow.gd) or to PLAYER_EXEMPT with why" % path)
	for path: String in PLAYER_SURFACES:
		_check(seen.has(path), "PLAYER_SURFACES names %s, which builds no player widget now: delete it" % path)
		var routed := false
		for call: String in PLAYER_ROUTES: routed = routed or str(_sources.get(path, "")).contains(call)
		_check(routed, "%s shows another player but never reaches the open-overview path (%s): a tap on the pip or name must open their overview" % [path, ", ".join(PLAYER_ROUTES)])
		_check(not PLAYER_EXEMPT.has(path), "%s is both a player surface and exempt" % path)
	for path: String in PLAYER_EXEMPT:
		_check(seen.has(path), "PLAYER_EXEMPT names %s, which builds no player widget now: delete it" % path)
	# The overview's Add friend comes from the overview itself: only friends_flow.gd builds the page, wires its Add friend for
	# every ref (a lobby, a leaderboard, a duel, Friends), and no caller or screen sets it on its own.
	var flow_path := "res://presentation/friends_flow.gd"
	var page_path := "res://presentation/profile_page.gd"
	for path: String in _sources:
		var source: String = _sources[path]
		if path == flow_path or path.begins_with("res://tests/"): continue
		var builds: bool = source.contains("profile_page.gd\"") or _found("\\.add_friend\\s*=", source) > 0
		_check(not builds, "%s builds the overview or sets its add_friend: only friends_flow.gd _profile_for does, so every entry gets the button" % path)
	var flow_source: String = _sources.get(flow_path, "")
	var wired := flow_source.find("_wire_add_friend(page, ref, known_id, seat_report)")
	_check(wired > flow_source.find("func _profile_for(") and wired < flow_source.find("page.notice.connect"), "friends_flow.gd _profile_for wires Add friend for every ref other than your own")
	var page_source: String = _sources.get(page_path, "")
	_check(page_source.contains("\"ProfileAddFriend\"") and page_source.contains("\"ProfileRequestSent\"") and page_source.contains("\"ProfileFriends\""), "The overview shows Add friend, Request sent and Friends itself")


# (v) UI icons ------------------------------------------------------------------

## assets/ui svgs that the 3D world draws as a material texture, with where. Each
## imports with the texture importer and mipmaps (CompressedTexture2D), never as a
## DPITexture; claude-20261010/tools/ui-icon-import.py reads this list and skips them.
const WORLD_ICONS := {
}

func _ui_icons() -> void:
	_check(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", 1)) == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "2D draws use mipmaps by default (project.godot rendering/textures/canvas_textures/default_texture_filter=2, Linear Mipmap)")
	var icons := _scripts("res://assets/ui", ".svg")
	_check(icons.size() > 50, "The scan finds the UI icons: %d" % icons.size())
	for path: String in icons:
		var settings := FileAccess.get_file_as_string(path + ".import")
		if WORLD_ICONS.has(path):
			_check(settings.contains("importer=\"texture\"") and settings.contains("mipmaps/generate=true"), "%s is drawn in the 3D world (%s), so it imports with the texture importer and mipmaps, never as a DPITexture: restore its .import" % [path, WORLD_ICONS[path]])
			continue
		_check(settings.contains("importer=\"svg\"") and settings.contains("type=\"DPITexture\""), "%s imports as a DPITexture: run claude-20261010/tools/ui-icon-import.py on game/" % path)
	for path: String in WORLD_ICONS:
		_check(icons.has(path), "WORLD_ICONS names %s, which is not an svg under assets/ui now: delete it" % path)
	for path: String in _sources:
		_check(_found("\\btexture_filter\\s*=\\s*(?:CanvasItem\\.)?TEXTURE_FILTER_LINEAR_WITH_MIPMAPS", _sources[path]) == 0, "%s sets its own mipmap filter, which is the 2D default now: delete the line" % path)

# (w) Turn guides -------------------------------------------------------------

func _turn_guides() -> void:
	for path: String in _sources:
		var source: String = _sources[path]
		_check(_found("[\"']part_done[\"']|\\.part_done\\b", source) == 0, "%s reads a part_done key: on open turns nothing says a turn's part is done" % path)
		var beacon := _alias(source, GOAL_BEACON)
		_check(path in [GOAL_BEACON, GOAL_BEACON_BUILDER] or beacon.is_empty() or _found("\\b" + beacon + "\\.new\\(", source) == 0, "%s builds the goal beacon itself: cooperative_world builds it for every chapter that has one" % path)
	_check(_found("\\bOpenTurns\\.pinned\\(", str(_sources.get(GOAL_BEACON_BUILDER, ""))) > 0, "%s builds the guide for every open turns chapter (OpenTurns.pinned)" % GOAL_BEACON_BUILDER)

# (x) Space backdrop ------------------------------------------------------------

func _space_backdrop() -> void:
	var builders := []
	for path: String in _sources:
		if path != SPACE_BACKDROP and _found("\\bEnvironment\\.new\\(", _sources[path]) > 0: builders.append(path)
	_check(builders == OWN_ENVIRONMENTS.keys(), "Worlds and the warm-up take their Environment from %s (SpaceBackdrop.environment); others build their own: %s" % [SPACE_BACKDROP, builders])
	_check(_found("\\bSpaceBackdrop\\.environment\\(", str(_sources.get("res://presentation/island_world.gd", ""))) > 0 and _found("\\bSpaceBackdrop\\.environment\\(", str(_sources.get("res://services/gl_warmup.gd", ""))) > 0, "island_world and the GL warm-up build the same Environment (SpaceBackdrop.environment)")
# (z) Fades ------------------------------------------------------------------------

## GeometryInstance3D.transparency draws nothing in the Compatibility renderer
## (the game's), so a mesh's fade, its tween or its warning blink never shows.
## Every fade goes through presentation/kit/fade.gd (a copy of the part's look
## faded through its alpha). The names a material goes by when its own
## `.transparency` (the alpha mode) is set or read; any other receiver is a mesh.
const MATERIAL_NAMES := ["material", "mat", "look", "veiled", "glow_material", "_ghost", "base", "BaseMaterial3D)"]
## Script path -> why it may still touch a mesh's own transparency. None needed.
const MESH_TRANSPARENCY: Dictionary = {}

func _fades() -> void:
	var access := RegEx.create_from_string("([\\w\\)]+)\\.transparency\\b")
	var tweened := RegEx.create_from_string("(?:tween_property|set_at|move|\\bset)\\([^\\n]*\"transparency\"")
	var found := {}
	for path: String in _sources:
		if path == "res://presentation/kit/fade.gd": continue
		var source: String = _sources[path]
		var bad := 0
		for hit: RegExMatch in access.search_all(source):
			if hit.get_string(1) not in MATERIAL_NAMES: bad += 1
		bad += tweened.search_all(source).size()
		if bad > 0: found[path] = true
		var allowed := int(MESH_TRANSPARENCY.get(path, [0])[0])
		_check(bad == allowed, "%s uses a mesh's own transparency %d times (MESH_TRANSPARENCY allows %d): it draws nothing in Compatibility; fade through presentation/kit/fade.gd" % [path, bad, allowed])
	for path: String in MESH_TRANSPARENCY:
		_check(found.has(path), "MESH_TRANSPARENCY names %s, which uses no mesh transparency now: delete it" % path)
	_check(tweened.search_all("tween.tween_property(part, \"transparency\", 1.0, 0.5)").size() == 1 and access.search_all("part.transparency = 0.5").size() == 1 and access.search_all("part.transparency = 0.5")[0].get_string(1) == "part", "A tweened or set mesh transparency is found, with its receiver")

# (z) Contact shadows -------------------------------------------------------------

func _pip_life() -> void:
	var life := str(_sources.get(PIP_LIFE, ""))
	_check(life.contains("func step(") and life.contains("func advance(") and not life.contains("home_view") and not life.contains("home_presentation_owner"), "presentation/kit/pip_life.gd runs one list for every world and never asks which one it is")
	for path: String in PIP_LIFE_WORLDS:
		var source := str(_sources.get(path, ""))
		_check(source.contains("pip_life.step(") and source.contains("pip_life.advance("), "%s moves pips without the shared list: call pip_life.step() for each and pip_life.advance() once a frame (presentation/kit/pip_life.gd)" % path)
	var users := {}
	for path: String in _sources:
		if path == PIP_LIFE: continue
		var source: String = _sources[path]
		for effect: String in PIP_EFFECTS:
			if not source.contains("preload(\"res://presentation/kit/%s.gd\")" % effect): continue
			var use := path + " " + effect
			users[use] = true
			_check(PIP_EFFECT_USERS.has(use), "%s wires presentation/kit/%s.gd itself, so it shows on one world only: run it in presentation/kit/pip_life.gd, or add it to PIP_EFFECT_USERS with why" % [path, effect])
		if _found(PIP_MOMENTS, source) == 0: continue
		users[path] = true
		_check(PIP_MOMENT_SURFACES.has(path), "%s moves a pip or plays its moments itself: ask presentation/kit/pip_life.gd (step, teeter, bump, bonk), or add it to PIP_MOMENT_SURFACES with why" % path)
	for use: String in PIP_EFFECT_USERS.keys() + PIP_MOMENT_SURFACES.keys():
		_check(users.has(use), "%s no longer does that: delete it from PIP_EFFECT_USERS or PIP_MOMENT_SURFACES" % use)

func _contact_shadows() -> void:
	var opted := {}
	for path: String in _sources:
		var source: String = _sources[path]
		for shader: String in CONTACT_SHADOW_SHADERS:
			_check(path == CONTACT_SHADOWS or _found("\"" + shader + "\"", source) == 0, "%s draws a contact shadow itself: use kit/contact_shadows.gd (mark a root, register a floor, or single_material for one quad)" % path)
		if path != CONTACT_SHADOWS and _found(GROUND_CALL, source) > 0: _check(FLOOR_GROUNDS.has(path), "%s registers floor grounds: add it to FLOOR_GROUNDS with what it lays" % path)
		var kit := _alias(source, CONTACT_SHADOWS)
		_check(path == CONTACT_SHADOW_LAYER or kit.is_empty() or _found("\\b" + kit + "\\.new\\(", source) == 0, "%s makes a contact shadow layer: island_world makes one per world" % path)
		if not path.begins_with(PIECE_KITS) or _found("^extends\\s+\"" + PIECE_KIT_BASE + "\"", source) == 0: continue
		_check(_found("\\b_root\\(", source) > 0, "%s makes its root itself: make it through piece.gd _root(), which gives it a contact shadow" % path)
		if _found("\\b_root\\([^\\n]*,\\s*false\\)", source) > 0:
			opted[path] = true
			_check(NO_CONTACT_SHADOW.has(path), "%s builds a piece with no contact shadow: add it to NO_CONTACT_SHADOW with why, or let _root() mark it" % path)
	for path: String in NO_CONTACT_SHADOW:
		_check(opted.has(path), "NO_CONTACT_SHADOW names %s, which casts its shadow now: delete it" % path)
	for path: String in FLOOR_GROUNDS:
		_check(_found(GROUND_CALL, str(_sources.get(path, ""))) > 0, "FLOOR_GROUNDS names %s, which registers no ground now: delete it" % path)
	_check(_found("\\bContactShadows\\.mark\\(root\\)", str(_sources.get(PIECE_KIT_BASE, ""))) > 0, "piece.gd _root() marks every piece root for a contact shadow")
	_check(_found("\\bContactShadows\\.prop\\(root, spec\\)", str(_sources.get("res://presentation/kit/props.gd", ""))) > 0, "kit/props.gd build() marks every dressing prop for a contact shadow")
	_check(_found("\\bContactShadows\\.(?:single_material|pip_quad)\\(", str(_sources.get("res://presentation/spirit_visual.gd", ""))) > 0, "A pip's shadow takes the contact shadows' look")

# (ad) Music -------------------------------------------------------------------

## The one script that owns the music voices, the Music bus and the track folder.
const MUSIC_OWNER := "res://services/soundscape.gd"

func _music() -> void:
	var touches := RegEx.create_from_string("assets/audio/music|MUSIC_BUS|\\.bus\\s*=\\s*\"Music\"|AudioServer\\.add_bus")
	for path: String in _sources:
		if path == MUSIC_OWNER or path == MIX_OWNER: continue
		_rule("music:" + path, touches.search(_sources[path]) == null, "%s plays music or builds the Music bus itself: only services/soundscape.gd has the music voices (its track comes from a chapter's \"music\" or MUSIC_DIR)" % path)
	var owner: String = _sources.get(MUSIC_OWNER, "")
	_check(owner.contains("MUSIC_BUS") and owner.contains("_sync_music"), "The soundscape owns the music voices")

# (ae) The mix -----------------------------------------------------------------

## The one script that builds the buses and their effects and eases them.
const MIX_OWNER := "res://services/audio_mix.gd"

func _mix() -> void:
	var buses := RegEx.create_from_string("AudioServer\\.(?:add_bus|remove_bus|set_bus_send|add_bus_effect|set_bus_volume_db|set_bus_mute|set_bus_effect_enabled)\\b|AudioEffect[A-Za-z]+\\.new\\(")
	var players := RegEx.create_from_string("AudioStreamPlayer(?:2D|3D)?\\.new\\(")
	for path: String in _sources:
		if path != MIX_OWNER: _rule("mix:" + path, buses.search(_sources[path]) == null, "%s builds or sets a bus itself: services/audio_mix.gd owns the buses (muffle, duck, hush, echo, volumes go through it)" % path)
		if path != MUSIC_OWNER: _rule("players:" + path, players.search(_sources[path]) == null, "%s makes its own sound player: services/soundscape.gd plays every sound, each through its bus" % path)
	_check(str(_sources.get(MUSIC_OWNER, "")).contains("AudioMix.ensure_buses()"), "The soundscape builds the mix's buses before its players take them")

# (aa) Thrown things -----------------------------------------------------------

const THROW_LOOK := "res://presentation/kit/throw_look.gd"
const THROW_LOOK_MAKER := "res://presentation/island_world.gd"
const PATH_BLUR := "res://presentation/seed_motion_trail.gd"

## (aa) One look for every flight, made by the world.
func _thrown() -> void:
	for path: String in _sources:
		var source: String = _sources[path]
		var blur := _alias(source, PATH_BLUR)
		_check(path == THROW_LOOK or blur.is_empty() or _found("\\b" + blur + "\\.new\\(", source) == 0, "%s makes a path blur itself: a thrown thing flies with kit/throw_look.gd" % path)
		var look := _alias(source, THROW_LOOK)
		_check(path == THROW_LOOK_MAKER or look.is_empty() or _found("\\b" + look + "\\.new\\(", source) == 0, "%s makes a throw look itself: island_world throw_look() makes each, with the world's blurs" % path)
	_check(_found("\\bThrowLook\\.new\\(", str(_sources.get(THROW_LOOK_MAKER, ""))) == 1, "island_world makes the throw looks")
	_check(_found("\\bthrow_look\\(piece\\.root,", str(_sources.get("res://presentation/journey_world.gd", ""))) == 1, "The journey world gives every item it can throw the throw look")

# (y) Water worlds -------------------------------------------------------------

const WATER_WORLD := "res://presentation/water_world.gd"
const LOSS_HOST := "res://presentation/cooperative_world.gd"
const DROWNING := "res://presentation/kit/drowning.gd"
const CLOSING_WARNING := "res://presentation/kit/closing_warning.gd"
## (y) The only sizes set from the water: the water itself, by script and line.
const WATER_SCALES := {
	"res://presentation/kit/water_bodies.gd": {
		"root.scale.y = maxf(level - bed(id), 0.02)": "a body's water, from its bed to its level",
		"(flood.node as Node3D).scale.y = maxf(level - bed(str(flood.water)), 0.02)": "a walled stub's flood, from its bed to its level",
	},
	"res://presentation/kit/water_locks.gd": {
		"sheet.mesh = _pour_mesh(_length(run) - 0.04, fall, turn)": "a spillway's pour, as long as its drop",
		"sheet.scale = Vector3(1, maxf(fall, 0.01), 1)": "a spillway's falling sheet, as long as its drop",
	},
}

## (y) One drowning and one closing warning, shown in every world through
## cooperative_world; one float rule and one way stones go under, in the water world.
func _water_worlds() -> void:
	var worlds := 0
	for path: String in _sources:
		var source: String = _sources[path]
		if path != LOSS_HOST:
			for kit: Array in [[DROWNING, "Drowning"], [CLOSING_WARNING, "ClosingWarning"]]:
				if path == kit[0]: continue
				var alias := _alias(source, kit[0])
				_check(_found("\\b(?:" + str(kit[1]) + ("|" + alias if not alias.is_empty() else "") + ")\\.new\\(", source) == 0, "%s builds a %s of its own: cooperative_world holds the one (%s)" % [path, kit[1], kit[0]])
		if not path.begins_with("res://presentation/") or not path.ends_with("_world.gd") or path == LOSS_HOST: continue
		worlds += 1
		_check(_found("CLOSING_COLOR|\"warned\"|\\bfunc closing_parts\\(", source) == 0, "%s fades a closing crossing of its own: kit/closing_warning.gd fades every one, over cooperative_world's closing_parts()" % path)
		if path == WATER_WORLD: continue
		_check(_found("\"drowned\"|DrownRing|DROWN_", source) == 0, "%s shows a drowning of its own: kit/drowning.gd shows every one, through cooperative_world" % path)
		_check(_found("\\bFloats\\.keel\\(|\"moored_boats\"", source) == 0, "%s floats boats of its own: presentation/water_world.gd floats every boat by the float rule" % path)
	var host: String = _sources.get(LOSS_HOST, "")
	_check(worlds > 10 and _found("Drowning\\.new\\(", host) == 1 and _found("ClosingWarning\\.new\\(", host) == 1 and _found("\"drowned\"", host) > 0 and _found("\"closing\"", host) > 0, "cooperative_world holds the one drowning and closing warning, and every chapter world is scanned (%d)" % worlds)
	_check(_found("(?m)^func closing_parts\\(", host) == 1 and _found("_world\\.closing_parts\\(", str(_sources.get(CLOSING_WARNING, ""))) == 1, "The closing warning fades what cooperative_world's one closing_parts() names")
	_water_sizes()

## (y) Nothing but the water changes size with it.
func _water_sizes() -> void:
	_check(_sized_lines("\tpost.scale.y = (0.50 + lift) / 0.50\n\tpost.position.y = lift").size() == 1 and _sized_lines("\tpunt.scale = Vector3(length / 1.92, 1.0, 1.0)").is_empty(), "The water size scan finds a scale set from the water, and only that")
	var scanned := 0
	for path: String in _sources:
		var source: String = _sources[path]
		if not path.begins_with("res://presentation/"): continue
		# A function a body's ride() calls follows the water: it only moves.
		for found: RegExMatch in RegEx.create_from_string("\\.ride\\([^,\\n]+,\\s*(\\w+)(?:\\.bind\\(|\\s*[,)])").search_all(source):
			var body := RegEx.create_from_string("(?ms)^func " + found.get_string(1) + "\\(.*?(?=^func |\\z)").search(source)
			if body == null: continue
			_check(_found("\\bscale(?:\\.[xyz])?\\s*=(?!=)|\\.mesh\\s*=(?!=)", body.get_string()) == 0, "%s %s follows the water and sets a size: build the piece once tall enough for every level and only move it (water: fixed-size pieces, never stretched)" % [path, found.get_string(1)])
		if not (path == WATER_WORLD or path.begins_with("res://presentation/kit/water_") or source.contains("extends \"" + WATER_WORLD + "\"")): continue
		scanned += 1
		var allowed: Dictionary = WATER_SCALES.get(path, {})
		for line: String in _sized_lines(source):
			_check(allowed.has(line), "%s sets a size from the water: %s (only the water and its effects may, WATER_SCALES; build the piece once tall enough for every level and only move it)" % [path, line])
	_check(scanned >= 6, "The water size scan reads the water world, its worlds and the water kits (%d)" % scanned)
	for path: String in WATER_SCALES:
		for line: String in WATER_SCALES[path]: _check(line in _sized_lines(_sources.get(path, "")), "WATER_SCALES names a line %s no longer has: %s" % [path, line])

## The lines of `source` that set a scale or a mesh from the water: its level,
## the shown water, a lift or a fall.
static func _sized_lines(source: String) -> Array[String]:
	var lines: Array[String] = []
	for found: RegExMatch in RegEx.create_from_string("(?m)^[^\\n]*(?:\\bscale(?:\\.[xyz])?|\\.mesh)\\s*=(?!=)[^\\n]*\\b(?:level|lift|fall|shown|tide)\\b[^\\n]*$").search_all(source):
		lines.append(found.get_string().strip_edges())
	return lines

func _suites() -> void:
	var shards := {}
	for line: String in FileAccess.get_file_as_string("res://tests/ci_shards.txt").split("\n"):
		var parts := line.strip_edges().split(" ", false)
		if parts.size() >= 2 and not parts[0].begins_with("#"): shards[parts[0]] = parts[1]
	for suite: String in GUARD_SUITES:
		_check(shards.get(suite, "skip") in ["1", "2", "3"], "test_%s.gd guards a shared path and runs in CI (tests/ci_shards.txt)" % suite)

# (ac) Hop rows ----------------------------------------------------------------

const HOP_PATH := "res://core/physical/hop_path.gd"
const HOP_ROW := "res://presentation/kit/hop_row.gd"
const SIM_RUNTIME := "res://core/physical/runtime.gd"

## (ac) A row of hop-across pieces (stepping stones; logs, posts, lily pads as they come) has one
## rule: core/physical/hop_path.gd places the stones and keeps a pip to them (runtime.gd _move
## settles every pip through it), kit/hop_row.gd draws them. A level only marks a crossing "hop"
## in its data. No script lays hop pieces by its own spacing, the decks that draw stones take
## their places from HopRow.plan over the crossing's own rect (never a drawn span), a pip's drawn
## hop is the simulation's (kit/stone_hops.gd fly), and every sinking stone is a hop row.
func _hops() -> void:
	var planners := 0
	for path: String in _sources:
		if path.begins_with("res://tests/") or path == HOP_PATH: continue
		var source: String = _sources[path]
		if path != HOP_ROW: _check(_found("\\bSTONE_STEP\\b|\\bHopPath\\.layout\\(", source) == 0, "%s lays hop pieces by its own spacing: core/physical/hop_path.gd lays every row (kit/hop_row.gd draws it)" % path)
		if path != HOP_ROW and _found("\\bHopRow\\.plan\\(", source) > 0:
			planners += 1
			_check(_found("\\bHopRow\\.plan\\([^)]*rect_cm", source) > 0, "%s draws hop stones from something other than the crossing's rect: HopRow.plan(rect_cm, ...)" % path)
	_check(planners == 1, "One deck draws hop stones and logs, tide_world lays through it (kit/pieces/deck.gd): %d" % planners)
	var runtime: String = _sources.get(SIM_RUNTIME, "")
	_check(_found("\\b_hop_start\\(", runtime) >= 2 and _found("\\b_hop_fly\\(", runtime) >= 2 and _found("(?m)^func _move\\(", runtime) == 1, "Every pip's move goes through the hop path (runtime.gd _move: _hop_fly in a hop, else a walk then _hop_start)")
	for entry: Array in [["res://core/journey/the_falls_catalog.gd", "the-falls"], ["res://core/journey/fog_marsh_catalog.gd", "fog-marsh"]]:
		var level: Dictionary = load(entry[0]).definition()
		var rows := HopPathScript.rows_for(level, "shared-" + str(entry[1]))
		var flagged := {}
		for row: Dictionary in rows: flagged[row.id] = true
		for stage: Dictionary in level.stages:
			for id: Variant in stage.get("sinking", []): _check(flagged.has(str(id)), "%s: sinking stone %s is not a hop row (mark the bridge \"hop\")" % [entry[1], id])
		_check(not rows.is_empty(), "%s lists its hop crossings in its data" % entry[1])

# (ac) Playback controls ----------------------------------------------------------

func _playback_controls() -> void:
	var seen := {}
	for path: String in _sources:
		if path == "res://presentation/memory_wait.gd": continue
		var source: String = _sources[path]
		if _found(PLAYBACK_STARTS, source) == 0: continue
		seen[path] = true
		_check(path in PLAYBACK_SURFACES, "%s plays a recorded turn (MemoryWait begin_replay or begin_playback): add it to PLAYBACK_SURFACES and give it the Fast-forward and Skip to end controls" % path)
	for path: String in PLAYBACK_SURFACES:
		_check(seen.has(path), "PLAYBACK_SURFACES names %s, which plays no recorded turn through MemoryWait now: delete it" % path)
		var source: String = _sources.get(path, "")
		for part: String in PLAYBACK_PARTS:
			_check(_found(PLAYBACK_PARTS[part], source) > 0, "%s plays a recorded turn without %s" % [path, part])
	_check(_found(PLAYBACK_STARTS, "memory_wait.begin_replay(frames)") == 1 and _found(PLAYBACK_PARTS.values()[0], "memory_wait.playback_tick(sim)") == 1, "The playback scans find what they should")

# (ab) A finished stage's turns ------------------------------------------------

func _stage_turns() -> void:
	var seen := {}
	for path: String in _sources:
		if path == STAGE_TURN_READERS[0]: continue
		var source: String = _sources[path]
		var raw: Array[String] = []
		for what: String in RAW_PAIR_TURNS:
			if _found(RAW_PAIR_TURNS[what], source) > 0: raw.append(what)
		var reads := _found(PAIR_TURN_READ, source) > 0
		var through := STAGE_TURN_READERS.any(func(reader: String) -> bool: return source.contains("preload(\"" + reader + "\")"))
		if RAW_PAIR_ALLOWED.has(path):
			seen[path] = true
			continue
		_check(raw.is_empty(), "%s reads a stage pair as two turns (%s): read its turns through core/physical/open_turns.gd (record_valid, pair_turns, closing_memory)" % [path, ", ".join(raw)])
		_check(not reads or through, "%s reads a stage pair's turns without the shared reader: preload core/physical/open_turns.gd (or a service in STAGE_TURN_READERS) and read them there" % path)
	for path: String in RAW_PAIR_ALLOWED:
		_check(seen.has(path) and (_found(PAIR_TURN_READ, _sources[path]) > 0 or RAW_PAIR_TURNS.values().any(func(pattern: String) -> bool: return _found(pattern, _sources[path]) > 0)), "RAW_PAIR_ALLOWED names %s, which reads no pair raw now: delete it" % path)

# (af) Unread dots -------------------------------------------------------------

## Every unread dot comes from presentation/kit/unread_dot.gd (the room hub's yellow, with its ring, and the count
## pill), and every list of what is new goes through services/unread_marks.gd: no screen paints the dot's yellow, names
## a node "UnreadDot" or keeps a seen list of its own.
func _unread_dots() -> void:
	var kit := "res://presentation/kit/unread_dot.gd"
	var users := 0
	for path: String in _sources:
		if path.begins_with("res://tests/") or path == kit: continue
		var source: String = _sources[path]
		_check(_found("(?i)(unread|dot)[^\\n]*f4d77b|f4d77b[^\\n]*(unread|dot)", source) == 0, "%s paints the unread dot's yellow itself: make the dot with kit/unread_dot.gd" % path)
		_check(_found("\"UnreadDot\"", source) == 0 and _found("\"WhatsNewDot\"", source) <= int(path == "res://presentation/whats_new_card.gd") * 4, "%s names an unread dot itself: UnreadDot.show_on or UnreadDot.make" % path)
		if source.contains("preload(\"" + kit + "\")"): users += 1
	for path: String in ["res://presentation/home_menu.gd", "res://presentation/wardrobe_page.gd", "res://presentation/world_picker_tile.gd", "res://presentation/duels/duels_screen.gd", "res://presentation/friends_screen.gd", "res://presentation/room_hub_screen.gd"]:
		_check(_sources.get(path, "").contains("preload(\"" + kit + "\")"), "%s shows unread news without the kit dot" % path)
	_check(users >= 6, "The unread dot has its screens")

# (ai) Loads ----------------------------------------------------------------------

const LOADER := "res://services/lazy_scripts.gd"
func _loads() -> void:
	# A bare load( call: not a method (.load), not preload, reload or another *load.
	var calls := "(?<![\\w.])load\\(|ResourceLoader\\.load(?:_threaded_\\w+)?\\(|change_scene_to_file\\(|get_cached_ref\\("
	_check(_found(calls, "x = load(p)\nResourceLoader.load_threaded_request(p)\ntree.change_scene_to_file(p)\ny = ResourceLoader.get_cached_ref(p)\n") == 4, "A load, a threaded request, a scene change and a cached resource by path are found")
	_check(_found(calls, "const A = preload(\"res://a.gd\")\nnode.reload()\nLazyScripts.fetch(p)\njournal.load_data()\n") == 0, "preload, other *load calls and the loader's own calls are not")
	for path: String in _sources:
		if path == LOADER: continue
		var source := _strings_out(str(_sources[path]))
		for match: RegExMatch in RegEx.create_from_string(calls).search_all(source):
			_check(false, "%s loads by path itself (line %d): load through services/lazy_scripts.gd fetch(), or request() for a background load" % [path, source.substr(0, match.get_start()).count("\n") + 1])
	# A queued load by path that preloads a resource which joins its own parts can hang a main thread that waits
	# for it inside a deferred call (lazy_scripts.gd _owed): no script preloads such a kind.
	var joined := "preload\\(\"[^\"]+\\.(glb|gltf|obj|tscn|scn|tres|res|material|theme)\"\\)"
	_check(_found(joined, "const A = preload(\"res://a.glb\")\nconst B = preload(\"res://b.tres\")\nconst C = preload(\"res://c.gd\")\n") == 2, "A preloaded model or resource is found")
	for path: String in _sources:
		if not path.begins_with("res://tests/"): _check(_found(joined, str(_sources[path])) == 0, "%s preloads a model, scene or resource: fetch it through services/lazy_scripts.gd" % path)
	# A deferred add_child is lost when a load's wait runs it while the parent is busy (lazy_scripts.gd add_later).
	var deferred_add := "\\badd_child\\.call_deferred\\b|\\badd_child\\.bind\\b"
	_check(_found(deferred_add, "tree.root.add_child.call_deferred(x)\nLazyScripts.add_later(tree.root, x)\n") == 1, "A deferred add is found")
	for path: String in _sources:
		if not path.begins_with("res://tests/"): _check(_found(deferred_add, str(_sources[path])) == 0, "%s defers an add_child: use services/lazy_scripts.gd add_later()" % path)
	var loader: String = _sources.get(LOADER, "")
	_check(loader.contains("static var _inflight := \"\"") and _found("ResourceLoader\\.load\\(", loader) == 2 and loader.contains("if _inflight.is_empty() or _starter == id:"), "The loader runs one load at a time; only a load inside a load runs on its own thread")

## `source` with the text of every string literal emptied, so a path or a
## message that names load( never counts as a call.
static func _strings_out(source: String) -> String:
	return RegEx.create_from_string("\"(?:[^\"\\\\\\n]|\\\\.)*\"").sub(source, "\"\"", true)

# (aj) Android Back ---------------------------------------------------------------

## presentation/back_layers.gd owns Android Back: a screen that hears the press asks it first, so what is
## open on top closes alone, and what closes on Escape by itself has told it so (an InGameModal card has).
func _back() -> void:
	const OWNER := "res://presentation/back_layers.gd"
	var screens := 0
	var overlays := 0
	for path: String in _sources:
		if path == OWNER: continue
		var source := _code(str(_sources[path]))
		if source.contains("NOTIFICATION_WM_GO_BACK_REQUEST"):
			screens += 1
			_check(source.contains("BackLayers.reaches(self)"), "%s answers Android Back without asking BackLayers.reaches(self) first" % path)
		if source.contains("\"ui_cancel\""):
			overlays += 1
			_check(source.contains("BackLayers.add("), "%s closes on Escape but never tells BackLayers.add, so Back goes to the screen under it" % path)
	_check(screens >= 6 and overlays >= 5, "The Back check reads the screens and what opens over them")

# (ah) Check and cross buttons ----------------------------------------------------

## A simple yes/no prompt wears the kit's check and cross (presentation/kit/check_cross.gd): nothing else draws
## those glyphs, and every prompt below builds them through the kit (a toast, InGameModal.add_actions with icons, a row).
## Prompts that stay in words (delete, leave, give up, report, block, a purchase, a choice of outcomes) are not listed.
const CHECK_CROSS_KIT := "res://presentation/kit/check_cross.gd"
const CHECK_CROSS_USERS := {
	"res://presentation/toast.gd": "CheckCross.check(",
	"res://presentation/friends_screen.gd": "CheckCross.check(",
	"res://presentation/duels/duel_party_page.gd": "CheckCross.check(",
	"res://presentation/notification_flow.gd": "PlayerCopy.REDO_NOT_NOW, false, true)",
	"res://presentation/queue_kit.gd": "PlayerCopy.QUEUE_MATCH_LATER, false, true)",
	"res://presentation/photo_resume_prompt.gd": "PlayerCopy.PHOTO_NOT_NOW, false, true)",
	"res://presentation/platform_games_flow.gd": "PlayerCopy.PLATFORM_GAMES_NOT_NOW, false, true)",
}
func _check_cross() -> void:
	for path: String in _sources:
		if path.begins_with("res://tests/") or path == CHECK_CROSS_KIT: continue
		_check(_found("M4\\.2 12\\.8|M5\\.5 5\\.5 18\\.5", _sources[path]) == 0, "%s draws its own check or cross glyph: use presentation/kit/check_cross.gd" % path)
	for path: String in CHECK_CROSS_USERS:
		_check(_sources.get(path, "").contains(str(CHECK_CROSS_USERS[path])), "%s no longer builds its yes/no through the kit check and cross" % path)
	var modal: String = _sources.get("res://presentation/in_game_modal.gd", "")
	_check(modal.contains("CheckCross.pair(") and modal.contains("icons: bool"), "InGameModal.add_actions(icons) builds the check and cross through the kit pair")
	_check(modal.contains("primary_label, cancel_label)"), "The modal's check and cross carry the card's own words")
	_check(_sources.get("res://presentation/friends_screen.gd", "").contains("\"Accept\")") and _sources.get("res://presentation/friends_screen.gd", "").contains("\"Decline\")"), "Friend request rows give the check and cross their words")
	_check(_sources.get("res://presentation/duels/duel_party_page.gd", "").contains("Callable(), str(item[0]))"), "Duel invite rows give the check and cross their words")
	var toast: String = _sources.get("res://presentation/toast.gd", "")
	_check(toast.contains("CheckCross.square(") and toast.contains("ASK_FONT_SIZE"), "The toast's ask line wears the kit's bigger icon squares and bigger words")

# (ag) Co-op keepsakes ---------------------------------------------------------

## Every co-op finish (a friend room, a public queue room, a duel's room: all one kind of room) marks keepsakes
## through HomeKeepsakes.record_friend_prefix and nothing else: only the room coordinator's accepted-snapshot path and
## the replay collection's backfill call it, and the coordinator's call sits under no duel, public or queue test, so
## a mode never decides alone whether its clear counts. Only home_keepsakes.gd awards (_award, _dispatch).
const COOP_KEEPSAKE_CALLERS := ["res://services/relay_room_coordinator.gd", "res://services/shared_replay_collection.gd"]
func _coop_keepsakes() -> void:
	var callers: Array[String] = []
	for path: String in _sources:
		if path.begins_with("res://tests/") or path == "res://services/home_keepsakes.gd": continue
		var source: String = _sources[path]
		_check(_found("\\.(?:_award|_dispatch)\\(", source) == 0, "%s awards a keepsake itself: record through HomeKeepsakes.record_friend_prefix or record_solo_prefix" % path)
		if source.contains("record_friend_prefix("): callers.append(path)
	callers.sort()
	_check(callers == COOP_KEEPSAKE_CALLERS, "record_friend_prefix callers are %s, want %s: a co-op finish records through the room coordinator or the replay collection alone" % [callers, COOP_KEEPSAKE_CALLERS])
	var lines: PackedStringArray = _sources["res://services/relay_room_coordinator.gd"].split("\n")
	var calls := 0
	for index in range(lines.size()):
		if not lines[index].contains("record_friend_prefix("): continue
		calls += 1
		var gate: String = lines[index - 1] + lines[index]
		_check(_found("(?i)duel|public|queue|stranger", gate) == 0, "The coordinator's record_friend_prefix call is gated by a mode (%s): every co-op finish counts alike" % gate.strip_edges())
	_check(calls == 2, "The coordinator records a co-op finish at its two places (a receipt and an accepted snapshot)")

# Helpers --------------------------------------------------------------------

## One set decides which crossings take both hands (carried_items.gd hands_routes: a "hands" stair or bridge, a
## ladder, a rope bridge, the leap, every hop row). The drop (simulation.gd _drop_on_hands) and the two hands sign
## (kit/hands_signs.gd) both read it, and only journey_world builds the signs.
func _hands() -> void:
	var carried: String = _sources.get("res://core/physical/carried_items.gd", "")
	_check(_found("(?m)^static func hands_routes\\(", carried) == 1 and _found("\\bget\\(\\s*\"hands\"", carried) == 1, "carried_items.gd hands_routes reads a crossing's \"hands\" flag alone")
	_check(_found("icons\\.texture\\(", _sources.get("res://presentation/kit/hands_signs.gd", "")) >= 2, "Every sign's picture comes from the crossed item builder (icons.texture)")
	_check(_found("CarriedItems\\.hands_routes\\(", _sources.get("res://presentation/kit/hands_signs.gd", "")) == 1 and _found("CarriedItems\\.hands_routes\\(", _sources.get("res://core/journey/simulation.gd", "")) == 1, "The hands sign and the drop both read CarriedItems.hands_routes")
	for path: String in _sources:
		if path.begins_with("res://tests/") or path == "res://core/physical/carried_items.gd": continue
		var source: String = _sources[path]
		_check(_found("\\bget\\(\\s*\"hands\"|\\.has\\(\\s*\"hands\"", source) == 0, "%s reads a crossing's \"hands\" flag itself: ask CarriedItems.hands_routes" % path)
		_check(path == "res://core/journey/simulation.gd" or _found("\\b_drop_on_hands\\(", source) == 0, "%s drops a carried item on a crossing itself: simulation.gd _drop_on_hands is the one drop" % path)
		_check(path == "res://presentation/journey_world.gd" or _found("\\bHandsSigns\\.new\\(", source) == 0, "%s places the two hands sign itself: journey_world builds one for every crossing that takes both hands" % path)
		_check(path == "res://presentation/kit/hands_signs.gd" or path == "res://presentation/kit/crossed_item.gd" or _found("crossed_item\\.gd|\\bCrossedItem\\b", source) == 0, "%s draws the crossed-out item itself: kit/hands_signs.gd asks kit/crossed_item.gd, the one picture of a carried item that can't go there" % path)
		_check(_found("hands\\.svg", source) == 0, "%s names the old two hands icon: the sign shows the crossed-out item now" % path)
	for entry: Array in [["res://core/journey/the_falls_catalog.gd", "the-falls"], ["res://core/journey/fog_marsh_catalog.gd", "fog-marsh"]]:
		var level: Dictionary = load(entry[0]).definition()
		var hands: Dictionary = CarriedItemsScript.hands_routes(level)
		for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
			if hands.has(str(route.id)): _check(HandsSignsScript.feet(route).size() >= 1, "%s: both-hands crossing %s has no hands sign at its foot" % [entry[1], route.id])

## A check that may be on KNOWN_FAILURES.
func _rule(id: String, ok: bool, message: String) -> void:
	if not KNOWN_FAILURES.has(id):
		_check(ok, message)
		return
	_known_seen[id] = true
	if ok:
		_check(false, "'%s' passes now (%s): delete it from KNOWN_FAILURES" % [id, KNOWN_FAILURES[id]])
		return
	known += 1
	print("KNOWN: %s: %s" % [id, KNOWN_FAILURES[id]])

## `text` with every comment line emptied, so line numbers stay.
static func _code(text: String) -> String:
	var lines := text.replace("\r\n", "\n").split("\n")
	for index in range(lines.size()):
		if lines[index].strip_edges().begins_with("#"): lines[index] = ""
	return "\n".join(lines)

## The const name `source` preloads `script` under, or "".
static func _alias(source: String, script: String) -> String:
	var match := RegEx.create_from_string("(?m)^const\\s+(\\w+)\\s*:?=\\s*preload\\(\"" + script + "\"\\)").search(source)
	return "" if match == null else match.get_string(1)

static func _found(pattern: String, source: String) -> int:
	return RegEx.create_from_string(pattern).search_all(source).size()

static func _scripts(directory: String, ending: String = ".gd") -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(directory)
	if dir == null: return found
	for name: String in dir.get_directories():
		if name.begins_with(".") or (directory == "res://" and name in ["addons", "tests"]): continue
		found.append_array(_scripts(directory.path_join(name), ending))
	for name: String in dir.get_files():
		if name.ends_with(ending): found.append(directory.path_join(name))
	return found

func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)

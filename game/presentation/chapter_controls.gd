extends CanvasLayer
const PlayerCopy = preload("res://presentation/player_copy.gd")
## Shared chapter controls. Puzzle progression and persistence stay with the owner.
signal pause_requested
## The redo chip beside the try pill was tapped (presentation/redo_flow.gd).
signal redo_chip_pressed
signal action_requested
signal finish_requested
## Skip to end, while the live spirit waits for its friend's memory.
signal skip_wait_requested
## The Jump button went down (presentation/jump_button.gd).
signal jump_requested
## The ability button was tapped (presentation/ability_button.gd).
signal ability_requested
## The Ask Elder Cane button was tapped (show_elder).
signal elder_requested
## The quick chat button was tapped (its availability and the muted state: show_chat).
signal chat_requested
## A card, menu or letter started or stopped covering the level (covering()):
## the soundscape muffles the world under it (Soundscape.muffle_under).
signal cover_changed

const ItemButton = preload("res://presentation/item_button.gd")
const Items = preload("res://services/items.gd")
const CastNames = preload("res://services/cast_names.gd")
const LevelWords = preload("res://services/level_words.gd")
const Joystick = preload("res://presentation/joystick.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const Actions = preload("res://presentation/action_buttons.gd")
## The quick chat button: as wide as Pause is tall, and the gap between them.
const CHAT_SIDE := 50.0
const CHAT_GAP := 12.0
const ObjectivePanel = preload("res://presentation/objective_panel.gd")
const SeedTimerBar = preload("res://presentation/seed_timer_bar.gd")
const HoldButton = preload("res://presentation/hold_button.gd")
const MemoryWaitBar = preload("res://presentation/memory_wait_bar.gd")
const FastForwardBadge = preload("res://presentation/fast_forward_badge.gd")
const TryPill = preload("res://presentation/try_pill.gd")
const ButtonTicks = preload("res://presentation/button_ticks.gd")
const TurnLine = preload("res://presentation/kit/turn_line.gd")
const PairChip = preload("res://presentation/kit/pair_chip.gd")
const Icons = preload("res://presentation/kit/icons.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const HomeSquare = preload("res://presentation/kit/home_square.gd")
const LetterView = preload("res://presentation/letter/letter_view.gd")
const AbilityButton = preload("res://presentation/ability_button.gd")
const JumpButton = preload("res://presentation/jump_button.gd")
const ThrowAim = preload("res://presentation/throw_aim.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const Registry = preload("res://services/chapter_registry.gd")
const ENVELOPE_ICON = preload("res://assets/ui/envelope.svg")
## The lobby envelope's side, as tall as the card Home square beside it.
const LETTER_BUTTON_SIDE := 56.0
const LETTER_ICON_SIDE := 30.0
## A card's Home square: as tall as the card's rows, so its touch target stays.
const CARD_HOME_SIDE := 54.0
const CREAM := UiTokens.CREAM
const MUTED := Color("afc7bd")
var settings: Dictionary = {}
## Solo play: the partner is the player's own memory, so a line with a solo
## wording reads that (PlayerCopy.from_canonical).
var solo := false
## Whether turns show their clock (a descriptor's "turn_clock"); set before _ready.
var clock := true
var ui: Control
var hud: Control
var overlay: Control
var stick: Control
var action_button: Button
const WHY_FADE := 0.6
## The action pop-up's pair letter (kit/pair_chip.gd), at the button's left end.
var pair_chip: PairChip
## Keeps room for the chip on the button's left (an icon that draws nothing).
var _chip_room := PlaceholderTexture2D.new()
var finish_button: Button
var pause_button: Button
var chat_button: Button
## Ask Elder Cane (presentation/ask_elder.gd), made on first use.
var elder_button: Button
var _elder_shown := []
var _chat_muted := false
var timer_label: Label
var chapter_label: Label
var hint_label: Label
var progress_label: Label
var objective_panel: PanelContainer
var turn_progress: SeedTimerBar
## Open turns (core/physical/open_turns.gd): the turn line chip under the timer
## (kit/turn_line.gd): whose turn it is and how many turns are left.
var turn_line: TurnLine
var title_font: Font
## The game's name over the chapter title, top left.
var brand: Label
var modal_shade: ColorRect
## What covering() last told cover_changed listeners, and a check already due.
var _covered := false
var _cover_due := false
var modal_scroll: ScrollContainer
## A button kept under a card's scrolling rows (pin_below), else null.
var _pinned: Control
var modal_stack: VBoxContainer
var _card_title: Label
## Shown once the player has pinched or panned the chapter view, as on Home.
var reset_view_button: Button
## "Waiting for Sam" and the memory still to play, under the chapter title.
var wait_row: HBoxContainer
## "Try 3" under the chapter title from the turn's second try on.
var try_pill: TryPill
## "Sunshine ×2" under the try pill while the player's Sunshine has turns left (an online turn).
var sunshine_pill: TryPill
## Beside the try pill on a friend's second turn: "Ask for a redo", then what
## became of it (presentation/redo_flow.gd draws its words). Hidden otherwise.
var redo_chip: Button
var wait_label: Label
var wait_bar: MemoryWaitBar
## Hold to fast-forward and Skip to end take the action and finish places
## while the live spirit waits. Built once and only shown or hidden, so a
## finger on them never loses its press to a rebuild.
var fast_forward_button: HoldButton
var skip_wait_button: Button
## Over the world while the wait goes by faster (skipped or held).
var fast_forward_badge: FastForwardBadge
## Open turns: the worn ability, over the action button, and the Throw's aim over the world.
var ability_button: AbilityButton
## Built the first time a level with low gravity shows it (show_jump).
var jump_button: JumpButton
var throw_aim: ThrowAim
var _memory_wait := false
## Whether the wait shows Skip to end (a Sleep ability doze has Fast-forward only).
var _skippable := true
var _view_world: Node
## The room a control docked beside Finish takes (dock_beside_finish).
var _docked_width := 0.0
var _docked: Control
## A docked control keeps this far from the buttons.
const DOCK_GAP := 20.0
## The turn line chip under the timer: its top (higher while the timer is hidden
## for a friend's turn playing back), height and the row it centres in.
const TURN_LINE_TOP := 94.0
const TURN_LINE_TOP_NO_TIMER := 30.0
const TURN_LINE_HEIGHT := 36.0
const TURN_LINE_WIDTH := 420.0
## Reset view's top with no turn line.
const RESET_VIEW_TOP := 92.0

## The names core/journey/simulation.gd gives a level's bell card.
const BELL_CARD_NAMES := ["Bell", "Window", "Garden light", "Lantern"]

func _ready() -> void:
	_build_ui()
	SafeArea.watch(self, _resize)
	_resize()

func show_play() -> void:
	overlay.visible = false
	hud.visible = true
	pause_button.visible = true
	Actions.apply(finish_button, "finish")

## Points at one of the play controls without a word: the stick shows a drag, a button breathes a few times. `what` is
## "stick", "action" or "finish"; one that is not on offer stays still.
func point_at(what: String) -> void:
	if what == "stick": stick.show_drag()
	else:
		var button: Button = {"action": action_button, "finish": finish_button}[what]
		if button.visible and not button.disabled and not settings.get("reduced_motion", false): FastForwardBadge.breathe(button, 4)

func update_state(title: String, remaining: float, state: Dictionary, interactive: bool) -> void:
	chapter_label.text = title
	turn_progress.reduced_motion = bool(settings.get("reduced_motion", false))
	turn_progress.set_remaining(remaining, float(state.get("duration_ticks", 600)) / 30.0)
	var message := str(state.get("message", ""))
	hint_label.text = LevelWords.free_hint(PlayerCopy.from_canonical(message, solo))
	var objective: Dictionary = state.get("objective_display", {})
	# Open turns (they alone count turn_number) have no bell, so no card for it under a level's own name either.
	# Hidden here: the snapshot keeps these words, which the replay goldens record.
	if state.has("turn_number") and str(objective.get("label", "")) in BELL_CARD_NAMES: objective = {}
	objective_panel.show_objective(objective, str(state.get("progress_message", "")))
	var action: Dictionary = state.get("context_action", {})
	action_button.text = PlayerCopy.from_canonical(str(action.get("label", "Interact")))
	# A press that would do nothing but can say why ("why") is still taken, and shows a little faded.
	action_button.disabled = not bool(action.get("enabled", false)) and not action.has("why")
	action_button.self_modulate.a = 1.0 if bool(action.get("enabled", false)) or not action.has("why") else WHY_FADE
	# Open turns (core/physical/open_turns.gd): a later turn may end at any time; it passes once its memory is over.
	finish_button.disabled = not (bool(state.get("can_commit", false)) or bool(state.get("can_pass", false)) or bool(state.get("can_end_early", false)) or bool(state.get("lands_first", false)))
	stick.visible = interactive or _watching
	action_button.visible = interactive and not action_button.text.is_empty() and not _memory_wait
	finish_button.visible = interactive and not _memory_wait
	fast_forward_button.visible = interactive and _memory_wait
	skip_wait_button.visible = interactive and _memory_wait and _skippable
	_show_pair_chip(state, interactive)
	_show_replay_mark(state)

## Open turns: the live pip's worn ability (its entry in the snapshot's
## "abilities" view: id, resting) and what a tap does now
## (`dozing`: a tap wakes a Sleep; `cancel`: a Throw's aim is open and the button is
## its cancel); {} hides the button. A turn that ends closes an open aim
## (ability_turn.gd close_throw_aim).
func show_ability(view: Dictionary, dozing: bool = false, cancel: bool = false) -> void:
	if view.is_empty():
		ability_button.visible = false
		return
	ability_button.show_ability(str(view.get("id", "")), float(view.get("resting", 0.0)), dozing, cancel)

## Low gravity: the Jump button, on levels that have one; `full`: the pip's hands are full. The ability button moves
## over beside it.
func show_jump(available: bool, full: bool = false) -> void:
	if jump_button == null:
		if not available: return
		jump_button = JumpButton.new()
		jump_button.pressed.connect(func() -> void: jump_requested.emit())
		ButtonTicks.quiet(jump_button)
		hud.add_child(jump_button)
		throw_aim.pass_through.append(jump_button)
		var left: bool = settings.get("left_handed", false)
		var preset := Control.PRESET_BOTTOM_LEFT if left else Control.PRESET_BOTTOM_RIGHT
		_anchor_rect(jump_button, preset, Rect2(28.0 if left else -30.0 - JumpButton.SIDE, -302, JumpButton.SIDE, JumpButton.SIDE))
		var beside := JumpButton.SIDE + 14.0
		_anchor_rect(ability_button, preset, Rect2(28.0 + beside if left else -30.0 - beside - AbilityButton.SIDE, -280, AbilityButton.SIDE, AbilityButton.SIDE))
	jump_button.visible = available
	jump_button.show_full(full)

## Where the next small button of the top right row ends: left of Pause, of Chat and of Ask Elder while they show.
func row_end() -> float:
	if elder_button == null or not elder_button.visible: return _elder_end()
	# Its painted words can be wider than its offsets; it grows leftwards.
	return elder_button.offset_right - maxf(elder_button.offset_right - elder_button.offset_left, elder_button.get_combined_minimum_size().x) - CHAT_GAP

## Where Ask Elder ends: left of Pause, and of Chat while that shows.
func _elder_end() -> float:
	return (chat_button if chat_button.visible else pause_button).offset_left - CHAT_GAP

func _place_elder() -> void:
	if elder_button == null: return
	elder_button.offset_right = _elder_end()
	elder_button.offset_left = elder_button.offset_right - elder_button.custom_minimum_size.x

## Ask Elder Cane, level with Pause: the item button for a whistle, `have` held, or with no price once there are hints to
## read again (`heard` of the stage's `total`, shown under the words). `ask` runs from its tap.
func show_elder(available: bool, have: int, heard: int, total: int, ask: Callable) -> void:
	if not available:
		if elder_button != null: elder_button.visible = false
		return
	if elder_button == null:
		elder_button = button_for("elder", func(): elder_requested.emit())
		elder_button.name = "AskElder"
		elder_button.icon = null
		elder_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		elder_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		elder_button.offset_top = 20
		elder_button.offset_bottom = 70
		hud.add_child(elder_button)
		elder_requested.connect(ask)
	elder_button.visible = true
	if _elder_shown == [have, heard, total]: return
	_elder_shown = [have, heard, total]
	elder_button.custom_minimum_size.x = 0.0
	ItemButton.paint(elder_button, {"action": CastNames.fill(PlayerCopy.ITEM_ASK_ELDER), "item": Items.WHISTLE, "have": have, "free": heard > 0, "steps": [heard, total], "font_size": 17,
		"ink": elder_button.get_theme_color("font_color")})
	_place_elder()


## Quick chat: the button shows while the turn is played live in a chat room. `muted` (Show quick chat off)
## greys it with a slash; a tap still answers with a toast saying why.
func show_chat(available: bool, muted: bool) -> void:
	chat_button.visible = available
	_place_elder()
	if muted == _chat_muted: return
	_chat_muted = muted
	chat_button.modulate = Color(1, 1, 1, 0.5) if muted else Color.WHITE
	var slash := chat_button.get_node_or_null("MuteSlash")
	if slash != null: slash.visible = muted
	elif muted:
		var mark := Control.new()
		mark.name = "MuteSlash"
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mark.draw.connect(func() -> void: mark.draw_line(Vector2(mark.size.x * 0.28, mark.size.y * 0.22), Vector2(mark.size.x * 0.72, mark.size.y * 0.78), UiTokens.CREAM, 3.0, true))
		chat_button.add_child(mark)

## An ability tapped with empty hands: the button nudges and a small item pulses once.
func hint_item(reduced: bool) -> void:
	ability_button.hint_item(reduced)

## Open turns: where the friend's replay ends in this turn (the snapshot's
## replay_ticks, M) as a notch on the timer in the friend's pip colour, filled
## once it has gone by, so a friend standing still still shows when their
## turn ended. Hidden with no replay (a first turn, a chapter without open turns).
func _show_replay_mark(state: Dictionary) -> void:
	var replay := int(state.get("replay_ticks", 0))
	var friend := _friend_slot(state)
	if replay <= 0 or friend.is_empty():
		turn_progress.clear_replay_mark()
		return
	var duration := maxf(1.0, float(state.get("duration_ticks", 600)))
	turn_progress.set_replay_mark(float(replay) / duration, SpiritLook.MINT if friend == "p1" else SpiritLook.PEACH, int(state.get("tick", 0)) >= replay)

## The slot of the friend's pip in `state` (the one marked ghost), "" for none.
static func _friend_slot(state: Dictionary) -> String:
	var players: Variant = state.get("players", {})
	if not players is Dictionary: return ""
	for key: Variant in players:
		if players[key] is Dictionary and bool(players[key].get("ghost", false)): return str(key)
	return ""

## The letter of the input the live pip is at, asked of the shown world's pair
## tags (kit/pair_tags.gd prompt()): inside the action button's left end, alone
## in that spot at a pad, which has no button, or beside a button that is up for
## something else. None while the memory's wait holds that spot, or out of play.
func _show_pair_chip(state: Dictionary, interactive: bool) -> void:
	var chip: Dictionary = {}
	if interactive and not _memory_wait and is_instance_valid(_view_world) and "pair_tags" in _view_world: chip = _view_world.pair_tags.prompt(state)
	pair_chip.show_chip(chip)
	var own := str(chip.get("input", "")) == str(state.get("context_action", {}).get("target_id", ""))
	var room: Texture2D = _chip_room if pair_chip.visible and action_button.visible and own else null
	if action_button.icon != room: action_button.icon = room
	_fit_action_button()
	_place_pair_chip()

## The action button grows to hold its tag, gap, full label and the edge padding
## on one line, up to the room before the docked React button (its near edge
## less DOCK_GAP, read at layout time) or, with none docked, the safe area. A
## label wider than that wraps onto a second line at that width; the text is
## never shrunk and nothing touches the edges.
func _fit_action_button() -> void:
	if not is_instance_valid(action_button) or not is_instance_valid(ui): return
	var left_handed := bool(settings.get("left_handed", false))
	var edge := 28.0 if left_handed else 30.0
	var room := ui.size.x - edge * 2.0
	if is_instance_valid(_docked) and _docked.visible:
		room = (_docked.offset_right + DOCK_GAP - edge) if left_handed else (-edge - (_docked.offset_left - DOCK_GAP))
	# A chip beside the button (_place_pair_chip) keeps its own room.
	if _chip_beside(): room -= pair_chip.size.x + Actions.ICON_GAP
	var margin := action_button.get_theme_stylebox("normal").get_margin(SIDE_LEFT) + action_button.get_theme_stylebox("normal").get_margin(SIDE_RIGHT)
	var lead := _chip_room.size.x + float(action_button.get_theme_constant("h_separation")) if action_button.icon != null else 0.0
	var font := action_button.get_theme_font("font")
	var text_width := font.get_string_size(action_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, action_button.get_theme_font_size("font_size")).x
	var need := margin + lead + text_width
	var wrap := need > room
	var width := maxf(210.0, room if wrap else need)
	action_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	var height := 64.0
	if wrap:
		action_button.size = Vector2(width, 0.0)
		height = maxf(64.0, action_button.get_combined_minimum_size().y)
	action_button.offset_bottom = -114.0
	action_button.offset_top = -114.0 - height
	if left_handed:
		action_button.offset_left = 28.0
		action_button.offset_right = 28.0 + width
	else:
		action_button.offset_right = -edge
		action_button.offset_left = -edge - width

## Whether the chip shown is not the button's own: the button left it no room.
func _chip_beside() -> bool:
	return pair_chip.visible and action_button.visible and action_button.icon == null

## Puts the chip in the room the button leaves at its left end, or, when the
## button is another input's, beside it toward the middle of the screen, again
## whenever the button moves or grows (a long prompt grows it).
func _place_pair_chip() -> void:
	if not pair_chip.visible: return
	var left := action_button.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
	if _chip_beside():
		left = action_button.size.x + Actions.ICON_GAP if bool(settings.get("left_handed", false)) else -pair_chip.size.x - Actions.ICON_GAP
	pair_chip.position = action_button.position + Vector2(left, (action_button.size.y - pair_chip.size.y) * 0.5)

## The live spirit is waiting for its friend's memory: `text` names the friend
## and `ratio` is how much of the memory is left (1 to 0); `skipping` is true
## while Skip to end runs. Cheap to call every tick; nothing is rebuilt and
## unchanged values change nothing.
func show_memory_wait(text: String, ratio: float, skipping: bool = false, skippable: bool = true) -> void:
	_skippable = skippable
	if not skippable: skip_wait_button.visible = false
	fast_forward_badge.reduced_motion = bool(settings.get("reduced_motion", false))
	fast_forward_badge.set_active(skipping or fast_forward_button.held())
	if wait_label.text != text: wait_label.text = text
	wait_bar.value = ratio
	if not wait_row.visible:
		wait_row.visible = true
		_place_wait_row.call_deferred()
	_memory_wait = true

## Carry-over turns: the friend's turn plays before this turn's hand-off. The
## wait row shows with Fast-forward and Skip as in a wait, and the stick's
## spot shows the watch (show_watching); the clock and the stick come at the
## hand-off (hide_memory_wait), with nothing said.
var _playback := false
func show_playback(text: String, ratio: float, skipping: bool = false) -> void:
	show_memory_wait(text, ratio, skipping)
	show_watching(1.0 - ratio)
	if _playback: return
	_playback = true
	turn_progress.visible = false
	_sync_penalty()
	_place_turn_line()

## Watching (a friend's turn before the hand-off, a stage's closing turn, a
## replay): the stick's spot shows the camera in a ring that fills toward the
## hand-off (`progress`, 0 to 1), and the stick takes no movement. Cheap to
## call every tick; nothing runs while not watching.
var _watching := false
func show_watching(progress: float) -> void:
	stick.watch(progress)
	if _watching: return
	_watching = true
	stick.visible = true

## The watch is over: the spot turns back into the stick with a short pop.
func hide_watching() -> void:
	if not _watching: return
	_watching = false
	stick.end_watch(bool(settings.get("reduced_motion", false)))

func watching() -> bool:
	return _watching

## True while the fast-forward mark shows (a skipped or fast-forwarded wait).
func fast_forwarding() -> bool:
	return fast_forward_badge.active()

## The wait is over (or there is none). Fast-forward lets go of its fingers.
func hide_memory_wait() -> void:
	fast_forward_badge.set_active(false)
	if _playback:
		_playback = false
		turn_progress.visible = clock
		_sync_penalty()
		_place_turn_line()
		hide_watching()
	if not _memory_wait and not wait_row.visible: return
	_memory_wait = false
	wait_row.visible = false
	fast_forward_button.visible = false
	skip_wait_button.visible = false

func memory_wait_shown() -> bool:
	return _memory_wait

## The stick fades while Fast-forward plays the memory, since the live
## spirit stands still meanwhile.
func dim_stick(dim: bool) -> void:
	var alpha := 0.45 if dim else 1.0
	if not is_equal_approx(stick.modulate.a, alpha): stick.modulate.a = alpha

## True while a finger or the mouse holds Fast-forward.
func fast_forward_held() -> bool:
	return _memory_wait and fast_forward_button.held()

## Open turns: `view` (kit/turn_line.gd view(), {} for none) as the turn line
## chip under the timer, naming the friend `who` (id `friend_id`) on their turn.
## Cheap to call every tick: an unchanged view changes nothing. Reset view moves
## below the chip, and the chip moves up while the timer is hidden.
func show_turns(view: Dictionary, who: String = "", friend_id: String = "") -> void:
	turn_line.friend_id = friend_id
	turn_line.reduced = bool(settings.get("reduced_motion", false))
	turn_line.show_line(view, who)
	_place_turn_line()

var _turn_line_top := -1.0
## Anchors the chip under the timer (or at the timer's place while it is hidden)
## and Reset view under the chip. Only moves when the spot changes.
func _place_turn_line() -> void:
	var shown := turn_line.visible
	var top := TURN_LINE_TOP if turn_progress.visible else TURN_LINE_TOP_NO_TIMER
	var spot := top if shown else -top
	if is_equal_approx(spot, _turn_line_top): return
	_turn_line_top = spot
	var bottom := RESET_VIEW_TOP
	if shown:
		_anchor_rect(turn_line, Control.PRESET_CENTER_TOP, Rect2(-TURN_LINE_WIDTH * 0.5, top, TURN_LINE_WIDTH, TURN_LINE_HEIGHT))
		bottom = top + TURN_LINE_HEIGHT + 6.0
	_anchor_rect(reset_view_button, Control.PRESET_CENTER_TOP, Rect2(-58, bottom, 116, 36))

## The turn's try count; the pill shows from the second try on.
## `text`: a hard run's line in place of the count (presentation/try_pill.gd).
func show_tries(tries: int, text: String = "") -> void:
	try_pill.show_try(tries, text)
	_place_wait_row.call_deferred()

## A duel turn's retries so far (services/duel_penalty.gd): the coral "+N s" chip beside the turn timer, hidden for none
## and while the timer is (a friend's turn playing back).
var penalty_pill: TryPill
var _penalty_seconds := 0
func show_penalty(seconds: int) -> void:
	_penalty_seconds = seconds
	_sync_penalty()

## A chip inside `button`, at its right end, for one more retry's seconds: a duel's Try again says what it costs.
static func attach_penalty(button: Button, seconds: int, font_size: int = 15) -> TryPill:
	var chip := TryPill.new(font_size)
	chip.name = "PenaltyChip"
	chip.show_penalty(seconds)
	button.add_child(chip)
	chip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	return chip

func _sync_penalty() -> void:
	if not is_instance_valid(penalty_pill): return
	penalty_pill.show_penalty(_penalty_seconds)
	penalty_pill.visible = _penalty_seconds > 0 and turn_progress.visible
	if not penalty_pill.visible: return
	var size := penalty_pill.get_combined_minimum_size()
	_anchor_rect(penalty_pill, Control.PRESET_CENTER_TOP, Rect2(168.0, 28.0, size.x, size.y))

## The redo chip: `text` with `icon` (null for none); a chip that only
## reports (Asked, kept) takes no tap. Empty `text` hides it.
func show_redo_chip(text: String, icon: Texture2D = null, tappable: bool = true) -> void:
	if not is_instance_valid(redo_chip) or (text.is_empty() and not redo_chip.visible): return
	redo_chip.visible = not text.is_empty()
	redo_chip.text = text
	redo_chip.icon = icon
	redo_chip.tooltip_text = text
	redo_chip.mouse_filter = Control.MOUSE_FILTER_STOP if tappable else Control.MOUSE_FILTER_IGNORE
	redo_chip.focus_mode = Control.FOCUS_ALL if tappable else Control.FOCUS_NONE
	_place_wait_row.call_deferred()

## The Sunshine pill under the try pill (presentation/try_pill.gd show_sunshine).
func show_sunshine(on: bool) -> void:
	if not is_instance_valid(sunshine_pill) or sunshine_pill.visible == on: return
	sunshine_pill.show_sunshine(on)
	_place_wait_row.call_deferred()

## The try pill and then the wait row sit just under the chapter title,
## however many lines it wraps to.
func _place_wait_row() -> void:
	if not is_instance_valid(wait_row) or not is_instance_valid(chapter_label): return
	var below := chapter_label.position.y + chapter_label.get_combined_minimum_size().y + 4.0
	if is_instance_valid(try_pill):
		try_pill.position = Vector2(chapter_label.position.x, below + 2.0)
		try_pill.size = try_pill.get_combined_minimum_size()
		# The redo chip shares the try pill's line, after it when it shows.
		if is_instance_valid(redo_chip) and redo_chip.visible:
			redo_chip.size = redo_chip.get_combined_minimum_size()
			var left := try_pill.position.x + (try_pill.size.x + 10.0 if try_pill.visible else 0.0)
			var line := maxf(try_pill.size.y if try_pill.visible else 0.0, redo_chip.size.y)
			redo_chip.position = Vector2(left, below + 2.0 + (line - redo_chip.size.y) * 0.5)
			if try_pill.visible: try_pill.position.y = below + 2.0 + (line - try_pill.size.y) * 0.5
			below += line + 8.0
		elif try_pill.visible: below += try_pill.size.y + 8.0
	if is_instance_valid(sunshine_pill):
		sunshine_pill.position = Vector2(chapter_label.position.x, below + 2.0)
		sunshine_pill.size = sunshine_pill.get_combined_minimum_size()
		if sunshine_pill.visible: below += sunshine_pill.size.y + 8.0
	wait_row.position = Vector2(chapter_label.position.x, below)

func _build_ui() -> void:
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	var theme := Theme.new()
	var body := FontVariation.new()
	body.base_font = preload("res://assets/fonts/nunito.ttf")
	body.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
	theme.default_font = body
	var heading := FontVariation.new()
	heading.base_font = preload("res://assets/fonts/fredoka.ttf")
	heading.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
	title_font = heading
	theme.default_font_size = 20
	theme.set_color("font_color", "Label", CREAM)
	ControlTheme.install_buttons(theme)
	ui.theme = theme
	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	brand = _label("AFTER YOU",22)
	brand.add_theme_font_override("font",title_font)
	_protect_world_label(brand)
	brand.position=Vector2(36,26)
	hud.add_child(brand)
	chapter_label = _label("",18)
	chapter_label.add_theme_color_override("font_color",MUTED)
	_protect_world_label(chapter_label)
	chapter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chapter_label.position = Vector2(36,61)
	hud.add_child(chapter_label)
	chapter_label.minimum_size_changed.connect(_fit_chapter_title.call_deferred)
	try_pill = TryPill.new(17)
	try_pill.visible = false
	hud.add_child(try_pill)
	redo_chip = Button.new()
	redo_chip.name = "RedoChip"
	redo_chip.visible = false
	redo_chip.custom_minimum_size.y = 46
	redo_chip.add_theme_font_size_override("font_size", 19)
	redo_chip.add_theme_constant_override("icon_max_width", 24)
	ControlTheme.secondary(redo_chip)
	redo_chip.pressed.connect(func() -> void: redo_chip_pressed.emit())
	hud.add_child(redo_chip)
	sunshine_pill = TryPill.new(17)
	sunshine_pill.name = "SunshinePill"
	sunshine_pill.visible = false
	hud.add_child(sunshine_pill)
	wait_row = HBoxContainer.new()
	wait_row.name = "MemoryWait"
	wait_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wait_row.add_theme_constant_override("separation", 10)
	wait_row.visible = false
	hud.add_child(wait_row)
	wait_label = _label("", 16)
	_protect_world_label(wait_label)
	wait_row.add_child(wait_label)
	wait_bar = MemoryWaitBar.new()
	wait_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wait_row.add_child(wait_bar)
	# The shared seed timer owns the remaining-seconds number above its track.
	turn_progress = SeedTimerBar.new()
	turn_progress.reduced_motion = bool(settings.get("reduced_motion", false))
	hud.add_child(turn_progress)
	turn_progress.visible = clock
	_anchor_rect(turn_progress, Control.PRESET_CENTER_TOP, Rect2(-160, 24, 320, SeedTimerBar.MIN_SIZE.y))
	timer_label = turn_progress.label
	penalty_pill = TryPill.new(15)
	penalty_pill.name = "PenaltyPill"
	penalty_pill.visible = false
	hud.add_child(penalty_pill)
	turn_line = TurnLine.new(16, bool(settings.get("reduced_motion", false)))
	hud.add_child(turn_line)
	objective_panel = ObjectivePanel.new()
	hud.add_child(objective_panel)
	_anchor_rect(objective_panel, Control.PRESET_TOP_RIGHT, Rect2(-248, 124, 224, 0))
	progress_label = objective_panel.label
	pause_button = button_for("pause", func(): pause_requested.emit())
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pause_button.position = Vector2(-156, 20)
	pause_button.size = Vector2(132, 50)
	hud.add_child(pause_button)
	# Quick chat: an icon-only square the height of Pause, just left of it, shown only in a room whose members all read chat.
	chat_button = button_for("chat", func(): chat_requested.emit())
	chat_button.name = "ChatButton"
	chat_button.text = ""
	chat_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	chat_button.position = Vector2(-156 - CHAT_GAP - CHAT_SIDE, 20)
	chat_button.size = Vector2(CHAT_SIDE, 50)
	chat_button.accessibility_name = "Quick chat"
	chat_button.visible = false
	ButtonTicks.quiet(chat_button)
	hud.add_child(chat_button)
	reset_view_button = Button.new()
	reset_view_button.name = "ChapterResetView"
	reset_view_button.text = "Reset view"
	reset_view_button.custom_minimum_size = Vector2(116, 36)
	reset_view_button.add_theme_font_size_override("font_size", 16)
	reset_view_button.pressed.connect(_reset_view)
	reset_view_button.visible = false
	reset_view_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	reset_view_button.position = Vector2(-58, RESET_VIEW_TOP)
	reset_view_button.size = Vector2(116, 36)
	hud.add_child(reset_view_button)
	hint_label = _label("", 21)
	_protect_world_label(hint_label)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint_label.position = Vector2(-340, -94)
	hint_label.size = Vector2(680, 78)
	hud.add_child(hint_label)
	stick = Joystick.new()
	stick.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	stick.position = Vector2(8, -218)
	stick.size = Vector2(Joystick.HIT_SIZE, Joystick.HIT_SIZE)
	hud.add_child(stick)
	action_button = button("Interact", func(): action_requested.emit())
	action_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	action_button.position = Vector2(-240, -178)
	action_button.size = Vector2(210, 64)
	# A long prompt with a pair chip grows the button toward the middle of the
	# screen, never past its edge.
	action_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# The controls a run is played with make its own cues: no tick over them.
	ButtonTicks.quiet(action_button)
	hud.add_child(action_button)
	# The room is the whole chip, so the chip sits at the button's own edge padding and the label keeps the button's usual icon gap.
	_chip_room.size = Vector2(PairChip.PairTags.CHIP, 1.0)
	action_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	action_button.add_theme_constant_override("h_separation", Actions.ICON_GAP)
	pair_chip = PairChip.new()
	hud.add_child(pair_chip)
	action_button.item_rect_changed.connect(_place_pair_chip)
	finish_button = button_for("finish", func(): finish_requested.emit())
	finish_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	finish_button.position = Vector2(-240, -100)
	finish_button.size = Vector2(210, 54)
	ButtonTicks.quiet(finish_button)
	hud.add_child(finish_button)
	fast_forward_button = HoldButton.new()
	fast_forward_button.name = "FastForward"
	fast_forward_button.custom_minimum_size.y = 50
	fast_forward_button.mouse_filter = Control.MOUSE_FILTER_STOP
	fast_forward_button.focus_mode = Control.FOCUS_NONE
	Actions.apply(fast_forward_button, "fast_forward")
	fast_forward_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	fast_forward_button.position = Vector2(-240, -178)
	fast_forward_button.size = Vector2(210, 64)
	fast_forward_button.visible = false
	ButtonTicks.quiet(fast_forward_button)
	hud.add_child(fast_forward_button)
	# Skip acts on release, so the turn ends after the finger has lifted.
	skip_wait_button = button_for("skip_wait", func(): skip_wait_requested.emit())
	skip_wait_button.name = "SkipWait"
	skip_wait_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_wait_button.position = Vector2(-240, -100)
	skip_wait_button.size = Vector2(210, 54)
	skip_wait_button.visible = false
	hud.add_child(skip_wait_button)
	ability_button = AbilityButton.new()
	ability_button.pressed.connect(func() -> void: ability_requested.emit())
	ButtonTicks.quiet(ability_button)
	hud.add_child(ability_button)
	_anchor_rect(ability_button, Control.PRESET_BOTTOM_RIGHT, Rect2(-30.0 - AbilityButton.SIDE, -270, AbilityButton.SIDE, AbilityButton.SIDE))
	fast_forward_badge = FastForwardBadge.new()
	hud.add_child(fast_forward_badge)
	var badge := FastForwardBadge.SIZE
	_anchor_rect(fast_forward_badge, Control.PRESET_CENTER, Rect2(-badge * 0.5, -badge * 0.5 - 60.0, badge, badge))
	if settings.get("left_handed", false):
		_anchor_rect(stick, Control.PRESET_BOTTOM_RIGHT, Rect2(-200, -218, Joystick.HIT_SIZE, Joystick.HIT_SIZE))
		_anchor_rect(action_button, Control.PRESET_BOTTOM_LEFT, Rect2(28, -178, 210, 64))
		action_button.grow_horizontal = Control.GROW_DIRECTION_END
		_anchor_rect(finish_button, Control.PRESET_BOTTOM_LEFT, Rect2(28, -100, 210, 54))
		_anchor_rect(fast_forward_button, Control.PRESET_BOTTOM_LEFT, Rect2(28, -178, 210, 64))
		_anchor_rect(skip_wait_button, Control.PRESET_BOTTOM_LEFT, Rect2(28, -100, 210, 54))
		_anchor_rect(ability_button, Control.PRESET_BOTTOM_LEFT, Rect2(28, -270, AbilityButton.SIDE, AbilityButton.SIDE))
	throw_aim = ThrowAim.new()
	# Over the whole HUD, but Pause still pauses (the aim waits for it), and the greyed Put
	# down and Finish take their own taps, doing nothing, rather than locking the aim, and
	# the ability button (a cancel while aiming) backs out.
	throw_aim.pass_through = [pause_button, chat_button, action_button, finish_button, ability_button]
	hud.add_child(throw_aim)
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	overlay.visibility_changed.connect(_note_cover)
	overlay.child_entered_tree.connect(_note_cover.unbind(1))
	overlay.child_exiting_tree.connect(_note_cover.unbind(1))
	visibility_changed.connect(_note_cover)


## Docks `control` (`size` big) on the bottom row beside Finish, toward the
## middle of the screen: left of it, or right of it in the left-handed layout,
## DOCK_GAP away, so it never covers the action button, Finish or the wait's
## buttons in their places. The hint line keeps clear of it. One control at most.
func dock_beside_finish(control: Control, size: Vector2) -> void:
	_docked_width = size.x + DOCK_GAP
	_docked = control
	# A run's reactions pop their own sound.
	ButtonTicks.quiet(control)
	hud.add_child(control)
	if settings.get("left_handed", false): _anchor_rect(control, Control.PRESET_BOTTOM_LEFT, Rect2(28.0 + 210.0 + DOCK_GAP, -100, size.x, size.y))
	else: _anchor_rect(control, Control.PRESET_BOTTOM_RIGHT, Rect2(-240.0 - DOCK_GAP - size.x, -100, size.x, size.y))
	_resize()

## The chapter world whose pinch-and-pan view the Reset view chip restores.
func watch_view(world: Node) -> void:
	_view_world = world

func _process(_delta: float) -> void:
	if not is_instance_valid(reset_view_button): return
	var exploration: Node = _view_world.get("camera_exploration") if is_instance_valid(_view_world) else null
	var explored := is_instance_valid(exploration) and (not is_equal_approx(float(exploration.zoom_ratio), 1.0) or not Vector2(exploration.pan).is_zero_approx())
	if reset_view_button.visible != explored: reset_view_button.visible = explored

func _reset_view() -> void:
	if is_instance_valid(_view_world) and _view_world.has_method("reset_camera_exploration"): _view_world.reset_camera_exploration()
	reset_view_button.visible = false

func _anchor_rect(control: Control, preset: int, rect: Rect2) -> void:
	# Set offsets, not absolute positions, after the control has a parent.
	control.set_anchors_and_offsets_preset(preset)
	control.offset_left = rect.position.x
	control.offset_top = rect.position.y
	control.offset_right = rect.end.x
	control.offset_bottom = rect.end.y


func _resize() -> void:
	if not is_inside_tree() or not is_instance_valid(ui):
		return
	SafeArea.inset(ui, SafeArea.rect(get_viewport()))
	_fit_action_button()
	if is_instance_valid(hint_label):
		_anchor_rect(hint_label, Control.PRESET_BOTTOM_LEFT, ControlTheme.hint_bounds(ui.size.x, bool(settings.get("left_handed", false)), _docked_width))
	if is_instance_valid(chapter_label):
		# Long stage names wrap in the title column instead of covering the
		# timer and progress text in the centre of the display.
		chapter_label.size.x = maxf(240.0, ui.size.x * 0.5 - 244.0)
		_fit_chapter_title.call_deferred()
	_layout_card.call_deferred()


func _fit_chapter_title() -> void:
	# Wrapping recomputes its minimum height after the width/text changes.
	# Release any height retained from the earlier narrow layout so its real
	# rectangle does not invisibly cover the playfield or suppress photo bubbles.
	if is_instance_valid(chapter_label):
		chapter_label.size.y = 0.0
	_place_wait_row()


func _label(text: String, size: int = 20) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _protect_world_label(label: Label) -> void:
	# Scrolling rooms can put pale walls behind the HUD. Keep its lettering
	# readable without adding a panel across the visible route.
	label.add_theme_color_override("font_outline_color", Color("101f31"))
	label.add_theme_constant_override("outline_size", 4)
	# A soft dark halo behind the letters keeps the title readable over
	# bright grass, plaster and tile in every chapter.
	label.add_theme_color_override("font_shadow_color", Color(0.04, 0.09, 0.13, 0.62))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 12)


func button_for(action_id: String, callback: Callable, primary: Variant = null) -> Button:
	return Actions.create(action_id, callback, primary)


func button(text: String, callback: Callable, primary: bool=true) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = UiTokens.CARD_BUTTON_HEIGHT
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.pressed.connect(callback)
	button.set_meta("primary", primary)
	if not primary: ControlTheme.secondary(button)
	return button


func card(title: String, body: String) -> VBoxContainer:
	# A card rebuilt over a card (a state change) stays put; one opening over play rises in.
	var entering := not covering()
	_open_overlay()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	if entering: InGameModal.rise_in(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 610
	panel.add_theme_stylebox_override("panel", card_style())
	center.add_child(panel)
	var margin := MarginContainer.new()
	for edge: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, UiTokens.CARD_PAD_X if edge in ["left", "right"] else UiTokens.CARD_PAD_Y)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	modal_scroll = ScrollContainer.new()
	modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	modal_scroll.follow_focus = true
	margin.add_child(modal_scroll)
	_pinned = null
	modal_scroll.add_child(stack)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_stack = stack
	stack.minimum_size_changed.connect(func(): _layout_card.call_deferred())
	# One primary (white) action per card, whichever builder adds the buttons.
	stack.child_order_changed.connect(func(): _single_primary.call_deferred(stack))
	var heading_label := _label(title, UiTokens.CARD_TITLE_SIZE)
	heading_label.add_theme_font_override("font", title_font)
	heading_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading_label.custom_minimum_size.x = 550
	stack.add_child(heading_label)
	_card_title = heading_label
	var paragraph := _label(body, 20)
	paragraph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	paragraph.add_theme_color_override("font_color", MUTED)
	paragraph.custom_minimum_size.x = 550
	# A card with only its title (pause, save) leaves no empty line under it.
	paragraph.visible = not body.is_empty()
	stack.add_child(paragraph)
	_layout_card.call_deferred()
	return stack

## Keeps `control` under the open card's rows, on screen while they scroll.
func pin_below(control: Control) -> void:
	var margin := modal_scroll.get_parent()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.remove_child(modal_scroll)
	margin.add_child(column)
	column.add_child(modal_scroll)
	column.add_child(control)
	_pinned = control
	_layout_card.call_deferred()

func _single_primary(stack: Variant) -> void:
	if is_instance_valid(stack) and stack.is_inside_tree(): Actions.single_primary(stack)

## The lobby's envelope: the chapter's letter, when the chapter has one (else null).
## `open` runs on a tap (it calls show_letter). A letter `readable` is false for
## (ChapterUnlocks.letter_open) is greyed and faded, and a tap does nothing.
func letter_button(chapter_key: String, open: Callable, readable: bool) -> Button:
	if Registry.letter(chapter_key).is_empty(): return null
	var envelope := Button.new()
	envelope.name = "ChapterLetter"
	envelope.focus_mode = Control.FOCUS_ALL
	envelope.accessibility_name = "Chapter letter"
	envelope.tooltip_text = "Chapter letter"
	envelope.custom_minimum_size = Vector2(LETTER_BUTTON_SIDE, LETTER_BUTTON_SIDE)
	envelope.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ControlTheme.secondary(envelope)
	envelope.icon = ENVELOPE_ICON
	envelope.expand_icon = true
	envelope.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	envelope.add_theme_constant_override("icon_max_width", int(LETTER_ICON_SIDE))
	# The secondary style's padding is for words; the envelope gets the square's room (as the back arrow).
	var room := (LETTER_BUTTON_SIDE - LETTER_ICON_SIDE) / 2.0
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		if envelope.has_theme_stylebox_override(state):
			var style := envelope.get_theme_stylebox(state).duplicate() as StyleBox
			envelope.add_theme_stylebox_override(state, ControlTheme.padded(style, room, room))
	if readable: envelope.pressed.connect(open)
	else:
		envelope.disabled = true
		ChapterArt.fade_locked(envelope)
	ButtonTicks.quiet(envelope)
	return envelope

## The chapter's letter over the dimmed world; Back runs `back`. `names` (a
## friends room's) is {"to": the player's name, "from": the friend's name}: the
## greeting and address say "To <to>" (a story letter keeps its own) and the friend signs under the sign-off.
## A missing name leaves the letter's own words. "called": what it calls the pips (services/cast_names.gd called()).
func show_letter(title: String, chapter_key: String, back: Callable, names: Dictionary = {}) -> void:
	var letter := LetterView.new()
	show_card_layer(letter)
	letter.configure(title, with_names(Registry.letter(chapter_key), names), title_font, bool(settings.get("reduced_motion", false)), button_for("back", back))

## A letter with the player's and the friend's names written in (see show_letter).
static func with_names(letter: Dictionary, names: Dictionary) -> Dictionary:
	# Before any player's name goes in, which is never read for placeholders.
	var out: Dictionary = CastNames.fill_all(letter, names.get("called", CastNames.called())).duplicate()
	var to := str(names.get("to", "")).strip_edges()
	var from := str(names.get("from", "")).strip_edges()
	if not to.is_empty():
		out.greeting = PlayerCopy.LETTER_GREETING_NAMED % to
		# A story letter's envelope is in its writer's words, with the names already in it.
		if not out.has("to"): out.to = PlayerCopy.LETTER_TO_NAMED % to
	# A story letter is signed by who wrote it; only one from "the other pip" takes the friend's name.
	if not from.is_empty() and out.get("friend_signs", true): out.from = from
	return out

## A whole-screen card of its own (a chapter's letter, presentation/letter/
## letter_view.gd) over the dimmed world, in place of the plain card.
func show_card_layer(layer: Control) -> void:
	_open_overlay()
	modal_scroll = null
	modal_stack = null
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(layer)

## The panel look every card shares.
func card_style() -> StyleBoxFlat:
	return ControlTheme.card_surface(false)

## True while a card dims the world behind it (_open_overlay): the overlay shows
## with its shade. An ending scene clears the shade from the overlay, so it never covers.
func covering() -> bool:
	return visible and is_instance_valid(overlay) and overlay.visible and is_instance_valid(modal_shade) and modal_shade.get_parent() == overlay and not modal_shade.is_queued_for_deletion()

## The overlay changed: once this frame's changes settle, tell listeners if covering() did.
func _note_cover() -> void:
	if _cover_due: return
	_cover_due = true
	_settle_cover.call_deferred()

func _settle_cover() -> void:
	_cover_due = false
	if covering() == _covered: return
	_covered = not _covered
	cover_changed.emit()

## Clears the overlay for a card: the HUD hides and the world dims behind it.
func _open_overlay() -> void:
	stick.release()
	hud.visible = false
	for child in overlay.get_children():
		overlay.remove_child(child)
		child.queue_free()
	overlay.visible = true
	modal_shade = ColorRect.new()
	modal_shade.color = UiTokens.CARD_DIM
	modal_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Controls respect display cutouts; the dimming backdrop covers the whole
	# world, including those insets. Otherwise a bright side strip remains.
	SafeArea.bleed(modal_shade)
	overlay.add_child(modal_shade)

## Report or block on the current card: the shared flag button (kit/icons.gd)
## at the card's top right, beside its title. Returns the button.
func card_report(action: Callable) -> Button:
	var flag := Icons.report_button(action, PlayerCopy.REPORT_OR_BLOCK)
	flag.name = "CardReport"
	flag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_card_title_line().add_child(flag)
	return flag

## Picture mode, on the pause card's top line beside its title (kit/icons.gd).
func card_picture(action: Callable) -> Button:
	var square := Icons.tab_button(Icons.CAMERA, action, PlayerCopy.PICTURE_TAKE)
	square.name = "CardPicture"
	square.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_card_title_line().add_child(square)
	return square

## The current card's way home, in place of a Back row: the Home square
## (kit/home_square.gd) at its top left, beside its title. `action` is what
## Back did; Android Back and Escape still do it. Returns the button.
func card_home(action: Callable) -> Button:
	var square := HomeSquare.make(action, Vector2(CARD_HOME_SIDE, CARD_HOME_SIDE))
	square.name = "CardHome"
	square.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var line := _card_title_line()
	line.add_child(square)
	line.move_child(square, 0)
	return square

## The card's Back square, first on its title line (before Home, which card_home puts before the title):
## the same size and coral look as the Home square. `label` names it for screen readers.
func card_back(action: Callable, label: String) -> Button:
	var square := HomeSquare.make_back(action, Vector2(CARD_HOME_SIDE, CARD_HOME_SIDE), label)
	square.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var line := _card_title_line()
	line.add_child(square)
	line.move_child(square, 0)
	return square

## Centres the card's title on the full card width: an invisible spacer right after the title stands
## in for the squares on the left (their widths and gaps), so the title's middle is the card's middle
## and a square on the right stays at the card's edge.
## Called last, once the squares and any Report flag are in place. Narrow cards wrap the title in the room left between them.
func centre_card_title() -> void:
	if not is_instance_valid(modal_stack) or _card_title == null: return
	var line := modal_stack.get_node_or_null("CardTitleLine") as HBoxContainer
	if line == null: return
	var gap := float(line.get_theme_constant("separation"))
	var spacer := line.get_node_or_null("CardTitleSpacer") as Control
	if spacer == null:
		spacer = Control.new()
		spacer.name = "CardTitleSpacer"
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(spacer)
	line.move_child(spacer, _card_title.get_index() + 1)
	# Each child before the title costs its width and a gap; each one after it costs a gap and its width.
	var left := 0.0
	var right := 0.0
	var past_title := false
	for child: Node in line.get_children():
		if child == spacer: continue
		if child == _card_title:
			past_title = true
			continue
		var item := child as Control
		if item == null or not item.visible: continue
		var width := item.get_combined_minimum_size().x
		if past_title: right += gap + width
		else: left += width + gap
	spacer.custom_minimum_size.x = maxf(0.0, left - right - gap)
	# An empty spacer would still cost its gap, pushing a right square off the edge.
	spacer.visible = left - right >= gap
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

## The current card's top line: its title, with Home before it and Report after.
func _card_title_line() -> HBoxContainer:
	var line := modal_stack.get_node_or_null("CardTitleLine") as HBoxContainer
	if line != null: return line
	line = HBoxContainer.new()
	line.name = "CardTitleLine"
	line.add_theme_constant_override("separation", 12)
	modal_stack.add_child(line)
	modal_stack.move_child(line, 0)
	_card_title.reparent(line, false)
	_card_title.custom_minimum_size.x = 0
	_card_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return line

func _layout_card() -> void:
	if not is_instance_valid(modal_scroll) or not is_instance_valid(modal_stack): return
	# Long checkpoint lists scroll inside the card instead of pushing the
	# final button beyond the safe display area.
	var limit := maxf(120.0, ui.size.y - 84.0)
	if is_instance_valid(_pinned): limit -= _pinned.get_combined_minimum_size().y + 12.0
	var required := modal_stack.get_combined_minimum_size().y
	modal_scroll.custom_minimum_size = Vector2(566.0, minf(required, limit))

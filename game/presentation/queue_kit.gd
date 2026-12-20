extends RefCounted
## The queue's small shared pieces, drawn the same on Duels' queue card and Play with a friend's
## queue row (board queue v2): the level collage, the "N levels" chip, "Shortest wait" in words,
## the "In N of 5 queues" chip with its dots, and the Match found card. No heart anywhere.
## Words come from presentation/player_copy.gd QUEUE_*; pictures from chapter_art.gd and the
## thumbnail shelf; chips from the duel kit. Nothing here reads the server.
const Kit = preload("res://presentation/duels/duel_kit.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const ThumbnailShelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const Multi = preload("res://presentation/world_picker_multi.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const RoomChapterTitle = preload("res://services/room_chapter_title.gd")
const Registry = preload("res://services/chapter_registry.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const MODAL := "QueueMatchModal"

## The words for a refused join (the energy words are the flows' own): a pause, a full list, the
## server's own line (offline, a wait, busy) when there is one, or the plain failure.
static func join_refusal(code: String, limit: int, server_line: String = "") -> String:
	match code:
		"public_paused": return PlayerCopy.PUBLIC_PAUSED
		"queue_limit_reached": return PlayerCopy.QUEUE_FULL % limit
		"queue_full", "duels_busy": return PlayerCopy.QUEUE_SERVICE_FULL
		"terms_acceptance_required": return PlayerCopy.PUBLIC_RULES_FIRST
		"full_journey_required": return PlayerCopy.QUEUE_FULL_JOURNEY
		"chapter_not_open": return PlayerCopy.QUEUE_NOT_OPEN
		"public_duels_off": return PlayerCopy.PUBLIC_TURN_ON_FIRST
		"chapter_creation_disabled": return PlayerCopy.DUELS_CHAPTER_CLOSED
		"give_up_capped": return PlayerCopy.GIVE_UP_CAPPED
	return server_line if not server_line.is_empty() else PlayerCopy.QUEUE_FAILED

## The words for a refused Leave: a match being made right now, or the plain failure.
static func leave_refusal(code: String) -> String:
	return PlayerCopy.QUEUE_MATCHING if code == "queue_matching" else PlayerCopy.QUEUE_FAILED

## "about 3 min", "under a minute", "over an hour", or three quiet dots while no wait is known yet.
static func wait_text(wait_s: int) -> String:
	if wait_s < 0: return PlayerCopy.QUEUE_WAIT_NONE
	if wait_s < 60: return PlayerCopy.QUEUE_WAIT_SHORT
	if wait_s > 3540: return PlayerCopy.QUEUE_WAIT_HOUR
	return PlayerCopy.QUEUE_WAIT_MIN % maxi(1, int(ceil(wait_s / 60.0)))

## Every text a wait slot can ever show, the widest digits included, so a slot reserves its room once and
## nothing around it moves when the estimate arrives or changes. `wrap` is the line the value sits in ("%s" alone for none).
static func wait_samples(wrap: String = "%s") -> Array[String]:
	var found: Array[String] = [wrap % PlayerCopy.QUEUE_WAIT_NONE, wrap % PlayerCopy.QUEUE_WAIT_SHORT, wrap % PlayerCopy.QUEUE_WAIT_HOUR]
	for tens: int in range(1, 6):
		for ones: int in range(10): found.append(wrap % (PlayerCopy.QUEUE_WAIT_MIN % (tens * 10 + ones)))
	return found

## `label` (already in the tree, so its own font and size count) never changes width: it keeps the room of the
## widest of `samples` (at least) and ends in an ellipsis rather than pushing what sits beside it.
static func reserve(label: Label, samples: Array) -> Label:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	var widest := 0.0
	for sample: Variant in samples: widest = maxf(widest, font.get_string_size(str(sample), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.custom_minimum_size.x = ceilf(widest) + 2.0
	return label

static func levels_text(count: int) -> String:
	return PlayerCopy.QUEUE_LEVELS_ONE if count == 1 else PlayerCopy.QUEUE_LEVELS % count

static func title_of(key: String) -> String:
	return RoomChapterTitle.title(key, str(Registry.descriptor(key).get("title", key)))

## The levels' pictures in one frame: one fills it, two sit side by side, three or more make a 2 by 2 of the first four.
static func collage(levels: Array, frame_size: Vector2, radius: int = 12) -> Control:
	var shown: Array = levels.slice(0, 4)
	if shown.size() <= 1: return Kit.picture(str(shown[0]) if not shown.is_empty() else "", frame_size, radius)
	var box := PanelContainer.new()
	box.name = "QueueCollage"
	box.custom_minimum_size = frame_size
	box.clip_contents = true
	box.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", ThemeRules.rounded(Color("0d2a27"), radius))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(grid)
	var cell := Vector2(frame_size.x / 2.0 - 1.0, frame_size.y / (2.0 if shown.size() > 2 else 1.0) - 1.0)
	for key: Variant in shown:
		var one := ChapterArt.picture_frame(cell, 0)
		one.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ThumbnailShelf.fill(one.get_child(0) as TextureRect, Thumbnails.path(str(key)))
		grid.add_child(one)
	return box

## "In 2 of 5 queues" with its dots, one small pill (beside Your duels).
static func count_chip(held: int, limit: int, known: bool = true) -> Control:
	var chip := PanelContainer.new()
	chip.name = "QueueCountChip"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(Color("204d47"), 14, Kit.PANEL_EDGE), 10.0, 3.0))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	chip.add_child(line)
	if known: line.add_child(Multi.dots(held, limit, 8.0))
	var label := Kit.text(PlayerCopy.QUEUE_COUNT % [held, limit] if known else PlayerCopy.QUEUE_COUNT_UNKNOWN, 15, UiTokens.CREAM, true)
	label.name = "QueueCountLabel"
	line.add_child(label)
	return chip

## A paused queue's or a waiting one's status chip for a row: "Wait: about 4 min", or "On hold".
static func status_text(entry: Dictionary) -> String:
	if entry.state == "paused": return PlayerCopy.QUEUE_HOLD_SHORT
	return PlayerCopy.QUEUE_WAIT_LINE % wait_text(int(entry.wait_s))

## Every status a row's chip can show (see `reserve`).
static func status_samples() -> Array[String]:
	var found := wait_samples(PlayerCopy.QUEUE_WAIT_LINE)
	found.append(PlayerCopy.QUEUE_HOLD_SHORT)
	return found

## Every "N levels" a row's chip can show (a queue holds at most 64 levels).
static func levels_samples() -> Array[String]:
	var found: Array[String] = [PlayerCopy.QUEUE_LEVELS_ONE]
	for count: int in range(10, 65): found.append(PlayerCopy.QUEUE_LEVELS % count)
	return found

## The Match found card over `root`: the level's picture, who you got, Accept and Later, and how long
## it stays open. `who`: "You and Maya"; `looks`: the pips beside it (a Control or null).
## Accept calls `play`, Later (and Back) call `later`; both close the card. Returns the modal.
static func match_card(root: Control, entry: Dictionary, who: String, pips: Control, play: Callable, later: Callable) -> Control:
	var level := str(entry.match.get("level", ""))
	if level.is_empty() and not entry.levels.is_empty(): level = str(entry.levels[0])
	var modal: Control = InGameModal.open(root, MODAL, PlayerCopy.QUEUE_MATCH_TITLE)
	modal.widen(560.0)
	var picture := Kit.picture(level, Vector2(0, 150), 14)
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture.name = "MatchPicture"
	var name_label := Kit.text(title_of(level), 24, UiTokens.CREAM, true)
	Kit.on_picture(picture, name_label, Vector2(12, 104))
	modal.content.add_child(picture)
	var row := Kit.panel("MatchWith", Kit.LANE_FILL, Kit.PANEL_EDGE, 12, 10.0)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	row.add_child(line)
	if pips != null: line.add_child(pips)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.add_child(Kit.text(who, 21, UiTokens.CREAM, true))
	words.add_child(Kit.text(PlayerCopy.QUEUE_MATCH_BOTH, 16, UiTokens.SOFT))
	line.add_child(words)
	modal.content.add_child(row)
	modal.content.move_child(row, picture.get_index() + 1)
	var go: Button = modal.add_actions(PlayerCopy.QUEUE_MATCH_PLAY, func() -> void:
		modal.close(false)
		play.call(), PlayerCopy.QUEUE_MATCH_LATER)
	# Later is the quiet Cancel beside the cream Play.
	var later_button := modal.find_child("ModalCancel", true, false) as Button
	if later_button != null:
		later_button.pressed.connect(func() -> void: later.call())
	modal.label(PlayerCopy.QUEUE_MATCH_STAYS, 16).add_theme_color_override("font_color", UiTokens.SOFT)
	go.name = "MatchPlay"
	return modal

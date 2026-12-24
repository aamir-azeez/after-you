extends Node
## The display name prompt (layout A): the in-game modal with the player's pip
## beside the field. The pip is the player's own, live (presentation/kit/
## pip_avatar.gd): drag to spin it, hold to squeeze it. A name tag above it
## shows what others will see as the choice changes.
##
## Three choices, all on one card:
## - type a name (1 to 18 characters; the counter and the error line say what
##   the rules want; services/display_names.gd);
## - "Keep me anonymous": others see the anonymous name made from the player id;
## - "Use my Play Games name" / "Use my Game Center name": shown while the
##   platform can give the name (signed in, being checked, or one sign-in sheet
##   away). The name is read from the platform only when this row is picked
##   (signing in first if needed, "Getting your name…" meanwhile), then copied
##   once through the same rules.
##
## The platform row follows the platform while the card is open: an offer that
## arrives after the card opened adds the row under the anonymous one, and losing
## it takes the row away (a platform choice falls back to the typed name, which
## may be empty). A name read from one account is dropped the same way once that
## account signs out or another signs in. Neither moves focus; a row change that
## lands while a finger is down on the card waits for the release, so that tap
## still counts.
##
## The prompt keeps no state of its own beyond the open card. `context`:
##   edit (bool): opened from Friends to change the name (its own title);
##   own (Dictionary): DisplayNames.own() for this player;
##   anonymous (String): this player's anonymous name;
##   platform (Callable () -> String, or String): the platform row's label now,
##     or "" for none; asked when the card opens and on every platform_changed;
##   platform_changed (Signal, optional): the platform's state changed. The card
##     listens only while it is open (the connection goes with it);
##   platform_account (Callable () -> String, optional): the signed-in account's
##     key, "" for none; asked when a name is read and on every platform_changed;
##   read_platform (Callable () -> {"ok", "name"}): awaited when that row is picked;
##   save (Callable (choice, name) -> {"closed": bool, "code": String, optional "text": String}): awaited on Save;
##   reduced_motion (bool), haptic (Callable, optional): the pip's grab tick;
##   dismissed (Callable, optional): called when the card closes with nothing saved;
##   price (Dictionary, optional): {price, balance, shown, next} while the shop is
##     on. As pollen board 6 draws it, a change to another name then says its
##     price on Save ("Save · [grain] 1,000") and in the line under the
##     field, with the balance under the choices; while the balance is short Save
##     waits ("Save · [grain] 1,000 · 400 more needed") and a "Get Pollen" link
##     shows under it. A free change followed by a paid one (`next`, what the
##     change after it costs, above 0) says "Save · free this time". Staying
##     anonymous and keeping the name are free. `shown` false (a build that shows
##     no price, services/pollen_surfaces.gd) names no price: a change that would
##     cost waits, with a line that the free change is used, and no link;
##   tag (Dictionary, optional): {have, cost, name_cost} while names cost a name
##     tag (services/items.gd) in place of Pollen (`name_cost`: a display name
##     changed alone on the names page): a change that costs one paints Save
##     as the item button (presentation/item_button.gd), greyed offline; with none
##     held it says "Get a name tag" and its tap calls get_tag;
##   get_tag (Callable (names: Array), optional): the card closes and the buy card
##     opens; `names` is what was typed, [name, the names page's display name or ""];
##   draft (Array, optional): those names, put back in the fields;
##   get_pollen (Callable (opener: Control), optional): the link's tap (the flow
##     opens the short of Pollen card, board 5b); without it there is no link;
##   username (bool, optional): the username mode (services/usernames.gd): the
##     same card with no anonymous or platform row, the username rules and words,
##     and the friend code the name makes under the field. `own` then holds the
##     current username as a typed name, a change of capitals alone is free, and
##     `alias` (String, optional) is the player's own short name, which they may
##     take although the game keeps it. Saving needs the server (save answers
##     whether the name was free). set_suggestion fills an empty field later.
##   two_names (bool, optional, with username): the names page. A display name
##     field sits above the username, both are asked, and the username fills in
##     from the name until the player writes in it (never one they already
##     have). `own.display` is the display name held ("" for none), set_held
##     brings what the server holds, save is awaited as save(choice, username,
##     display_name), and `price` also has {name_price, name_next} for a
##     display name changed alone.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const DisplayNames = preload("res://services/display_names.gd")
const Usernames = preload("res://services/usernames.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const KeyboardLift = preload("res://presentation/kit/keyboard_lift.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const PollenMark = preload("res://presentation/kit/pollen_mark.gd")
const NUNITO = preload("res://assets/fonts/nunito.ttf")
## The tag above the pip: the world badge's cream and ink (kit/badges.gd).
const TAG_FILL := Color("e9edd6")
const TAG_INK := Color("102133")
const MUTED := Color("afc6be")
const ERROR := Color("f2b8ae")
const WIDTH := 860.0
const PIP_SIZE := Vector2(180, 236)
## Save's words beside the grain, on the cream main button.
const SAVE_SIZE := 20
## The quiet lines' size: on the names page larger, to read on a phone.
const SMALL_SIZE := 15
const NAMES_SMALL_SIZE := 20

var modal: Control
var field: LineEdit
var tag: Label
var tag_bubble: Control
## The username card's empty bubble: typing dots ".", "..", "..." in calm steps (still "..." under reduced motion).
const DOTS_STEP := 0.4
var _dots := 3
var _dotting := false
var _dots_timer: Timer
var preview: Control
var save_button: Button
var anonymous_row: Button
var platform_row: Button
var _counter: Label
var _error: Label
## The username field is showing a character the rules do not allow (red border).
var _field_bad := false
## The field text the last text_changed announced (see _typed).
var _announced := ""
var _platform_note: Label
## The username mode's friend code line under the field.
var _code_line: Label
## The price line under the field, the balance line under the choices, and the
## Get Pollen link under Save (pollen board 6).
var _price_note: RichTextLabel
var _have_line: HBoxContainer
var _have_label: Label
var get_pollen_link: LinkButton
## What Save's content shows ([amount, short, ink]), so a keystroke that changes nothing rebuilds nothing.
var _save_shown: Array = []
## The rows' column, and the platform row's label as shown ("" for none).
var _column: VBoxContainer
var _platform_label := ""
## A platform change held back until the pressed button is let go, and whether
## a sign-out came while it waited.
var _platform_waiting := false
var _platform_held: BaseButton = null
var _platform_pending := ""
var _platform_drop_pending := false
var _context: Dictionary = {}
var _choice := "typed"
var _platform_name := ""
## The account `_platform_name` was read from ("" when it came from the saved choice).
var _platform_account := ""
var _busy := false
var _saved := false
## Whether the player has typed in the field, and whether the keyboard waits for the suggestion.
var _edited := false
const ItemButton = preload("res://presentation/item_button.gd")
const Items = preload("res://services/items.gd")
const Connectivity = preload("res://services/connectivity.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
var _awaiting_suggestion := false
## The names page's display name field with its own line (error, counter), and whether the player has written in it.
var name_field: LineEdit
var _name_error: Label
var _name_counter: Label
var _name_edited := false
var _name_announced := ""
const SUGGESTION_WAIT := 1.5

## Opens the prompt over `parent` and returns the modal (InGameModal).
static func open(parent: Control, context: Dictionary, opener: Control = null) -> Control:
	var prompt: Node = LazyScripts.fetch("res://presentation/display_name_prompt.gd").new()
	prompt.name = "DisplayNamePrompt"
	prompt._context = context
	var named := bool(context.get("username", false))
	var two := named and bool(context.get("two_names", false))
	var heading := (PlayerCopy.DISPLAY_NAME_EDIT_TITLE if two else PlayerCopy.USERNAME_EDIT_TITLE if named else PlayerCopy.DISPLAY_NAME_EDIT_TITLE) if context.get("edit", false) else (PlayerCopy.USERNAME_ASK if named else PlayerCopy.DISPLAY_NAME_ASK)
	var modal: Control = InGameModal.open(parent, "DisplayNameModal", heading, PlayerCopy.NAMES_ASK_NOTE if two else PlayerCopy.USERNAME_ASK_NOTE if named else PlayerCopy.DISPLAY_NAME_ASK_NOTE, opener)
	modal.add_child(prompt)
	prompt._build(modal)
	return modal

## The choice as it stands: typed, anonymous or platform.
func choice() -> String:
	return _choice

func _build(card: Control) -> void:
	modal = card
	modal.widen(WIDTH)
	var body := HBoxContainer.new()
	body.name = "DisplayNameBody"
	body.add_theme_constant_override("separation", 22)
	modal.content.add_child(body)
	var art := VBoxContainer.new()
	# The preview frames the pip with room above its leaf; the tag sits into it.
	art.add_theme_constant_override("separation", -26)
	art.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(art)
	art.add_child(_tag())
	# The player's own pip, live.
	preview = PipAvatar.new(bool(_context.get("reduced_motion", false)), PipAvatar.PEACH, PIP_SIZE, false, true)
	preview.smooth = true
	preview.name = "DisplayNamePip"
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var haptic: Variant = _context.get("haptic")
	if haptic is Callable and haptic.is_valid(): preview.turn.grabbed.connect(haptic)
	art.add_child(preview)
	_column = VBoxContainer.new()
	var column := _column
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(column)
	if _two_names():
		# Tighter, so each label and line sits with its field.
		column.add_theme_constant_override("separation", 6)
		if modal.subtitle_label != null: modal.subtitle_label.add_theme_font_size_override("font_size", NAMES_SMALL_SIZE)
		_add_name_field(column)
		_field_label(column, "DisplayNameUsernameLabel", PlayerCopy.USERNAME_FIELD)
	column.add_child(_field())
	var under := HBoxContainer.new()
	under.add_theme_constant_override("separation", 12)
	column.add_child(under)
	_error = _small("", ERROR, under)
	_error.name = "DisplayNameError"
	_error.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# The price line shares the error's place, under the field beside the counter; an error wins.
	_price_note = RichTextLabel.new()
	_price_note.name = "DisplayNamePrice"
	_price_note.bbcode_enabled = true
	_price_note.fit_content = true
	_price_note.scroll_active = false
	_price_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_price_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_price_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_price_note.add_theme_font_size_override("normal_font_size", _small_size())
	_price_note.add_theme_font_size_override("bold_font_size", _small_size())
	_price_note.add_theme_font_override("bold_font", ShopKit.bold_font())
	_price_note.add_theme_color_override("default_color", MUTED)
	_price_note.visible = false
	under.add_child(_price_note)
	_counter = _small("", MUTED, under)
	_counter.name = "DisplayNameCounter"
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Its counter shows under it above the on screen keyboard too.
	KeyboardLift.attach(field, field.placeholder_text if _two_names() else modal.title_label.text, _counter)
	if _username_mode():
		_code_line = _small("", MUTED, column)
		_code_line.name = "UsernameCode"
	else:
		anonymous_row = _row(column, "DisplayNameAnonymous", PlayerCopy.DISPLAY_NAME_ANONYMOUS, PlayerCopy.DISPLAY_NAME_ANONYMOUS_NOTE % str(_context.get("anonymous", "")))
		anonymous_row.pressed.connect(_pick.bind("anonymous"))
		var platform_label := _platform_now()
		if not platform_label.is_empty(): _add_platform(platform_label)
		var follow: Variant = _context.get("platform_changed")
		# A method of this node, not a lambda: the connection is dropped when the card is freed.
		if follow is Signal and not (follow as Signal).is_null(): (follow as Signal).connect(_platform_changed)
	# "[grain] You have 24,000. Keeping me anonymous is always free."
	_have_line = HBoxContainer.new()
	_have_line.name = "DisplayNameHave"
	_have_line.add_theme_constant_override("separation", 8)
	_have_line.visible = false
	column.add_child(_have_line)
	_have_line.add_child(PollenMark.beside(15))
	_have_label = _small("", MUTED, _have_line)
	_have_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_have_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button = modal.add_actions(PlayerCopy.DISPLAY_NAME_SAVE, _save, PlayerCopy.DISPLAY_NAME_NOT_NOW if not _context.get("edit", false) else PlayerCopy.DISPLAY_NAME_CANCEL)
	_add_get_pollen()
	var dismissed: Variant = _context.get("dismissed")
	if dismissed is Callable and dismissed.is_valid(): modal.closed.connect(func() -> void: if not _saved: dismissed.call())
	save_button.name = "DisplayNameSave"
	var cancel: Button = modal.find_child("ModalCancel", true, false)
	# Nothing is lost by closing, so the way out is quiet, not the coral warning.
	if cancel != null: ThemeRules.secondary(cancel)
	var own: Dictionary = _context.get("own", {})
	match str(own.get("choice", "")):
		"anonymous": _choice = "anonymous"
		"platform":
			if platform_row != null and not str(own.get("name", "")).is_empty():
				_platform_name = str(own.name)
				_choice = "platform"
			else:
				field.text = str(own.get("name", ""))
		_: field.text = str(own.get("name", ""))
	var draft: Array = _context.get("draft", [])
	if not draft.is_empty():
		field.text = str(draft[0])
		_choice = "typed"
		_edited = true
	# Also when a tag cost arrives later (set_tag).
	Connectivity.shared().changed.connect(_connection_changed)
	field.caret_column = field.text.length()
	_announced = field.text
	if _two_names():
		_name_edited = not draft.is_empty() and not str(draft[1]).is_empty()
		_fill_name(str(draft[1]) if _name_edited else str(own.get("display", "")))
		_follow_name()
	_show()
	if _two_names():
		if _context.get("edit", false): return
		# The keyboard waits for what the server holds, as on the username card.
		if str(own.get("name", "")).is_empty():
			_awaiting_suggestion = true
			get_tree().create_timer(SUGGESTION_WAIT).timeout.connect(settle)
		else: _first_empty().grab_focus.call_deferred()
		return
	if _choice == "typed" and not _context.get("edit", false):
		# A username card waits for its suggestion before the keyboard opens: text put in
		# under a live keyboard leaves the keyboard's own copy stale, and the next
		# backspace wipes or restores the whole name (0.9.1).
		if _username_mode() and field.text.is_empty():
			_awaiting_suggestion = true
			get_tree().create_timer(SUGGESTION_WAIT).timeout.connect(settle)
		else: field.grab_focus.call_deferred()

func _tag() -> Control:
	var holder := PanelContainer.new()
	holder.name = "DisplayNameTag"
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var style := ThemeRules.rounded(TAG_FILL, 20, TAG_INK)
	style.set_border_width_all(2)
	holder.add_theme_stylebox_override("panel", ThemeRules.padded(style, 16.0, 4.0))
	var bubble := VBoxContainer.new()
	bubble.name = "DisplayNameTagBubble"
	bubble.add_theme_constant_override("separation", -2)
	bubble.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bubble.z_index = 1
	tag = Label.new()
	tag.name = "DisplayNameTagText"
	tag.add_theme_font_override("font", NUNITO)
	tag.add_theme_font_size_override("font_size", 22)
	tag.add_theme_color_override("font_color", TAG_INK)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(tag)
	_dots_timer = Timer.new()
	_dots_timer.name = "DisplayNameDots"
	_dots_timer.wait_time = DOTS_STEP
	_dots_timer.timeout.connect(_next_dots)
	bubble.add_child(_dots_timer)
	bubble.add_child(holder)
	var tail := Tail.new()
	tail.custom_minimum_size = Vector2(22, 12)
	tail.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bubble.add_child(tail)
	tag_bubble = bubble
	return bubble

func _field() -> LineEdit:
	field = _box("DisplayNameField", PlayerCopy.USERNAME_FIELD if _username_mode() else PlayerCopy.DISPLAY_NAME_FIELD, _max_length())
	_paint_field()
	field.text_changed.connect(_typed)
	field.focus_entered.connect(func() -> void:
		if _choice != "typed" and not _busy:
			_choice = "typed"
			_show())
	field.text_submitted.connect(func(_text: String) -> void: _save())
	# Above the on screen keyboard the field shows large under the card's question (on the names page, under its own word).
	KeyboardLift.attach(field, field.placeholder_text if _two_names() else modal.title_label.text)
	return field

## A name field in the card's look.
func _box(node_name: String, words: String, longest: int) -> LineEdit:
	var made := LineEdit.new()
	made.name = node_name
	made.placeholder_text = words
	made.max_length = longest + 4
	made.custom_minimum_size.y = 54
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.caret_blink = true
	made.accessibility_name = words
	made.add_theme_color_override("font_color", ThemeRules.CREAM)
	made.add_theme_color_override("caret_color", ThemeRules.CREAM)
	made.add_theme_color_override("font_placeholder_color", Color("7f9a92"))
	made.add_theme_font_size_override("font_size", 22)
	# Each caller gives its own title and counter with a second attach.
	KeyboardLift.attach(made)
	return made

# --- The names page -----------------------------------------------------------

func _two_names() -> bool:
	return _username_mode() and bool(_context.get("two_names", false))

## The display name field over the username, with its error and counter line.
func _add_name_field(column: VBoxContainer) -> void:
	name_field = _box("DisplayNameShownField", PlayerCopy.DISPLAY_NAME_FIELD, DisplayNames.MAX_LENGTH)
	_paint(name_field, false)
	_field_label(column, "DisplayNameShownLabel", PlayerCopy.DISPLAY_NAME_FIELD)
	column.add_child(name_field)
	var under := HBoxContainer.new()
	under.add_theme_constant_override("separation", 12)
	column.add_child(under)
	_name_error = _small("", ERROR, under)
	_name_error.name = "DisplayNameShownError"
	_name_error.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_counter = _small("", MUTED, under)
	_name_counter.name = "DisplayNameShownCounter"
	name_field.text_changed.connect(_name_typed)
	# Return goes on to the username with the keyboard still up.
	name_field.text_submitted.connect(func(_text: String) -> void: _to_username.call_deferred())
	KeyboardLift.attach(name_field, "", _name_counter)

## The word over a field on the names page: once both are filled, nothing else says which is which.
func _field_label(column: VBoxContainer, node_name: String, words: String) -> void:
	_small(words, ThemeRules.CREAM, column).name = node_name

func _small_size() -> int:
	return NAMES_SMALL_SIZE if _two_names() else SMALL_SIZE

func _to_username() -> void:
	if not is_instance_valid(field) or not field.is_inside_tree(): return
	field.grab_focus()
	field.edit()

func _first_empty() -> LineEdit:
	return name_field if name_field.text.is_empty() else field

func _name_typed(text: String) -> void:
	if text == _name_announced: return
	_name_announced = text
	_name_edited = true
	_name_error.text = ""
	_follow_name()
	_show()

## The username fills in from the name, for a player with none who has not written in it.
func _follow_name() -> void:
	if _edited or field.has_focus() or not str((_context.get("own", {}) as Dictionary).get("name", "")).is_empty(): return
	var made := Usernames.from_name(DisplayNames.clean(name_field.text))
	if made == field.text: return
	_fill(made)
	_error.text = ""

## Text put in a field by the card, which the field's next re-announce must not count as typing.
func _fill(text: String) -> void:
	field.text = text
	field.caret_column = text.length()
	_announced = text

func _fill_name(text: String) -> void:
	name_field.text = text
	name_field.caret_column = text.length()
	_name_announced = text

## What the server holds, read after the card opened ("" for none). It fills only
## fields the player has not written in and is not writing in.
func set_held(username: String, display: String) -> void:
	if not _two_names(): return
	var own: Dictionary = (_context.get("own", {}) as Dictionary).duplicate()
	if not username.is_empty(): own.name = username
	if not display.is_empty(): own.display = display
	_context.own = own
	if _busy: return
	if not display.is_empty() and not _name_edited and not name_field.has_focus(): _fill_name(display)
	if not username.is_empty() and not _edited and not field.has_focus(): _fill(username)
	_follow_name()
	_show()

## What a Save of `username` and `display` costs: [cost, own, name], the name it is measured against and the
## new one. `cost` is the context's `price` or `tag`: a new username is priced as one, its display name
## included; a display name changed alone is priced as a display name. The one place on the phone that
## chooses, as the server's renameCost (pollen/name-price.ts) does.
static func names_priced(cost: Dictionary, own: Dictionary, username: String, display: String) -> Array:
	if cost.is_empty() or display.is_empty() or is_change(own, "typed", username): return [cost, own, username]
	var alone := cost.duplicate()
	if cost.has("price"): alone.merge({"price": int(cost.get("name_price", 0)), "next": int(cost.get("name_next", -1))}, true)
	if cost.has("cost"): alone.cost = int(cost.get("name_cost", 0))
	return [alone, {"choice": "typed", "name": str(own.get("display", ""))}, display]

## [cost, own, choice, name] for the card as it stands, in Pollen ("price") or name tags ("tag").
func _priced(in_what: String = "price") -> Array:
	var cost: Dictionary = _context.get(in_what, {})
	var own: Dictionary = _context.get("own", {})
	if not _two_names(): return [cost, own, _choice, _chosen_name()]
	var made := names_priced(cost, own, _typed_name(), DisplayNames.clean(name_field.text))
	return [made[0], made[1], "typed", made[2]]

func _small(text: String, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", _small_size())
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

## One choice row: a radio dot, its title and a quiet note, as one button.
func _row(parent: Node, node_name: String, title: String, note: String) -> Button:
	var row := Button.new()
	row.name = node_name
	row.custom_minimum_size.y = 62
	row.focus_mode = Control.FOCUS_ALL
	row.accessibility_name = title
	parent.add_child(row)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 16
	line.offset_right = -16
	row.add_child(line)
	var dot := Dot.new()
	dot.name = "Dot"
	dot.custom_minimum_size = Vector2(28, 28)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(dot)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	var head := Label.new()
	head.name = "Title"
	head.text = title
	head.add_theme_font_size_override("font_size", 20)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(head)
	var small := _small(note, MUTED, words)
	small.name = "Note"
	small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row

# --- The platform row, following the platform ----------------------------------

## The platform row's label as the platform stands now ("" for none).
func _platform_now() -> String:
	var source: Variant = _context.get("platform", "")
	if source is Callable: return str((source as Callable).call()) if (source as Callable).is_valid() else ""
	return str(source)

func _platform_changed() -> void:
	_forget_other_account()
	set_platform(_platform_now())

func _account_now() -> String:
	var source: Variant = _context.get("platform_account")
	return str((source as Callable).call()) if source is Callable and (source as Callable).is_valid() else ""

## A name read from an account that is no longer the signed-in one goes at once
## (no rows move, so a press needs no wait); the row stays for the next read.
func _forget_other_account() -> void:
	if _platform_account.is_empty() or _platform_account == _account_now(): return
	_platform_account = ""
	_platform_name = ""
	if _choice == "platform": _choice = "typed"
	if _platform_note != null and not _busy: _platform_note.text = PlayerCopy.DISPLAY_NAME_PLATFORM_NOTE
	_show()

## Shows the platform row with `label`, or takes it away for "", in place under
## the anonymous row. Focus and the choice stay put; only a platform choice
## whose row goes falls back to the typed name. A change that lands while a
## finger is down on the card waits for its release: the rows shift, and the
## release would miss the button it pressed. A sign-out seen while it waits
## still drops the old account's name, even if a sign-in follows before the release.
func set_platform(label: String) -> void:
	if not is_instance_valid(modal): return
	if label == _platform_label and not _platform_waiting: return
	var held := TouchInput.held_button(modal)
	if held != null:
		if label.is_empty(): _platform_drop_pending = true
		_platform_pending = label
		_wait_for_release(held)
		return
	_stop_waiting()
	if _platform_drop_pending or label.is_empty(): _drop_platform()
	_platform_drop_pending = false
	if not label.is_empty():
		if platform_row == null: _add_platform(label)
		else:
			(platform_row.find_child("Title", true, false) as Label).text = label
			platform_row.accessibility_name = label
			_platform_label = label
	_show()
	modal.refresh_focus_order()

## The held button's release, or anything that ends its press without one
## (focus taken by another card, hidden, removed), applies the waiting change.
func _wait_for_release(held: BaseButton) -> void:
	if _platform_held == held: return
	_stop_waiting()
	_platform_held = held
	_platform_waiting = true
	for ended: Signal in [held.button_up, held.focus_exited, held.visibility_changed, held.tree_exiting]:
		ended.connect(_platform_released, CONNECT_DEFERRED)

func _stop_waiting() -> void:
	_platform_waiting = false
	var held := _platform_held
	_platform_held = null
	if not is_instance_valid(held): return
	for ended: Signal in [held.button_up, held.focus_exited, held.visibility_changed, held.tree_exiting]:
		if ended.is_connected(_platform_released): ended.disconnect(_platform_released)

func _platform_released() -> void:
	if _platform_waiting: set_platform(_platform_pending)

func _add_platform(label: String) -> void:
	platform_row = _row(_column, "DisplayNamePlatform", label, PlayerCopy.DISPLAY_NAME_PLATFORM_NOTE)
	_column.move_child(platform_row, anonymous_row.get_index() + 1)
	_platform_note = platform_row.find_child("Note", true, false)
	platform_row.pressed.connect(_pick_platform)
	_platform_label = label

func _drop_platform() -> void:
	if platform_row == null: return
	var row := platform_row
	if row.has_focus(): anonymous_row.grab_focus()
	# Out of the card now, so the focus order never reaches it again.
	_column.remove_child(row)
	row.queue_free()
	platform_row = null
	_platform_note = null
	_platform_label = ""
	# The account may be a different one when it signs in again.
	_platform_name = ""
	_platform_account = ""
	if _choice == "platform": _choice = "typed"

func _typed(text: String) -> void:
	# The field re-announces the text it already has (on a frame, or when it takes focus back after Save):
	# that is no edit, so a line that says why Save was refused stays.
	if text == _announced: return
	_announced = text
	_edited = true
	_choice = "typed"
	_error.text = ""
	if _username_mode() and not Usernames.characters_ok(field.text): _error.text = str(PlayerCopy.USERNAME_ERRORS.characters)
	_show()

## The field's border: red while a username holds a character the rules do not allow (Usernames.characters_ok).
func _paint_field() -> void:
	_paint(field, _field_bad)

func _paint(edit: LineEdit, bad: bool) -> void:
	for state: String in ["normal", "focus", "read_only"]:
		var edge := ERROR if bad else (ThemeRules.CREAM if state == "focus" else Color("4f776d"))
		var style := ThemeRules.rounded(Color("123533"), 12, edge)
		if state == "focus" or bad: style.set_border_width_all(2)
		edit.add_theme_stylebox_override(state, ThemeRules.padded(style, 16.0, 10.0))

func _pick(which: String) -> void:
	if _busy: return
	_choice = which
	_error.text = ""
	field.release_focus()
	_show()

## The platform name is read now, and only now; a failed read keeps the card
## as it was and says so under the row.
func _pick_platform() -> void:
	if _busy: return
	if not _platform_name.is_empty():
		_pick("platform")
		return
	var reader: Variant = _context.get("read_platform")
	if not reader is Callable or not reader.is_valid(): return
	_busy = true
	var row := platform_row
	_platform_note.text = PlayerCopy.DISPLAY_NAME_PLATFORM_READING
	var answer: Variant = await reader.call()
	if not is_inside_tree(): return
	_busy = false
	# Signed out while it read: the row is gone and the answer is dropped.
	if platform_row != row: return
	var name := DisplayNames.clean(str(answer.get("name", ""))) if answer is Dictionary and answer.get("ok", false) else ""
	if name.is_empty():
		_platform_note.text = PlayerCopy.DISPLAY_NAME_PLATFORM_FAILED
		return
	if not DisplayNames.problem(name).is_empty():
		# A gamer name the rules don't take goes into the field to edit.
		_platform_note.text = PlayerCopy.DISPLAY_NAME_PLATFORM_NOTE
		field.text = name.left(DisplayNames.MAX_LENGTH)
		_announced = field.text
		_choice = "typed"
		_error.text = str(PlayerCopy.DISPLAY_NAME_ERRORS.get(DisplayNames.problem(field.text), ""))
		_show()
		return
	_platform_name = name
	_platform_account = _account_now()
	_pick("platform")

## The tag, the rows, the counter and the field's look for the choice now.
func _show() -> void:
	if field != null:
		var bad := _username_mode() and not Usernames.characters_ok(field.text)
		if bad != _field_bad:
			_field_bad = bad
			_paint_field()
	var typed := _typed_name()
	_counter.text = PlayerCopy.DISPLAY_NAME_COUNTER % [typed.length(), _max_length()]
	_counter.add_theme_color_override("font_color", ERROR if typed.length() > _max_length() else MUTED)
	if _code_line != null:
		_code_line.text = PlayerCopy.USERNAME_CODE % Usernames.key(typed) if Usernames.shaped(typed) else ""
		# The tag shows what others will see: on the names page, the display name.
		var writing := DisplayNames.clean(name_field.text) if _two_names() else typed
		var said := writing if not writing.is_empty() else str((_context.get("own", {}) as Dictionary).get("display" if _two_names() else "name", ""))
		if _two_names():
			_name_counter.text = PlayerCopy.DISPLAY_NAME_COUNTER % [writing.length(), DisplayNames.MAX_LENGTH]
			_name_counter.add_theme_color_override("font_color", ERROR if writing.length() > DisplayNames.MAX_LENGTH else MUTED)
		_dots_wait(said.is_empty())
		if not said.is_empty(): tag.text = DisplayNames.short(said)
		tag.modulate.a = 0.6 if writing.is_empty() and not _dotting else 1.0
		_paint_tag()
		_show_price()
		return
	field.modulate.a = 1.0 if _choice == "typed" else 0.55
	_counter.modulate.a = field.modulate.a
	var anonymous := str(_context.get("anonymous", ""))
	match _choice:
		"anonymous": tag.text = anonymous
		"platform": tag.text = _platform_name
		_: tag.text = DisplayNames.short(typed) if not typed.is_empty() else anonymous
	tag.modulate.a = 0.6 if _choice == "typed" and typed.is_empty() else 1.0
	_paint_tag()
	if anonymous_row != null: _mark(anonymous_row, _choice == "anonymous")
	if platform_row != null:
		_mark(platform_row, _choice == "platform")
		if not _platform_name.is_empty() and not _busy: _platform_note.text = _platform_name
	_show_price()

## While the username box is empty the bubble shows typing dots instead of nothing; text takes it over at once.
func _dots_wait(waiting: bool) -> void:
	if waiting == _dotting: return
	_dotting = waiting
	if waiting:
		_dots = 3 if bool(_context.get("reduced_motion", false)) else 1
		tag.text = ".".repeat(_dots)
		# One width for every step, so the bubble does not breathe in and out.
		tag.custom_minimum_size.x = tag.get_theme_font("font").get_string_size("...", HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 8.0
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		# A thin outline in the ink fattens the dots so they read at the tag's size without changing its height.
		tag.add_theme_color_override("font_outline_color", TAG_INK)
		tag.add_theme_constant_override("outline_size", 3)
		if not bool(_context.get("reduced_motion", false)): _dots_timer.start()
	else:
		_dots_timer.stop()
		tag.custom_minimum_size.x = 0.0
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag.remove_theme_constant_override("outline_size")

func _next_dots() -> void:
	_dots = _dots % 3 + 1
	tag.text = ".".repeat(_dots)

## The bubble shows only while it has a name to say. It fades rather than hides, so the layout (and the pip's place) stays put.
func _paint_tag() -> void:
	if tag_bubble != null: tag_bubble.modulate.a = 0.0 if tag.text.is_empty() else 1.0

## The price and balance changed while the card is open (Pollen bought on its
## short card): Save and the lines follow them. Saving still takes Save's tap.
func set_price(price: Dictionary) -> void:
	_context.price = price
	_show()

## The name tags held or the cost changed while the card is open (the username read).
func set_tag(tag: Dictionary) -> void:
	_context.tag = tag
	_show()

## How many name tags saving the choice now takes: 0 or 1.
func tag_cost() -> int:
	var priced := _priced("tag")
	return choice_tags(priced[0], priced[1], priced[2], priced[3])

func _connection_changed(_online: bool = true) -> void:
	_show_price()

## Save for a name that costs a tag, else the plain Save.
func _show_tag_save() -> void:
	_price_note.visible = false
	_error.visible = true
	_have_line.visible = false
	save_button.disabled = false
	_save_shown = []
	if tag_cost() == 0:
		ShopKit.set_button_content(save_button, null)
		save_button.text = PlayerCopy.DISPLAY_NAME_SAVE
		save_button.accessibility_name = save_button.text
		return
	ItemButton.paint(save_button, {"action": PlayerCopy.DISPLAY_NAME_SAVE, "item": Items.NAME_TAG, "have": int(_context.tag.get("have", 0)),
		"blocked": not Connectivity.shared().online(), "ink": save_button.get_theme_color("font_color")})

## What saving the choice now costs: 0 for anonymous, the name already set, or a free change.
func cost() -> int:
	var priced := _priced()
	return choice_cost(priced[0], priced[1], priced[2], priced[3])

func _chosen_name() -> String:
	return _platform_name if _choice == "platform" else _typed_name()

func _username_mode() -> bool:
	return bool(_context.get("username", false))

func _max_length() -> int:
	return Usernames.MAX_LENGTH if _username_mode() else DisplayNames.MAX_LENGTH

## The field's text as the rules read it: a username only loses its outer spaces.
func _typed_name() -> String:
	return field.text.strip_edges() if _username_mode() else DisplayNames.clean(field.text)

## The words for a refusal code in this mode.
func _error_words(code: String) -> String:
	# A code with no line of its own (an outage) is never said as a bad name; the flow brings the shared server line as its own text.
	var lines: Dictionary = PlayerCopy.USERNAME_ERRORS if _username_mode() else PlayerCopy.DISPLAY_NAME_ERRORS
	if lines.has(code): return str(lines[code])
	return PlayerCopy.ERR_UNKNOWN if not code.is_empty() else str(lines.get("invalid_username" if _username_mode() else "characters"))

## Puts a line under the field (a read that failed while the card is open).
func say(text: String) -> void:
	_set_error(text)

## Whether a save is out.
func busy() -> bool:
	return _busy

## Closes the card with nothing said, as a save does (the player turned out to
## have a username already).
func close_quietly() -> void:
	_saved = true
	if is_instance_valid(modal): modal.close()

## A name the server suggested (the display name, when it passes as a username
## and nobody has it): it fills the field only while the player has typed nothing.
func set_suggestion(name: String) -> void:
	# Never once the player has typed (an emptied field is theirs; on the names page a
	# typed name fills it instead) or while the field has focus (the keyboard holds its
	# own copy of the text).
	if not _busy and not _edited and not _name_edited and not field.has_focus() and field.text.strip_edges().is_empty() and not name.is_empty():
		_fill(name)
		_show()
	settle()

## The suggestion arrived, failed or timed out: the keyboard may open now, on the final text.
func settle() -> void:
	if not _awaiting_suggestion: return
	_awaiting_suggestion = false
	if not is_instance_valid(field) or not field.is_inside_tree() or _busy: return
	if not _two_names(): field.grab_focus()
	elif not name_field.has_focus() and not field.has_focus(): _first_empty().grab_focus()

## Whether `choice` with `name` changes the name: not anonymous, not empty, not the name already set.
## A username (`own` with fold) changes only when more than its capitals change.
static func is_change(own: Dictionary, choice: String, name: String) -> bool:
	if choice == "anonymous" or name.is_empty(): return false
	if own.get("fold", false): return name.to_lower() != str(own.get("name", "")).to_lower()
	return not (name == str(own.get("name", "")) and str(own.get("choice", "")) != "anonymous")

## The same rule for a choice saved: `price` and `own` as in the context.
static func choice_cost(price: Dictionary, own: Dictionary, choice: String, name: String) -> int:
	if price.is_empty() or not is_change(own, choice, name): return 0
	return maxi(0, int(price.get("price", 0)))

## The same in name tags: `tag` as in the context.
static func choice_tags(tag: Dictionary, own: Dictionary, choice: String, name: String) -> int:
	return maxi(0, int(tag.get("cost", 0))) if is_change(own, choice, name) else 0

## Whether a change is free now and the next one costs ("Save · free this time").
## `next` is the server's price after this change; a server that sends none
## (-1) leaves it to the phone: a player who holds a name now has used their
## first name, so this free change is their last.
static func free_this_time(price: Dictionary, own: Dictionary, choice: String, name: String) -> bool:
	if price.is_empty() or not is_change(own, choice, name) or int(price.get("price", 0)) > 0: return false
	var next := int(price.get("next", -1))
	if next >= 0: return next > 0
	return str(own.get("choice", "")) in ["typed", "platform"] and not str(own.get("name", "")).is_empty()

## Whether this build names the change price (the context's price `shown`, else the build's own answer).
func _price_shown() -> bool:
	var price: Dictionary = _context.get("price", {})
	return bool(price.get("shown")) if price.has("shown") else PollenSurfaces.shared().shop_visible()

## Pollen still needed for the change now (0 when the balance covers it or it is free).
func _short_by() -> int:
	var amount := cost()
	if amount <= 0: return 0
	return maxi(0, amount - int((_context.get("price", {}) as Dictionary).get("balance", 0)))

## Whether the price holds Save back: the change costs and the balance is short,
## or the change costs on a build that shows no price.
func _price_blocks() -> bool:
	return cost() > 0 and (not _price_shown() or _short_by() > 0)

## Save, the price line, the balance line and the link for the choice now (pollen board 6).
func _show_price() -> void:
	if save_button == null or _price_note == null or _busy: return
	if not (_context.get("tag", {}) as Dictionary).is_empty():
		_show_tag_save()
		return
	var amount := cost()
	var shown := _price_shown()
	var short := _short_by()
	_show_save(amount, short)
	save_button.disabled = _price_blocks()
	# One of the two holds the line's left part, so the counter stays at the right.
	_price_note.visible = amount > 0 and _error.text.is_empty()
	_error.visible = not _price_note.visible
	if amount > 0:
		_price_note.text = PlayerCopy.DISPLAY_NAME_PRICE_NOTE % PollenMoney.grouped(amount) if shown else PlayerCopy.DISPLAY_NAME_PRICE_HIDDEN
	_have_line.visible = amount > 0 and shown
	if _have_line.visible:
		_have_label.text = PlayerCopy.DISPLAY_NAME_PRICE_HAVE % PollenMoney.grouped(int((_context.get("price", {}) as Dictionary).get("balance", 0)))
	if get_pollen_link != null and get_pollen_link.visible != (shown and short > 0):
		get_pollen_link.visible = shown and short > 0
		modal.refresh_focus_order()

## Save's face: plain words, "free this time", or the price with the grain inside the button.
func _show_save(amount: int, short: int) -> void:
	if amount <= 0 or not _price_shown():
		_save_shown = []
		ShopKit.set_button_content(save_button, null)
		var priced := _priced()
		var free := _price_shown() and free_this_time(priced[0], priced[1], priced[2], priced[3])
		save_button.text = PlayerCopy.DISPLAY_NAME_SAVE_FREE if free else PlayerCopy.DISPLAY_NAME_SAVE
		save_button.accessibility_name = save_button.text
		return
	var ink: Color = save_button.get_theme_color("font_disabled_color" if short > 0 else "font_color")
	if _save_shown == [amount, short, ink]: return
	_save_shown = [amount, short, ink]
	var row := HBoxContainer.new()
	row.name = "DisplayNameSaveContent"
	row.add_theme_constant_override("separation", 8)
	row.add_child(ShopKit.text(PlayerCopy.DISPLAY_NAME_SAVE_DOT, SAVE_SIZE, ink, ShopKit.bold_font()))
	var needed := PlayerCopy.DISPLAY_NAME_SAVE_NEEDED % PollenMoney.grouped(short) if short > 0 else ""
	row.add_child(ShopKit.amount(amount, SAVE_SIZE, ink, "", needed))
	save_button.text = ""
	ShopKit.set_button_content(save_button, row)
	if short > 0: save_button.accessibility_name = PlayerCopy.DISPLAY_NAME_SAVE_SHORT % [PollenMoney.grouped(amount), PollenMoney.grouped(short)]
	else: save_button.accessibility_name = PlayerCopy.DISPLAY_NAME_SAVE_PRICED % PollenMoney.grouped(amount)

## The "Get Pollen" link under Save, shown only while the balance is short.
func _add_get_pollen() -> void:
	var open: Variant = _context.get("get_pollen")
	if not open is Callable or not (open as Callable).is_valid(): return
	var row := HBoxContainer.new()
	row.name = "DisplayNameGetPollenRow"
	row.add_theme_constant_override("separation", 14)
	row.visible = false
	modal.content.add_child(row)
	# Under Save: the left half, under Cancel, stays empty.
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var holder := HBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(holder)
	get_pollen_link = LinkButton.new()
	get_pollen_link.name = "DisplayNameGetPollen"
	get_pollen_link.text = PlayerCopy.WARDROBE_GET_POLLEN
	get_pollen_link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	get_pollen_link.custom_minimum_size = Vector2(0, 44)
	get_pollen_link.focus_mode = Control.FOCUS_ALL
	get_pollen_link.add_theme_font_size_override("font_size", maxi(16, _small_size()))
	get_pollen_link.add_theme_color_override("font_color", Color("cfe7dc"))
	get_pollen_link.add_theme_color_override("font_hover_color", ThemeRules.CREAM)
	get_pollen_link.visible = false
	get_pollen_link.pressed.connect(func() -> void: if not _busy: (open as Callable).call(get_pollen_link))
	holder.add_child(get_pollen_link)
	# The row shows only with its link.
	get_pollen_link.visibility_changed.connect(func() -> void: row.visible = get_pollen_link.visible)

## The line under the field: an error, or (with none) the price line.
func _set_error(text: String) -> void:
	_error.text = text
	_price_note.visible = _price_note.visible and text.is_empty()
	_error.visible = not _price_note.visible
	_show_price()

func _mark(row: Button, on: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var style := ThemeRules.rounded(ThemeRules.CHOICE_HIGHLIGHT if on or state in ["hover", "pressed", "hover_pressed"] else ThemeRules.CHOICE_PANEL, 14, ThemeRules.CREAM if on or state == "focus" else ThemeRules.CHOICE_BORDER)
		if on or state == "focus": style.set_border_width_all(2)
		row.add_theme_stylebox_override(state, style)
	(row.find_child("Dot", true, false) as Dot).on = on
	row.set_pressed_no_signal(on)

func _save() -> void:
	# Enter in the field saves too, so a hidden price or a short balance holds it here as well as on the button.
	if _busy or not is_instance_valid(modal) or _price_blocks(): return
	var name := ""
	# Nothing typed and nothing picked: the tag already shows the anonymous
	# name, so Save keeps that. A username has no such choice.
	var display := ""
	if _two_names():
		display = DisplayNames.clean(name_field.text)
		var wrong_name := DisplayNames.problem(display)
		if not wrong_name.is_empty():
			_name_error.text = str(PlayerCopy.DISPLAY_NAME_ERRORS.get(wrong_name, ""))
			name_field.grab_focus()
			return
	if _username_mode():
		name = _typed_name()
		if not Usernames.characters_ok(field.text):
			_set_error(str(PlayerCopy.USERNAME_ERRORS.characters))
			field.grab_focus()
			return
		var problem := Usernames.problem(name, str(_context.get("alias", "")))
		if not problem.is_empty():
			_set_error(_error_words(problem))
			field.grab_focus()
			return
	else:
		if _choice == "typed" and DisplayNames.clean(field.text).is_empty(): _choice = "anonymous"
		match _choice:
			"typed":
				name = DisplayNames.clean(field.text)
				var wrong := DisplayNames.problem(name)
				if not wrong.is_empty():
					_set_error(str(PlayerCopy.DISPLAY_NAME_ERRORS.get(wrong, "")))
					field.grab_focus()
					return
			"platform": name = _platform_name
	if not (_context.get("tag", {}) as Dictionary).is_empty() and tag_cost() > 0:
		if not Connectivity.shared().online():
			OfflineHold.say_reason(PlayerCopy.ITEM_NAMES_OFFLINE)
			Connectivity.shared().check_now()
			return
		var get_tag: Variant = _context.get("get_tag")
		if int(_context.tag.get("have", 0)) < 1 and get_tag is Callable and get_tag.is_valid():
			close_quietly()
			get_tag.call([name, display])
			return
	var save: Variant = _context.get("save")
	if not save is Callable or not save.is_valid():
		modal.close()
		return
	_busy = true
	save_button.disabled = true
	_save_shown = []
	ShopKit.set_button_content(save_button, null)
	save_button.text = PlayerCopy.DISPLAY_NAME_SAVING
	save_button.accessibility_name = save_button.text
	_error.text = ""
	if _two_names(): _name_error.text = ""
	var sends: Array = [_choice, name]
	if _two_names(): sends.append(display)
	var answer: Variant = await save.callv(sends)
	# The card was closed while it waited (the prompt is the card's child).
	if not is_inside_tree(): return
	_busy = false
	_show_price()
	if answer is Dictionary and not answer.get("closed", true):
		# A refusal can bring its own line (a wait, an outage): the shared server-code words.
		# On the names page a refusal of the display name goes under its field.
		var code := str(answer.get("code", ""))
		if _two_names() and code.contains("display_name"):
			_name_error.text = str(answer.text) if answer.has("text") else str(PlayerCopy.DISPLAY_NAME_ERRORS.get(code, PlayerCopy.ERR_UNKNOWN))
		else: _error.text = str(answer.text) if answer.has("text") else _error_words(code)
		_show()
		return
	_saved = true
	modal.close()

## The tag's tail, pointing down at the pip.
class Tail extends Control:
	func _draw() -> void:
		var w := size.x
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.5, size.y)]), TAG_INK)
		draw_colored_polygon(PackedVector2Array([Vector2(3, 0), Vector2(w - 3, 0), Vector2(w * 0.5, size.y - 3.5)]), TAG_FILL)

## The radio dot of a choice row.
class Dot extends Control:
	var on := false:
		set(value):
			on = value
			queue_redraw()
	func _draw() -> void:
		var c := size * 0.5
		draw_arc(c, 12.0, 0.0, TAU, 40, ThemeRules.CREAM if on else ThemeRules.CHOICE_BORDER, 2.5, true)
		if on: draw_circle(c, 6.5, ThemeRules.CREAM, true, -1.0, true)

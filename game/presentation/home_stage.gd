extends Control
const ButtonTicks = preload("res://presentation/button_ticks.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const EdgeTeeter = preload("res://presentation/kit/edge_teeter.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const PipBonk = preload("res://presentation/kit/pip_bonk.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
## Home-only presentation. No simulation, recordings, persistence or account I/O.
const CameraExploration = preload("res://presentation/camera_exploration.gd")
const KeepsakeLayer = preload("res://presentation/home_keepsake_layer.gd")
const Isles = preload("res://presentation/keepsakes/home_isles.gd")
const KeepsakeCard = preload("res://presentation/keepsakes/keepsake_card.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const ReactionCatalog = preload("res://services/reaction_catalog.gd")
const RunReactions = preload("res://presentation/run_reactions.gd")
const RunReactionPlayer = preload("res://presentation/run_reaction_player.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const SlotLooks = preload("res://presentation/slot_looks.gd")
const Joystick = preload("res://presentation/joystick.gd")
const RecordPill = preload("res://presentation/kit/record_pill.gd")
const AbilityLevelUp = preload("res://presentation/kit/ability_levelup.gd")
const AbilityState = preload("res://services/ability_state.gd")
const Soundscape = preload("res://services/soundscape.gd")
## Explore mode: the gold spirit walks the islands with the joystick and the
## camera follows it, closer in. Presentation only; nothing is saved.
const EXPLORE_SIZE := 9.5
## Explore's pinch range: close enough to see a spirit's face, out as far as
## Home's own resting view.
const EXPLORE_MIN_SIZE := 6.0
const EXPLORE_MAX_SIZE := DEFAULT_SIZE
const EXPLORE_SPEED := 2.2
## Walking this close to a keepsake's ground (metres) names it in the box and
## offers its action.
const EXPLORE_NOTICE := 0.7
## A wandering spirit keeps this far (metres) from every keepsake's ground.
const SPIRIT_CLEARANCE := 0.4
## Keepsake box rows: the browser, a status line and the count (same height in every state).
## The count shrinks from COUNT_SIZES[0] only when its widest line would not fit.
const COUNT_SIZES := [19, 17, 15]
const BROWSER_HEIGHT := 50.0
const BOX_ROW_GAP := 4.0
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const PAGE_FILL := UiTokens.PAGE_FILL
const PAGE_BORDER := UiTokens.PAGE_BORDER
const PAGE_CHEVRON := UiTokens.CREAM
const PAGE_CHEVRON_HEIGHT := 22.0
const VARIANT_ICON := 24.0
## The keepsake box: up to this wide, and no taller than the status line needs,
## so it never covers a keepsake standing at the island's front edge. The title
## is as large as fits on one line (it wraps to two lines at the smallest size).
const BOX_MAX_WIDTH := 500.0
## The status line's size: small enough that every line reads on one line in the
## box at every scale, so the box stays low and clear of the island's front keepsakes.
const STATUS_SIZE := 14
const TITLE_SIZES := [25, 22, 20, 18]
## Explore and Reset view: cream pills with their icons, a full touch height.
const PILL_HEIGHT := 52.0
const PILL_GAP := 14.0
const EXPLORE_ICON = preload("res://assets/ui/social/compass.svg")
const RESET_ICON = preload("res://assets/ui/social/crosshair-simple.svg")
const HINT_ICON = preload("res://assets/ui/whats_new/tap.svg")
const HINT_ICON_SIZE := 22.0
const HEADING_FONT = preload("res://assets/fonts/fredoka.ttf")
static var _heading: FontVariation
const DEFAULT_SIZE := 15.7
const MIN_SIZE := 8.0
const MAX_SIZE := 25.0
## How far Home's view pans (camera-plane units of DEFAULT_SIZE): enough to
## bring the keepsake isles behind and beside the Home islands into view; an
## isle further out pans further (home_isles.gd "pan") once it is built.
const HOME_PAN := Vector2(0.42, 0.40)
const WALK_SPEED := 0.52
## A wandering pip takes a free outside seat this often when it picks its next
## goal, and stays sat this long (seconds).
const SIT_CHANCE := 0.3
const SIT_MIN := 5.0
const SIT_MAX := 9.0
const SEPARATION := 0.92
## In Explore the other spirit keeps this far from a keepsake's trigger or stay.
const TRIGGER_ROOM := 0.5
# A tap is a short, nearly still press near a spirit; anything else stays a gesture.
const TAP_RADIUS := 56.0
const TAP_SLOP := 18.0
const TAP_MAX_MSEC := 450
const MOUSE_TAP := -2
# Menus and chapter scenes are transient; this view lasts only this app session.
static var _retained_view: Dictionary = {}
var zoom_target := DEFAULT_SIZE
## How many times the layout ran (tests count them).
var layouts := 0
var _layout_stamp: Array = []
var zoom_size := DEFAULT_SIZE
var _world: Node3D
var _active: Callable
## True while a card open over Home takes the input (set by the owner); the
## island then starts no pinch, pan or wheel zoom, and still animates.
var input_blocked: Callable
var _terrain: Node3D
var _camera: Camera3D
var _actors: Dictionary = {}
var _saved: Dictionary = {}
var _goals: Dictionary = {}
var _rests: Dictionary = {}
## Who sits where (role -> seat key) and the seat a wandering pip is walking to
## (role -> seat), from a keepsake's seats() (home_keepsake_layer.gd).
var _sitting: Dictionary = {}
var _seat_goal: Dictionary = {}
## Per wandering pip walking a seat's path (home_keepsake_layer.gd seats()): the waypoints
## still ahead of it, going in or (once it has sat) back out.
var _seat_walk: Dictionary = {}
## Per pip out on a keepsake isle: the route it came by (from open ground to the seat), so it walks back
## along it when a seat is done with or its goal fails.
var _away: Dictionary = {}
var _floor := Rect2()
var _camera_transform := Transform3D.IDENTITY
var _camera_size := DEFAULT_SIZE
var _camera_offsets := Vector2.ZERO
## Home's view and Explore's close follow each zoom through their own shared
## gesture controller (camera_exploration.gd). Explore's never pans, since its
## camera stays on the walking spirit, and Home's view waits untouched for Back.
var _exploration := CameraExploration.new()
var _explore_view := CameraExploration.new()
var _touches: Dictionary:
	get: return _view().touches
var _pinch_span: float:
	get: return _view().pinch_span
var _foreground := true
var _random := RandomNumberGenerator.new()
var _reset: Button
var _header_actions: Array[Control] = []
var _hint: Label
var _keepsakes: Array[Dictionary] = []
## Every Hard mark (HardMode.marks()) and whether the server hosts together Hard.
var _hard_marks: Dictionary = {}
var _together_hard := false
var _full_journey := false
var _keepsake_layer: Node3D
## (cue: String, variant: int) -> void: a keepsake beat's sound (Main: the
## soundscape's play_fixed_cue).
var play_cue: Callable
## () -> void: a light tap of the phone, when Settings' Haptics is on (Main:
## the soundscape's tap_haptic).
var play_haptic: Callable
## The reactions' pop and tap (Main's soundscape), as in a turn.
var soundscape: Node
## Explore's action button: the nearby keepsake's own words.
var _explore_action: Button
## The level-up moments playing now, one per pip wearing the pack (kit/ability_levelup.gd).
var _levelups: Array = []
## The pip's pack reached a level not shown yet: Home plays the moment once it is in view.
var _levelup_due := true
## The React pill (presentation/run_reactions.gd): the player's own pip reacts.
var _react: Button
## The chapters' reaction player (presentation/run_reaction_player.gd): one
## live track per Home visit, on Home's own clock in turn ticks.
var _reactions: RefCounted
var _react_seconds := 0.0
## The card's measured status height and count size, per width.
var _box_fit: Dictionary = {}
## Only the free chapters' keepsakes (configure()).
var _free_only := false
var _keepsake_controls: Control
var _keepsake_title: Label
## Previous / next paging. Hidden while exploring: the camera follows the spirit
## there, and walking up to a keepsake names it instead.
var _page_buttons: Array[Button] = []
## The selected keepsake's upgrade marks (keepsake_card.gd marks_row).
var _keepsake_variant_icons: HBoxContainer
var _hidden_props: Array[Dictionary] = []
var _hint_icon: TextureRect
## The hint's text width, measured once per text.
var _hint_width := {}
## The keepsake title's font size for the current title and room.
var _title_fit := {}
## Centred panel holding only keepsake content, the same height in every state:
## a browser over every island slot (title and variant icons), a line saying
## what the selected keepsake still needs, and the collection count. The
## keepsakes themselves stand on the island (home_keepsake_layer.gd).
var _keepsake_box: PanelContainer
var _keepsake_content: VBoxContainer
var _keepsake_count: Label
var _keepsake_status: Label
var _tap: Dictionary = {}
## A tap on the player's own pip (actor "a", the one Explore walks), outside
## Explore and outside a greeting: Main opens the Wardrobe and answers true, or
## answers false (no wardrobe, or Home not free) and the pips greet as before.
## A tap on the friend's pip always greets. Pinch, pan, a second finger or a
## drag cancel the tap exactly as before (_track_tap), so neither fights it.
var own_pip_tapped: Callable
var _exploring := false
var _explore_button: Button
## Names the record playing, under the Explore row while one does (kit/record_pill.gd).
var _record_pill: Control
var _explore_back: Button
var _stick: Control
var _explore_focus := Vector3.ZERO
var _explore_hidden: Array[CanvasItem] = []
var _explore_return: Dictionary = {}
## Explore asks the keepsakes again on the next frame (Explore just began)
## though the spirit has not stepped.
var _explore_recheck := false
## Where Home's view is easing its pan to, to show a keepsake picked on the
## card that stands off the stage (null when still).
var _pan_goal: Variant = null
## Where the explorer stood last frame: any change since is a step.
var _explore_last := Vector3.ZERO
var _edge_teeter := EdgeTeeter.new()
## The pips the walked one has met and not yet parted from (pip_contact.gd PART_CM):
## {role: whether it is squeezing past, not bonked}.
var _met: Dictionary = {}
## The levels' own bonk, stars and lean (kit/pip_bonk.gd), on this world.
var _pip_bonk: RefCounted
var _greeting_left := 0.0
## The island's fold while it runs over frames ({} once done).
var _fold_job: Dictionary = {}
## The fold's slice of each frame: the kit's slice for a world that runs.
const FOLD_SLICE_USEC := 3000

## `free_only`: a build that sells nothing (Purchases.paid_content_hidden) shows and
## counts the free chapters' keepsakes alone.
func configure(world: Node3D, active: Callable, keepsakes: Array[Dictionary] = [], free_only: bool = false) -> void:
	_world = world
	_active = active
	_keepsakes = keepsakes.duplicate(true)
	_free_only = free_only

func set_keepsakes(items: Array[Dictionary]) -> void:
	if _keepsakes == items: return
	_keepsakes = items.duplicate(true)
	if not is_inside_tree() or not is_instance_valid(_terrain): return
	if not is_instance_valid(_keepsake_layer): _create_keepsake_display()
	else: _keepsake_layer.set_marks(_keepsakes, _hard_marks, _together_hard)
	_update_keepsake_labels()
	_layout()

## Where a row of the top bar's pills must end (this stage's x): just before the
## first header action right of the row's start on the same band, else the screen's edge.
func _top_bar_end(row: Rect2) -> float:
	var end := size.x - 24.0
	var band := Rect2(global_position + row.position, Vector2(size.x, row.size.y))
	for action: Control in _header_actions:
		if not is_instance_valid(action) or not action.is_visible_in_tree(): continue
		var header := action.get_global_rect()
		if header.position.x > band.position.x and header.position.y < band.end.y and header.end.y > band.position.y:
			end = minf(end, header.position.x - global_position.x - 12.0)
	return end

func set_header_actions(actions: Array[Control]) -> void:
	_header_actions = actions.duplicate()
	_layout()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_exploration.manual = true
	_exploration.auto_return = false
	_exploration.minimum_zoom = MIN_SIZE / DEFAULT_SIZE
	_exploration.maximum_zoom = MAX_SIZE / DEFAULT_SIZE
	_exploration.maximum_pan = HOME_PAN
	_exploration.allowed = _allowed
	add_child(_exploration)
	_explore_view.manual = true
	_explore_view.auto_return = false
	_explore_view.minimum_zoom = EXPLORE_MIN_SIZE / EXPLORE_SIZE
	_explore_view.maximum_zoom = EXPLORE_MAX_SIZE / EXPLORE_SIZE
	_explore_view.maximum_pan = Vector2.ZERO
	_explore_view.allowed = _allowed
	add_child(_explore_view)
	if not is_instance_valid(_world) or not is_instance_valid(_world.camera):
		return
	var retained: Dictionary = _retained_view
	zoom_target = float(retained.get("zoom_target", DEFAULT_SIZE))
	zoom_size = float(retained.get("zoom_size", zoom_target))
	_exploration.zoom_ratio = zoom_target / DEFAULT_SIZE
	_exploration.pan = retained.get("pan", Vector2.ZERO)
	_terrain = _world.terrain
	_camera = _world.camera
	_camera_transform = _world.camera.global_transform
	_camera_size = _world.camera.size
	_camera_offsets = Vector2(_world.camera.h_offset,_world.camera.v_offset)
	_random.seed = 64107
	var bounds: Array = _world.current_level.get("bounds",[-560,-290,560,290])
	var gap: Array = _world.current_level.get("gap",[-100,100])
	_floor = Rect2(float(bounds[0])/100.0+0.65,float(bounds[1])/100.0+0.85,
		float(gap[0]-bounds[0])/100.0-1.3,float(bounds[3]-bounds[1])/100.0-1.7)
	if _floor.size.x<2.0 or _floor.size.y<2.0:
		return
	for role: String in _world.actors:
		var actor: Node3D = _world.actors[role]
		_actors[role] = actor
		_saved[role] = {"position":actor.position,"target":_world.actor_targets[role],"visible":actor.visible}
		var center := _floor.get_center()
		var offset := Vector2(-0.68,0.42) if _actors.size()==1 else Vector2(0.68,-0.42)
		actor.position = Vector3(center.x+offset.x,0,center.y+offset.y)
		actor.visible = true
		actor.reset_motion()
		_world.actor_targets[role] = actor.position
		_goals[role] = actor.position
		_rests[role] = 0.7 if _actors.size()==1 else 1.4
	_world.home_presentation_owner = get_instance_id()
	_pip_bonk = PipBonk.new(_world)
	refresh_look()
	_reset = _pill("HomeResetView", "Reset view", RESET_ICON)
	_reset.pressed.connect(_reset_view)
	add_child(_reset)
	_hint_icon = TextureRect.new()
	_hint_icon.name = "HomeGestureHintIcon"
	_hint_icon.texture = HINT_ICON
	_hint_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hint_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hint_icon.self_modulate = UiTokens.HINT
	_hint_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_icon.size = Vector2(HINT_ICON_SIZE, HINT_ICON_SIZE)
	add_child(_hint_icon)
	_hint = Label.new()
	_hint.text = PlayerCopy.HOME_STAGE_88876AC2DD42 if PlatformSupport.is_phone() else PlayerCopy.HOME_STAGE_CA9AEFEB7961
	_hint.name = "HomeGestureHint"
	_hint.add_theme_font_size_override("font_size",16)
	_hint.add_theme_color_override("font_color",UiTokens.HINT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_create_keepsake_box()
	_create_explore_controls()
	_create_reactions()
	_record_pill = RecordPill.new(soundscape, _world.reduced_motion)
	add_child(_record_pill)
	_create_keepsake_display()
	# The island's static geometry draws as a few batches (kit/static_batch.gd);
	# everything the world, this stage or Main moves, hides or recolours stays
	# its own node. It folds FOLD_SLICE_USEC a frame from the first frame on
	# (_process), not all in the frame Home opens in; a half-folded island draws
	# the same pixels.
	_fold_job = StaticBatch.start(_terrain, [_world, self, get_tree().current_scene])
	_layout()
	_frame_camera()

## Both Home pips wear the player's look, as in a solo chapter
## (presentation/slot_looks.gd home()). Main calls it again whenever the
## wardrobe changes; a pip already in that look keeps its items as they are
## (SpiritVisual.wear).
func refresh_look() -> void:
	if not is_instance_valid(_world) or _world.home_presentation_owner != get_instance_id() or _world.terrain != _terrain: return
	_world.wear_slots(SlotLooks.home())

func _stage_rect() -> Rect2:
	return _stage_in(get_global_rect())

## The stage within `rect` (this screen's rect, or the authored frame).
func _stage_in(rect: Rect2) -> Rect2:
	# Exploring hides the menu, so the whole screen is the stage.
	if _exploring: return Rect2(rect.position + Vector2(24, 40), Vector2(maxf(100, rect.size.x - 48), maxf(100, rect.size.y - 138)))
	var left := minf(UiTokens.HOME_STAGE_LEFT,rect.size.x*0.52)
	return Rect2(rect.position+Vector2(left,40),Vector2(maxf(100,rect.size.x-left-24),maxf(100,rect.size.y-138)))

## Home's heading face (Fredoka), as Main and the menu use it.
static func heading_font() -> FontVariation:
	if _heading == null:
		_heading = FontVariation.new()
		_heading.base_font = HEADING_FONT
		_heading.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
	return _heading

## A cream pill over the island: its icon, then its label.
func _pill(node_name: String, text: String, icon: Texture2D) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.icon = icon
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0, PILL_HEIGHT)
	button.add_theme_font_override("font", heading_font())
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_constant_override("icon_max_width", 24)
	button.add_theme_constant_override("h_separation", 10)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_color_override("icon_" + state + "_color", UiTokens.INK)
	return button

## The pill's own width at its full touch height.
static func _fit_pill(button: Button) -> void:
	button.size = Vector2(ceilf(button.get_combined_minimum_size().x), PILL_HEIGHT)

## What _layout reads that other code sets: this screen's geometry and mode,
## the header actions it keeps clear of, and the size, visibility and text of the
## controls it places. Equal to the last layout's means placing them again
## would change nothing.
func _layout_inputs() -> Array:
	var inputs: Array = [size, global_position, zoom_target, _view().pan, _exploring, _hint.text]
	for control: Control in [_reset, _explore_button, _explore_back, _react, _record_pill, _keepsake_box, _keepsake_content, _keepsake_count, _keepsake_status, _keepsake_title, _keepsake_variant_icons]:
		if not is_instance_valid(control): continue
		inputs.append(control.visible)
		inputs.append(control.get_combined_minimum_size())
	if is_instance_valid(_keepsake_title): inputs.append(_keepsake_title.text)
	if is_instance_valid(_keepsake_count): inputs.append(_keepsake_count.text)
	if is_instance_valid(_keepsake_status): inputs.append(_keepsake_status.text)
	for action: Control in _header_actions:
		var shown := is_instance_valid(action) and action.is_visible_in_tree()
		inputs.append(shown)
		if shown: inputs.append(action.get_global_rect())
	return inputs

## The per-frame layout: places everything only when an input of it changed
## since the last time (`layouts` counts the runs, for tests).
func _layout_if_changed() -> void:
	if not is_instance_valid(_reset) or not is_instance_valid(_hint): return
	if _layout_inputs() == _layout_stamp: return
	_layout()

func _layout() -> void:
	layouts += 1
	_place_everything()
	_layout_stamp = _layout_inputs()

func _place_everything() -> void:
	if not is_instance_valid(_reset): return
	var rect := _stage_rect()
	_reset.visible = not is_equal_approx(zoom_target,_base_size()) or not _view().pan.is_zero_approx()
	# Explore sits at the island's top left, just right of the menu panel, with
	# Reset view beside it (beside Back while exploring).
	var top_left := Vector2(UiTokens.HOME_PANEL_WIDTH + UiTokens.HOME_STAGE_GAP, UiTokens.HOME_TOP)
	_fit_pill(_reset)
	_reset.position = top_left
	if is_instance_valid(_explore_button):
		_fit_pill(_explore_button)
		var lead: Control = _explore_back if _exploring else _explore_button
		if not _exploring: _explore_button.position = top_left
		# React follows Explore (Back while exploring), and Reset view follows React,
		# along the top bar up to the header's actions (the Pollen and Fruits chips,
		# Full Journey); a pill that would reach them starts a row under Explore.
		if is_instance_valid(_react): _react.size = RunReactions.SIZE
		var cursor := lead.position.x + lead.size.x + PILL_GAP
		var row := Rect2(lead.position, lead.size)
		for pill: Control in [_react, _reset]:
			# A hidden pill takes no room: the next pill and the record chip move up into its place.
			if not is_instance_valid(pill) or not pill.visible: continue
			if cursor + pill.size.x > _top_bar_end(row) and cursor > lead.position.x:
				row = Rect2(Vector2(lead.position.x, row.end.y + PILL_GAP), pill.size)
				cursor = lead.position.x
			pill.position = Vector2(cursor, row.position.y + (row.size.y - pill.size.y) * 0.5)
			cursor += pill.size.x + PILL_GAP
		if is_instance_valid(_record_pill):
			_record_pill.reset_size()
			_record_pill.position = Vector2(lead.position.x, row.end.y + PILL_GAP)
	for action: Control in _header_actions:
		if not is_instance_valid(action) or not action.is_visible_in_tree(): continue
		var header := action.get_global_rect()
		if _reset.get_global_rect().intersects(header.grow(12)):
			_reset.position = Vector2(header.end.x-_reset.size.x,maxf(rect.position.y,header.end.y+12))-global_position
	# The gesture hint sits in the footer band (the bottom 68 units, its words 18 up), right-aligned,
	# its hand icon just before the words; the keepsake box always ends above that band.
	var band_left := rect.position.x-global_position.x
	_hint.position = Vector2(band_left, size.y-68)
	# It ends before a header action down in that band (the camera).
	var hint_end := minf(size.x-30, _top_bar_end(Rect2(band_left, size.y-68, 1, 50)))
	_hint.size = Vector2(maxf(1, hint_end-band_left), 50)
	if not _hint_width.has(_hint.text):
		_hint_width = {_hint.text: _hint.get_theme_font("font").get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _hint.get_theme_font_size("font_size")).x}
	var words: float = _hint_width[_hint.text]
	_hint_icon.position = Vector2(hint_end-words-10-HINT_ICON_SIZE, size.y-18-_hint.get_line_height()*0.5-HINT_ICON_SIZE*0.5)
	_hint.visible = not _exploring
	# The icon goes with a one-line hint; a wrapped one shows the words alone.
	_hint_icon.visible = _hint.visible and words + 10 + HINT_ICON_SIZE <= _hint.size.x
	if is_instance_valid(_explore_button):
		_explore_back.position = Vector2(24, 24)
		_stick.position = Vector2(24, size.y-_stick.size.y-24)
		_explore_action.position = Vector2(size.x-240, size.y-178)
	if is_instance_valid(_keepsake_box):
		var width := clampf(rect.size.x-24, 300, BOX_MAX_WIDTH)
		var inner := width-28
		_keepsake_controls.custom_minimum_size = Vector2(inner, BROWSER_HEIGHT)
		_keepsake_controls.get_child(0).position = Vector2.ZERO
		_keepsake_controls.get_child(0).size = Vector2(52, BROWSER_HEIGHT)
		_keepsake_controls.get_child(2).position = Vector2(inner-52, 0)
		_keepsake_controls.get_child(2).size = Vector2(52, BROWSER_HEIGHT)
		_place_keepsake_heading(inner)
		_keepsake_count.custom_minimum_size.x = inner
		var wrap := inner
		_keepsake_status.custom_minimum_size.x = wrap
		# One box height for every state: the browser, the tallest status line
		# (which may wrap) and the count, measured once per width.
		var fit := _fit_box(wrap)
		var status_height: float = fit.status
		if _keepsake_count.get_theme_font_size("font_size") != int(fit.count): _keepsake_count.add_theme_font_size_override("font_size", int(fit.count))
		var count_height := _keepsake_count.get_combined_minimum_size().y
		_keepsake_status.custom_minimum_size.y = ceilf(status_height)
		_keepsake_content.custom_minimum_size.y = ceilf(BROWSER_HEIGHT + status_height + count_height + BOX_ROW_GAP * 2.0)
		var height := _keepsake_box.get_combined_minimum_size().y
		_keepsake_box.size = Vector2(width, height)
		# Low in the stage, just above the hint band, so it covers as little island as possible.
		_keepsake_box.position = Vector2(rect.get_center().x-global_position.x-width*0.5, size.y-70-height)

## The tallest status line any keepsake can show and the count's font size, at
## a wrap width: measured once per width, not every frame.
func _fit_box(wrap: float) -> Dictionary:
	var key := roundi(wrap)
	if _box_fit.has(key): return _box_fit[key]
	var lines: Array[String] = _keepsake_layer.every_line() if is_instance_valid(_keepsake_layer) else [""]
	var status_font := _keepsake_status.get_theme_font("font")
	var status_size := _keepsake_status.get_theme_font_size("font_size")
	var line_height := status_font.get_height(status_size)
	var status_height := 0.0
	for line: String in lines:
		var block := status_font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_CENTER, wrap, status_size).y
		# The label adds its line spacing between wrapped lines.
		block += maxf(0.0, roundf(block / line_height) - 1.0) * _keepsake_status.get_theme_constant("line_spacing")
		status_height = maxf(status_height, block)
	var widest: String = _keepsake_layer.widest_count() if is_instance_valid(_keepsake_layer) else ""
	var count_font := _keepsake_count.get_theme_font("font")
	var count_size: int = COUNT_SIZES[-1]
	for size_option: int in COUNT_SIZES:
		if count_font.get_string_size(widest, HORIZONTAL_ALIGNMENT_LEFT, -1, size_option).x <= wrap:
			count_size = size_option
			break
	_box_fit = {key: {"status": status_height, "count": count_size}}
	return _box_fit[key]

## Centres the selected keepsake's title and its variant icons as one group between
## the paging buttons. The title takes the largest of TITLE_SIZES that fits on one
## line beside the icons; one too long even at the smallest wraps beside them.
func _place_keepsake_heading(inner: float) -> void:
	var area := maxf(1, inner-120)
	var icons := 0
	for icon: Control in _keepsake_variant_icons.get_children():
		if icon.visible: icons += 1
	var icons_width := icons * VARIANT_ICON + maxi(0, icons-1) * _keepsake_variant_icons.get_theme_constant("separation")
	var gap := 8.0 if icons > 0 else 0.0
	var font := _keepsake_title.get_theme_font("font")
	var room := area-icons_width-gap
	var key := "%s|%d" % [_keepsake_title.text, roundi(room)]
	if not _title_fit.has(key):
		var chosen: int = TITLE_SIZES[-1]
		for font_size: int in TITLE_SIZES:
			if ceilf(font.get_string_size(_keepsake_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 2.0 <= room:
				chosen = font_size
				break
		_title_fit = {key: chosen}
	var title_size: int = _title_fit[key]
	if _keepsake_title.get_theme_font_size("font_size") != title_size: _keepsake_title.add_theme_font_size_override("font_size", title_size)
	var text_width := ceilf(font.get_string_size(_keepsake_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x) + 2.0
	var title_width := minf(text_width, area-icons_width-gap)
	var start := 60.0 + (area-(title_width+gap+icons_width))*0.5
	_keepsake_title.position = Vector2(start, 0)
	_keepsake_title.size = Vector2(maxf(1, title_width), BROWSER_HEIGHT)
	_keepsake_variant_icons.position = Vector2(start+title_width+gap, (BROWSER_HEIGHT-VARIANT_ICON)*0.5)
	_keepsake_variant_icons.size = Vector2(icons_width, VARIANT_ICON)

func _create_keepsake_display() -> void:
	if not is_instance_valid(_terrain): return
	_keepsake_layer = KeepsakeLayer.new()
	_keepsake_layer.cue = func(cue: String, variant: int) -> void:
		if play_cue.is_valid(): play_cue.call(cue, variant)
	_keepsake_layer.pop_heart = _pop_heart
	_keepsake_layer.haptic = func() -> void:
		if play_haptic.is_valid(): play_haptic.call()
	_terrain.add_child(_keepsake_layer)
	_keepsake_layer.full_journey = _full_journey
	_keepsake_layer.configure(_world, _keepsakes, _hard_marks, _together_hard, _free_only)
	_exploration.maximum_pan = Isles.pan(_keepsake_layer.island_ids(), HOME_PAN)
	_box_fit.clear()
	for prop: Variant in [_world.garden, _world.goal_ring, _world.seed, _world.landing_marker, _world.keepsake_landmark]:
		if is_instance_valid(prop):
			_hidden_props.append({"node":prop,"visible":prop.visible})
			prop.visible = false
	_update_keepsake_labels()

## A ride's heart over the pip: the reaction bubble's heart (end_reactions.gd),
## following the pip while it shows, then gone.
const HEART_HEIGHT := 1.5
const HEART_SECONDS := 0.9
func _pop_heart(actor: Node3D) -> void:
	if not is_instance_valid(_world) or not is_instance_valid(_world.camera) or not is_inside_tree(): return
	var camera: Camera3D = _world.camera
	var at: Variant = EndReactions.point_above(camera, actor, self, HEART_HEIGHT)
	if not at is Vector2: return
	var refs := [weakref(camera), weakref(actor), weakref(self)]
	var follow := func() -> Variant: return EndReactions.point_above(refs[0], refs[1], refs[2], HEART_HEIGHT)
	EndReactions.pop(self, at, ReactionCatalog.HEART, "peach", {"reduced_motion": _world.reduced_motion}, HEART_SECONDS, follow)

func _create_keepsake_box() -> void:
	_keepsake_box = PanelContainer.new()
	_keepsake_box.name = "KeepsakeBox"
	# The panel itself passes presses on to the stage; _allowed keeps them from
	# starting a camera gesture, and its buttons still take their own taps.
	_keepsake_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = UiTokens.BOX
	style.set_corner_radius_all(18)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	_keepsake_box.add_theme_stylebox_override("panel", style)
	add_child(_keepsake_box)
	_keepsake_content = VBoxContainer.new()
	_keepsake_content.name = "KeepsakeContent"
	_keepsake_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keepsake_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_keepsake_content.add_theme_constant_override("separation", int(BOX_ROW_GAP))
	_keepsake_box.add_child(_keepsake_content)
	# Slot browser. Explicit bounds avoid wrapped-label minimum height feeding back
	# through a container before its first width is assigned by the home layout.
	_keepsake_controls = Control.new()
	_keepsake_controls.name = "KeepsakeBrowser"
	_keepsake_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keepsake_content.add_child(_keepsake_controls)
	for offset: int in [-1, 1]:
		var button := _page_button(offset)
		_keepsake_controls.add_child(button)
		_page_buttons.append(button)
		if offset < 0:
			_keepsake_title = Label.new()
			_keepsake_title.name = "KeepsakeTitle"
			_keepsake_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_keepsake_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_keepsake_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_keepsake_title.clip_text = true
			_keepsake_title.max_lines_visible = 2
			_keepsake_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_keepsake_title.add_theme_font_override("font", heading_font())
			_keepsake_title.add_theme_font_size_override("font_size", TITLE_SIZES[0])
			_keepsake_title.add_theme_color_override("font_color", UiTokens.CREAM)
			_keepsake_controls.add_child(_keepsake_title)
	# The selected keepsake's three upgrade marks: Together, Hard, Together Hard.
	_keepsake_variant_icons = KeepsakeCard.marks_row(VARIANT_ICON)
	_keepsake_controls.add_child(_keepsake_variant_icons)
	_keepsake_status = _box_label(STATUS_SIZE, UiTokens.HINT, _keepsake_content)
	_keepsake_status.name = "KeepsakeStatus"
	_keepsake_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_keepsake_status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_keepsake_count = _box_label(19, UiTokens.CREAM, _keepsake_content)
	_keepsake_count.name = "KeepsakeCount"
	_update_keepsake_labels()

## Secondary-style paging button with a drawn chevron, as on the menu rows; the 52x50 button is the hit area.
func _page_button(offset: int) -> Button:
	var button := Button.new()
	button.name = "KeepsakePrevious" if offset < 0 else "KeepsakeNext"
	button.tooltip_text = "Previous keepsake" if offset < 0 else "Next keepsake"
	button.accessibility_name = button.tooltip_text
	button.custom_minimum_size = Vector2(52, BROWSER_HEIGHT)
	var fills := {"normal": PAGE_FILL, "hover": UiTokens.SELECTED, "pressed": UiTokens.PAGE_PRESSED, "hover_pressed": UiTokens.PAGE_PRESSED, "disabled": PAGE_FILL}
	for state: String in fills:
		var style := StyleBoxFlat.new()
		style.bg_color = fills[state]
		style.border_color = PAGE_BORDER
		style.set_border_width_all(1)
		style.set_corner_radius_all(14)
		button.add_theme_stylebox_override(state, style)
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color.TRANSPARENT
	ring.border_color = UiTokens.MINT
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(14)
	button.add_theme_stylebox_override("focus", ring)
	button.draw.connect(func():
		# The menu rows' chevron (assets/ui/settings/chevron.svg) in a PAGE_CHEVRON_HEIGHT
		# box: a quarter of the box wide and half of it tall, mirrored for Previous.
		var middle := button.size * 0.5
		var unit := PAGE_CHEVRON_HEIGHT / 24.0
		var reach := 3.0 * unit * float(offset)
		button.draw_polyline(PackedVector2Array([
			middle + Vector2(-reach, -6.0 * unit),
			middle + Vector2(reach, 0),
			middle + Vector2(-reach, 6.0 * unit)]), PAGE_CHEVRON, 2.4, true))
	button.pressed.connect(func():
		if not is_instance_valid(_keepsake_layer): return
		_keepsake_layer.select_offset(offset)
		_update_keepsake_labels()
		frame_selected())
	return button

func _box_label(font_size: int, color: Color, parent: Node) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

## Every Hard mark (HardMode.marks()) and whether the server hosts together
## Hard rooms: Hard upgrades show on the keepsakes, and the gold top is offered.
## `full_journey`: whether the player has it (which keepsake is the next one).
func set_hard(marks: Dictionary, together: bool, full_journey: bool = false) -> void:
	_hard_marks = marks.duplicate(true)
	_together_hard = together
	_full_journey = full_journey
	if is_instance_valid(_keepsake_layer):
		_keepsake_layer.full_journey = full_journey
		_keepsake_layer.set_marks(_keepsakes, _hard_marks, _together_hard)
	_update_keepsake_labels()

func _update_keepsake_labels() -> void:
	if not is_instance_valid(_keepsake_box): return
	var item: Dictionary = _keepsake_layer.selected_item() if is_instance_valid(_keepsake_layer) else {}
	_keepsake_controls.visible = not item.is_empty()
	_update_page_buttons()
	_keepsake_count.text = _keepsake_layer.count_line() if is_instance_valid(_keepsake_layer) else ""
	_keepsake_status.text = str(item.get("line", ""))
	_update_explore_action()
	if item.is_empty(): return
	_keepsake_title.text = str(item.name)
	KeepsakeCard.show_marks(_keepsake_variant_icons, item)
	if _keepsake_controls.custom_minimum_size.x > 0:
		_place_keepsake_heading(_keepsake_controls.custom_minimum_size.x)

## Previous/Next show only outside explore mode and with 2 or more keepsakes to page through.
func _update_page_buttons() -> void:
	var paging: bool = not _exploring and is_instance_valid(_keepsake_layer) and _keepsake_layer.shown_ids().size() >= 2
	for page: Button in _page_buttons: page.visible = paging

## Whether a keepsake's tap is playing (Main draws at full rate meanwhile).
func keepsake_playing() -> bool:
	return is_instance_valid(_keepsake_layer) and _keepsake_layer.playing()

func _is_active() -> bool:
	return is_inside_tree() and is_visible_in_tree() and _foreground and is_instance_valid(_world) and _world.visible and _world.home_view and _world.terrain==_terrain and _world.home_presentation_owner==get_instance_id() and _active.is_valid() and _active.call()

func _allowed(point: Vector2) -> bool:
	for action: Control in _header_actions:
		if is_instance_valid(action) and action.is_visible_in_tree() and action.get_global_rect().has_point(point): return false
	if is_instance_valid(_keepsake_box) and _keepsake_box.visible and _keepsake_box.get_global_rect().has_point(point): return false
	for control: Control in [_explore_button, _explore_back, _stick, _explore_action, _react]:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(point): return false
	# The open faces card keeps its taps.
	if is_instance_valid(_react) and _react.faces_open() and _react.faces_card.panel_rect().has_point(point): return false
	# The menu panel keeps its own presses; only Explore has the whole screen.
	if not _exploring and point.x < global_position.x + UiTokens.HOME_PANEL_WIDTH: return false
	return _stage_rect().has_point(point) and not (is_instance_valid(_reset) and _reset.visible and _reset.get_global_rect().has_point(point))

func _input(event: InputEvent) -> void:
	# Any press ends a level-up moment at once; the press itself goes on to whatever it was for.
	if not _levelups.is_empty() and ((event is InputEventScreenTouch and event.pressed) or (event is InputEventMouseButton and event.pressed)): _end_levelups()
	if not _is_active() or (input_blocked.is_valid() and input_blocked.call()):
		_cancel_gesture()
		return
	_track_tap(event)
	if _gesture(event): get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	if not _is_active(): return
	# Taps begin only here, so menus and dialogs above the stage keep their input.
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		_begin_tap(event.index, event.position + global_position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != CameraExploration.SYNTHETIC_MOUSE:
		_begin_tap(MOUSE_TAP, event.position + global_position)
	# GUI events use local positions; the shared controller takes viewport ones.
	if event is InputEventMouse or event is InputEventGesture:
		var screen_event := event.duplicate()
		screen_event.position += global_position
		if _gesture(screen_event): accept_event()

## The gesture controller for the current mode, and the camera size it is relative to.
func _view() -> CameraExploration:
	return _explore_view if _exploring else _exploration

func _base_size() -> float:
	return EXPLORE_SIZE if _exploring else DEFAULT_SIZE

## One event through the current mode's controller. A pinch or a trackpad
## magnify moves the camera with the fingers, finishing any ease still under
## way, so it stays in the mode's bounds; wheel steps and Reset view ease in.
func _gesture(event: InputEvent) -> bool:
	var before := zoom_target
	_view().zoom_ratio = zoom_target / _base_size()
	var handled := _view().handle_event(event)
	if handled: _pan_goal = null
	_sync_zoom()
	if (event is InputEventScreenDrag or event is InputEventMagnifyGesture) and zoom_target != before:
		zoom_size = zoom_target
	return handled

func _sync_zoom() -> void:
	var low := EXPLORE_MIN_SIZE if _exploring else MIN_SIZE
	var high := EXPLORE_MAX_SIZE if _exploring else MAX_SIZE
	zoom_target = clampf(_view().zoom_ratio * _base_size(), low, high)
	if is_equal_approx(zoom_target, low): zoom_target = low
	if is_equal_approx(zoom_target, high): zoom_target = high

func _zoom(factor: float) -> void:
	_view().zoom_ratio = zoom_target / _base_size()
	_view().zoom(factor)
	_sync_zoom()

func _cancel_gesture() -> void:
	_exploration.cancel_gesture()
	_explore_view.cancel_gesture()
	_tap = {}

func _begin_tap(index: int, point: Vector2) -> void:
	_tap = {}
	if _touches.size() > 1 or not _allowed(point): return
	# Spirits win a tap near them; otherwise a tap near a keepsake selects it.
	var keepsake := ""
	var role := "" if _greeting_left > 0.0 else _spirit_role_near(point)
	if role.is_empty():
		if is_instance_valid(_keepsake_layer): keepsake = _keepsake_layer.pick(_world.camera, point)
		if keepsake.is_empty(): return
	_tap = {"index": index, "start": point, "msec": Time.get_ticks_msec(), "keepsake": keepsake, "role": role}

func _track_tap(event: InputEvent) -> void:
	# Any second finger, drag, wheel, pan button or long hold turns a tap into a gesture.
	if _tap.is_empty(): return
	var index: int = _tap.index
	if event is InputEventScreenTouch:
		if event.index != index or event.canceled: _tap = {}
		elif not event.pressed: _finish_tap(event.position)
	elif event is InputEventScreenDrag:
		if event.index == index and event.position.distance_to(_tap.start) > TAP_SLOP: _tap = {}
	elif event is InputEventMouse:
		if event.device == CameraExploration.SYNTHETIC_MOUSE: return
		if event is InputEventMouseButton:
			if event.button_index != MOUSE_BUTTON_LEFT or index != MOUSE_TAP: _tap = {}
			elif not event.pressed: _finish_tap(event.position)
		elif index == MOUSE_TAP and event.position.distance_to(_tap.start) > TAP_SLOP: _tap = {}
	elif event is InputEventGesture:
		_tap = {}

func _finish_tap(point: Vector2) -> void:
	var tap := _tap
	_tap = {}
	if point.distance_to(tap.start) <= TAP_SLOP and Time.get_ticks_msec() - int(tap.msec) <= TAP_MAX_MSEC:
		if str(tap.keepsake).is_empty():
			if tap.get("role") == "a" and not _exploring and own_pip_tapped.is_valid() and own_pip_tapped.call(): return
			_greet()
		elif select_keepsake(str(tap.keepsake)): play_keepsake(str(tap.keepsake))

## Shows a keepsake in the box: its name and what it still needs.
func select_keepsake(id: String) -> bool:
	if not is_instance_valid(_keepsake_layer) or not _keepsake_layer.select_id(id): return false
	_update_keepsake_labels()
	return true

## Plays a keepsake's tap (`rider`: the pip, from Explore's button). A second
## tap while one plays is ignored. Explore's button words follow what it did
## (the lamp woken or put to rest).
func play_keepsake(id: String, rider: Node3D = null) -> bool:
	var played: bool = is_instance_valid(_keepsake_layer) and _keepsake_layer.play(id, rider)
	_update_explore_action()
	return played

## Explore's action button names the keepsake the spirit stands by, once it is earned.
func _update_explore_action() -> void:
	if not is_instance_valid(_explore_action): return
	var item: Dictionary = _keepsake_layer.selected_item() if is_instance_valid(_keepsake_layer) else {}
	var near: bool = _exploring and _actors.has("a") and is_instance_valid(_keepsake_layer) and _keepsake_layer.nearest(_actors.a.position, EXPLORE_NOTICE) == str(item.get("id", "-"))
	_explore_action.visible = near and item.get("playable", false)
	if _explore_action.visible: _explore_action.text = str(item.action)

func _greet() -> void:
	# Presentation only: both spirits share the meet greeting, then wander again.
	if _greeting_left > 0.0 or not _is_active() or not _world.greet_home_spirits(): return
	_greeting_left = SpiritVisual.GREETING_DURATION
	for role: String in _rests:
		_rests[role] = maxf(float(_rests[role]), SpiritVisual.GREETING_DURATION)

func _spirit_near(point: Vector2) -> bool:
	return not _spirit_role_near(point).is_empty()

## The role of the spirit nearest a tap ("a" is the player's own), or "" when none is near.
func _spirit_role_near(point: Vector2) -> String:
	# Each spirit projects to a feet-to-crown segment with a generous radius.
	var camera: Camera3D = _world.camera
	if not is_instance_valid(camera): return ""
	var best := ""
	var best_distance := TAP_RADIUS
	for role: String in _actors:
		var actor: Node3D = _actors[role]
		if not is_instance_valid(actor) or not actor.is_visible_in_tree(): continue
		var feet := actor.to_global(Vector3(0,0.1,0))
		var crown := actor.to_global(Vector3(0,1.0,0))
		if camera.is_position_behind(feet) or camera.is_position_behind(crown): continue
		var closest := Geometry2D.get_closest_point_to_segment(point,camera.unproject_position(feet),camera.unproject_position(crown))
		var distance := closest.distance_to(point)
		if distance <= best_distance:
			best = role
			best_distance = distance
	return best

func _reset_view() -> void:
	_pan_goal = null
	_view().reset_view()
	zoom_target = _base_size()

## Whether the island is still folding (see _ready).
func folding() -> bool:
	return not _fold_job.is_empty()

func _process(delta: float) -> void:
	if not _fold_job.is_empty() and StaticBatch.step(_fold_job, FOLD_SLICE_USEC): _fold_job = {}
	if not _is_active():
		_cancel_gesture()
		# Leaving Home ends a moment at once, so the pack is never left hidden.
		_end_levelups()
		if _pip_bonk != null: _pip_bonk.end()
		return
	_step_levelups(delta)
	var step := clampf(delta,0.0,0.05)
	_pip_bonk.advance(step)
	_step_reactions(step)
	# Same clock as the spirits' own greeting, so the debounce ends with it.
	_greeting_left = maxf(0.0,_greeting_left-step)
	# Home's own refresh can turn part of the menu back on (the Full Journey
	# offer); it stays hidden until Back.
	if _exploring:
		for node: CanvasItem in _explore_hidden:
			if is_instance_valid(node) and node.visible: node.visible = false
	_layout_if_changed()
	# Settled sizes stop changing, so a still camera draws nothing new.
	if _world.reduced_motion or absf(zoom_size-zoom_target) < 0.001: zoom_size = zoom_target
	else: zoom_size = lerpf(zoom_size,zoom_target,1.0-exp(-12.0*step))
	_ease_pan(step)
	_frame_camera()
	# A keepsake left on (the lighthouse's beam) turns only while Home runs.
	if is_instance_valid(_keepsake_layer):
		_keepsake_layer.advance_held(step)
		_keepsake_layer.wind_cranks(step)
		_world.note_motion("drawbridge", "drawbridge", _keepsake_layer.bridge_motion())
	_world.update_spirit_attention()
	for role: String in _actors:
		var actor: Node3D = _actors[role]
		var previous := actor.position
		if _exploring and role == "a":
			_walk(actor, step)
		elif not _world.reduced_motion:
			if float(_rests[role])>0:
				_rests[role] = maxf(0,float(_rests[role])-step)
			elif actor.position.distance_to(_goals[role])<0.025:
				_arrive(role)
			else:
				var candidate := actor.position.move_toward(_goals[role],WALK_SPEED*step)
				if _step_clear(role,candidate):
					actor.position = candidate
				else:
					_choose_goal(role)
		_world.actor_targets[role] = actor.position
		# A keepsake ride carries the explorer: it turns to the way it goes, and
		# its feet do not walk.
		if _exploring and role == "a" and is_instance_valid(_keepsake_layer) and _keepsake_layer.riding(): actor.advance_carried(step,_world.reduced_motion)
		else: actor.advance_motion(actor.position-previous,step,_world.reduced_motion)
	_world.finish_spirit_motion()

## Eases Home's view toward a keepsake the card picked (frame_selected()).
func _ease_pan(step: float) -> void:
	if _pan_goal == null or _exploring: return
	var goal: Vector2 = _pan_goal
	if _world.reduced_motion or _exploration.pan.distance_to(goal) < 0.002:
		_exploration.pan = goal
		_pan_goal = null
	else:
		_exploration.pan = _exploration.pan.lerp(goal, 1.0 - exp(-8.0 * step))

## Pans Home's view, within its bounds, so the selected keepsake stands in the
## island stage, when the card picks one that is off it.
func frame_selected() -> void:
	if _exploring or not is_instance_valid(_keepsake_layer) or not is_instance_valid(_world) or not is_instance_valid(_world.camera): return
	var camera: Camera3D = _world.camera
	var screen := camera.unproject_position(_keepsake_layer.to_global(_keepsake_layer.selected_point()))
	var stage := _stage_rect()
	var room := stage.grow_individual(-80, -110, -80, -200)
	if room.has_point(screen): return
	var delta := stage.get_center() - screen
	var height := maxf(get_viewport_rect().size.y, 1.0)
	_pan_goal = (_exploration.pan + Vector2(-delta.x, delta.y) * (zoom_target / DEFAULT_SIZE) / height).clamp(-_exploration.maximum_pan, _exploration.maximum_pan)

func _frame_camera() -> void:
	var camera: Camera3D = _world.camera
	var viewport := get_viewport_rect()
	var rect := _stage_rect()
	var zoom := clampf((DEFAULT_SIZE-zoom_size)/(DEFAULT_SIZE-MIN_SIZE),0,1)
	var center := _floor.get_center()
	# Zoom toward the spirits; the keepsakes on the other island are a pan away.
	var focus_target := Vector3(center.x,0.35,center.y)
	var focus := Vector3.ZERO.lerp(focus_target,zoom)
	if _exploring: focus = _explore_focus + Vector3(0, 0.35, 0)
	camera.global_transform = _camera_transform
	camera.global_position += _world.global_basis*focus
	# KEEP_HEIGHT is the existing orthographic camera mode. A taller screen
	# grows the size until the stage shows the island as wide as the authored
	# frame's stage does (kit/view_fit.gd); a phone keeps zoom_size itself.
	var authored := _stage_in(Rect2(Vector2.ZERO, ViewFit.BASE))
	# Measured on the whole screen: a cutout inset never zooms a 16:9 phone out.
	var whole := _stage_in(Rect2(Vector2.ZERO, viewport.size))
	var fit := ViewFit.fit(1.0, whole.size.x/maxf(viewport.size.y,1), authored.size.x/ViewFit.BASE.y)
	camera.size = zoom_size*fit
	# Offsets place the world in the clear right-side stage at every supported
	# landscape width.
	var units_per_pixel := zoom_size*fit/maxf(viewport.size.y,1)
	var offset := rect.get_center()-viewport.get_center()
	camera.h_offset = -offset.x*units_per_pixel
	camera.v_offset = offset.y*units_per_pixel
	if not _exploring: _exploration.apply_pan(camera, DEFAULT_SIZE*fit)

## The Explore button, and while exploring a Back button and the joystick.
func _create_explore_controls() -> void:
	_explore_button = _pill("HomeExplore", PlayerCopy.HOME_EXPLORE, EXPLORE_ICON)
	_explore_button.pressed.connect(set_exploring.bind(true))
	add_child(_explore_button)
	_explore_back = Button.new()
	_explore_back.name = "HomeExploreBack"
	_explore_back.text = PlayerCopy.HOME_EXPLORE_BACK
	_explore_back.custom_minimum_size = Vector2(116, 48)
	_explore_back.add_theme_font_size_override("font_size", 18)
	_explore_back.pressed.connect(set_exploring.bind(false))
	_explore_back.visible = false
	add_child(_explore_back)
	_stick = Joystick.new()
	_stick.name = "HomeExploreStick"
	_stick.visible = false
	add_child(_stick)
	_stick.size = Vector2(Joystick.HIT_SIZE, Joystick.HIT_SIZE)
	# The chapters' action button, in the same place: the nearby keepsake's own words.
	_explore_action = Button.new()
	_explore_action.name = "HomeExploreAction"
	_explore_action.custom_minimum_size = Vector2(210, 64)
	_explore_action.size = Vector2(210, 64)
	_explore_action.mouse_filter = Control.MOUSE_FILTER_STOP
	_explore_action.visible = false
	# The keepsake it sets off plays its own sound.
	ButtonTicks.quiet(_explore_action)
	_explore_action.pressed.connect(func() -> void:
		var item: Dictionary = _keepsake_layer.selected_item() if is_instance_valid(_keepsake_layer) else {}
		if not item.is_empty(): play_keepsake(str(item.id), _actors.get("a") if _exploring else null))
	add_child(_explore_action)

## Reactions on Home: the chapters' React pill and faces card with the player's
## own reaction slots, played by the chapters' reaction player on the player's
## pip, so a face, its bubble, its pop, the cooldown and the cap are a turn's.
## Kept on this phone only: nothing is sent or saved but the last face the pill shows.
func _create_reactions() -> void:
	if not _actors.has("a"): return
	var settings := {"reduced_motion": _world.reduced_motion}
	_reactions = RunReactionPlayer.new()
	_reactions.world = _world
	_reactions.hud = self
	_reactions.soundscape = soundscape
	_reactions.settings = settings
	_reactions.actor_keys = {"p0": "a"}
	_reactions.begin("p0")
	_react = RunReactions.new()
	_react.name = "HomeReactions"
	_react.context = {"local": true}
	_react.settings = settings
	_react.reacted.connect(_react_on_home)
	add_child(_react)
	_react.visible = _exploring

## A face tapped on Home: the player's pip makes it now, as in a turn.
func _react_on_home(face: String) -> void:
	var tick := _react_tick()
	if _reactions.react(tick, face): _reactions.show_pill(_react, tick)

## Home's clock in turn ticks, run only while Home is active.
func _react_tick() -> int:
	return int(_react_seconds * RunReactionPlayer.Track.TICK_RATE)

func _step_reactions(step: float) -> void:
	if _reactions == null: return
	_react_seconds += step
	_reactions.show_pill(_react, _react_tick())

func is_exploring() -> bool:
	return _exploring

## The controls that belong to each mode: Explore and the keepsake paging
## arrows outside it, Back and the joystick inside it.
func _show_explore_controls() -> void:
	_stick.visible = _exploring
	_explore_back.visible = _exploring
	_explore_button.visible = not _exploring
	# React shows only while exploring (hiding it closes its faces card).
	if is_instance_valid(_react): _react.visible = _exploring
	_update_page_buttons()
	_update_explore_action()

## Switches Home into explore mode and back. The menu and header hide while
## exploring and come back as they were; the gold spirit returns to where it
## started.
func set_exploring(on: bool) -> void:
	if on == _exploring or not _actors.has("a"): return
	var actor: Node3D = _actors.a
	_cancel_gesture()
	_exploring = on
	if on:
		# The system Back leaves Explore like the Back button.
		BackLayers.add(self, func() -> void:
			if _is_active(): set_exploring(false))
		_explore_return = {"position": actor.position, "zoom_target": zoom_target}
		# Every Explore starts at the close follow; Home's own view is kept for Back.
		_explore_view.reset_view()
		_explore_hidden.clear()
		if get_parent() != null:
			for node: Node in get_parent().get_children():
				if node != self and node is CanvasItem and (node as CanvasItem).visible:
					_explore_hidden.append(node)
					(node as CanvasItem).visible = false
		_explore_focus = actor.position
		zoom_target = EXPLORE_SIZE
		_explore_recheck = true
		_explore_last = actor.position
	else:
		BackLayers.remove(self)
		_stand("a")
		if is_instance_valid(_keepsake_layer): _keepsake_layer.end_explore()
		for node: CanvasItem in _explore_hidden:
			if is_instance_valid(node): node.visible = true
		_explore_hidden.clear()
		actor.position = _explore_return.get("position", actor.position)
		actor.reset_motion()
		_met.clear()
		_pip_bonk.end()
		_world.actor_targets["a"] = actor.position
		_goals["a"] = actor.position
		zoom_target = float(_explore_return.get("zoom_target", DEFAULT_SIZE))
		if is_instance_valid(_keepsake_layer): _keepsake_layer.shut_bridges()
	# The other spirit picks its next goal by the new mode's rules (in view on
	# Home, clear of the triggers in Explore), not the one it was walking to.
	for role: String in _actors:
		if role != "a": _goals[role] = _actors[role].position
	_stick.release()
	_show_explore_controls()
	if _world.reduced_motion: zoom_size = zoom_target
	_layout()
	_frame_camera()

## One explore step: the joystick moves the spirit across the screen's ground
## directions, anywhere a Home island, isle, bridge or walkway is underfoot and
## no keepsake stands; the camera follows. Only a step that moves the spirit
## asks anything of the keepsakes (what it sets off, the stay it walks in, the
## one it names); a spirit standing still asks nothing. A ride carries the
## spirit itself until it lands.
func _walk(actor: Node3D, step: float) -> void:
	if _keepsake_layer.riding():
		_explore_last = actor.position
		_follow_explorer(actor, step)
		return
	var push: Vector2 = _stick.value
	var from := _explore_last
	for other: String in _met.keys():
		if actor.position.distance_to(_actors[other].position) >= PipContact.PART_CM * 0.01: _met.erase(other)
	if push.length() > 0.0:
		var across := Vector3(0.832, 0, -0.555)
		var away := Vector3(-0.555, 0, -0.832)
		var move := (across * push.x - away * push.y) * EXPLORE_SPEED * step
		# Straight on, else sliding along whatever is in the way.
		var to: Vector3 = _keepsake_layer.step(actor.position, move)
		var bumped := not _meet_pips("a", actor.position, to)
		if not bumped: actor.position = to
		# A step cut at the island's edge teeters like a level's (kit/edge_teeter.gd).
		var asked := Vector2(move.x, move.z)
		var drop: bool = not bumped and _keepsake_layer.drop_ahead(from, move.normalized())
		_teeter_at_drop(actor, "a", step, asked, Vector2(actor.position.x - from.x, actor.position.z - from.z), drop)
	else: _teeter_at_drop(actor, "a", step, Vector2.ZERO, Vector2.ZERO, false)
	var moved := actor.position != from
	if moved: _stand("a")
	elif push.length() == 0.0 and not _sitting.has("a"):
		# A pip that stops on a seat's spot sits down on it.
		var seat: Dictionary = _keepsake_layer.seat_near(actor.position, _sitting.values())
		if not seat.is_empty(): _sit("a", seat)
	if moved:
		_keepsake_layer.walked(from, actor.position, actor)
		if not _keepsake_layer.riding(): actor.position.y = _keepsake_layer.ground_height(actor.position)
	_explore_last = actor.position
	if moved or _explore_recheck:
		_explore_recheck = false
		# A bridge pulls taut as the spirit comes near and carries it only once it
		# is (home_keepsake_layer.gd).
		_keepsake_layer.update_bridges(actor.position)
		var near: String = _keepsake_layer.nearest(actor.position, EXPLORE_NOTICE)
		if not near.is_empty() and near != str(_keepsake_layer.selected_item().get("id", "")): select_keepsake(near)
		else: _update_explore_action()
	_follow_explorer(actor, step)

## Whether the walked pip `role` may step from `from` to `to` among the others, by the
## levels' own rule (core/physical/pip_contact.gd): walking into one stops it there with
## a bonk, once until they part; only it gives way, and a step off or past is free.
## Where there is no room to go round, it squeezes past instead, so nothing is shut in.
func _meet_pips(role: String, from: Vector3, to: Vector3) -> bool:
	var way := Vector2(to.x - from.x, to.z - from.z).normalized()
	var heading := Vector2i((way * 1000.0).round())
	for other: String in _actors:
		if other == role: continue
		var there: Vector3 = _actors[other].position
		if _met.get(other, false) or absf(there.y - from.y) >= PipContact.BODY_CM * 0.01: continue
		if not PipContact.meets(_cm(from), _cm(to), heading, _cm(there)): continue
		var aside := Vector3(-way.y, 0.0, way.x) * (PipContact.BODY_CM * 0.01)
		if not _keepsake_layer.walkable(there + aside) and not _keepsake_layer.walkable(there - aside):
			_met[other] = true
			_pip_bonk.squeeze(role, other)
			continue
		if not _met.has(other):
			_met[other] = false
			_bonk(role, other)
		return false
	return true

static func _cm(point: Vector3) -> Vector2i:
	return Vector2i(roundi(point.x * 100.0), roundi(point.z * 100.0))

## The levels' bonk (kit/pip_bonk.gd) with their sound and a tap. A seated pip keeps its
## seat, as a resting one does in a level; a wandering one stands for the little hop.
func _bonk(role: String, other: String) -> void:
	_stand(role)
	_rests[other] = maxf(float(_rests[other]), SpiritVisual.BONK_DURATION)
	_pip_bonk.bonk(role, other)
	if play_cue.is_valid(): play_cue.call("pips_bonk", 0)
	if play_haptic.is_valid(): play_haptic.call()

## The explorer faces its stick and wobbles at a drop, the shared rules
## (SpiritVisual.set_stick, kit/edge_teeter.gd).
func _teeter_at_drop(actor: Node3D, slot: String, step: float, asked: Vector2, got: Vector2, drop: bool) -> void:
	actor.set_stick(asked.normalized(), EdgeTeeter.walks_on(asked, got))
	var toward := _edge_teeter.check(slot, step, asked, got, drop)
	if toward == Vector2.ZERO: return
	actor.play_teeter(toward, _world.reduced_motion)
	_world.teetered.emit(slot)

func _follow_explorer(actor: Node3D, step: float) -> void:
	_explore_focus = actor.position if _world.reduced_motion else _explore_focus.lerp(actor.position, 1.0 - exp(-8.0 * step))

## Whether a wandering spirit may head for `goal`: on its island, clear of the
## keepsakes and the other spirit, and in view on Home. In Explore the camera
## follows the explorer, so the other spirit roams its island out of view too,
## but never toward a keepsake's trigger or stay, where the explorer sets one off.
func _goal_clear(role: String, goal: Vector3) -> bool:
	if not _floor.has_point(Vector2(goal.x,goal.z)): return false
	if is_instance_valid(_keepsake_layer) and _keepsake_layer.blocks_step(_actors[role].position, goal, SPIRIT_CLEARANCE): return false
	for other: String in _actors:
		if other!=role and goal.distance_to(_actors[other].position)<SEPARATION: return false
	if _exploring: return not (is_instance_valid(_keepsake_layer) and _keepsake_layer.near_trigger(goal, TRIGGER_ROOM))
	return _in_view(goal)

## Whether a wandering spirit may take a step to `to`: on its island, never
## deeper into a keepsake, nearer the other spirit or (on Home) out of view than
## it already is, and in Explore never from outside a trigger's room into one.
## So a spirit put where it should not stand (the explorer put back from
## Explore where the other has wandered) always walks out of it.
func _step_clear(role: String, to: Vector3) -> bool:
	var from: Vector3 = _actors[role].position
	if _away.has(role) or _seat_walk.has(role):
		# On a seat's route (over a keepsake isle's bridge): the layer's ground, not the island's floor.
		# Out on the isle it walks back whatever the bridge does; going out it was checked taut when chosen.
		if not is_instance_valid(_keepsake_layer) or _keepsake_layer.blocks_step(from, to, SPIRIT_CLEARANCE): return false
		for other: String in _actors:
			if other != role and to.distance_to(_actors[other].position) < SEPARATION and to.distance_to(_actors[other].position) < from.distance_to(_actors[other].position): return false
		return true
	if not _floor.has_point(Vector2(to.x,to.z)): return false
	if is_instance_valid(_keepsake_layer) and _keepsake_layer.blocks_step(from, to, SPIRIT_CLEARANCE): return false
	for other: String in _actors:
		if other==role: continue
		var apart := to.distance_to(_actors[other].position)
		if apart<SEPARATION and apart<from.distance_to(_actors[other].position): return false
	if _exploring: return not (is_instance_valid(_keepsake_layer) and _keepsake_layer.near_trigger(to, TRIGGER_ROOM) and not _keepsake_layer.near_trigger(from, TRIGGER_ROOM))
	return not _in_view(from) or _in_view(to)

## Whether a spirit standing at `point` shows whole in Home's stage.
func _in_view(point: Vector3) -> bool:
	var safe := _stage_rect().grow(-42)
	return safe.has_point(_world.camera.unproject_position(_world.to_global(point))) and safe.has_point(_world.camera.unproject_position(_world.to_global(point+Vector3(0,1.15,0))))

## A wandering pip reached its goal: walks on along a seat's path, sits down when it is at the
## seat (for a while), walks the path back out when it has sat, else stands (if it was
## sitting) and picks the next goal.
func _arrive(role: String) -> void:
	if _seat_walk.has(role):
		var walk: Dictionary = _seat_walk[role]
		var ahead: Array = walk.ahead
		if not ahead.is_empty():
			_goals[role] = ahead.pop_front()
			return
		_seat_walk.erase(role)
		if walk.going_in and _seat_goal.has(role):
			_sit_down(role)
		else: _choose_goal(role)
		return
	if _seat_goal.has(role) and not _sitting.has(role):
		_sit_down(role)
		return
	var path: Array = _seat_goal.get(role, {}).get("path", [])
	if _sitting.has(role) and path.size() > 1:
		# Sat long enough: up, and back out along the path it came by.
		_stand(role)
		_seat_goal.erase(role)
		_walk_seat_path(role, path.duplicate(), false)
		return
	_choose_goal(role)

func _sit_down(role: String) -> void:
	_sit(role, _seat_goal[role])
	_rests[role] = _random.randf_range(SIT_MIN, SIT_MAX)

## `role` walks `points` one after the other (in order when going in, from the seat out otherwise).
func _walk_seat_path(role: String, points: Array, going_in: bool) -> void:
	if not going_in:
		points.reverse()
		points.pop_front()
	_goals[role] = points.pop_front()
	_seat_walk[role] = {"ahead": points, "going_in": going_in}
	_rests[role] = 0.0

## `role` sits on `seat` (a layer seats() entry): faces the way it looks and the
## sit pose (spirit_idle.gd) eases its body onto the seat's top.
func _sit(role: String, seat: Dictionary) -> void:
	var actor: Node3D = _actors[role]
	var holder := actor.get_parent() as Node3D
	if holder == null: return
	actor.facing_target = float(seat.face)
	actor.set_pose(SpiritVisual.SpiritIdle.SIT, {"seat": holder.to_global(seat.top), "seat_radius": float(seat.radius)}, _world.reduced_motion)
	_sitting[role] = seat.key
	if is_instance_valid(_keepsake_layer): _keepsake_layer.occupy(seat.key, true)

## `role` gets up (nothing if it is not sitting).
func _stand(role: String) -> void:
	if not _sitting.has(role): return
	if is_instance_valid(_keepsake_layer): _keepsake_layer.occupy(_sitting[role], false)
	_sitting.erase(role)
	var actor: Node3D = _actors.get(role)
	if is_instance_valid(actor) and actor.pose() == SpiritVisual.SpiritIdle.SIT: actor.set_pose(SpiritVisual.SpiritIdle.REST)

## Sometimes the next goal is a free seat outside a keepsake, in view and clear.
func _seat_for(role: String) -> Dictionary:
	if not is_instance_valid(_keepsake_layer) or _random.randf() > SIT_CHANCE: return {}
	var taken: Array = _sitting.values()
	for other: String in _seat_goal: taken.append(_seat_goal[other].key)
	for seat: Dictionary in _keepsake_layer.seats():
		if seat.inside or taken.has(seat.key): continue
		if str(seat.get("island", "left")) in ["left", "right"]:
			if _exploring: continue
			if _goal_clear(role, seat.stand) and seat.path.all(func(point: Vector3) -> bool: return _goal_clear(role, point)): return seat
			continue
		# A seat on a keepsake isle: the pip must be on the island its bridge leaves, and that bridge pulled
		# taut (the explorer on its plate), so it is a way a pip can really walk.
		var route: Array[Vector3] = _keepsake_layer.seat_route(seat, _floor, SPIRIT_CLEARANCE)
		if route.is_empty() or not _floor.has_point(Vector2(_actors[role].position.x, _actors[role].position.z)): continue
		if _goal_clear_ground(role, route[route.size() - 1]):
			var routed: Dictionary = seat.duplicate()
			routed.path = route
			return routed
	return {}

## `goal` is free of the other pip and not at a keepsake's trigger, wherever on Home's ground it is.
func _goal_clear_ground(role: String, goal: Vector3) -> bool:
	for other: String in _actors:
		if other != role and goal.distance_to(_actors[other].position) < SEPARATION: return false
	return not _keepsake_layer.near_trigger(goal, TRIGGER_ROOM)

func _choose_goal(role: String) -> void:
	_stand(role)
	_seat_goal.erase(role)
	_seat_walk.erase(role)
	var actor: Node3D = _actors[role]
	if _away.has(role):
		var route: Array = _away[role]
		if _floor.has_point(Vector2(actor.position.x, actor.position.z)):
			_away.erase(role)
		else:
			# Out on a keepsake isle with nowhere to be: back the way it came, from the nearest waypoint.
			var near := 1
			for index in range(1, route.size()):
				if actor.position.distance_to(route[index]) < actor.position.distance_to(route[near]): near = index
			_walk_seat_path(role, route.slice(0, near + 1), false)
			return
	var seat := _seat_for(role)
	if not seat.is_empty():
		_seat_goal[role] = seat
		if str(seat.get("island", "left")) in ["left", "right"]: _away.erase(role)
		else: _away[role] = seat.path
		if seat.path.size() > 1: _walk_seat_path(role, seat.path.duplicate(), true)
		else: _goals[role] = Vector3(seat.stand.x, 0.0, seat.stand.z)
		_rests[role] = _random.randf_range(0.2, 0.6)
		return
	for attempt in range(12):
		var candidate := Vector3(_random.randf_range(_floor.position.x,_floor.end.x),0,_random.randf_range(_floor.position.y,_floor.end.y))
		if actor.position.distance_to(candidate)>0.65 and _goal_clear(role,candidate):
			_goals[role] = candidate
			_rests[role] = _random.randf_range(0.6,1.6)
			return
	_goals[role] = actor.position
	_rests[role] = 0.8

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		_foreground = false
		_cancel_gesture()
		# A held joystick must not keep walking the spirit after a resume.
		if is_instance_valid(_stick): _stick.release()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:
		_foreground = true

## Plays the ability level-up moment due (services/ability_state.gd take_levelup: once per level reached, kept
## across restarts) on each Home pip that wears the pack, then keeps every moment running by `delta`.
func _step_levelups(delta: float) -> void:
	if _levelup_due and not folding():
		_levelup_due = false
		var due: Dictionary = AbilityState.shared().take_levelup()
		if not due.is_empty():
			for role: String in _actors:
				var moment: RefCounted = AbilityLevelUp.start(_actors[role], str(due.id), int(due.from), int(due.level), _world.reduced_motion)
				if moment != null: _levelups.append(moment)
			if not _levelups.is_empty(): Soundscape.play_on(self, "ui_ability_up_%d" % mini(int(due.level), 3))
	for moment: RefCounted in _levelups.duplicate():
		if not moment.advance(delta): _levelups.erase(moment)

## True while a level-up moment is due or playing, so a card waits for it.
func moment_running() -> bool:
	return _levelup_due or not _levelups.is_empty()

func _end_levelups() -> void:
	for moment: RefCounted in _levelups: moment.finish()
	_levelups.clear()

func _exit_tree() -> void:
	_end_levelups()
	if _pip_bonk != null: _pip_bonk.end()
	# The island is marked folded from the start: a fold still running ends
	# here, so the island never stays half folded once this stage has gone.
	if not _fold_job.is_empty():
		StaticBatch.step(_fold_job, 0)
		_fold_job = {}
	_cancel_gesture()
	for node: CanvasItem in _explore_hidden:
		if is_instance_valid(node): node.visible = true
	_explore_hidden.clear()
	# A ride or a stay ends now, before the pip is put back below, so nothing
	# of the layer's Tween moves it after Home has gone.
	if is_instance_valid(_keepsake_layer):
		_keepsake_layer.end_explore()
		_keepsake_layer.stop_play()
		_keepsake_layer.queue_free()
	# Nothing reports the bridge after this stage is gone, so its reel is
	# released here instead of running on to the motion cap.
	if is_instance_valid(_world): _world.note_motion("drawbridge", "drawbridge", 0)
	if not is_instance_valid(_world) or _world.home_presentation_owner!=get_instance_id(): return
	for saved_prop: Dictionary in _hidden_props:
		if is_instance_valid(saved_prop.node): saved_prop.node.visible = saved_prop.visible
	# Keep normalized exploration, never the already-composed camera transform.
	# Leaving mid-Explore keeps Home's view from before it, not the close follow.
	if _exploring:
		var before := float(_explore_return.get("zoom_target", DEFAULT_SIZE))
		_retained_view = {"zoom_target": before, "zoom_size": before, "pan": _exploration.pan}
	else:
		_retained_view = {"zoom_target": zoom_target, "zoom_size": zoom_size, "pan": _exploration.pan}
	_world.home_presentation_owner = 0
	if is_instance_valid(_keepsake_layer): _keepsake_layer.shut_bridges(true)
	# The greeting is Home-only; never carry it into the next screen.
	if _greeting_left > 0.0:
		for role: String in _actors:
			if is_instance_valid(_actors[role]) and _world.actors.get(role)==_actors[role]: _actors[role].end_greeting()
	_greeting_left = 0.0
	# Gameplay can set home_view=false before removing the menu. Its static
	# camera still needs the home-only focus translation and offsets restored.
	if is_instance_valid(_camera) and _world.camera==_camera:
		_camera.global_transform = _camera_transform
		_camera.size = _camera_size
		_camera.h_offset = _camera_offsets.x
		_camera.v_offset = _camera_offsets.y
	if not _world.home_view or _world.terrain!=_terrain: return
	for role: String in _saved:
		if is_instance_valid(_actors[role]) and _world.actors.get(role)==_actors[role]:
			_actors[role].position = _saved[role].position
			_actors[role].visible = _saved[role].visible
			_actors[role].reset_motion()
			_world.actor_targets[role] = _saved[role].target

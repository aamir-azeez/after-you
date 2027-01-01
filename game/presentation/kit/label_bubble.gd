extends Node3D
## World kit: a speech bubble that names a lever, switch or pad. One rounded
## body with a tail floats over the control and points down at it; inside sit
## one pill per value, so a selector reads as a single choice with the current
## value filled and the others dimmed. A single word (a pad's name) uses the
## same bubble with no pill. Values are passed raw ("low", "stowed") and shown
## upper-cased, or under a name the caller gives (a chapter descriptor's
## "selector_names").
##
##   var bubble := LabelBubble.create(terrain, lever_top, ["rose", "moss"], "rose")
##   bubble.set_selected("moss")      # every frame is fine: colours only
##   bubble.highlight(1, rose_colour) # by index, with the chosen pill's own fill
##   bubble.set_lift(0.6)             # rise clear of a spirit standing behind it
##   bubble.set_lean(-1.1)            # slide aside on screen, past a spirit
##   bubble.set_anchor(knob_top)      # the tip follows a lever as it tilts
##   bubble.set_bob(true)             # gentle idle bob, off by default
##   bubble.advance_bob(delta)        # from the world's clock, so it stops with it
##
## Sentence mode says one short sentence instead: the text keeps its own case
## and wraps onto a second line, under the same body and tail.
##
##   var hint := LabelBubble.new()
##   hint.build_sentence(terrain, lever_top, "Not quite yet…")
##   hint.set_sentence("Hmm, this crossing needs the sluice running…")
##
## Icon mode shows one small icon instead: a white svg from assets/ui inked
## like letters, or a full colour picture (tint WHITE), in the same body and
## tail: the crossed-out item sign (kit/hands_signs.gd, kit/crossed_item.gd).
##
##   var sign := LabelBubble.new()
##   sign.build_icon(terrain, ladder_foot, picture, 0.0, Color.WHITE)
##   sign.set_icon(other_picture)     # only swaps the texture, if it differs
##
## The tail's tip never leaves its anchor. A lift, a lean or the bob moves the
## body, pills and letters; the tail stretches (and leans, when its tip lies
## beyond the body's straight edge) so its tip stays on the anchor on the fixed
## journey view plane. A tail never grows past MAX_TAIL: a lift that would
## need more is cut short.
##
## The body faces the camera; the tail below it stands on its anchor's upright
## card (the plane through the anchor holding world up and screen right), so a
## spirit standing at the control hides the stretch of tail that runs behind
## it, as it hides the control itself. The journey camera is orthographic, so
## only depth changes: nothing moves on screen.
##
## The node sits at its parent's origin, so every piece keeps parent-space
## positions. `labels` holds one Label3D per value; each carries meta "backing",
## its pill: a MeshInstance3D with its own QuadMesh and StandardMaterial3D,
## because worlds may resize, recolour or restyle a single pill (Turn of the
## Tide re-lays its pills, Long Way Home tints the lamp's chosen pill).
##
## Shared once for every bubble: the body shader, its four material variants,
## the unit body quad, the pill texture and the font. Nothing is allocated per
## frame; a highlight only changes colours, the body takes on another cached
## variant's look, and the body refits only when its pills move or resize. Each
## body wears its own material (made once, copying its variant) holding its
## tail's stretch and sink as plain uniforms, sent only when they change. Never
## instance uniforms: GL Compatibility reads those from one shared texture by a
## per-draw offset, and on phones bubbles rebuilt in a later turn read garbage
## there and threw their tails all over the screen.

const LazyScripts = preload("res://services/lazy_scripts.gd")
const NUNITO = preload("res://assets/fonts/nunito.ttf")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
## Letters stay at 30 px: worlds that restyle pills scale pixel_size from it.
const FONT_SIZE := 30
const PIXEL_SIZE := 0.0092
const INK := Color("21403a")
## The chosen value: a deep teal pill with cream letters.
const ACTIVE_FILL := Color("2c6458")
const ACTIVE_INK := Color("fff6e2")
const DIM := 0.42
const CLEAR := Color(1, 1, 1, 0)
## The body: warm cream for dark letters, deep teal for light ones.
const FILL := Color("fff6e2")
const EDGE := Color("b98d5f")
const DARK_FILL := Color("1b4740")
const DARK_EDGE := Color("e9edd6")
const PILL_HEIGHT := 0.36
## Sentence mode: a sentence wider than this on one line (metres) takes two.
const SENTENCE_WIDTH := 3.2
const PILL_PAD := 0.12
const GAP := 0.04
const PAD := Vector2(0.07, 0.07)
const TAIL := 0.18
const EDGE_WIDTH := 0.028
const RADIUS := 0.20
## Pills sit this far nearer the camera than the body, letters twice as far,
## so the layers never share a depth. Draw order is body (priority 0, writes
## depth so scenery behind never shows through), pills (1), letters (2), the
## same layer as spirits' badges, which never test depth.
const NUDGE := 0.03
## Below the body's straight edge the tail turns from the body's depth onto
## its anchor's card within this height (metres on screen).
const NECK := 0.05
## The journey worlds' camera offset, used to lay out pills before a camera
## exists (see cooperative_world._frame_camera). A world whose level stands
## its camera elsewhere (camera_from(), kit/view_fit.gd: a lower follow angle)
## gives its bubbles that view instead (`view`); the static helpers take it too.
const VIEW := Vector3(3, 13, 10)
## The body's z scale carries the tail's sideways offset (the quad is flat,
## so z scale is otherwise unused): scale.z = TAIL_CODE + offset in metres.
const TAIL_CODE := 8.0
const BOB_HEIGHT := 0.035
## The room a dodging bubble leaves between itself and a control or the screen's foot (pixels).
const SCREEN_GAP := 8.0
const BOB_SPEED := 2.1
## The longest a tail may grow (metres on screen), settled length included:
## room for the highest lift any chapter asks for (Turn of the Tide climbs its
## tide bubble about 2.4 m over a spirit and its gauges, a 1.7 m tail).
const MAX_TAIL := 2.0
## The body's shader uniform: how much longer than TAIL the tail is
## drawn, so its tip reaches the anchor wherever the body stands.
const STRETCH := &"tail_stretch"
## A tail never runs flatter than this: its sideways run is at most this many
## times its drop (about 34 degrees), so it still points down at its anchor
## instead of lying along the body's edge. Placement lifts the body for it.
const MAX_RUN := 1.5
## How quickly a body glides to a new lean or lift (per second, exponential).
const GLIDE := 14.0
## The body's shader uniform: how far behind the body's centre (metres
## along the view) the tail's tip lies, on its anchor's card.
const SINK := &"tail_sink"

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_always%s;
uniform vec4 fill : source_color;
uniform vec4 edge : source_color;
uniform float edge_width = 0.028;
uniform float radius = 0.2;
uniform float tail = 0.18;
uniform float tail_code = 8.0;
uniform float card_slope = 1.25;
uniform float neck = 0.05;
uniform float tail_stretch = 0.0;
uniform float tail_sink = 0.0;
varying vec2 local;
varying vec2 size;
varying float tail_x;
varying float tail_length;

void vertex() {
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	tail_x = length(MODEL_MATRIX[2].xyz) - tail_code;
	// Clamped to the longest tail any world asks for (MAX_TAIL): NaN fails
	// both tests, so a bad value draws a settled tail, never a wild one.
	float stretch = tail_stretch < 2.0 ? max(tail_stretch, -tail) : 0.0;
	float sunk = tail_sink > -8.0 && tail_sink < 8.0 ? tail_sink : 0.0;
	tail_length = tail + stretch;
	// The quad spans the body and the tail below it, down to the tip and wide
	// enough for a tip that lies beyond the body's side. Its four rows: the
	// body's top and straight edge, flat at the body's depth; then the neck
	// and the tip, on the anchor's upright card (tail_sink at the tip, nearer
	// by card_slope per metre up the screen).
	float top = (size.y - tail) * 0.5;
	float tip = -top - tail_length;
	float half_width = max(size.x * 0.5, abs(tail_x) + 0.02);
	float y = top;
	float sink = 0.0;
	if (VERTEX.y < -0.3) {
		y = tip - 0.02;
		sink = sunk + 0.02 * card_slope;
	} else if (VERTEX.y < 0.0) {
		y = -top - min(neck, tail_length * 0.5);
		sink = sunk - (y - tip) * card_slope;
	} else if (VERTEX.y < 0.3) {
		y = -top;
	}
	local = vec2(VERTEX.x * 2.0 * half_width, y);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(MAIN_CAM_INV_VIEW_MATRIX[0], MAIN_CAM_INV_VIEW_MATRIX[1], MAIN_CAM_INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	VERTEX = vec3(local, -sink);
}

float round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// Signed distance to the triangle a, b, c.
float triangle(vec2 p, vec2 a, vec2 b, vec2 c) {
	vec2 e0 = b - a;
	vec2 e1 = c - b;
	vec2 e2 = a - c;
	vec2 v0 = p - a;
	vec2 v1 = p - b;
	vec2 v2 = p - c;
	vec2 q0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
	vec2 q1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
	vec2 q2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	vec2 d = min(min(vec2(dot(q0, q0), s * (v0.x * e0.y - v0.y * e0.x)), vec2(dot(q1, q1), s * (v1.x * e1.y - v1.y * e1.x))), vec2(dot(q2, q2), s * (v2.x * e2.y - v2.y * e2.x)));
	return -sqrt(d.x) * sign(d.y);
}

void fragment() {
	vec2 half_body = vec2(size.x, size.y - tail) * 0.5;
	float corner = min(radius, half_body.y);
	float body = round_box(local, half_body, corner);
	float reach = max(half_body.x - corner - tail * 0.62, 0.0);
	// The tip lands exactly on the anchor; only the root keeps to the body's
	// straight edge, so the tail leans when its tip lies beyond that edge.
	vec2 tip = vec2(tail_x, -half_body.y - tail_length);
	float root_x = clamp(tail_x, -reach, reach);
	float root_y = -half_body.y + 0.04;
	float tip_d = triangle(local, tip, vec2(root_x - tail * 0.62, root_y), vec2(root_x + tail * 0.62, root_y));
	float k = 0.05;
	float h = clamp(0.5 + 0.5 * (tip_d - body) / k, 0.0, 1.0);
	float d = mix(tip_d, body, h) - k * h * (1.0 - h);
	float w = max(fwidth(d), 0.0005);
	float inside = 1.0 - smoothstep(-w, w, d);
	if (inside < 0.02) discard;
	float core = 1.0 - smoothstep(-edge_width - w, -edge_width + w, d);
	vec4 color = mix(edge, fill, core);
	ALBEDO = color.rgb;
	ALPHA = color.a * inside;
}
"""

## Kept for the session; they go before the renderer stops (release_cached),
## not when this script is freed.
static var _font: FontVariation
static var _pill_texture: ImageTexture
static var _body_mesh: QuadMesh
static var _shaders: Dictionary = {}
static var _bodies: Dictionary = {}

const SCRIPT_PATH := "res://presentation/kit/label_bubble.gd"

var labels: Array[Label3D] = []
## The raw values, in label order.
var values: Array = []
var body: MeshInstance3D
## Where the tail points, in parent space.
var anchor := Vector3.ZERO
var _right := Vector3.RIGHT
var _up := Vector3.UP
var _forward := Vector3.FORWARD
## The view this bubble lays out on: its world's camera_from(), else VIEW.
var view := VIEW
## How far the body is raised to clear a spirit (metres); the tail stretches.
var lift := 0.0
## Whether a new lean or lift is eased in (a world sets it unless Reduce motion)
## instead of snapping. `lift` and `lean` are always where placement wants the
## body; _shown_lift and _shown_lean are where it stands on its way there.
var glide := false
var _shown_lift := 0.0
var _shown_lean := 0.0
## How far the body slides sideways on screen (metres, screen right) to stand
## beside a spirit; the tail leans to keep its tip on the anchor.
var lean := 0.0
## A further rise (metres) off the screen's controls (keep_above); placement never reads it.
var dodge := 0.0
var _bob := false
var _bob_time := 0.0
## The tail stretch and sink last sent to the shader (their defaults are 0).
var _stretch := 0.0
var _sink := 0.0
## This body's own material and the shared variant whose look it copies.
## How many times sync fitted the bubble (the rest returned early; tests count them).
var fits := 0
var _inputs_now: Array = []
var _inputs_fitted: Array = []
## Each label's backing pill, in label order.
var _pills: Array[MeshInstance3D] = []
var _look: ShaderMaterial
var _worn: ShaderMaterial

## A new bubble under parent with its tail's tip at anchor_at (parent space).
## options are raw values; selected is a raw value or an index (null: none
## chosen yet). shift and names: see build().
static func create(parent: Node3D, anchor_at: Vector3, options: Array, selected: Variant = null, shift: float = 0.0, names: Array = []) -> Node3D:
	var bubble: Node3D = LazyScripts.fetch(SCRIPT_PATH).new()
	bubble.build(parent, anchor_at, options, shift, names)
	if selected != null: bubble.set_selected(selected)
	return bubble

## Builds the bubble under parent with its tail's tip at `at` (parent space).
## options: one entry for a plain name, two or more for a selector's choices.
## shift moves the body sideways on screen (metres) while the tail keeps
## pointing at `at`, to clear a nearby prop. names, when given, holds one
## display name per option, shown upper-cased in its place; `values` and
## set_selected keep the raw options.
func build(parent: Node3D, at: Vector3, options: Array, shift: float = 0.0, names: Array = []) -> void:
	assert(names.is_empty() or names.size() == options.size(), "One display name per option")
	var shown: Array[String] = []
	for index in range(options.size()):
		shown.append(str(names[index] if index < names.size() else options[index]).to_upper())
	_build(parent, at, options, shown, shift)

## Sentence mode: one sentence in its own case, broken onto two lines when one
## would be wider than SENTENCE_WIDTH. Plain: no pill is filled. `values`
## holds the sentence as given.
func build_sentence(parent: Node3D, at: Vector3, text: String, shift: float = 0.0) -> void:
	_build(parent, at, [text], [sentence_lines(text)], shift)

## Says another sentence in a bubble built with build_sentence. The body
## refits around it; its tail stays on the anchor. Nothing changes when the
## sentence is the same.
func set_sentence(text: String) -> void:
	if labels.is_empty() or (not values.is_empty() and str(values[0]) == text): return
	values = [text]
	var label := labels[0]
	var pill: MeshInstance3D = label.get_meta("backing")
	var shape := pill.mesh as QuadMesh
	var before := shape.size.y
	label.text = sentence_lines(text)
	shape.size = _pill_size(label.text)
	# The pill grows from its foot, so the body still stands on its tail.
	var rise := _up * ((shape.size.y - before) * 0.5)
	pill.position += rise
	label.position += rise
	sync()

## Icon mode: `icon` (a white UI svg) inked `tint` (INK) on a square pill the
## height of a line, in the same body and tail; a full colour picture takes
## tint WHITE. `values` holds one "" and labels one empty Label3D whose
## backing pill draws the icon; never highlight it.
func build_icon(parent: Node3D, at: Vector3, icon: Texture2D, shift: float = 0.0, tint: Color = INK) -> void:
	_build(parent, at, [""], [""], shift)
	var pill: MeshInstance3D = labels[0].get_meta("backing")
	(pill.mesh as QuadMesh).size = Vector2(PILL_HEIGHT, PILL_HEIGHT)
	var look := pill.material_override as StandardMaterial3D
	look.albedo_texture = icon
	look.albedo_color = tint
	sync()

## Icon mode: shows `icon` instead (a texture swap only, nothing when it is the one shown).
func set_icon(icon: Texture2D) -> void:
	var look := (labels[0].get_meta("backing") as MeshInstance3D).material_override as StandardMaterial3D
	if look.albedo_texture != icon: look.albedo_texture = icon

## A sentence wider than SENTENCE_WIDTH on one line, broken at the space that
## leaves its longer line shortest; at most two lines.
static func sentence_lines(text: String) -> String:
	var font := shared_font()
	if _line_width(font, text) <= SENTENCE_WIDTH: return text
	var best := text
	var best_width := INF
	var at := text.find(" ")
	while at >= 0:
		var width := maxf(_line_width(font, text.left(at)), _line_width(font, text.substr(at + 1)))
		if width < best_width:
			best_width = width
			best = text.left(at) + "\n" + text.substr(at + 1)
		at = text.find(" ", at + 1)
	return best

static func _line_width(font: Font, text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * PIXEL_SIZE

## A pill's size around `text` (metres): one line is PILL_HEIGHT tall, each
## further line adds a line of letters.
static func _pill_size(text: String) -> Vector2:
	var font := shared_font()
	var width := 0.0
	var lines := text.split("\n")
	for line: String in lines: width = maxf(width, _line_width(font, line))
	var extra := float(lines.size() - 1) * font.get_height(FONT_SIZE) * PIXEL_SIZE
	return Vector2(width + PILL_PAD * 2.0, PILL_HEIGHT + extra)

func _build(parent: Node3D, at: Vector3, options: Array, shown: Array[String], shift: float) -> void:
	name = "LabelBubble"
	anchor = at
	values = options.duplicate()
	parent.add_child(self)
	view = world_view(parent)
	_axes_from(view)
	var font := shared_font()
	var sizes: Array[Vector2] = []
	var total := -GAP
	var tallest := PILL_HEIGHT
	for text: String in shown:
		var size := _pill_size(text)
		sizes.append(size)
		total += size.x + GAP
		tallest = maxf(tallest, size.y)
	var body_height := tallest + PAD.y * 2.0
	# The tail must still reach its anchor from inside the body's straight edge.
	var reach := maxf((total + PAD.x * 2.0) * 0.5 - minf(RADIUS, body_height * 0.5) - TAIL * 0.62 - 0.02, 0.0)
	shift = clampf(shift, -reach, reach)
	# Lifted straight up until the tail's tip lands on the anchor on screen.
	var center := at + Vector3(0, (body_height * 0.5 + TAIL) / maxf(_up.y, 0.2), 0) + _right * shift
	body = MeshInstance3D.new()
	body.name = "BubbleBody"
	body.mesh = _shared_body_mesh()
	_wear(body_material(false, false, view))
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The quad's bounds hold the settled tail; a stretched one reaches further.
	body.extra_cull_margin = MAX_TAIL
	body.position = center
	body.scale = Vector3(total + PAD.x * 2.0, body_height + TAIL, TAIL_CODE - shift)
	add_child(body)
	var x := -total * 0.5
	for index in range(shown.size()):
		var middle := center + _right * (x + sizes[index].x * 0.5)
		x += sizes[index].x + GAP
		var shape := QuadMesh.new()
		shape.size = sizes[index]
		var pill := MeshInstance3D.new()
		pill.name = "BubblePill"
		pill.mesh = shape
		pill.material_override = _pill_material()
		pill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pill.extra_cull_margin = 1.0
		pill.position = middle - _forward * NUDGE
		add_child(pill)
		var label := Label3D.new()
		label.text = shown[index]
		label.font = font
		label.font_size = FONT_SIZE
		label.pixel_size = PIXEL_SIZE
		label.outline_size = 0
		label.modulate = INK
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.render_priority = 2
		label.outline_render_priority = 1
		label.extra_cull_margin = 1.0
		label.position = middle - _forward * NUDGE * 2.0
		label.set_meta("backing", pill)
		_pills.append(pill)
		add_child(label)
		labels.append(label)
	highlight(-1)
	_fit_tail()

## Fills the chosen value's pill with accent (cream letters) and dims the
## others; -1 shows every value plainly. Only colours change, and only when
## they differ.
func highlight(index: int, accent: Color = ACTIVE_FILL) -> void:
	for i in range(labels.size()):
		var label := labels[i]
		var chosen := i == index
		var ink := ACTIVE_INK if chosen else (INK if index < 0 else Color(INK, DIM))
		if label.modulate != ink: label.modulate = ink
		var plate := (label.get_meta("backing") as MeshInstance3D).material_override as StandardMaterial3D
		var color := accent if chosen else CLEAR
		if plate.albedo_color != color: plate.albedo_color = color

## Highlights a value by its raw value ("rose") or index; anything not found
## shows every value plainly.
func set_selected(value: Variant, accent: Color = ACTIVE_FILL) -> void:
	highlight(value if value is int else values.find(value), accent)

## Raises the body, pills and letters by `metres` to clear a spirit standing
## behind it on screen, while the tail stretches to keep its tip on the anchor;
## 0 settles it back over its control. A lift past max_lift() is cut to it.
func set_lift(metres: float) -> void:
	metres = minf(metres, max_lift())
	if is_equal_approx(metres, lift): return
	lift = metres
	if not glide: _shown_lift = lift
	_place()

## Slides the body, pills and letters `metres` sideways on screen (screen
## right; negative is left), to stand beside a spirit instead of over it; the
## tail leans so its tip stays on the anchor. 0 settles it back.
func set_lean(metres: float) -> void:
	if is_equal_approx(metres, lean): return
	lean = metres
	if not glide: _shown_lean = lean
	_place()

## The controls' `rects` in the order keep_above() reads them.
static func lowest_first(rects: Array) -> Array:
	var sorted := rects.duplicate()
	sorted.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.y > b.position.y)
	return sorted

## Eases the body up off the screen's controls in `rects` (screen pixels) and the screen's foot, tail still on its
## anchor, and back once it is clear of them. One that would need a longer tail than MAX_TAIL stays. `weight` 1 snaps.
## `rects` come lowest_first(), so rising off one control never lands on another.
func keep_above(rects: Array, camera: Camera3D, weight: float) -> void:
	var at := screen_rect(camera)
	var tall := camera.get_viewport().get_visible_rect().size.y
	var metre := tall / maxf(camera.size, 0.01) * maxf(screen_up(view).y, 0.2)
	# As it stands without the dodge.
	at.position.y += dodge * metre
	var foot := at.end.y
	if at.has_area() and at.position.y < tall:
		foot = minf(foot, tall - SCREEN_GAP)
		for rect: Rect2 in rects:
			if rect.get_center().y > tall * 0.5 and rect.intersects(Rect2(at.position.x, foot - at.size.y, at.size.x, at.size.y)): foot = rect.position.y - SCREEN_GAP
	var need := (at.end.y - foot) / metre
	if lift + need > max_lift(): need = 0.0
	var next := lerpf(dodge, need, weight)
	if absf(next - need) < 0.002: next = need
	if is_equal_approx(next, dodge): return
	dodge = next
	_place()

## Moves the tail's tip to `at` (parent space), as a lever's knob tilts; the
## body stays where it is.
func set_anchor(at: Vector3) -> void:
	if at.is_equal_approx(anchor): return
	anchor = at
	if lift > max_lift(): set_lift(lift)
	_fit_tail()

## The highest lift whose tail, bob included, stays within MAX_TAIL.
func max_lift() -> float:
	if not is_instance_valid(body): return 0.0
	var settled := (body.position - anchor).dot(_up) - (body.scale.y - TAIL) * 0.5
	return maxf((MAX_TAIL - settled) / maxf(_up.y, 0.2) - BOB_HEIGHT, 0.0)

## The gentle idle bob: the body rises and falls a few centimetres; the tail's
## tip stays put. Each bubble's phase comes from where it stands. Off, the
## body settles straight back to its lift.
func set_bob(enabled: bool) -> void:
	_bob = enabled
	_bob_time = absf(anchor.x)
	_place()

func is_bobbing() -> bool:
	return _bob

## Moves the bob on by `delta` seconds. The world that owns the bubble calls
## it from its own frame, so a held world (a pause, a card) holds its bubbles
## still too.
func advance_bob(delta: float) -> void:
	if delta <= 0.0: return
	var gliding := not (is_equal_approx(_shown_lift, lift) and is_equal_approx(_shown_lean, lean))
	if gliding and not glide:
		_shown_lift = lift
		_shown_lean = lean
	elif gliding:
		var k := 1.0 - exp(-GLIDE * delta)
		_shown_lift = lift if absf(lift - _shown_lift) < 0.002 else lerpf(_shown_lift, lift, k)
		_shown_lean = lean if absf(lean - _shown_lean) < 0.002 else lerpf(_shown_lean, lean, k)
	if not _bob and not gliding: return
	if _bob: _bob_time += delta
	_place()

func _bob_offset() -> float:
	return sin(_bob_time * BOB_SPEED) * BOB_HEIGHT if _bob else 0.0

## The node's offset from its parent's origin: the lean, the lift and the bob.
func _place() -> void:
	position = _right * _shown_lean + Vector3(0, _shown_lift + dodge + _bob_offset(), 0)
	_fit_tail()

## Points the tail at the anchor on the fixed view plane, wherever the body now
## stands (lifted, leaning, bobbing or refitted around its pills): its
## sideways offset (the body's z scale code), its stretch, and how far behind
## the body its tip lies on the anchor's card. Sends the shader only what
## changed.
func _fit_tail() -> void:
	if not is_instance_valid(body): return
	var offset := anchor - position - body.position
	var code := TAIL_CODE + offset.dot(_right)
	if absf(body.scale.z - code) > 0.00001: body.scale.z = code
	var stretch := -offset.dot(_up) - (body.scale.y - TAIL) * 0.5 - TAIL
	if absf(stretch - _stretch) >= 0.0001:
		_stretch = stretch
		_look.set_shader_parameter(STRETCH, stretch)
	var sink := offset.dot(_forward)
	if absf(sink - _sink) >= 0.0001:
		_sink = sink
		_look.set_shader_parameter(SINK, sink)

## The body's rectangle on screen with its settled tail's height below it
## (the box placement works with, as plane_rect); settled = as if not lifted.
func screen_rect(camera: Camera3D, settled: bool = false) -> Rect2:
	if not is_instance_valid(body) or camera.is_position_behind(body.global_position): return Rect2()
	var center := body.global_position
	if settled and get_parent() is Node3D: center -= global_position - (get_parent() as Node3D).global_position
	var metre := camera.get_viewport().get_visible_rect().size.y / maxf(camera.size, 0.01)
	var size := Vector2(body.scale.x, body.scale.y) * metre
	var at := camera.unproject_position(center)
	return Rect2(at.x - size.x * 0.5, at.y - size.y * 0.5 + TAIL * 0.5 * metre, size.x, size.y)

## Where the tail's tip lands on screen, as the shader draws it: on the anchor.
func tail_tip(camera: Camera3D) -> Vector2:
	var metre := camera.get_viewport().get_visible_rect().size.y / maxf(camera.size, 0.01)
	var at := camera.unproject_position(body.global_position)
	return at + Vector2((body.scale.z - TAIL_CODE) * metre, _tip_drop() * metre)

## A bubble's rectangle on the journey view plane, in metres: x along screen
## right, y down the screen (like pixels), from world positions alone, so it
## is the same on every platform and viewport. settled = as if not lifted.
## It is the box placement works with: the body and its settled tail's height
## below it (TAIL), moving with the body as it lifts. The stretched tail down
## to the anchor is in plane_span; the tip itself is plane_tail.
func plane_rect(settled: bool = false) -> Rect2:
	var center := body.global_position
	if settled and get_parent() is Node3D: center -= global_position - (get_parent() as Node3D).global_position
	var at := plane_point(center, view)
	return Rect2(at.x - body.scale.x * 0.5, at.y - body.scale.y * 0.5 + TAIL * 0.5, body.scale.x, body.scale.y)

## Where the tail's tip lands on the journey view plane, as the shader draws
## it: the anchor's point, however the body is lifted or bobbing.
func plane_tail() -> Vector2:
	return plane_point(body.global_position, view) + Vector2(body.scale.z - TAIL_CODE, _tip_drop())

## Everything the bubble covers on the view plane: plane_rect grown to hold
## the whole tail down to its tip, which stays on the anchor either way.
func plane_span(settled: bool = false) -> Rect2:
	return plane_rect(settled).expand(plane_tail())

## How far the tip lies below the body's centre on the view plane (metres).
func _tip_drop() -> float:
	return (body.scale.y - TAIL) * 0.5 + TAIL + _stretch

## How far (screen metres) a body box `rect` (as plane_rect) must rise so its
## tail to `tip` is no flatter than MAX_RUN; 0 when it already points down.
static func flat_lift(rect: Rect2, tip: Vector2) -> float:
	var root := tail_root(rect, tip)
	return maxf(absf(tip.x - root.x) / MAX_RUN - (tip.y - root.y), 0.0)

## Where the root of the tail meets the body on the view plane, for a body box
## as plane_rect gives it and the tip: as the shader draws it, under the tip
## when the body's straight edge reaches over it, else at that edge's end.
static func tail_root(rect: Rect2, tip: Vector2) -> Vector2:
	var half := Vector2(rect.size.x, rect.size.y - TAIL) * 0.5
	var reach := maxf(half.x - minf(RADIUS, half.y) - TAIL * 0.62, 0.0)
	var middle := rect.position.x + half.x
	return Vector2(clampf(tip.x, middle - reach, middle + reach), rect.end.y - TAIL - 0.04)

## Whether the tail's triangle (root corners and tip, as the shader draws it)
## for a body box `rect` (as plane_rect) overlaps `box`, all on the view plane;
## trim: leave out the stretch of tail within about this far of its tip.
## Separating axes; allocates nothing.
static func tail_crosses(rect: Rect2, tip: Vector2, box: Rect2, trim: float = 0.0) -> bool:
	var root := tail_root(rect, tip)
	var a := root - Vector2(TAIL * 0.62, 0)
	var b := root + Vector2(TAIL * 0.62, 0)
	if trim <= 0.0: return _meets(a, b, tip, box)
	var length := root.distance_to(tip)
	if length <= trim: return false
	# What is left is a trapezoid: the tail less the like triangle at its tip.
	var p := tip + (a - tip) * (trim / length)
	var q := tip + (b - tip) * (trim / length)
	return _meets(a, b, q, box) or _meets(a, q, p, box)

## Whether the triangle a, b, c overlaps box (separating axes).
static func _meets(a: Vector2, b: Vector2, c: Vector2, box: Rect2) -> bool:
	if maxf(maxf(a.x, b.x), c.x) < box.position.x or minf(minf(a.x, b.x), c.x) > box.end.x: return false
	if maxf(maxf(a.y, b.y), c.y) < box.position.y or minf(minf(a.y, b.y), c.y) > box.end.y: return false
	return not (_parts(a, b, c, Vector2(a.y - b.y, b.x - a.x), box) or _parts(a, b, c, Vector2(b.y - c.y, c.x - b.x), box) or _parts(a, b, c, Vector2(c.y - a.y, a.x - c.x), box))

## Whether `axis` separates the triangle a, b, c from box.
static func _parts(a: Vector2, b: Vector2, c: Vector2, axis: Vector2, box: Rect2) -> bool:
	var low := minf(minf(a.dot(axis), b.dot(axis)), c.dot(axis))
	var high := maxf(maxf(a.dot(axis), b.dot(axis)), c.dot(axis))
	var center := box.get_center().dot(axis)
	var extent := absf(axis.x) * box.size.x * 0.5 + absf(axis.y) * box.size.y * 0.5
	return high < center - extent or low > center + extent

## How far a point lies behind the upright card through `anchor` (metres
## along the journey view; negative: in front), where both meet on screen:
## the card is the plane a tail stands on (world up and screen right).
static func behind_card(point: Vector3, anchor: Vector3, view: Vector3 = VIEW) -> float:
	var forward := -view.normalized()
	var normal := forward.cross(Vector3.UP).normalized().cross(Vector3.UP)
	return (point - anchor).dot(normal) / forward.dot(normal)

## How much nearer the camera a point on an upright card lies per metre it
## stands higher on screen.
static func card_slope(view: Vector3 = VIEW) -> float:
	return view.normalized().y / screen_up(view).y

## A world point on the journey view plane (see plane_rect).
static func plane_point(world: Vector3, view: Vector3 = VIEW) -> Vector2:
	if view != _plane_view: _take_plane(view)
	return Vector2(world.dot(_plane_right), -world.dot(_plane_up))

## What a world box covers of that plane: its eight corners' points, from the one corner furthest each way.
static func plane_box(box: AABB, view: Vector3 = VIEW) -> Rect2:
	if view != _plane_view: _take_plane(view)
	var low := Vector2(_far_corner(box, -_plane_right).dot(_plane_right), -_far_corner(box, _plane_up).dot(_plane_up))
	return Rect2(low, Vector2(_far_corner(box, _plane_right).dot(_plane_right), -_far_corner(box, -_plane_up).dot(_plane_up)) - low)

static func _far_corner(box: AABB, way: Vector3) -> Vector3:
	return Vector3(box.end.x if way.x > 0.0 else box.position.x, box.end.y if way.y > 0.0 else box.position.y, box.end.z if way.z > 0.0 else box.position.z)

## The journey camera's screen-up direction in world space.
static func screen_up(view: Vector3 = VIEW) -> Vector3:
	if view != _plane_view: _take_plane(view)
	return _plane_up

## The view plane last asked for: placement asks for the same one hundreds of times a pass.
static var _plane_view := Vector3(NAN, NAN, NAN)
static var _plane_right := Vector3.RIGHT
static var _plane_up := Vector3.UP

static func _take_plane(view: Vector3) -> void:
	var forward := -view.normalized()
	_plane_right = forward.cross(Vector3.UP).normalized()
	_plane_up = _plane_right.cross(forward).normalized()
	_plane_view = view

func _process(_delta: float) -> void:
	if visible: sync()

## A hidden bubble is fitted the moment it shows.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree(): sync()

## Keeps the pills on one screen row and the body fitted around them, after
## any world has moved, resized or restyled pills. Cheap when nothing moved.
func sync() -> void:
	if labels.is_empty() or not is_instance_valid(body): return
	# Nothing the fit reads moved: the pills, body, tail and look are already right.
	_read_inputs(_inputs_now)
	if _inputs_now == _inputs_fitted: return
	fits += 1
	# The fixed journey view, never the live camera: placement must not depend
	# on the viewport, the platform or how many frames ran before framing.
	_axes_from(view)
	var row := 0.0
	for label: Label3D in labels:
		row += (label.get_meta("backing") as Node3D).position.dot(_up)
	row /= float(labels.size())
	var origin: Vector3 = (labels[0].get_meta("backing") as Node3D).position
	var low := INF
	var high := -INF
	var tall := 0.0
	var depth := -INF
	for label: Label3D in labels:
		var pill: MeshInstance3D = label.get_meta("backing")
		_onto_row(pill, row)
		_onto_row(label, row)
		var size: Vector2 = (pill.mesh as QuadMesh).size * pill.scale.x
		var along := (pill.position - origin).dot(_right)
		low = minf(low, along - size.x * 0.5)
		high = maxf(high, along + size.x * 0.5)
		tall = maxf(tall, size.y)
		depth = maxf(depth, (pill.position - origin).dot(_forward))
	var center := origin + _right * ((low + high) * 0.5) + _forward * (depth + NUDGE)
	var scale_wanted := Vector3(high - low + PAD.x * 2.0, tall + PAD.y * 2.0 + TAIL, body.scale.z)
	if not body.position.is_equal_approx(center): body.position = center
	if not body.scale.is_equal_approx(scale_wanted): body.scale = scale_wanted
	if lift > max_lift(): set_lift(lift)
	_fit_tail()
	# Dark letters on every value (the chosen one may be cream on its pill)
	# take the cream body; a world that letters every value light, the teal.
	var light := true
	for label: Label3D in labels:
		if label.modulate.get_luminance() <= 0.55: light = false
	var material := body_material(light, labels[0].no_depth_test, view)
	_wear(material)
	# Taken after the fit, which itself moves pills and body.
	_read_inputs(_inputs_fitted)

## Everything the fit reads, in `into` (kept between frames, so it allocates nothing). Where the whole bubble
## stands is not in it: only the tail reads that, and _place, which alone moves the bubble (its bob does every frame),
## fits the tail.
func _read_inputs(into: Array) -> void:
	into.resize(6 + labels.size() * 6)
	into[0] = view
	into[1] = anchor
	into[2] = body.position
	into[3] = body.scale
	into[4] = lift
	into[5] = labels.size()
	var at := 6
	for index in range(labels.size()):
		var label := labels[index]
		var pill := _pills[index]
		into[at] = pill.position
		into[at + 1] = pill.scale
		into[at + 2] = (pill.mesh as QuadMesh).size
		into[at + 3] = label.position
		into[at + 4] = label.modulate
		into[at + 5] = label.no_depth_test
		at += 6

func _onto_row(node: Node3D, row: float) -> void:
	var off := row - node.position.dot(_up)
	if absf(off) > 0.002 and absf(_up.z) > 0.1: node.position.z += off / _up.z

## The view of the world `node` stands in: the first ancestor that says where
## its camera stands (camera_from()), else VIEW.
static func world_view(node: Node) -> Vector3:
	while node != null:
		if node.has_method(&"camera_from"): return node.call(&"camera_from")
		node = node.get_parent()
	return VIEW

func _axes_from(offset: Vector3) -> void:
	_forward = -offset.normalized()
	_right = _forward.cross(Vector3.UP).normalized()
	_up = _right.cross(_forward).normalized()

static func shared_font() -> FontVariation:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = NUNITO
		_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800.0}
		_release_at_exit()
	return _font

## Lets go of the kept font, pill texture, body mesh and body looks
## (SessionRelease calls this at shutdown).
static func release_cached() -> void:
	_font = null
	_pill_texture = null
	_body_mesh = null
	_shaders.clear()
	_bodies.clear()

static func _release_at_exit() -> void:
	SessionRelease.on_exit(Callable(LazyScripts.fetch(SCRIPT_PATH), "release_cached"))

## One of four shared body materials: cream or deep teal, and drawn over
## scenery or depth tested. Over-scenery bodies sit just under the
## pills of worlds that draw pills over scenery (render priority 3 and up).
static func body_material(light_text: bool, over: bool, view: Vector3 = VIEW) -> ShaderMaterial:
	var key: Variant = int(light_text) * 2 + int(over)
	if view != VIEW: key = [key, view]
	var cached: ShaderMaterial = _bodies.get(key)
	if cached != null: return cached
	var shader: Shader = _shaders.get(over)
	if shader == null:
		shader = Shader.new()
		# A Windows checkout may store this file with CRLF line ends; the shader
		# code is the same on every platform only with LF.
		shader.code = (SHADER % (", depth_test_disabled" if over else "")).replace("\r", "")
		_shaders[over] = shader
	cached = ShaderMaterial.new()
	cached.shader = shader
	cached.set_shader_parameter("fill", DARK_FILL if light_text else FILL)
	cached.set_shader_parameter("edge", DARK_EDGE if light_text else EDGE)
	cached.set_shader_parameter("edge_width", EDGE_WIDTH)
	cached.set_shader_parameter("radius", RADIUS)
	cached.set_shader_parameter("tail", TAIL)
	cached.set_shader_parameter("tail_code", TAIL_CODE)
	cached.set_shader_parameter("card_slope", card_slope(view))
	cached.set_shader_parameter("neck", NECK)
	cached.render_priority = 2 if over else 0
	_bodies[key] = cached
	_release_at_exit()
	return cached

## Gives the body `variant`'s look (one of body_material's) on its own
## material, keeping its tail's stretch and sink.
func _wear(variant: ShaderMaterial) -> void:
	if _look == null:
		_look = ShaderMaterial.new()
		body.material_override = _look
	if _worn == variant: return
	_worn = variant
	_look.shader = variant.shader
	for name: String in ["fill", "edge", "edge_width", "radius", "tail", "tail_code", "card_slope", "neck"]:
		_look.set_shader_parameter(name, variant.get_shader_parameter(name))
	_look.render_priority = variant.render_priority
	_look.set_shader_parameter(STRETCH, _stretch)
	_look.set_shader_parameter(SINK, _sink)

## The shared variant this body's look copies (body_material's).
func worn_look() -> ShaderMaterial:
	return _worn

static func _shared_body_mesh() -> QuadMesh:
	if _body_mesh == null:
		_body_mesh = QuadMesh.new()
		_body_mesh.size = Vector2.ONE
		# Four rows: the body's top and straight edge, the tail's neck and tip.
		_body_mesh.subdivide_depth = 2
		_release_at_exit()
	return _body_mesh

## A pill's own material over the shared rounded texture.
static func _pill_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = pill_texture()
	mat.albedo_color = CLEAR
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.render_priority = 1
	return mat

## A white rounded pill with soft edges, built once.
static func pill_texture() -> ImageTexture:
	if _pill_texture != null: return _pill_texture
	var w := 192
	var h := 72
	var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var radius := float(h) * 0.5 - 1.0
	for y in range(h):
		for x in range(w):
			var p := Vector2(float(x) + 0.5 - float(w) * 0.5, float(y) + 0.5 - float(h) * 0.5)
			var q := Vector2(absf(p.x) - (float(w) * 0.5 - 1.0 - radius), absf(p.y) - (float(h) * 0.5 - 1.0 - radius))
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius
			image.set_pixel(x, y, Color(1, 1, 1, clampf(0.5 - d, 0.0, 1.0)))
	image.generate_mipmaps()
	_pill_texture = ImageTexture.create_from_image(image)
	_release_at_exit()
	return _pill_texture

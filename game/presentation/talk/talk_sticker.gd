extends Control
## The speaker's sticker: a few held drawings in a loop, two for joy, surprise and thinking, three for sad and normal, flat
## with a white rim. A character's are drawn beforehand (assets/talk/<id>/<look>_<n>.webp); a pip's is that very pip in what
## it wears now (kit/pip_snapshots.gd), so a hat is never missing. A change of speaker dips out of sight behind the plank and
## the new one springs up; Reduce motion holds one drawing and fades.
const Stock = preload("res://presentation/talk/talk_stock.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const FOLDER := "res://assets/talk/"
const HOLD := 8.0 / 30.0
const BLINK_EVERY := 3.0
const BLINK := 0.13
const SWAP := 0.36
const DROP := 46.0
const COUNTS := {"joy": 2, "surprised": 2, "thinking": 2, "sad": 3, "normal": 3}
## A pip's held drawings: its picture leaning a little one way, then the other.
const LEANS := [0.0, 2.4, -1.8]
const PIP_SIZE := Vector2i(384, 384)
const PIP_FOV := 28.0
const RIM := """shader_type canvas_item;
uniform float wide = 0.026;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float edge = 0.0;
	for (int i = 0; i < 16; i++) {
		vec2 d = vec2(cos(float(i) * 0.3927), sin(float(i) * 0.3927));
		edge = max(edge, max(texture(TEXTURE, UV + d * wide).a, texture(TEXTURE, UV + d * wide * 0.55).a));
	}
	float a = max(c.a, smoothstep(0.25, 0.75, edge));
	COLOR = vec4(mix(vec3(1.0), c.rgb, c.a), a);
}"""

var reduced := false
## Slot -> its pip (presentation/spirit_visual.gd), for its colour and what it wears.
var pips: Callable
## Slot -> its pip's personality (services/personality.gd), "" when it is not known.
var tempers := {}
## The white edge's width, as a share of the sticker.
var rim := 0.026
## The level's own (talk_stock.gd), so every sticker of a level shares one set of drawings; one made here has its own.
var stock := Stock.new()
var who := ""
var mood := "normal"
var _next: Array = []
var _swap := 1.0
var _time := 0.0
var _beat := 9.0
var _frames := {}
var _pictures: Array[TextureRect] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for _i in 2:
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(picture)
		_pictures.append(picture)

## Whether `id` has a sticker at all (a card on the wall, a character still to be drawn, has none).
static func has(id: String) -> bool:
	return Cast.PIP_VOICES.has(id) or ResourceLoader.exists(_path(id, "normal", 0))

static func _path(id: String, look: String, index: int) -> String:
	return "%s%s/%s_%d.webp" % [FOLDER, id, look, index]

## Has the drawings of a character's look loaded into `into` behind whatever is on screen.
static func ask(into: Stock, id: String, look: String) -> void:
	for index: int in COUNTS.get(look, 3): into.ask(_path(id, look, index))
	if look == "normal": into.ask(_path(id, "shut", 0))

## Gets a speaker's look ready before it is shown.
func warm(id: String, look: String) -> void:
	if not has(id): return
	for slot: String in _slots(id):
		if Cast.PIP_VOICES.has(id): _pip(slot, look)
		else: ask(stock, id, look)

func show_speaker(id: String, look: String) -> void:
	if who.is_empty() or id == who:
		_swap = 0.5 if who.is_empty() else (_swap if mood == look else 0.6)
		who = id
		mood = look
		_next = []
	else:
		_next = [id, look]
		_swap = minf(_swap, 0.0) if _swap >= 1.0 else _swap
	if reduced: _settle()

func beat() -> void:
	_beat = 0.0

func _settle() -> void:
	if not _next.is_empty():
		who = _next[0]
		mood = _next[1]
		_next = []
	_swap = 1.0

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_time += delta
	_beat += delta
	if _swap < 1.0:
		_swap = minf(_swap + delta / SWAP, 1.0)
		if _swap >= 0.5 and not _next.is_empty():
			who = _next[0]
			mood = _next[1]
			_next = []
	_draw_now()

func _slots(id: String) -> Array:
	return ["p1", "p0"] if id == "both" else [id]

func _draw_now() -> void:
	var slots := _slots(who) if has(who) else []
	var squash := 1.0 if reduced else 1.0 + 0.03 * sin(clampf(_beat / 0.16, 0.0, 1.0) * PI)
	var y := 0.0
	modulate.a = 1.0
	if _swap < 0.5:
		var k := _swap / 0.5
		y = k * k * DROP
		modulate.a = 1.0 - k * k
	elif _swap < 1.0:
		var k := (_swap - 0.5) / 0.5
		y = -(2.6 * pow(k - 1.0, 3) + 1.6 * pow(k - 1.0, 2)) * DROP
		modulate.a = minf(k * 3.0, 1.0)
	for index in _pictures.size():
		var picture := _pictures[index]
		picture.visible = index < slots.size()
		if not picture.visible: continue
		var held := 0 if reduced else int(_time / HOLD)
		var side := Vector2.ONE * size.y * (0.86 if slots.size() > 1 else 1.0)
		picture.size = side
		picture.position = Vector2((size.x - side.x) * 0.5 + (0.0 if slots.size() == 1 else (float(index) - 0.5) * side.x * 0.42), size.y - side.y + y)
		picture.pivot_offset = Vector2(side.x * 0.5, side.y)
		picture.scale = Vector2(1.0 / sqrt(squash), squash)
		if Cast.PIP_VOICES.has(who):
			picture.texture = _pip(slots[index], mood)
			picture.material = stock.edge(RIM, rim)
			var stance := Cast.stance(mood, str(tempers.get(slots[index], "")))
			picture.rotation_degrees = LEANS[held % int(COUNTS.get(mood, 3))] + float(stance.lean)
			picture.scale *= Vector2(1.0 / sqrt(float(stance.tall)), stance.tall)
		else:
			var blink := not reduced and mood == "normal" and fmod(_time, BLINK_EVERY) > BLINK_EVERY - BLINK
			picture.texture = _drawn(who, "shut", 0) if blink else _drawn(who, mood, held % int(COUNTS.get(mood, 3)))
			picture.material = null
			picture.rotation = 0.0

func _drawn(id: String, look: String, index: int) -> Texture2D:
	var found := stock.picture(_path(id, look, index))
	return found if found != null or look == "normal" else stock.picture(_path(id, "normal", 0))

func _pip(slot: String, look: String) -> Texture2D:
	var id := slot + look
	if _frames.has(id): return _frames[id]
	var pip: Node3D = pips.call(slot) if pips.is_valid() else null
	if pip == null: return null
	var made := pip_picture(pip, slot, look, str(tempers.get(slot, "")), _pip_drawn.bind(id))
	if made != null: _frames[id] = made
	return _frames.get(id)

## `pip`'s drawing for `slot` in a mood: at once when it is drawn already, else null and `done` is told.
static func pip_picture(pip: Node3D, slot: String, look: String, temper: String, done: Callable) -> Texture2D:
	var stance := Cast.stance(look, temper)
	return Snapshots.request(Cast.PIP_COLOURS[slot], pip.outfit(), PIP_SIZE, deg_to_rad(stance.yaw), done, PipOutfit.STUDIO, stance.face, PIP_FOV, true)

## A pip's picture came. A method, so a sticker that is gone by then is simply not told.
func _pip_drawn(_key: String, texture: Texture2D, id: String) -> void:
	_frames[id] = texture

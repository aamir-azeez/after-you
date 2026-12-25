extends Control
## The speaker's sticker: a feeling's held drawings in a loop (presentation/feelings.gd), flat with a white rim. A character's
## are drawn beforehand (assets/talk/<id>/<feeling>_<n>.webp); a pip's is that very pip in what it wears now
## (kit/pip_snapshots.gd), so a hat is never missing, with the feeling's marks behind it (assets/talk/pip/). A change of speaker dips out of sight behind the plank and
## the new one springs up; Reduce motion holds one drawing and fades.
const Stock = preload("res://presentation/talk/talk_stock.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const FOLDER := "res://assets/talk/"
const Feelings = preload("res://presentation/feelings.gd")
const PIP := "pip"
const BLINK_EVERY := 3.0
const BLINK := 0.13
const SWAP := 0.36
const DROP := 46.0
## A metre of a feeling's hop, as a share of the sticker.
const HOP := 0.62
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

## The speaker asked for is the one drawn from now on.
signal changed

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
## Since when it feels what it shows.
var _felt := 0.0
var _frames := {}
var _pictures: Array[TextureRect] = []
var _marks: Array[TextureRect] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for made in 4:
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(picture)
		(_marks if made < 2 else _pictures).append(picture)

## Whether `id` has a sticker at all (a card on the wall, a character still to be drawn, has none).
static func has(id: String) -> bool:
	return Cast.PIP_VOICES.has(id) or ResourceLoader.exists(_path(id, "normal", 0))

static func _path(id: String, look: String, index: int) -> String:
	return "%s%s/%s_%d.webp" % [FOLDER, id, look, index]

## Has a look's drawings loaded into `into` behind whatever is on screen: a character's own, a pip's marks.
static func ask(into: Stock, id: String, look: String) -> void:
	for index in Feelings.frames(Feelings.entry(look)): into.ask(_path(PIP if Cast.PIP_VOICES.has(id) else id, look, index))
	if look == "normal": into.ask(_path(id, "shut", 0))

## Gets a speaker's look ready before it is shown.
func warm(id: String, look: String) -> void:
	if not has(id): return
	for slot: String in _slots(id):
		if Cast.PIP_VOICES.has(id): _pip(slot, look)
		ask(stock, id, look)

func show_speaker(id: String, look: String) -> void:
	if who.is_empty() or id == who:
		_swap = 0.5 if who.is_empty() else (_swap if mood == look else 0.6)
		if mood != look or who.is_empty(): _felt = 0.0
		who = id
		mood = look
		_next = []
	else:
		_next = [id, look]
		_swap = minf(_swap, 0.0) if _swap >= 1.0 else _swap
	if reduced: _settle()

## Still showing the last speaker while the one asked for is on the way.
func changing() -> bool:
	return not _next.is_empty()

## Takes the one on the way at once.
func hurry() -> void:
	if changing(): _settle()

func beat() -> void:
	_beat = 0.0

func _settle() -> void:
	_change()
	_swap = 1.0

func _change() -> void:
	if _next.is_empty(): return
	who = _next[0]
	mood = _next[1]
	_next = []
	_felt = 0.0
	changed.emit()

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_time += delta
	_beat += delta
	_felt += delta
	if _swap < 1.0:
		_swap = minf(_swap + delta / SWAP, 1.0)
		if _swap >= 0.5: _change()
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
		_marks[index].visible = false
		if not picture.visible: continue
		var pip := Cast.PIP_VOICES.has(who)
		var feeling := Feelings.entry(mood, str(tempers.get(slots[index], "")) if pip else "")
		var held := 0 if reduced else Feelings.frame(feeling, _time)
		# A drawn character has the held pose in its drawing, all but the hop; a pip has the whole of it here.
		var pose := Feelings.held(feeling, held)
		if not pip: pose = Feelings.POSE.merged({"hop": pose.hop}, true)
		if not reduced: pose = Feelings.add(pose, Feelings.act(feeling, _felt))
		var side := Vector2.ONE * size.y * (0.86 if slots.size() > 1 else 1.0)
		picture.size = side
		picture.position = Vector2((size.x - side.x) * 0.5 + (0.0 if slots.size() == 1 else (float(index) - 0.5) * side.x * 0.42), size.y - side.y + y - float(pose.hop) * HOP * side.y)
		picture.pivot_offset = Vector2(side.x * 0.5, side.y)
		var tall := squash * float(pose.sq)
		picture.scale = Vector2(1.0 / sqrt(tall), tall)
		picture.rotation_degrees = -float(pose.roll) - float(pose.tilt)
		_mark(index, picture, held if pip and feeling.has("marks") else -1)
		if pip:
			picture.texture = _pip(slots[index], mood)
			picture.material = stock.edge(RIM, rim)
		else:
			var blink := not reduced and mood == "normal" and fmod(_time, BLINK_EVERY) > BLINK_EVERY - BLINK
			picture.texture = _drawn(who, "shut", 0) if blink else _drawn(who, mood, held)
			picture.material = null

## The marks round a pip's head, behind it: they hop with it and never lean.
func _mark(index: int, picture: TextureRect, held: int) -> void:
	var marks := _marks[index]
	marks.visible = held >= 0
	if not marks.visible: return
	marks.texture = _drawn(PIP, mood, held)
	marks.size = picture.size
	marks.position = picture.position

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
	var feeling := Feelings.entry(look, temper)
	return Snapshots.request(Cast.PIP_COLOURS[slot], pip.outfit(), PIP_SIZE, deg_to_rad(float(feeling.get("yaw", Feelings.YAW))), done, PipOutfit.STUDIO, feeling.face, PIP_FOV, true)

## A pip's picture came. A method, so a sticker that is gone by then is simply not told.
func _pip_drawn(_key: String, texture: Texture2D, id: String) -> void:
	_frames[id] = texture

extends "res://presentation/keepsakes/keepsake_builder.gd"
## The A House for Two keepsake: a little house the pip walks into. Walking up
## to the door (or a tap) swings the door and the shutters open and lights the
## windows. While the pip is at the door or inside, the roof and the front wall
## fade away the way raised floors fade in the chapters (kit/cutaway.gd), and
## the inside is there: a lamp on over two chairs at a table. Together: a mint
## mailbox by the path with a letter waiting, and two mugs on the table, one in
## the friend's mint. Hard: the house stands on a slate cellar with porch
## steps; a hatch in the floor glows and the cellar window lights. Together
## Hard: a gold chimney that puffs rings of smoke, and a gold fireplace inside.
## The inside is made only while the pip is there, and goes when it leaves.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Cutaway = preload("res://presentation/kit/cutaway.gd")
const Models = preload("res://presentation/kit/models.gd")
## The mailbox, its flag and the gold chimney (tools/blender/models/little_house.py).
const MODEL := "res://assets/models/little_house.glb"
## The house, its inside, its porch seats and every upgrade's pieces
## (tools/blender/models/keepsake_little_house.py).
const HOUSE_MODEL := "res://assets/models/keepsake_little_house.glb"
const LOOK := {"plaster": P.CREAM, "timber": P.WOOD, "timber_light": P.WOOD_LIGHT, "stone": P.STONE, "stone_light": P.STONE_LIGHT, "roof": P.ROOF,
	"roof_dark": Color("b8705d"), "floor": P.WOOD_LIGHT, "iron": P.SLATE_DARK, "glass": Color("c9dcd2"), "knob": P.GOLD, "cushion": P.PEACH, "cushion_b": P.MINT,
	"leaf": P.LEAF, "bloom": P.CORAL, "bloom_b": P.SNOW, "peach": P.PEACH, "cloth": P.SNOW, "slate": P.SLATE, "slate_dark": P.SLATE_DARK,
	"flag_a": P.PEACH, "flag_b": P.MINT, "rope": Color("d1b98c"), "gold": P.GOLD, "gold_deep": {"color": P.GOLD_DEEP, "roughness": 0.6, "glow": P.GOLD_DEEP, "energy": 0.45},
	"shade": {"color": P.LAMP, "glow": P.LAMP, "energy": 1.4}, "fire": {"color": Color("f09a3e"), "glow": Color("f09a3e"), "energy": 1.6}}
## The seats' tops over their floor (the chair's cushion, the rocker's) and where they stand.
## The chairs and rockers are drawn CHAIR_SCALE larger than modelled, to seat a pip (the pip's
## body is about 0.5 m wide), and the table beside them TABLE_SCALE smaller, a low table.
const CHAIR_SCALE := 1.7
const TABLE_SCALE := 0.6
const CHAIR_TOP := 0.34 * CHAIR_SCALE
const ROCKER_TOP := 0.325 * CHAIR_SCALE
const CHAIR_GAP := 0.55
## How far the sitting pip's body stands back from a seat's middle (toward its backrest), and how far
## past that its feet hang: where the body meets the backrest, and the seat's front edge (the sit
## pose's "seat_radius", spirit_idle.gd).
const ROCKER_BACK := -0.02
const ROCKER_FEET := 0.38
const CHAIR_FEET := 0.28
## The pip sits this far forward of an inside chair's middle (away from its backrest).
const CHAIR_FORWARD := 0.1
## The porch rockers, each turned this many degrees toward the other.
const ROCKER_YAW := 12.0
const ROCKER_ONE := Vector3(1.45, 0.0, 1.55)
const ROCKER_TWO := Vector3(0.5, 0.0, 1.55)
const TABLE := Vector3(0.0, 0.0, 0.05)
const LAMP := Vector3(-0.78, 0.0, -0.55)
const HEARTH := Vector3(0.45, 0.0, 0.0)
const HATCH := Vector3(-0.1, 0.0, -0.42)
## A pip walks in from the doorstep to the chairs along this line of the floor, clear of the table.
const WALK_IN := 0.4
## Where the cutaway and the windows pivot: in the clear floor, so no solid owns them.
const PIVOT := Vector3(0.0, 0.0, 0.6)
const FLOOR := 0.06
## The house is drawn this much larger than its pieces.
const SIZE := 1.3
const W := 1.9
const D := 1.5
const H := 1.25
const CELLAR := 0.42
const DOOR_X := -0.45
## The doorway. A chapter's corner draws this keepsake too (island_world.gd
## show_keepsake_landmark), so the house is drawn as it always was.
const DOOR_W := 0.42
## The shut door stops the pip until it has swung open this far (radians of
## its 1.45 swing).
const OPEN_ENOUGH := 0.9
const MAILBOX := Vector3(1.95, 0, 0.95)

static func _y0(state: Dictionary) -> float:
	return CELLAR if state.get("hard", false) else 0.0

func build(root: Node3D, state: Dictionary) -> Dictionary:
	var house := P.grown(root, SIZE)
	var hard: bool = state.get("hard", false)
	var y0 := _y0(state)
	var windows_pivot := P.pivot(house, PIVOT, "Windows")
	var windows := P.pivot(windows_pivot, -PIVOT, "Rest")
	if hard:
		# The stone cellar under the house, its window and the porch steps.
		Models.still(HOUSE_MODEL, "house_cellar", LOOK, house).name = "Footing"
		Models.still(HOUSE_MODEL, "house_steps", LOOK, house)
		P.box(windows, Vector3(0.42, 0.16, 0.03), P.LAMP_OFF, Vector3(0.5, y0 * 0.5, D * 0.5 + 0.06))
	Models.still(HOUSE_MODEL, "house_shell", LOOK, house).position.y = y0
	P.box(windows, Vector3(0.5, 0.38, 0.03), P.LAMP_OFF, Vector3(0.35, y0 + 0.75, -D * 0.5 + 0.05))
	# The front wall (round the doorway) and the roof cut away as one.
	var cut_pivot := P.pivot(house, PIVOT, "Cutaway")
	var cut := P.pivot(cut_pivot, -PIVOT, "Rest")
	Models.still(HOUSE_MODEL, "house_front", LOOK, cut).position.y = y0
	Models.still(HOUSE_MODEL, "house_roof", LOOK, cut).position.y = y0
	if not hard: Models.still(HOUSE_MODEL, "house_step", LOOK, house)
	P.box(cut, Vector3(0.44, 0.36, 0.03), P.LAMP_OFF, Vector3(0.45, y0 + 0.72, D * 0.5 + 0.05)).name = "FrontPane"
	var door := P.pivot(cut, Vector3(DOOR_X, y0 + 0.06, D * 0.5 + 0.05), "Door")
	Models.moving(HOUSE_MODEL, "house_door", LOOK, door, false)
	var parts := {"cutaway": cut_pivot, "door": door, "windows": windows_pivot}
	for side: int in [-1, 1]:
		var shutter := P.pivot(cut, Vector3(0.45 + side * 0.24, y0 + 0.72, D * 0.5 + 0.08), "Shutter")
		var leaf := Models.moving(HOUSE_MODEL, "house_shutter", LOOK, shutter, false)
		if side < 0: leaf.scale.x = -1.0
		parts["shutter_%s" % ("left" if side < 0 else "right")] = shutter
	P.box(house, Vector3(0.55, 0.02, 0.32), P.CORAL, Vector3(-0.25, 0.01, D * 0.5 + 0.35 + (0.4 if hard else 0.0)))
	# The porch rocker: a seat out by the door (Together adds a second one).
	parts.rocker_one = _rocker(house, ROCKER_ONE, "porch_rocker", -ROCKER_YAW)
	if state.get("together", false):
		parts.rocker_two = _rocker(house, ROCKER_TWO, "porch_rocker_two", ROCKER_YAW)
		Models.still(HOUSE_MODEL, "house_bunting", LOOK, cut).position.y = y0
		Models.still(MODEL, "mailbox", {"post": P.WOOD, "box": P.MINT, "trim": P.MINT_DEEP}, house).position = MAILBOX
		# The flag's own part, its origin on its hinge, lying down until a letter comes.
		var flag := Models.still(MODEL, "mailbox_flag", {"flag": P.CORAL}, house)
		flag.name = "MailFlag"
		flag.position += MAILBOX
		flag.rotation.z = -PI / 2
		parts.mail_flag = flag
	if state.get("top", false):
		var gold := {"color": P.GOLD_DEEP, "roughness": 0.6, "glow": P.GOLD_DEEP, "energy": 0.45}
		Models.still(MODEL, "chimney", {"stack": gold, "cap": P.GOLD}, house).position = Vector3(-0.35, y0 + H + 0.15, -D * 0.5 + 0.12)
		Models.still(HOUSE_MODEL, "house_vane", LOOK, house).position = Vector3(0, y0 + H + 0.85 + 0.075, D * 0.5 - 0.35)
		var lantern := Models.still(HOUSE_MODEL, "house_lantern", LOOK, house)
		lantern.position = Vector3(DOOR_X - 0.1, y0 + 0.92, D * 0.5 + 0.1)
		lantern.rotation.y = PI
	return parts

## A porch rocker at `at` (on the ground), turned `yaw` degrees toward the other one. It is a
## part of its own: a sitting pip rocks it (home_keepsake_layer.gd occupy()).
func _rocker(house: Node3D, at: Vector3, part: String, yaw: float) -> Node3D:
	var pivot := P.pivot(house, at, part)
	pivot.rotation.y = deg_to_rad(yaw)
	var seat := Models.moving(HOUSE_MODEL, part, LOOK, pivot, false)
	seat.scale = Vector3.ONE * CHAIR_SCALE
	return pivot

func base_time() -> float:
	return 1.8

func upgrade_time(beat: String) -> float:
	return 0.7 if beat == "top" else 0.6

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	var y0 := _y0(state)
	match beat:
		"base":
			# The door and the shutters swing open and the windows light.
			anim.move(parts.door, "rotation:y", -1.45, 0.0, 0.45, Tween.TRANS_BACK, Tween.EASE_OUT)
			anim.move(parts.shutter_left, "rotation:y", 1.3, 0.15, 0.4, Tween.TRANS_BACK, Tween.EASE_OUT)
			anim.move(parts.shutter_right, "rotation:y", -1.3, 0.2, 0.4, Tween.TRANS_BACK, Tween.EASE_OUT)
			_light(anim, parts.windows, 0.3)
			anim.sound(str(sounds.get("base", "")), 0.0)
		"together":
			# The mailbox flag pops up with a letter waiting.
			anim.move(parts.mail_flag, "rotation:z", 0.0, 0.0, 0.25, Tween.TRANS_BACK, Tween.EASE_OUT)
			var letter: MeshInstance3D = anim.spawn(anim.fx, P.Primitives.shared_mesh("box", 0.2 * SIZE, 0.13 * SIZE, 0.015 * SIZE), P.mat(P.SNOW), (MAILBOX + Vector3(0, 1.02, 0.23)) * SIZE, Vector3(0, 0, 0.15))
			anim.set_at(letter, "visible", true, 0.15)
			anim.move(letter, "position:y", (MAILBOX.y + 1.12) * SIZE, 0.15, 0.3, Tween.TRANS_BACK, Tween.EASE_OUT)
			anim.sound(str(sounds.get("together", "")), 0.0)
		"hard":
			anim.halo(anim.fx, Vector3(0.5, y0 * 0.5, D * 0.5 + 0.08) * SIZE, 0.25, P.LAMP, 0.0, 0.55)
			anim.sound(str(sounds.get("hard", "")), 0.0)
		"top":
			# The gold chimney puffs three rings of smoke.
			var chimney := Vector3(-0.35, y0 + H + 0.85, -D * 0.5 + 0.12) * SIZE
			for index in range(3):
				var ring: MeshInstance3D = anim.spawn(anim.fx, P.torus(0.12, 0.05), P.mat(P.SNOW), chimney, Vector3(PI / 2, 0, 0), Vector3.ONE * 0.6)
				anim.set_at(ring, "visible", true, index * 0.15)
				anim.move(ring, "position", chimney + Vector3(index * 0.12, 0.5 + index * 0.1, 0), index * 0.15, 0.45, Tween.TRANS_QUAD, Tween.EASE_OUT)
				anim.move(ring, "scale", Vector3.ONE * (1.1 + index * 0.25), index * 0.15, 0.45)
				anim.set_at(ring, "visible", false, index * 0.15 + 0.5)
			anim.sound(str(sounds.get("top", "")), 0.0)

## Lights every unlit window under `windows` from `at`.
func _light(anim: RefCounted, windows: Node3D, at: float) -> void:
	for found: Node in windows.get_children():
		if found is MeshInstance3D and (found as MeshInstance3D).material_override == P.mat(P.LAMP_OFF): anim.set_at(found, "material_override", P.glow(P.LAMP, 1.6), at)

# --- inside -----------------------------------------------------------------------------

## Walking up to the door, from the path or from inside: far enough out that
## the door has swung open by the time the pip reaches it.
func trigger() -> Dictionary:
	return {"area": Rect2((DOOR_X - 0.3) * SIZE, D * 0.5 * SIZE - 0.5, (DOOR_W + 0.6) * SIZE, 1.3)}

## At the door and inside.
func stay() -> Rect2:
	return Rect2((-W * 0.5 + 0.04) * SIZE, (-D * 0.5 + 0.04) * SIZE, (W - 0.08) * SIZE, (D - 0.04) * SIZE + 0.75)

## The roof and front wall fade, and the inside is made under `visit`.
func arrive(visit: Node3D, parts: Dictionary, state: Dictionary) -> String:
	Cutaway.set_faded(parts.cutaway, true)
	var room := P.grown(visit, SIZE)
	var y0 := _y0(state)
	_furnish(room, y0)
	if state.get("together", false):
		var top := y0 + FLOOR + 0.51 * TABLE_SCALE + 0.045
		P.cyl(room, 0.045, 0.09, P.MINT, Vector3(TABLE.x + 0.09, top, TABLE.z + 0.04))
		P.cyl(room, 0.045, 0.09, P.PEACH, Vector3(TABLE.x - 0.07, top, TABLE.z - 0.06))
	if state.get("hard", false):
		P.box(room, Vector3(0.4, 0.02, 0.4), Color("6e5b47"), Vector3(HATCH.x, y0 + 0.07, HATCH.z))
		_glow(room, Vector3(HATCH.x, y0 + 0.05, HATCH.z), 0.22, P.LAMP, 0.22)
	if state.get("top", false):
		Models.still(HOUSE_MODEL, "house_hearth", LOOK, room).position = Vector3(HEARTH.x, y0 + FLOOR, -D * 0.5 + 0.13)
	# The door's own play sounds as the pip walks up; going in is quiet.
	return ""

## The inside: a lamp on over two chairs (the peach one and the friend's mint
## one) either side of a low table, the lamp in the back corner and a clear way in from the door.
func _furnish(room: Node3D, y0: float) -> void:
	var floor_y := y0 + FLOOR
	var table := Models.still(HOUSE_MODEL, "house_table", LOOK, room)
	table.position = Vector3(TABLE.x, floor_y, TABLE.z)
	table.scale = Vector3.ONE * TABLE_SCALE
	for side: int in [-1, 1]:
		var chair := Models.still(HOUSE_MODEL, "house_chair", _cushion(P.PEACH if side < 0 else P.MINT), room)
		chair.position = Vector3(TABLE.x + side * CHAIR_GAP, floor_y, TABLE.z)
		chair.scale = Vector3.ONE * CHAIR_SCALE
		chair.rotation.y = deg_to_rad(-side * 90.0)
	Models.still(HOUSE_MODEL, "house_lamp", LOOK, room).position = Vector3(LAMP.x, floor_y, LAMP.z)
	_glow(room, Vector3(LAMP.x, y0 + 0.9, LAMP.z), 0.35, P.LAMP, 0.18)

static func _cushion(color: Color) -> Dictionary:
	var look := LOOK.duplicate()
	look.cushion = color
	return look

## Where a pip can sit: the two chairs inside (while it is in the house) and the
## porch rockers out by the door (the second comes with Together). Each seat's "at" is where the
## sitting body goes (its back to the backrest, on the cushion), "radius" how far its feet hang
## past that, and "path" the way to it from open ground (waypoints, the last the seat's own spot;
## inside, through the door), which a wandering pip walks in and back out.
func seats(state: Dictionary) -> Array:
	var y0 := _y0(state)
	var door := Vector3((DOOR_X + DOOR_W * 0.5) * SIZE, 0.0, D * 0.5 * SIZE)
	var result: Array = []
	for side: int in [-1, 1]:
		var chair := Vector3(TABLE.x + side * CHAIR_GAP, 0.0, TABLE.z) * SIZE
		var inside := Vector3(door.x, 0.0, WALK_IN * SIZE)
		var along := Vector3(chair.x, 0.0, WALK_IN * SIZE)
		var spot := chair + Vector3(-side * CHAIR_FORWARD * SIZE, 0.0, 0.0)
		result.append({"at": spot + Vector3(0, (y0 + FLOOR + CHAIR_TOP) * SIZE, 0), "radius": CHAIR_FEET * SIZE, "zone": 0.3 * SIZE,
			"face": PI * 0.5 * -side, "inside": true, "path": [door + Vector3(0, 0, 0.9), door, inside, along, spot]})
	var first := _rocker_seat(ROCKER_ONE, -ROCKER_YAW, "rocker_one")
	result.append(first)
	if state.get("together", false): result.append(_rocker_seat(ROCKER_TWO, ROCKER_YAW, "rocker_two"))
	return result

## A porch rocker's seat: the body's spot a little back from the rocker's middle, along the rocker's
## own yaw, and the way in straight from the front.
func _rocker_seat(at: Vector3, yaw_degrees: float, rock: String) -> Dictionary:
	var yaw := deg_to_rad(yaw_degrees)
	var toward := Vector3(sin(yaw), 0.0, cos(yaw))
	var body := (at - toward * ROCKER_BACK) * SIZE
	return {"at": body + Vector3(0, ROCKER_TOP * SIZE, 0), "radius": ROCKER_FEET * SIZE, "zone": 0.3 * SIZE, "face": yaw, "rock": rock,
		"path": [body + toward * 1.0 * SIZE, body]}

static func _glow(parent: Node3D, at: Vector3, radius: float, color: Color, alpha: float) -> void:
	var glow := P.node(parent, P.low_sphere(radius), P.clear(color, alpha, 1.4), at)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func depart(parts: Dictionary, _state: Dictionary) -> void:
	if is_instance_valid(parts.get("cutaway")): Cutaway.set_faded(parts.cutaway, false)

## The house's floor inside, and the porch on Hard.
func floor(state: Dictionary, at: Vector2) -> float:
	var y0 := _y0(state) * SIZE
	var inside := 0.06 * SIZE + y0
	var front := D * 0.5 * SIZE
	if at.y <= front: return inside
	if not state.get("hard", false): return 0.0
	return lerpf(inside, 0.0, clampf((at.y - front) / 0.65, 0.0, 1.0))

func solids(state: Dictionary) -> Array[Rect2]:
	var s := SIZE
	var t := 0.06 * s
	var x0 := -W * 0.5 * s
	var z0 := -D * 0.5 * s
	var z1 := D * 0.5 * s
	var door0 := DOOR_X * s
	var door1 := (DOOR_X + DOOR_W) * s
	var result: Array[Rect2] = [Rect2(x0, z0 - t, W * s, t * 2.0), Rect2(x0 - t, z0, t * 2.0, D * s), Rect2(-x0 - t, z0, t * 2.0, D * s),
		Rect2(x0, z1 - t, door0 - x0, t * 2.0), Rect2(door1, z1 - t, -x0 - door1, t * 2.0)]
	if state.get("together", false): result.append(Rect2((MAILBOX.x - 0.15) * s, (MAILBOX.z - 0.22) * s, 0.3 * s, 0.44 * s))
	# The inside, once a pip is in: the low table, the lamp and the hearth stand in the way.
	result.append_array(round_solid(Vector2(TABLE.x, TABLE.z) * s, 0.2 * s))
	result.append_array(round_solid(Vector2(LAMP.x, LAMP.z) * s, 0.14 * s))
	if state.get("top", false): result.append(Rect2((HEARTH.x - 0.35) * s, z0, 0.7 * s, 0.3 * s))
	return result

## The door, shut until it has swung open: a pip already inside (behind the
## doorway) is never shut in.
func gates(parts: Dictionary, _state: Dictionary, at: Vector2) -> Array[Rect2]:
	var door: Node3D = parts.get("door")
	if door != null and absf(door.rotation.y) >= OPEN_ENOUGH: return []
	if at.y < D * 0.5 * SIZE and absf(at.x) < W * 0.5 * SIZE: return []
	var t := 0.06 * SIZE
	return [Rect2(DOOR_X * SIZE, D * 0.5 * SIZE - t, DOOR_W * SIZE, t * 2.0)]

func footprint() -> Rect2:
	return Rect2(-1.4, -1.2, 4.7, 3.8)

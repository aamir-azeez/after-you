extends "res://presentation/keepsakes/keepsake_builder.gd"
## The Conservatory keepsake: a glasshouse with a flower in a pot and a pump
## by the door. Pushing the pump handle (walking up to it, or a tap) runs water
## in; the roof opens and the flower grows taller than the pip and blooms, and
## it stays grown, the roof open, until the pump is pushed again, when the
## flower starts small and grows again. With the mint watering can (Together;
## a Blender model, models/watering_can.py) the flower waits for the can: the
## pump opens the roof, the can lifts and swings over the open roof, tips its
## rose and its stream lands on the flower, and only then does it grow and
## bloom; then the can goes back. Hard: vines climb both back corners from
## slate plinths, and their flowers open with the bloom and stay open. Together Hard: a gold sun
## on the ridge turns, and the flower's middle turns gold and stays gold.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Models = preload("res://presentation/kit/models.gd")
const PUMP_MODEL := "res://assets/models/garden_pump.glb"
const W := 1.9
const D := 1.35
const WALL := 1.15
const RIDGE := 1.75
const PUMP := Vector3(1.25, 0, 0.62)
## The can stands back beside the glass, behind the pump (far enough back that
## the pump handle never crosses it on screen), its spout pointing away from
## the glasshouse (+x), so it never reaches into the glass at rest or as it
## tips (test_keepsake_props: its pieces stay apart).
const CAN := Vector3(1.6, 0, -0.62)
const CAN_MODEL := "res://assets/models/watering_can.glb"
## The rose's middle in the model: its SPOUT end, plus 0.9 ROSE_LENGTH along ROSE_TILT.
const CAN_ROSE := Vector3(0.51, 0.5, 0)
const CAN_TIP := -0.75
## The remodelled flower and pot (models/keepsake_glass_flower.py): a bud that
## opens into a bloom. False draws the first look from primitives (a stick and six
## petal balls); both stay until the owner picks.
const REDO := true
const FLOWER_MODEL := "res://assets/models/keepsake_glass_flower.glb"
const FLOWER_LOOK := {"pot": P.POT, "pot_light": Color("d9a98d"), "soil": Color("6b4f3a"), "pebble": P.STONE_LIGHT, "stem": Color("5f8f5a"), "leaf": P.LEAF,
	"leaf_deep": Color("4f7e4f"), "petal": P.PEACH, "petal_deep": P.CORAL, "heart": Color("d68f2e")}
## The upgrades (models/keepsake_glass_up.py): the vines, the sun and its pole. REDO false
## draws them from primitives as before.
const UP_MODEL := "res://assets/models/keepsake_glass_up.glb"
const UP_LOOK := {"slate_dark": P.SLATE_DARK, "slate": P.SLATE, "snow": P.SNOW, "timber": P.WOOD, "timber_light": P.WOOD_LIGHT, "iron": P.SLATE_DARK,
	"stem": Color("5f8f5a"), "leaf": P.LEAF, "leaf_deep": Color("4f7e4f"), "petal": P.PEACH, "petal_deep": P.CORAL, "heart": Color("d68f2e"),
	"sun": P.GOLD_SLOT, "sun_light": P.GOLD}
## Where the vine's top bud sits over its footing, and the bloom opens.
const VINE_BUD := Vector3(0, 1.55, 0.02)
## The pot stands left of the ridge, so the open roof and the ridge bar are never
## over the bloom and the can's stream reaches it.
const FLOWER_AT := Vector3(-0.35, 0.26, 0.05)
const BUD := Vector3(0, 0.55, 0)
## The bloom faces the camera, tipped up toward it, and starts small as it opens.
const BLOOM_TILT := -0.35
const BLOOM_START := 0.3
## How much the flower grows when it blooms (the redone bloom is bigger, so less).
const GROWN := 2.0 if REDO else 2.2
## The roof panes hang from the eaves and swing up and out, leaving the roof open
## over the flower: the can reaches in over it.
const PANE_LEN := 1.12
const PANE_SHUT := 0.56
const PANE_OPEN := 1.77
## The pour: the rose's middle over the flower (the can's stream starts there), its
## clearance on the way over the roof, and where the stream lands on the bloom.
const CAN_ROSE_AT := Vector3(-0.3, 2.3, 0.06)
const CAN_CLEAR := 2.9
const CAN_YAW := PI
const STREAM_LAND := Vector3(-0.3, 1.44, 0.06)
## Where it lands first: on the small flower's bud, before the bloom is up there.
const BUD_LAND := Vector3(-0.3, 0.97, 0.06)
## The tap with the can: the pump and roof, the can over, the pour, the bloom.
const CAN_BASE_TIME := 3.3
const CAN_BACK_TIME := 0.6

func build(root: Node3D, state: Dictionary) -> Dictionary:
	P.box(root, Vector3(W, 0.06, D), P.WOOD, Vector3(0, 0.03, 0))
	for z: float in [-D * 0.5, D * 0.5]:
		for x: float in [-W * 0.5, W * 0.5]: P.box(root, Vector3(0.07, WALL, 0.07), P.CREAM, Vector3(x, WALL * 0.5, z))
		P.box(root, Vector3(W, 0.06, 0.07), P.CREAM, Vector3(0, WALL, z))
		for side: int in [-1, 1]: P.bar(root, Vector3(side * W * 0.5, WALL, z), Vector3(0, RIDGE, z), 0.06, P.CREAM)
	P.box(root, Vector3(0.06, 0.06, D), P.CREAM, Vector3(0, RIDGE, 0))
	# The four glass walls as one see-through mesh.
	var walls := P.merged_boxes("glasshouse|walls", [[Vector3(W - 0.1, WALL - 0.05, 0.015), Vector3(0, WALL * 0.5, -D * 0.5)], [Vector3(W - 0.1, WALL - 0.05, 0.015), Vector3(0, WALL * 0.5, D * 0.5)],
		[Vector3(0.015, WALL - 0.05, D - 0.1), Vector3(-W * 0.5, WALL * 0.5, 0)], [Vector3(0.015, WALL - 0.05, D - 0.1), Vector3(W * 0.5, WALL * 0.5, 0)]])
	P.node(root, walls, _glass(), Vector3.ZERO)
	var parts := {}
	for side: int in [-1, 1]:
		var eave := Vector3(side * PANE_LEN * cos(PANE_SHUT), RIDGE - PANE_LEN * sin(PANE_SHUT), 0)
		var pane := P.pivot(root, eave, "RoofPane")
		pane.rotation.z = -side * PANE_SHUT
		P.node(pane, P.Primitives.shared_mesh("box", PANE_LEN, 0.015, D - 0.06), _glass(), Vector3(-side * PANE_LEN * 0.5, 0, 0))
		parts["roof_%s" % ("left" if side < 0 else "right")] = pane
	if REDO:
		Models.still(FLOWER_MODEL, "glass_pot", FLOWER_LOOK, root).position = Vector3(FLOWER_AT.x, 0, FLOWER_AT.z)
		# The flower grows from the pot as one part: stem and leaves, with the bud
		# and the bloom (hidden) on its top.
		var flower := P.pivot(root, FLOWER_AT, "Flower")
		Models.moving(FLOWER_MODEL, "glass_stem", FLOWER_LOOK, flower, false)
		Models.moving(FLOWER_MODEL, "glass_bud", FLOWER_LOOK, flower).name = "Bud"
		var bloom := Models.moving(FLOWER_MODEL, "glass_bloom", FLOWER_LOOK, flower)
		bloom.name = "Bloom"
		bloom.rotation.x = BLOOM_TILT
		bloom.scale = Vector3.ONE * BLOOM_START
		bloom.visible = false
		parts.flower = flower
	else:
		P.cyl(root, 0.32, 0.26, P.POT, Vector3(FLOWER_AT.x, 0.13, FLOWER_AT.z - 0.05), 0.36)
		var flower := P.pivot(root, FLOWER_AT, "Flower")
		P.cyl(flower, 0.025, 0.5, P.LEAF, Vector3(0, 0.25, 0))
		for side: int in [-1, 1]: P.sph(flower, 0.1, P.LEAF, Vector3(side * 0.13, 0.32, 0), Vector3(0.95, 0.45, 0.95), Vector3(0, 0, side * 0.3))
		P.sph(flower, 0.11, P.PEACH, Vector3(0, 0.55, 0), Vector3(0.8, 1.3, 0.8))
		parts.flower = flower
	# The pump outside the door, its pipe in to the glass and its handle the pip
	# pushes (tools/blender/models/garden_pump.py), the handle on its own pivot.
	Models.still(PUMP_MODEL, "garden_pump", {"body": P.SLATE, "band": P.GOLD, "stone": P.STONE_LIGHT}, root).position = PUMP
	var handle := Models.still(PUMP_MODEL, "garden_pump_handle", {"arm": P.SLATE_DARK, "grip": P.WOOD}, root)
	handle.name = "Handle"
	handle.position += PUMP
	handle.rotation.z = 0.5
	parts.handle = handle
	if state.get("together", false):
		var can := P.pivot(root, CAN, "Can")
		Models.moving(CAN_MODEL, "watering_can", {"body": P.MINT, "trim": P.MINT_DEEP, "rose": P.GOLD}, can)
		parts.can = can
	if state.get("hard", false):
		for side: int in [-1, 1]:
			var foot := _vine(side)
			if REDO:
				var base := Models.still(UP_MODEL, "glass_vine_base", UP_LOOK, root, false)
				base.name = "Footing"
				base.position = foot
				var plant := Models.still(UP_MODEL, "glass_vine", UP_LOOK, root, false)
				plant.position = foot
				# The left vine turns about so its leaves face the other way.
				if side < 0: plant.rotation.y = PI
				continue
			P.plinth(root, 0.36, 0.36, foot)
			P.cyl(root, 0.025, 1.4, P.LEAF, foot + Vector3(0, 0.34 + 0.7, 0))
			for index in range(5): P.sph(root, 0.08, P.LEAF, foot + Vector3(0.07 if index % 2 == 0 else -0.07, 0.5 + index * 0.22, 0), Vector3(0.95, 0.5, 0.95), Vector3(0, 0, 0.5 if index % 2 == 0 else -0.5))
	if state.get("top", false):
		var sun: Node3D
		if REDO:
			Models.still(UP_MODEL, "glass_pole", UP_LOOK, root, false).position = Vector3(0, RIDGE, 0)
			# The model part is the pivot itself, so its gold slot is the moving part's own piece.
			sun = Models.still(UP_MODEL, "glass_sun", UP_LOOK, root, false)
			sun.name = "Sun"
			sun.position = Vector3(0, RIDGE + 0.38, 0)
		else:
			sun = P.pivot(root, Vector3(0, RIDGE + 0.38, 0), "Sun")
			P.cyl(root, 0.02, 0.2, P.WOOD, Vector3(0, RIDGE + 0.1, 0))
			P.node(sun, P.Primitives.shared_mesh("cylinder", 0.18, 0.04, 0.18), P.gold(), Vector3.ZERO, Vector3(PI / 2, 0, 0))
			for index in range(8):
				var angle := index * TAU / 8.0
				P.node(sun, P.Primitives.shared_mesh("box", 0.1, 0.035, 0.035), P.gold(), Vector3(cos(angle) * 0.26, sin(angle) * 0.26, 0), Vector3(0, 0, angle))
		parts.sun = sun
	return parts

static func _glass() -> Material:
	return P.clear(P.GLASS, 0.28)

## Each vine's plinth, on a back corner, clear of the little house's doormat behind it.
static func _vine(side: int) -> Vector3:
	return Vector3(side * (W * 0.5 + 0.12), 0, -D * 0.5)

func base_time() -> float:
	return 2.4

func upgrade_time(beat: String) -> float:
	return CAN_BACK_TIME if beat == "together" else 0.6

## With the can the base beat holds the whole watering, and the Together beat
## after it puts the can back.
func beats(state: Dictionary) -> Array:
	var result: Array = [{"beat": "base", "time": CAN_BASE_TIME if state.get("together", false) else base_time()}]
	for beat: String in UPGRADES:
		if state.get(beat, false): result.append({"beat": beat, "time": upgrade_time(beat)})
	return result

## The roof's panes swing open about their eaves, at `at` for `time` seconds.
func _open_roof(anim: RefCounted, parts: Dictionary, at: float, time: float) -> void:
	anim.move(parts.roof_left, "rotation:z", PANE_OPEN, at, time)
	anim.move(parts.roof_right, "rotation:z", -PANE_OPEN, at, time)
	for part: Node3D in [parts.roof_left, parts.roof_right]: anim.keep(part)

## Two pushes on the pump's handle run water in along the pipe.
func _pump(anim: RefCounted, parts: Dictionary) -> void:
	var handle: Node3D = parts.handle
	for push in range(2):
		anim.move(handle, "rotation:z", -0.55, push * 0.45, 0.2)
		anim.move(handle, "rotation:z", 0.5, push * 0.45 + 0.2, 0.22)
	for index in range(4):
		var drop: MeshInstance3D = anim.spawn(anim.fx, P.low_sphere(0.045, 0.12), P.mat(P.TIDE), PUMP + Vector3(-0.1, 0.62, 0))
		anim.set_at(drop, "visible", true, 0.2 + index * 0.12)
		anim.move(drop, "position", Vector3(W * 0.5 - 0.1, 0.58, 0.42), 0.2 + index * 0.12, 0.4, Tween.TRANS_LINEAR)
		anim.set_at(drop, "visible", false, 0.6 + index * 0.12)
	# Each drop drips into the glasshouse as it arrives. Water always follows a
	# beat's own cue, which Reduce motion plays alone.
	for index in range(4): anim.sound("drip", 0.6 + index * 0.12, index)

## The flower grows from `at` (taller than the pip) and blooms `open` seconds later,
## and stays so until the pump is pushed again.
func _grow(anim: RefCounted, parts: Dictionary, at: float, time: float, open: float) -> void:
	var flower: Node3D = parts.flower
	anim.move(flower, "scale", Vector3.ONE * GROWN, at, time, Tween.TRANS_BACK, Tween.EASE_OUT)
	anim.keep(flower)
	var heart_at := FLOWER_AT + BUD * GROWN + Vector3(0, 0.15, 0.2)
	if REDO:
		# The bud shrinks away as the bloom pops open in its place.
		var bud: Node3D = flower.get_node("Bud")
		var bloom: Node3D = flower.get_node("Bloom")
		anim.move(bud, "scale", Vector3.ZERO, at + open, 0.18)
		anim.set_at(bud, "visible", false, at + open + 0.2)
		anim.set_at(bloom, "visible", true, at + open)
		anim.move(bloom, "scale", Vector3.ONE, at + open, 0.5, Tween.TRANS_BACK, Tween.EASE_OUT)
		for part: Node3D in [bud, bloom]: anim.keep(part)
	else:
		for index in range(6):
			var angle := index * TAU / 6.0
			var petal: MeshInstance3D = anim.spawn(flower, P.low_sphere(0.075, 0.15), P.mat(P.PEACH), BUD + Vector3(cos(angle), sin(angle), 0) * 0.04, Vector3(0, 0, angle))
			anim.set_at(petal, "visible", true, at + open)
			anim.move(petal, "position", BUD + Vector3(cos(angle), sin(angle), 0) * 0.09 + Vector3(0, 0, 0.02), at + open, 0.3, Tween.TRANS_BACK, Tween.EASE_OUT)
			anim.keep(petal)
	anim.burst(anim.fx, heart_at, 6, 0.45, at + open + 0.1, 0.6)

## The can's own way: up from its place, clear over the roof, down to the pour.
## `t` 0 is the can at rest and 1 the can over the flower.
static func can_path(t: float) -> Vector3:
	var pour := pour_at()
	var top := Vector3(CAN.x, CAN_CLEAR, CAN.z + 0.2)
	if t < 0.4: return CAN.lerp(top, smoothstep(0.0, 1.0, t / 0.4))
	return top.lerp(pour, smoothstep(0.0, 1.0, (t - 0.4) / 0.6))

## Where the can stands to pour: its rose (tipped and turned as it pours) over the flower.
static func pour_at() -> Vector3:
	return CAN_ROSE_AT - Basis.from_euler(Vector3(0, CAN_YAW, CAN_TIP)) * CAN_ROSE

## The can waters the flower: over the open roof, a stream from its rose lands on
## the bloom, drops spring off the petals, and the flower grows as it falls.
func _water_flower(anim: RefCounted, parts: Dictionary, sounds: Dictionary) -> void:
	var can: Node3D = parts.can
	anim.path(can, can_path, 0.25, 0.95)
	anim.move(can, "rotation:y", CAN_YAW, 0.6, 0.55)
	anim.move(can, "rotation:z", CAN_TIP, 1.2, 0.3)
	# The stream grows down from the rose, runs, and thins away.
	var lead: Node3D = anim.spawn_pivot(anim.fx, CAN_ROSE_AT)
	var fall := CAN_ROSE_AT.y - BUD_LAND.y
	var short := (CAN_ROSE_AT.y - STREAM_LAND.y) / fall
	anim.spawn(lead, P.Primitives.shared_mesh("cylinder", 0.03, 1.0, 0.02), P.clear(P.TIDE, 0.7), Vector3(0, -fall * 0.5, 0), Vector3.ZERO, Vector3(1, fall, 1)).visible = true
	lead.scale = Vector3(1, 0.02, 1)
	anim.set_at(lead, "visible", true, 1.45)
	# It shortens as the flower rises to meet it (the first call, so Reduce motion's lit pose is the short one).
	anim.move(lead, "scale", Vector3(1, short, 1), 1.75, 0.95)
	anim.move(lead, "scale", Vector3.ONE, 1.45, 0.25, Tween.TRANS_QUAD, Tween.EASE_OUT)
	anim.move(lead, "scale", Vector3(0.5, 0.02, 0.5), 2.7, 0.25)
	anim.set_at(lead, "visible", false, 2.97)
	# Drops fall down the stream and land on the petals.
	for index in range(8):
		var begin := 1.5 + index * 0.15
		var drop: MeshInstance3D = anim.spawn(anim.fx, P.low_sphere(0.04, 0.1), P.mat(P.TIDE), CAN_ROSE_AT)
		anim.set_at(drop, "visible", true, begin)
		var lands := BUD_LAND if index < 4 else STREAM_LAND
		anim.move(drop, "position", lands, begin, 0.3, Tween.TRANS_QUAD, Tween.EASE_IN)
		anim.set_at(drop, "visible", false, begin + 0.3)
		if index in [1, 3, 6]: anim.sound("drip", begin + 0.3, 4 + [1, 3, 6].find(index))
	# A few drops spring off the petals as it lands.
	for splash in range(4):
		var landed := 1.85 + splash * 0.27
		var spot := BUD_LAND if splash < 2 else STREAM_LAND
		for index in range(3):
			var side := float(index - 1)
			var bead: MeshInstance3D = anim.spawn(anim.fx, P.low_sphere(0.028, 0.07), P.mat(P.SNOW), spot)
			anim.set_at(bead, "visible", true, landed)
			anim.move(bead, "position", spot + Vector3(side * 0.16, 0.12 + 0.03 * (splash % 2), 0.05 * side), landed, 0.14, Tween.TRANS_QUAD, Tween.EASE_OUT)
			anim.move(bead, "position", spot + Vector3(side * 0.28, -0.04, 0.1 * side), landed + 0.14, 0.14, Tween.TRANS_QUAD, Tween.EASE_IN)
			anim.set_at(bead, "visible", false, landed + 0.28)
	anim.halo(anim.fx, BUD_LAND + Vector3(0, 0.02, 0), 0.12, P.SNOW, 1.7, 0.5, 0.18)
	anim.halo(anim.fx, STREAM_LAND + Vector3(0, 0.02, 0), 0.2, P.SNOW, 2.3, 0.7, 0.18)

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	var flower: Node3D = parts.flower
	match beat:
		"base":
			# The beat's own cue first: Reduce motion plays only the first cue.
			anim.sound(str(sounds.get("base", "")), 1.75 + 0.8 if state.get("together", false) else 0.8 + 0.7)
			_pump(anim, parts)
			_open_roof(anim, parts, 0.5, 0.5)
			if state.get("together", false):
				# The flower waits for the can's water: it grows only as the stream lands.
				_water_flower(anim, parts, sounds)
				_grow(anim, parts, 1.75, 0.95, 0.8)
			else:
				_grow(anim, parts, 0.8, 0.8, 0.7)
		"together":
			# The can tips back up and goes home the way it came.
			var can: Node3D = parts.can
			anim.sound(str(sounds.get("together", "")), 0.0)
			anim.move(can, "rotation:z", 0.0, 0.0, 0.25)
			anim.move(can, "rotation:y", 0.0, 0.1, 0.5)
			anim.path(can, func(t: float) -> Vector3: return can_path(1.0 - t), 0.04, 0.55)
		"hard":
			# The vines' flowers open.
			for side: int in [-1, 1]:
				if REDO:
					# The small flower opens over the top bud and stays open.
					var open: Node3D = anim.spawn_pivot(anim.fx, _vine(side) + VINE_BUD)
					Models.moving(UP_MODEL, "glass_vine_bloom", UP_LOOK, open, false)
					open.scale = Vector3.ONE * 0.2
					open.rotation.x = BLOOM_TILT
					anim.set_at(open, "visible", true, 0.0)
					anim.move(open, "scale", Vector3.ONE, 0.0, 0.35, Tween.TRANS_BACK, Tween.EASE_OUT)
					anim.keep(open)
					continue
				var bloom: MeshInstance3D = anim.spawn(anim.fx, P.low_sphere(0.07), P.mat(P.CORAL), _vine(side) + Vector3(0, 1.55, 0.02), Vector3.ZERO, Vector3.ONE * 0.2)
				anim.set_at(bloom, "visible", true, 0.0)
				anim.move(bloom, "scale", Vector3.ONE, 0.0, 0.35, Tween.TRANS_BACK, Tween.EASE_OUT)
				anim.keep(bloom)
			anim.sound(str(sounds.get("hard", "")), 0.0)
		"top":
			# The sun turns and lights, and the flower's middle turns gold.
			var sun: Node3D = parts.sun
			anim.move(sun, "rotation:z", TAU * 0.5, 0.0, 0.55)
			brighten(anim, sun, 0.0)
			var heart: MeshInstance3D
			if REDO: heart = anim.spawn(flower.get_node("Bloom"), P.low_sphere(0.05, 0.08), P.gold(true), Vector3(0, 0, 0.08))
			else: heart = anim.spawn(flower, P.low_sphere(0.055), P.gold(true), BUD + Vector3(0, 0, 0.03))
			anim.set_at(heart, "visible", true, 0.0)
			anim.keep(heart)
			anim.halo(anim.fx, Vector3(0, RIDGE + 0.38, 0), 0.4, P.GOLD, 0.0, 0.55, 0.22)
			anim.sound(str(sounds.get("top", "")), 0.0)

## Walking up to the pump handle.
func trigger() -> Dictionary:
	return {"area": Rect2(PUMP.x + 0.1, PUMP.z - 0.1, 0.65, 0.6)}

func solids(state: Dictionary) -> Array[Rect2]:
	var result: Array[Rect2] = [Rect2(-W * 0.5 - 0.05, -D * 0.5 - 0.05, W + 0.1, D + 0.1), Rect2(PUMP.x - 0.1, PUMP.z - 0.1, 0.2, 0.2)]
	# The can's body, its handle behind and its spout and rose out in front.
	if state.get("together", false): result.append(Rect2(CAN.x - 0.3, CAN.z - 0.18, 0.88, 0.36))
	if state.get("hard", false):
		for side: int in [-1, 1]: result.append(Rect2(_vine(side).x - 0.18, _vine(side).z - 0.18, 0.36, 0.36))
	return result

func footprint() -> Rect2:
	# As wide as before the can moved, so the chapters' corner draws it the same size.
	return Rect2(-1.4, -0.95, 3.65, 2.1)

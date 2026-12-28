extends SceneTree
## Soft contact shadows (presentation/kit/contact_shadows.gd): every piece
## style and every dressing kind gets one by default, sized from its own feet,
## unless it is ground itself, hangs or rides the water (each listed with why);
## a world bakes what stands still into the floor it stands on (soft, round,
## never doubled, grass worn round a base) and draws what moves in one
## MultiMesh that follows it and hides what is hidden, carried or afloat.
## Every chapter stage's world bakes them (test_world_looks checks it there).
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const Fade = preload("res://presentation/kit/fade.gd")
const Props = preload("res://presentation/kit/props.gd")
const Styles = preload("res://content/dressing/prop_styles.gd")
const Lever = preload("res://presentation/kit/pieces/lever.gd")
const Selector = preload("res://presentation/kit/pieces/selector.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const Goal = preload("res://presentation/kit/pieces/goal.gd")
const Pulley = preload("res://presentation/kit/pieces/pulley.gd")
const Lift = preload("res://presentation/kit/pieces/lift.gd")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const Socket = preload("res://presentation/kit/pieces/socket.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Cutaway = preload("res://presentation/kit/cutaway.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const KeepsakeParts = preload("res://presentation/keepsakes/keepsake_parts.gd")
## How far past its own footprint (Props.extent()) a grown or tiny dressing
## prop's shade may reach, metres.
const STAMP_MARGIN := 0.1
const AT := Vector3(1, 0.5, 2)
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	_check_props(holder)
	_check_pieces(holder)
	_check_feet(holder)
	_check_dressing_stamps(holder)
	_check_unseen(holder)
	holder.free()
	_check_bake()
	_check_patch()
	await _check_layer()
	_check_playing()
	await _check_raised()
	_check_walkers()
	_check_pip()
	_check_goal_footing()
	print("CONTACT SHADOWS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The school's kinds, built past props.gd's own match.
const SchoolSet = preload("res://presentation/kit/school_set.gd")

## The kinds kit/props.gd build() makes, read from its match.
func _prop_kinds() -> Array[String]:
	var source := FileAccess.get_file_as_string("res://presentation/kit/props.gd")
	var body := source.substr(source.find("static func build("))
	body = body.substr(0, body.find("\n\t\t_:"))
	var kinds: Array[String] = []
	var pattern := RegEx.create_from_string("\\n\\t\\t\"([a-z_]+)\":")
	for found: RegExMatch in pattern.search_all(body): kinds.append(found.get_string(1))
	return kinds

## Every dressing kind casts one standing on its own base, sized within its
## extent, unless PROP_NONE says why not; a prop set below its floor (in the
## marsh) or hung on a wall gets none.
func _check_props(holder: Node3D) -> void:
	var kinds := _prop_kinds()
	_check(kinds.size() > 40 and "tree" in kinds and "lamp_post" in kinds, "The dressing kinds are read from props.gd: %d" % kinds.size())
	for kind: String in ContactShadows.PROP_NONE: _check(kind in kinds or SchoolSet.has(kind), "PROP_NONE names %s, which props.gd no longer builds: delete it" % kind)
	for kind: String in kinds:
		if ContactShadows.PROP_NONE.has(kind):
			var bare := Node3D.new()
			holder.add_child(bare)
			ContactShadows.prop(bare, {"kind": kind, "at": [0, 0]})
			_check(not bare.is_in_group(ContactShadows.GROUP), "A %s gets no contact shadow" % kind)
			continue
		var spec := {"kind": kind, "at": [0, 0]}
		if kind in Styles.LINE_KINDS: spec = {"kind": kind, "from": [-80, 0], "to": [80, 0]}
		var prop := Props.build(spec, holder, 0.0, false)
		_check(prop != null and prop.is_in_group(ContactShadows.GROUP), "A %s is marked for a contact shadow" % kind)
		if prop == null: continue
		var feet := ContactShadows.feet(prop)
		_check(not feet.is_empty(), "A %s has feet" % kind)
		var reach := (Props.extent(spec).rect as Rect2).grow(0.3)
		for foot: Array in feet:
			var rect := Rect2((foot[0] as Vector2) - (foot[1] as Vector2), (foot[1] as Vector2) * 2.0)
			_check(reach.encloses(rect) and float(foot[2]) >= 0.0 and float(foot[2]) <= ContactShadows.GROUND_REACH, "A %s's shadow lies under it, on its ground: %s in %s at %.3f" % [kind, rect, reach, float(foot[2])])
	var marsh := Props.build({"kind": "bush", "at": [0, 0], "y": -10}, holder, 0.0, false)
	var hung := Props.build({"kind": "lantern", "at": [0, 0], "wall": true}, holder, 0.0, false)
	_check(not marsh.is_in_group(ContactShadows.GROUP) and not hung.is_in_group(ContactShadows.GROUP), "A prop set below its floor or hung on a wall gets none")
	# A tree stands on its trunk, not under its crown.
	var tree := Props.build({"kind": "tree", "at": [0, 0]}, holder, 0.0, false)
	var trunk: Vector2 = ContactShadows.feet(tree)[0][1]
	_check(trunk.x < 0.2 and trunk.y < 0.2, "A tree's shadow is its trunk's: %s" % trunk)

## Every piece style is marked through piece.gd _root(), stands on its spot's
## level and leaves out what moves; a lift's deck, a raft and a crossing are
## ground or ride the water and get none.
func _check_pieces(holder: Node3D) -> void:
	var built: Array = []
	for style: String in Styles.SLOTS.lever: built.append(["lever " + style, Lever.build(style, AT, holder, {"owner": "p1"})])
	for style: String in Styles.SLOTS.selector: built.append(["selector " + style, Selector.build(style, AT, holder, {"owner": "p0", "values": ["off", "rose", "moss"], "marks": [0, 1, 2], "id": "s"})])
	for style: String in Styles.SLOTS.pad: built.append(["pad " + style, Pad.build(style, AT, 0.32, holder, {"owner": "p0", "id": "step"})])
	for style: String in Styles.SLOTS.goal: built.append(["goal " + style, Goal.build(style, AT, 0.28, holder)])
	for style: String in Styles.SLOTS.pulley: built.append(["pulley " + style, Pulley.build(style, AT, holder)])
	for style: String in ["parcel", "pipsport"]: built.append(["item " + style, CarriedItem.build(style, AT, holder, {"id": style})])
	for entry: Array in built:
		var piece: RefCounted = entry[1]
		if entry[0] == "pad board":
			_check(not piece.root.is_in_group(ContactShadows.GROUP), "A board lies flat on the floor: no shadow")
			continue
		_check(piece.root.is_in_group(ContactShadows.GROUP), "The %s is marked for a contact shadow" % entry[0])
		var kept := {}
		for part: Node3D in piece.moving_parts():
			if part != piece.root: kept[part.get_instance_id()] = true
		var feet := ContactShadows.feet(piece.root, kept)
		_check(not feet.is_empty(), "The %s has feet" % entry[0])
		for foot: Array in feet: _check(float(foot[2]) <= ContactShadows.GROUND_REACH and (foot[1] as Vector2).x < 1.0 and (foot[1] as Vector2).y < 1.0, "The %s's shadow lies at its foot: %s" % [entry[0], foot])
	for style: String in Styles.SLOTS.lift: _check(not Lift.build(style, Rect2(-1.0, -0.9, 2.0, 1.8), 0.0, 1.6, holder, {"drive": Vector3(-3.0, 0, -1.3)}).root.is_in_group(ContactShadows.GROUP), "A %s lift's deck is a floor: no shadow" % style)
	var nest := Node3D.new()
	holder.add_child(nest)
	Socket.relay(nest)
	_check(nest.is_in_group(ContactShadows.GROUP) and not ContactShadows.feet(nest).is_empty(), "A relay nest has a shadow")

## Feet: the parts that reach the lowest point, each its own shadow; a thing
## hung above its origin has none; parts the fold keeps (they move) never count.
func _check_feet(holder: Node3D) -> void:
	var gate := _marked(holder)
	_box(gate, Vector3(0.1, 1.0, 0.1), Vector3(-0.6, 0.5, 0))
	_box(gate, Vector3(0.1, 1.0, 0.1), Vector3(0.6, 0.5, 0))
	_box(gate, Vector3(1.3, 0.1, 0.1), Vector3(0, 1.05, 0))
	var feet := ContactShadows.feet(gate)
	_check(feet.size() == 2 and (feet[0][1] as Vector2).is_equal_approx(Vector2(0.05, 0.05)), "Two posts make two small shadows, not one under the beam: %s" % [feet])
	var hung := _marked(holder)
	_box(hung, Vector3(0.3, 0.3, 0.3), Vector3(0, 0.6, 0))
	_check(ContactShadows.feet(hung).is_empty(), "A thing hung over its spot has no shadow")
	var lever := _marked(holder)
	_box(lever, Vector3(0.3, 0.1, 0.2), Vector3(0, 0.05, 0))
	var handle := _box(lever, Vector3(0.8, 0.05, 0.05), Vector3(0.5, 0.04, 0))
	feet = ContactShadows.feet(lever, {handle.get_instance_id(): true})
	_check(feet.size() == 1 and (feet[0][1] as Vector2).is_equal_approx(Vector2(0.15, 0.1)), "A kept moving part is left out of the feet: %s" % [feet])
	var sunk := _marked(holder)
	_box(sunk, Vector3(0.1, 1.0, 0.1), Vector3(0, 0.2, 0))
	_check(is_zero_approx(float(ContactShadows.feet(sunk)[0][2])), "A post sunk into the floor casts at the floor's level")

## Dressing that grows (PROP_SOFT) or is tiny (under TINY_HEIGHT): every
## stamp round, never square-edged, wearing no grass, and no shade past the
## prop's own footprint plus STAMP_MARGIN; a tiny one is one faint stamp with
## no sun shadow. A part that leans a little keeps its base's outline, never
## its whole box.
func _check_dressing_stamps(holder: Node3D) -> void:
	var tested := 0
	for kind: String in _prop_kinds():
		if ContactShadows.PROP_NONE.has(kind): continue
		var spec := {"kind": kind, "at": [37, 11]}
		if kind in Styles.LINE_KINDS: spec = {"kind": kind, "from": [-80, 0], "to": [80, 0]}
		var prop := Props.build(spec, holder, 0.0, false)
		if prop == null: continue
		var feet := ContactShadows.feet(prop)
		var tiny := feet.size() == 1 and float(feet[0][5]) < 1.0
		var sun_fills: Array = (prop.get_meta(ContactShadows.CASTERS_META) as Array).map(func(caster: Array) -> float: return float(caster[4]))
		if kind == "net_rack": _check(not sun_fills.is_empty() and sun_fills.all(func(fill: float) -> bool: return fill < 0.4), "A net rack's open net casts a light sun shadow, never a solid block: %s" % [sun_fills])
		if kind == "crate": _check(sun_fills.all(func(fill: float) -> bool: return is_equal_approx(fill, 1.0)), "A solid crate casts a full sun shadow: %s" % [sun_fills])
		_check(ContactShadows.PROP_SOFT.has(kind) == (str(prop.get_meta(ContactShadows.LOOK_META)) == "soft"), "A %s is marked soft only when PROP_SOFT names it" % kind)
		if not tiny and not ContactShadows.PROP_SOFT.has(kind): continue
		tested += 1
		if tiny: _check((prop.get_meta(ContactShadows.CASTERS_META) as Array).is_empty() and is_equal_approx(float(feet[0][5]), ContactShadows.TINY_STRENGTH), "A tiny %s gets one faint shade and no sun shadow" % kind)
		var footprint: Rect2 = Props.extent(spec).rect
		var area := footprint.grow(1.0)
		for foot: Array in feet:
			_check(is_equal_approx(float(foot[3]), 1.0) and not bool(foot[6]), "A %s's shade is round and wears no grass: %s" % [kind, foot])
			var baked := ContactShadows.bake(area, [ContactShadows._ground_foot(foot, prop.transform)], [], true)
			var image: Image = baked.image
			var past := 0.0
			for j in range(image.get_height()):
				for i in range(image.get_width()):
					var shade := image.get_pixel(i, j)
					if shade.r == 0.0 and shade.g == 0.0: continue
					var at := area.position + (Vector2(i, j) + Vector2.ONE * 0.5) * ContactShadows.TEXEL
					past = maxf(past, Vector2(maxf(maxf(footprint.position.x - at.x, at.x - footprint.end.x), 0.0), maxf(maxf(footprint.position.y - at.y, at.y - footprint.end.y), 0.0)).length())
			_check(past <= STAMP_MARGIN, "A %s's shade reaches %.2f m past its footprint (at most %.2f)" % [kind, past, STAMP_MARGIN])
			# Not square-edged: at its footprint's corner the shade is lighter
			# than at the middle of its side (a stamp a few texels across is a
			# blur either way).
			var centre := ContactShadows._ground_foot(foot, prop.transform)[0] as Vector2
			var half := ContactShadows._ground_foot(foot, prop.transform)[1] as Vector2
			var pixel := func(point: Vector2) -> float: return image.get_pixelv(Vector2i(((point - area.position) / ContactShadows.TEXEL).floor())).r
			var side: float = pixel.call(centre + Vector2(half.x, 0))
			var corner: float = pixel.call(centre + half)
			_check(minf(half.x, half.y) < ContactShadows.TEXEL * 2.0 or corner < side, "A %s's shade is round, not a box: corner %.2f, side %.2f" % [kind, corner, side])
	_check(tested >= 4, "Grown and tiny dressing is checked: %d kinds" % tested)
	var leaning := _marked(holder)
	var straight := _marked(holder)
	var flower: Mesh = (Props.build({"kind": "flowers", "at": [0, 0]}, holder, 0.0, false).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	for pair: Array in [[leaning, 0.08], [straight, 0.0]]:
		var part := MeshInstance3D.new()
		part.mesh = flower
		part.material_override = Primitives.shared_material(Color("6f9a64"))
		part.rotation = Vector3(pair[1], 0, 0)
		(pair[0] as Node3D).add_child(part)
	var lean_half: Vector2 = ContactShadows.feet(leaning)[0][1]
	var straight_half: Vector2 = ContactShadows.feet(straight)[0][1]
	_check(lean_half.distance_to(straight_half) < 0.02, "A part leaning a little keeps its base's outline, not its whole box: %s vs %s" % [lean_half, straight_half])

## Only what is drawn solid and stays is baked: a hidden part, a see-through
## one, an unearned keepsake's outline, a part drawn with no shadow and a
## part that moves or shows as its thing plays never count; a mesh the
## cutaway fades for now is still there.
func _check_unseen(holder: Node3D) -> void:
	var thing := _marked(holder)
	_box(thing, Vector3(0.2, 1.0, 0.2), Vector3(0, 0.5, 0))
	var hidden := _box(thing, Vector3(0.3, 1.2, 0.3), Vector3(1, 0.6, 0))
	hidden.visible = false
	var clear := Primitives.mesh_node(Primitives.cached_box(Vector3(0.3, 1.2, 0.3)), Primitives.shared_material(Color(0.8, 0.8, 0.8, 0.4)), Vector3(-1, 0.6, 0), thing)
	var faded := _box(thing, Vector3(0.3, 1.2, 0.3), Vector3(0, 0.6, 1))
	Fade.new(faded).set_alpha(0.5)
	var unlit := _box(thing, Vector3(0.3, 1.2, 0.3), Vector3(0, 0.6, -1))
	unlit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var veil := Primitives.mesh_node(Primitives.cached_box(Vector3(0.3, 1.2, 0.3)), KeepsakeParts.ghost(), Vector3(1, 0.6, 1), thing)
	var spinning := _box(thing, Vector3(0.3, 1.2, 0.3), Vector3(-1, 0.6, -1))
	ContactShadows.changes(spinning)
	_check(clear != null and veil != null, "The see-through parts are built")
	var feet := ContactShadows.feet(thing)
	var casters: Array = thing.get_meta(ContactShadows.CASTERS_META)
	_check(feet.size() == 1 and casters.size() == 1 and (feet[0][0] as Vector2).is_zero_approx(), "Only the solid post is baked, nothing hidden, see-through, unlit or changing: %d feet, %d casters" % [feet.size(), casters.size()])
	var under_cutaway := _marked(holder)
	var deck := _box(under_cutaway, Vector3(0.3, 1.2, 0.3), Vector3(0, 0.6, 0))
	Cutaway.fade_mesh(deck, true)
	_check(ContactShadows.feet(under_cutaway).size() == 1, "A part the cutaway fades for now still has its shadow")
	# A tall post outranks low wide plinths for the sun's shadow, so an arch's
	# shadow keeps its legs instead of floating off as its top alone.
	var arch := _marked(holder)
	for index in range(ContactShadows.CASTS_MOST): _box(arch, Vector3(0.6, 0.24, 0.6), Vector3(index * 0.7, 0.12, 3))
	_box(arch, Vector3(0.1, 2.4, 0.1), Vector3(-1, 1.2, 3))
	ContactShadows.feet(arch)
	_check((arch.get_meta(ContactShadows.CASTERS_META) as Array).any(func(caster: Array) -> bool: return float(caster[3]) > 2.0), "A tall post casts the sun's shadow before low wide plinths")
	var source := FileAccess.get_file_as_string("res://presentation/home_keepsake_layer.gd")
	_check(source.contains("parts = builder.build(holder, state)") and source.contains("# Only an earned keepsake") and source.contains("ContactShadows.changes(part)"), "Home marks only earned keepsakes and leaves their moving parts out")

func _marked(holder: Node3D) -> Node3D:
	var node := Node3D.new()
	holder.add_child(node)
	ContactShadows.mark(node)
	return node

func _box(parent: Node3D, size: Vector3, at: Vector3) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.cached_box(size), Primitives.shared_material(Color("8a6b4e")), at, parent)

## Baking a floor: each foot its own soft shape, the darkest of overlapping
## feet (never their sum), round feet round, grass worn round a base, the
## space between two feet left clear, and drawn only over tiles that hold some.
func _check_bake() -> void:
	var rect := Rect2(0, 0, 4, 2)
	var round_foot := [Vector2(0.6, 0.6), Vector2(0.2, 0.2), 1.0, Vector2.RIGHT]
	var square_foot := [Vector2(1.4, 0.6), Vector2(0.2, 0.2), 0.0, Vector2.RIGHT]
	var baked := ContactShadows.bake(rect, [round_foot, square_foot], [], true)
	var image: Image = baked.image
	var at := func(x: float, z: float) -> Color: return image.get_pixel(int(x / ContactShadows.TEXEL), int(z / ContactShadows.TEXEL))
	_check(at.call(0.6, 0.6).r > 0.99 and at.call(1.4, 0.6).r > 0.99, "A foot is darkest where it stands")
	_check(at.call(0.6 + 0.19, 0.6 + 0.19).r < at.call(0.6 + 0.19, 0.6).r - 0.2, "A round foot's shade is round, not a box: %.2f by %.2f" % [at.call(0.79, 0.79).r, at.call(0.79, 0.6).r])
	_check(at.call(1.4 + 0.19, 0.6 + 0.19).r > 0.9, "A square foot's shade fills its corners")
	_check(at.call(1.0, 0.6).r == 0.0 and at.call(1.0, 0.6).g > 0.0, "Between two feet a little apart the grass is worn, not dark")
	_check(at.call(3.5, 1.5) == Color.BLACK, "Far from any foot the floor is untouched")
	var turned_foot := [Vector2(2.6, 1.1), Vector2(0.3, 0.12), 0.4, Vector2(0.6, 0.8)]
	var sun := [Vector2(3.0, 1.0), Vector2(0.8, 0.6), Vector2(0.4, 0.15), 0.1]
	var forward := ContactShadows.bake(rect, [round_foot, square_foot, turned_foot], [sun], true)
	_check((forward.image as Image).get_data() == (ContactShadows.bake(rect, [turned_foot, square_foot, round_foot], [sun], true).image as Image).get_data(), "A floor bakes the same in any order")
	var nudged := [turned_foot[0] + Vector2(1e-6, -1e-6), turned_foot[1], turned_foot[2], (turned_foot[3] as Vector2) + Vector2(1e-6, 0)]
	_check((forward.image as Image).get_data() == (ContactShadows.bake(rect, [round_foot, square_foot, nudged], [sun], true).image as Image).get_data(), "A last-bit difference in a foot changes no texel (inputs snap to a grid)")
	var twice := ContactShadows.bake(rect, [round_foot, round_foot], [], true)
	_check((twice.image as Image).get_data() == ContactShadows.bake(rect, [round_foot], [], true).image.get_data(), "Two feet in one place shade like one: no doubled layers")
	var bare := ContactShadows.bake(rect, [round_foot], [], false)
	_check((bare.image as Image).get_pixel(int(0.6 / ContactShadows.TEXEL) + 5, int(0.6 / ContactShadows.TEXEL)).g == 0.0, "A floor that is not grass does not wear")
	var tiles: Array[Rect2] = baked.tiles
	var covered := 0.0
	for tile: Rect2 in tiles: covered += tile.get_area()
	_check(covered < rect.get_area() * 0.5 and tiles.all(func(tile: Rect2) -> bool: return rect.encloses(tile)), "The overlay covers only tiles with shade, inside the floor: %.2f of %.2f m2" % [covered, rect.get_area()])
	_check(ContactShadows.bake(rect, [[Vector2(9, 9), Vector2(0.2, 0.2), 1.0, Vector2.RIGHT]], [], true).is_empty(), "A floor with nothing on it bakes nothing")
	# A floor drawn as two pieces cut round a neighbour (kit/walk_reach.gd): one
	# ground, a foot by the seam baked whole, shade drawn only over the pieces.
	var cut_parent := Node3D.new()
	var cut := ContactShadows.ground_cm(cut_parent, [[0, 0, 200, 200], [200, 0, 400, 100]], 0.0, true)
	var cut_rect: Rect2 = cut.get_meta(ContactShadows.GROUND_RECT_META)
	var cut_pieces: Array = cut.get_meta(ContactShadows.GROUND_PIECES_META)
	_check(cut_rect == rect and ContactShadows.holds(cut, Vector2(3, 0.5)) and not ContactShadows.holds(cut, Vector2(3, 1.5)), "A floor in pieces is one ground over their bounds that holds only its pieces")
	var by_seam := ContactShadows.bake(cut_rect, [[Vector2(2.0, 0.6), Vector2(0.3, 0.3), 1.0, Vector2.RIGHT], [Vector2(3.0, 0.9), Vector2(0.3, 0.3), 1.0, Vector2.RIGHT]], [], true, cut_pieces)
	var seam_image: Image = by_seam.image
	_check(seam_image.get_pixel(int(1.9 / ContactShadows.TEXEL), 12).r > 0.99 and seam_image.get_pixel(int(2.1 / ContactShadows.TEXEL), 12).r > 0.99, "A foot on a seam between pieces shades both sides")
	_check((by_seam.tiles as Array).all(func(tile: Rect2) -> bool: return cut_pieces.any(func(piece: Rect2) -> bool: return piece.encloses(tile))), "Shade is drawn only over the floor's pieces, never over its cut")
	cut_parent.free()
	var cast := ContactShadows.bake(rect, [], [[Vector2(2, 1), Vector2(1, 0), Vector2(0.5, 0.2), 0.1]], true)
	_check((cast.image as Image).get_pixel(int(2.4 / ContactShadows.TEXEL), int(1.0 / ContactShadows.TEXEL)).b > 0.9 and (cast.image as Image).get_pixel(int(2.4 / ContactShadows.TEXEL), int(1.0 / ContactShadows.TEXEL)).r == 0.0, "The sun's shadow has its own channel")
	# A long thin beam high up (the Bell Arch's top) casts a thin band, not a
	# blob as wide as the beam is long; a round post keeps its round shadow.
	var sun_x := Vector3(0.6, 0, 0)
	var beam := ContactShadows._cast([Vector2.ZERO, Vector2(0.14, 1.6), 2.7, 2.8], Transform3D.IDENTITY, sun_x)
	var beam_half: Vector2 = beam[2]
	_check(beam_half.y > 1.2 and beam_half.x < 0.2, "A beam across the sun casts a thin band its length: half %s" % beam_half)
	var along_beam := ContactShadows._cast([Vector2.ZERO, Vector2(1.6, 0.14), 2.7, 2.8], Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO), sun_x)
	_check(is_equal_approx((along_beam[2] as Vector2).y, beam_half.y), "A beam turned a quarter round to lie the same way casts the same band")
	var post := ContactShadows._cast([Vector2.ZERO, Vector2(0.2, 0.2), 0.0, 1.0], Transform3D(Basis(Vector3.UP, PI / 4), Vector3.ZERO), sun_x)
	_check(is_equal_approx((post[2] as Vector2).y, 0.16), "A round post's shadow is as wide whichever way it is turned")
	var look := FileAccess.get_file_as_string(ContactShadows.SHADE_SHADER.resource_path)
	_check(look.contains("blend_mul") and look.contains("depth_draw_never") and look.contains("max(s.r"), "The floor's shade multiplies the floor, writes no depth and takes the darker of contact and sun")

## Baking a floor again where a few stamps came or went (patch()) gives the
## very bytes and tiles a whole bake gives, drawing only the stamps round them;
## nothing changed draws nothing, and much changed bakes whole.
func _check_patch() -> void:
	var rect := Rect2(0, 0, 6, 4)
	var feet_list: Array = []
	for index in range(10): feet_list.append([Vector2(0.4 + index * 0.55, 0.5 + (index % 3) * 1.2), Vector2(0.15, 0.1 + index * 0.01), 0.6, Vector2(0.6, 0.8) if index % 2 else Vector2.RIGHT])
	var casts := [[Vector2(3.0, 2.0), Vector2(0.8, 0.6), Vector2(0.4, 0.15), 0.1]]
	var before := ContactShadows.bake(rect, feet_list, casts, true)
	# A part moved, one came and one went: on a floor full of others.
	var after := feet_list.duplicate()
	after[4] = [Vector2(2.6, 3.1), Vector2(0.2, 0.12), 1.0, Vector2.RIGHT]
	after.remove_at(7)
	after.append([Vector2(5.4, 3.5), Vector2(0.1, 0.1), 1.0, Vector2.RIGHT, 0.5, false])
	var patched := ContactShadows.patch(rect, before, after, casts, true)
	var whole := ContactShadows.bake(rect, after, casts, true)
	_check((patched.image as Image).get_data() == (whole.image as Image).get_data() and patched.tiles == whole.tiles, "A floor baked again only where it changed is the same, texel for texel and tile for tile, as one baked whole")
	_check(int(patched.stamped) < after.size() + casts.size(), "and draws only the stamps round what changed: %d of %d" % [int(patched.stamped), after.size() + casts.size()])
	_check((before.image as Image).get_data() != (whole.image as Image).get_data(), "while what it was baked from stays as it was")
	var again := ContactShadows.patch(rect, whole, after, casts, true)
	_check(int(again.stamped) == 0 and again.image == whole.image, "Nothing changed: nothing drawn")
	var gone := ContactShadows.patch(rect, whole, [], [], true)
	_check(gone.is_empty(), "Everything gone: nothing left to draw")
	var moved_all: Array = feet_list.map(func(foot: Array) -> Array: return [(foot[0] as Vector2) + Vector2(0.03, 0), foot[1], foot[2], foot[3]])
	var rebaked := ContactShadows.patch(rect, before, moved_all, casts, true)
	_check(int(rebaked.stamped) == moved_all.size() + casts.size() and (rebaked.image as Image).get_data() == (ContactShadows.bake(rect, moved_all, casts, true).image as Image).get_data(), "Much changed: it bakes whole")

## A thing's changing parts (a keepsake's arm): baked where they rest; while
## it plays, out of the bake and drawn live, following the part, fading as it
## hides, cast along the sun as it rises (a blob under it alone on Low); once
## it stops, baked where it ended, the floor again only round them. At rest
## nothing of it is live.
func _check_playing() -> void:
	var world := Node3D.new()
	var with_sun := GDScript.new()
	with_sun.source_code = "extends Node3D\nvar sun: DirectionalLight3D\n"
	with_sun.reload()
	world.set_script(with_sun)
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	world.add_child(sun)
	world.set("sun", sun)
	var layer: Node3D = ContactShadows.new()
	world.add_child(layer)
	# Driven a fixed step at a time, so its fades never hang on the clock.
	layer.set_process(false)
	var lawn := ContactShadows.ground(world, Rect2(-3, -3, 6, 6), 0.0, true)
	for index in range(12): Props.build({"kind": "crate", "at": [-250 + index * 40, -200]}, world, 0.0, false)
	var thing := _marked(world)
	_box(thing, Vector3(0.3, 0.6, 0.3), Vector3(0, 0.3, 0))
	var arm := Node3D.new()
	thing.add_child(arm)
	_box(arm, Vector3(0.4, 0.3, 0.3), Vector3(0.6, 0.15, 0))
	ContactShadows.changes(arm)
	var lamp := _box(thing, Vector3(0.2, 0.2, 0.2), Vector3(-0.6, 0.1, 0))
	ContactShadows.changes(lamp)
	lamp.visible = false
	_steps(layer, 60)
	# The floor as drawn: the darker of what stands still and its resting moving parts.
	var texel := func(x: float, z: float) -> float:
		var at := Vector2i(int((x + 3.0) / ContactShadows.TEXEL), int((z + 3.0) / ContactShadows.TEXEL))
		var drawn_now: Dictionary = layer.overlays()[0]
		return maxf((drawn_now.image as Image).get_pixelv(at).r, (drawn_now.moving as Image).get_pixelv(at).r if drawn_now.moving != null else 0.0)
	_check(ContactShadows.feet(thing).size() == 1 and (thing.get_meta(ContactShadows.MOVERS_META).movers as Array).size() == 2, "A changing part is no foot of its thing, but measured on its own, shown or not")
	_check(texel.call(0.6, 0.0) > 0.9 and texel.call(-0.6, 0.0) == 0.0 and layer.part_shadows().is_empty(), "At rest a changing part is baked where it stands, a hidden one not, and nothing is live")
	_check((layer.overlays()[0].image as Image).get_pixel(int(3.6 / ContactShadows.TEXEL), int(3.0 / ContactShadows.TEXEL)).r == 0.0 and bool((ContactShadows.overlay_of(lawn).material_override as ShaderMaterial).get_shader_parameter("has_moving")), "in its floor's second texture, read with the first")
	var still: Image = layer.overlays()[0].image
	ContactShadows.set_playing(thing, true)
	_steps(layer, 1)
	_check(layer.part_shadows().size() == 2 and texel.call(0.6, 0.0) == 0.0 and texel.call(0.0, 0.0) > 0.9, "Playing, its parts leave the bake at once and are drawn live: %d" % layer.part_shadows().size())
	_check(layer.overlays()[0].image == still and not bool((ContactShadows.overlay_of(lawn).material_override as ShaderMaterial).get_shader_parameter("has_moving")), "and what stands still round them is never baked again")
	_check(layer.shown() == 0 and (layer.get_node("Shadows") as MultiMeshInstance3D).multimesh.instance_count == 2, "in the one MultiMesh")
	var drawn: Dictionary = _part_shadow(layer, arm)
	_check(is_equal_approx((drawn.transform as Transform3D).origin.x, 0.6) and is_equal_approx(float(drawn.strength), 1.0) and is_zero_approx(float(_part_shadow(layer, lamp).strength)), "A resting part's live shadow lies under it; a hidden one draws nothing")
	arm.position = Vector3(-1.2, 0, 1.0)
	_steps(layer, 1)
	drawn = _part_shadow(layer, arm)
	_check((drawn.transform as Transform3D).origin.is_equal_approx(Vector3(-0.6, ContactShadows.SHADE_TOP, 1.0)), "and follows it as it moves: %s" % (drawn.transform as Transform3D).origin)
	arm.position.y = 1.2
	_steps(layer, 1)
	drawn = _part_shadow(layer, arm)
	var flat := Vector2((drawn.transform as Transform3D).origin.x + 0.6, (drawn.transform as Transform3D).origin.z - 1.0)
	_check(flat.length() > 0.3 and is_equal_approx(float(drawn.strength), ContactShadows.PART_CAST), "Raised, it falls along the sun, as dark as a floor's sun shadow: %s at %.2f" % [flat, float(drawn.strength)])
	layer.set_quality("low")
	_steps(layer, 1)
	drawn = _part_shadow(layer, arm)
	_check(is_zero_approx(float(drawn.strength)) and is_equal_approx((drawn.transform as Transform3D).origin.x, -0.6), "On Low a part's live shadow is a blob under it alone, gone as it rises")
	layer.set_quality("balanced")
	arm.position.y = 0.0
	_steps(layer, 60)
	lamp.visible = true
	_steps(layer, 2)
	var easing := float(_part_shadow(layer, lamp).strength)
	_steps(layer, ceili(ContactShadows.PART_FADE * 30.0))
	_check(easing > 0.0 and easing < 1.0 and is_equal_approx(float(_part_shadow(layer, lamp).strength), 1.0), "A part that shows eases its shadow in: %.2f, then %.2f" % [easing, float(_part_shadow(layer, lamp).strength)])
	still = layer.overlays()[0].image
	ContactShadows.set_playing(thing, false)
	_steps(layer, 1)
	_check(layer.part_shadows().is_empty() and (layer.get_node("Shadows") as MultiMeshInstance3D).multimesh.instance_count == 0, "Once it stops nothing of it is live")
	_check(texel.call(-0.6, 1.0) > 0.9 and texel.call(-0.6, 0.0) > 0.9 and texel.call(0.6, 0.0) == 0.0, "and its parts are baked where they ended, at once")
	var moving: Dictionary = layer._baked[lawn].moving.bake
	_check(layer.overlays()[0].image == still and int(moving.stamped) == (moving.records as Array).size() and (moving.records as Array).size() <= 4, "drawing only their own few stamps: %d" % int(moving.stamped))
	# The same floor baked whole from nothing: the same bytes.
	var patched: Dictionary = layer.overlays()[0]
	layer._baked.erase(lawn)
	ContactShadows.touch()
	_steps(layer, 60)
	var whole: Dictionary = layer.overlays()[0]
	_check((whole.image as Image).get_data() == (patched.image as Image).get_data() and (whole.moving as Image).get_data() == (patched.moving as Image).get_data(), "and the floor is what a whole bake makes")
	# Put away, or back, while its thing rests: its shade goes and comes with it.
	for shown: bool in [false, true]:
		lamp.visible = shown
		ContactShadows.came_or_went(lamp)
		_steps(layer, 1)
		_check((texel.call(-0.6, 0.0) > 0.9) == shown and texel.call(0.0, 0.0) > 0.9, "A part %s at rest %s its shade" % ["back" if shown else "put away", "brings" if shown else "takes"])
	world.free()

## Runs a layer `count` steps of a thirtieth of a second.
func _steps(layer: Node3D, count: int) -> void:
	for step in range(count): layer.refresh(1.0 / 30.0)

## The playing part's live shadow as drawn.
func _part_shadow(layer: Node3D, part: Node3D) -> Dictionary:
	for drawn: Dictionary in layer.part_shadows():
		if drawn.part == part: return drawn
	return {}

## A world's layer: still things are baked into the floor they stand on, one
## overlay per floor; what moves, or stands on no floor, gets a live quad in
## one draw that follows it, fades as it is lifted and goes when it is hidden,
## carried or afloat. A still thing that moves is baked again where it settles.
func _check_layer() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var layer: Node3D = ContactShadows.new()
	world.add_child(layer)
	var lawn := ContactShadows.ground(world, Rect2(-3, -3, 6, 6), 0.0, true)
	var lawn_nodes := lawn.find_children("*", "", true, false).size()
	_check(ContactShadows.overlay_of(lawn) != null and ContactShadows.overlay_of(lawn).get_parent() == lawn and ContactShadows.overlay_of(lawn).mesh != null and ContactShadows.overlay_of(lawn).layers == 0, "A floor comes with its overlay, a whole mesh that draws nothing until it bakes")
	var lamp := Props.build({"kind": "lantern", "at": [100, 0]}, world, 0.0, false)
	var crate := Props.build({"kind": "crate", "at": [-100, 0]}, world, 0.0, false)
	var lever: RefCounted = Lever.build("plain", Vector3(0, 0, 1), world)
	var aloft: RefCounted = Lever.build("plain", Vector3(0, 0.6, 2), world)
	var item: RefCounted = CarriedItem.build("parcel", Vector3(0, 0, -1), world, {"id": "p"})
	# A jetty: one post on the lawn, one past its edge over the water.
	var jetty := _marked(world)
	_box(jetty, Vector3(0.1, 0.4, 0.1), Vector3(2.8, 0.2, -2.0))
	_box(jetty, Vector3(0.1, 0.4, 0.1), Vector3(3.6, 0.2, -2.0))
	await _settle(layer)
	_check(_index(layer, jetty) < 0 and jetty in layer.baked_roots().map(func(entry: Array) -> Node3D: return entry[0]), "A foot past the floor's edge gets no shadow; the one on it is baked")
	jetty.free()
	await _settle(layer)
	var baked: Array = layer.baked_roots().map(func(entry: Array) -> Node3D: return entry[0])
	_check(lamp in baked and crate in baked and lever.root in baked and baked.size() == 3, "Still things on the floor are baked into it: %s" % [baked])
	var overlays: Array = layer.overlays()
	_check(overlays.size() == 1 and overlays[0].ground == lawn and (overlays[0].overlay as Node).get_parent() == lawn, "One overlay for the floor, under its ground (so it moves and hides with it)")
	_check(lawn.find_children("*", "", true, false).size() == lawn_nodes and overlays[0].overlay == ContactShadows.overlay_of(lawn), "Baking fills the floor's own overlay and adds no node")
	var overlay: MeshInstance3D = overlays[0].overlay
	_check((overlay.material_override as ShaderMaterial).shader == ContactShadows.SHADE_SHADER and is_equal_approx(overlay.mesh.get_aabb().position.y, ContactShadows.SHADE_TOP) and overlay.layers != 0, "The overlay lies at the shadows' height in the floor's look, drawn")
	var image: Image = overlays[0].image
	var texel := func(of: Image, x: float, z: float) -> Color: return of.get_pixel(int((x + 3.0) / ContactShadows.TEXEL), int((z + 3.0) / ContactShadows.TEXEL))
	_check(texel.call(image, -1.0, 0.0).r > 0.9 and texel.call(image, 1.0, 0.0).r > 0.9, "The crate and the lamp shade the floor where they stand")
	var many: MultiMesh = (layer.get_node("Shadows") as MultiMeshInstance3D).multimesh
	var live_roots := {}
	for index in range(layer.shown()): live_roots[layer.shadow(index).root] = true
	_check(live_roots.keys() == [item.root, aloft.root] or live_roots.keys() == [aloft.root, item.root], "Only the item and the lever on no floor get live shadows: %s" % [live_roots.keys()])
	_check(many.instance_count == layer.shown(), "One quad per live foot")
	_check(layer.find_children("*", "MultiMeshInstance3D", true, false).size() == 1, "Live shadows draw in one MultiMesh")
	_check(is_equal_approx((layer.shadow(_index(layer, aloft.root)).transform as Transform3D).origin.y, 0.6 + ContactShadows.SHADE_TOP), "A live shadow lies on its spot's level")
	# A live thing is followed within a few frames, without gathering again.
	item.root.position.x = 2.0
	await _frames(ceili(2.0 / ContactShadows.POLL_PER_FRAME) + 3)
	_check(is_equal_approx((layer.shadow(_index(layer, item.root)).transform as Transform3D).origin.x, 2.0 + (ContactShadows.feet(item.root)[0][0] as Vector2).x), "A moved item's shadow follows it")
	item.root.position.y = ContactShadows.LIFT_FADE * 0.5
	await _frames(3)
	var drawn: Dictionary = layer.shadow(_index(layer, item.root))
	_check(is_equal_approx(float(drawn.strength), 0.5) and is_equal_approx((drawn.transform as Transform3D).origin.y, ContactShadows.SHADE_TOP), "A lifted thing's shadow stays on the ground, half faded: %.2f" % float(drawn.strength))
	item.root.position = Vector3(2, 0, -1)
	# A still thing moved is baked again where it settles.
	crate.position.x = -2.0
	await _frames(ContactShadows.HOT_FRAMES + 20)
	await _settle(layer)
	image = layer.overlays()[0].image
	_check(texel.call(image, -2.0, 0.0).r > 0.9 and texel.call(image, -1.0, 0.0).r == 0.0, "A still thing moved is baked again where it settled")
	# Hidden, carried, floating: gone; set down: back.
	lamp.visible = false
	await _settle(layer)
	_check(lamp not in layer.baked_roots().map(func(entry: Array) -> Node3D: return entry[0]), "A hidden prop is baked out")
	var carrier := SpiritVisual.new()
	world.add_child(carrier)
	item.carry(carrier)
	await _frames(2)
	_check(_index(layer, item.root) < 0, "A carried item's shadow goes (the pip shows it)")
	item.rest(Vector3(0, 0, -1), world, true)
	await _frames(2)
	_check(_index(layer, item.root) < 0, "A floating item has none (the water shows it)")
	item.rest(Vector3(0, 0, -1), world, false)
	await _frames(2)
	_check(_index(layer, item.root) >= 0, "An item set down has its shadow again")
	layer.set_quality("low")
	_check(not bool((overlay.material_override as ShaderMaterial).get_shader_parameter("detail")), "Low drops the worn grass's detail")
	_check(is_equal_approx(float(ContactShadows.material().get_shader_parameter("shadow_strength")), GraphicsPolicy.contact_shadow_strength("low")), "Low lightens the live shadows on their shared material")
	layer.set_quality("balanced")
	_check(is_equal_approx(float(ContactShadows.material().get_shader_parameter("shadow_strength")), GraphicsPolicy.contact_shadow_strength("balanced")), "Balanced puts their strength back")
	_check(bool((overlay.material_override as ShaderMaterial).get_shader_parameter("detail")), "Balanced keeps it")
	Cutaway.set_faded(world, true)
	_check(not overlay.visible, "A faded floor hides its shade")
	Cutaway.set_faded(world, false)
	_check(overlay.visible, "A floor shown again shows it")
	lawn.visible = false
	await _settle(layer)
	_check(layer.overlays().is_empty() and layer.baked_roots().is_empty() and overlay.mesh != null and overlay.layers == 0, "A hidden floor bakes nothing and its overlay stays whole, drawing nothing")
	world.free()

## A world with a sun, as the chapters' worlds have.
class Sunny extends Node3D:
	var sun: DirectionalLight3D

## A character's shadows stay under its own feet as they step, on the floor it is over: down a ramp with it, up one, and on the
## floor it leapt from.
func _check_walkers() -> void:
	for id: String in ["crab", "keeper", "otter", "elder"]:
		var world := Node3D.new()
		root.add_child(world)
		var layer: Node3D = ContactShadows.new()
		world.add_child(layer)
		ContactShadows.ground(world, Rect2(-3, -3, 6, 6), 0.0, true)
		var talker: Node3D = Talker.new()
		world.add_child(talker)
		talker.setup(id, 0.3)
		layer.refresh()
		var body := talker.get_child(0) as Node3D
		var on: Array = body.get_meta(ContactShadows.WALKS_META)
		_check(on.size() >= 2 and layer.shadows_of(body).size() >= on.size(), "%s stands on each of its feet: %d" % [id, on.size()])
		talker.act(["walk"], 3.0)
		var off := 0.0
		for step in range(30):
			talker.position += Vector3(0.02, 0, 0.01)
			talker.advance(1.0 / 30.0, PackedVector3Array(), false)
			layer.refresh(1.0 / 30.0)
			for index: int in layer.shadows_of(body):
				var foot: Array = layer.shadow(index).on
				if foot.is_empty(): continue
				var tip := (foot[0] as Node3D).global_transform * (foot[1] as Vector3)
				var at := (layer.shadow(index).transform as Transform3D).origin
				off = maxf(off, maxf(Vector2(at.x - tip.x, at.z - tip.z).length(), absf(at.y - ContactShadows.SHADE_TOP)))
		_check(off < 0.001, "%s's shadows keep to its feet: %.3f m off" % [id, off])
		var level := func() -> float: return (layer.shadow(layer.shadows_of(body)[0]).transform as Transform3D).origin.y - ContactShadows.SHADE_TOP
		talker.position = Vector3(1, 0, 1)
		for step in range(10):
			talker.position.y += 0.06
			layer.refresh(1.0 / 30.0)
		_check(absf(level.call()) < 0.001, "%s leaps and its shadow stays on the floor: %.2f" % [id, level.call()])
		talker.position = Vector3(5, 0, 0)
		layer.refresh(1.0 / 30.0)
		for step in range(20):
			talker.position += Vector3(0.04, 0.02, 0)
			layer.refresh(1.0 / 30.0)
		_check(absf(level.call() - 0.4) < 0.001, "%s goes up a ramp and its shadow with it: %.2f" % [id, level.call()])
		world.free()

## Structure up in the air (raised()) casts the sun's shadow only, down the sun
## on the floor under it, and follows what moves; over no floor, none.
func _check_raised() -> void:
	var world := Sunny.new()
	root.add_child(world)
	world.sun = DirectionalLight3D.new()
	# Straight along +x, half a metre of floor per metre of height.
	world.sun.basis = Basis.looking_at(Vector3(0.5, -1.0, 0.0))
	world.add_child(world.sun)
	var layer: Node3D = ContactShadows.new()
	world.add_child(layer)
	ContactShadows.ground(world, Rect2(-3, -3, 6, 6), 0.0, false)
	var beam := Node3D.new()
	beam.position = Vector3(0, 2, 0)
	world.add_child(beam)
	_box(beam, Vector3(0.4, 0.1, 0.4), Vector3.ZERO)
	ContactShadows.raised(beam)
	await _settle(layer)
	var cast := func(x: float) -> float:
		var found: Array = layer.overlays()
		return 0.0 if found.is_empty() or found[0].moving == null else (found[0].moving as Image).get_pixel(int((x + 3.0) / ContactShadows.TEXEL), int(3.0 / ContactShadows.TEXEL)).b
	_check(cast.call(1.0) > 0.9 and cast.call(0.0) == 0.0, "A raised part's shadow lies down the sun from it: %.2f %.2f" % [cast.call(1.0), cast.call(0.0)])
	beam.position.y = 1.0
	await _settle(layer)
	_check(cast.call(0.5) > 0.9 and cast.call(1.0) < 0.1, "It follows as the part comes down")
	beam.position.x = 8.0
	await _settle(layer)
	_check(cast.call(0.5) == 0.0, "Over no floor it casts none")
	beam.free()
	await _check_open_wheel(world, layer)
	world.free()

## An open upright wheel casts its rim, never a disc: nothing in the middle of
## its shadow or on the sunny side, and the same whichever way it has turned.
func _check_open_wheel(world: Node3D, layer: Node3D) -> void:
	var rim := TorusMesh.new()
	rim.inner_radius = 0.9
	rim.outer_radius = 1.1
	rim.rings = 24
	rim.ring_segments = 8
	var flat := SurfaceTool.new()
	flat.append_from(rim, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
	var mesh := flat.commit()
	_check(ContactShadows.open_ring(mesh), "An upright ring is an open one")
	var small := SurfaceTool.new()
	small.append_from(rim, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * 0.035, Vector3.ZERO))
	_check(not ContactShadows.open_ring(small.commit()), "A lantern's hanging ring is too small for one")
	var disc := CylinderMesh.new()
	disc.height = 0.1
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	var solid := SurfaceTool.new()
	solid.append_from(disc, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
	_check(not ContactShadows.open_ring(solid.commit()), "A solid disc is not")
	# The Falls' keepsake wheel is deeper than it looks (buckets and an axle out the back), and still a wheel.
	var prop := Node3D.new()
	var parts: Dictionary = load("res://presentation/keepsakes/the_falls.gd").new().build(prop, {})
	_check(ContactShadows.open_ring((parts.wheel.get_child(0) as MeshInstance3D).mesh), "The Falls keepsake's wheel casts its rim")
	prop.free()
	var wheel := MeshInstance3D.new()
	wheel.mesh = mesh
	wheel.position = Vector3(-1.0, 1.0, 0)
	# Its axle along the sun, so its whole circle shows on the floor.
	wheel.basis = Basis(Vector3.UP, PI / 2.0)
	world.add_child(wheel)
	ContactShadows.raised(wheel, true)
	await _settle(layer)
	var found: Array = layer.overlays()
	var image := found[0].moving as Image
	var at := func(x: float, z: float) -> float: return image.get_pixel(int((x + 3.0) / ContactShadows.TEXEL), int((z + 3.0) / ContactShadows.TEXEL)).b
	# The hub falls at x -0.5, the rim half a metre either side along the sun
	# and a metre either side across it.
	_check(at.call(0.0, 0.0) > 0.5 and at.call(-1.0, 0.0) > 0.5 and at.call(-0.5, 0.97) > 0.5, "Its shadow is the rim's band: %.2f %.2f %.2f" % [at.call(0.0, 0.0), at.call(-1.0, 0.0), at.call(-0.5, 0.97)])
	_check(at.call(-0.5, 0.0) == 0.0 and at.call(-1.5, 0.0) == 0.0 and at.call(0.5, 0.0) == 0.0, "Open inside, nothing past it")
	var before := image.get_data()
	wheel.basis = Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.BACK, 0.7)
	await _settle(layer)
	_check((found[0].moving as Image).get_data() == before, "Turning, its shadow holds still")
	wheel.free()
	_check_rim_at_a_ledge()
	await _check_flies(world, layer)

## Thrown down from up high, a thing's shadow is on the floor under it, never on the thing, and full where it lands.
func _check_flies(world: Node3D, layer: Node3D) -> void:
	var floor_top := ContactShadows.ground(world, Rect2(40, 40, 6, 6), 0.0, true)
	var thing := Node3D.new()
	world.add_child(thing)
	_box(thing, Vector3(0.3, 0.2, 0.3), Vector3(0, 0.1, 0))
	thing.position = Vector3(42, 0.9, 42)
	ContactShadows.mark(thing, true, true)
	ContactShadows.flies(thing)
	await _settle(layer)
	var own: Dictionary = layer._shown[_index(layer, thing)][4]
	_check(absf((own.transform as Transform3D).origin.y - 0.9) < 0.05, "Resting up there its shadow is there")
	var off := 0
	for step in range(1, 10):
		thing.position.y = 0.9 - step * 0.1
		if step == 5: ContactShadows.touch()
		await _frames(1)
		own = layer._shown[_index(layer, thing)][4]
		if (own.transform as Transform3D).origin.y > 0.05 or (thing.position.y > ContactShadows.LIFT_FADE and float(own.strength) > 0.0): off += 1
	_check(off == 0, "On its way down its shadow is on the floor alone (%d frames off it)" % off)
	thing.position.y = 0.0
	await _frames(2)
	_check(is_equal_approx(float(layer._shown[_index(layer, thing)][4].strength), 1.0), "and full as it lands")
	thing.free()
	floor_top.free()

## A rim whose middle falls on a floor casts nothing on a lower one, though
## some of it falls past that floor's edge; over no floor, it reaches down.
func _check_rim_at_a_ledge() -> void:
	var upper := Node3D.new()
	var lower := Node3D.new()
	upper.set_meta(ContactShadows.GROUND_PIECES_META, [Rect2(-0.5, -0.5, 1.0, 1.0)] as Array[Rect2])
	lower.set_meta(ContactShadows.GROUND_PIECES_META, [Rect2(-5.0, -5.0, 10.0, 10.0)] as Array[Rect2])
	upper.set_meta(ContactShadows.GROUND_RECT_META, Rect2(-0.5, -0.5, 1.0, 1.0))
	lower.set_meta(ContactShadows.GROUND_RECT_META, Rect2(-5.0, -5.0, 10.0, 10.0))
	root.add_child(upper)
	root.add_child(lower)
	upper.position.y = 1.0
	var grounds: Array[Node3D] = [upper, lower]
	var casts: Dictionary = {}
	ContactShadows._hoop_on_floors([Vector3(0, 1.8, 0), Vector3.BACK, 0.7], Transform3D.IDENTITY, ContactShadows._stood(grounds), Vector3.ZERO, 1.0, casts)
	_check(casts.has(upper) and not casts.has(lower), "Nothing of it drops past the ledge")
	casts.clear()
	ContactShadows._hoop_on_floors([Vector3(2, 1.8, 0), Vector3.BACK, 0.7], Transform3D.IDENTITY, ContactShadows._stood(grounds), Vector3.ZERO, 1.0, casts)
	_check(casts.has(lower) and not casts.has(upper), "Beside the ledge, it reaches the floor below")
	upper.free()
	lower.free()

## Frames until the layer has baked everything waiting.
func _settle(layer: Node3D) -> void:
	await _frames(2)
	for frame in range(60):
		if layer.settled(): return
		await process_frame
## process_frame comes before the nodes' _process: a change shows a frame later.
func _frames(count: int) -> void:
	for frame in range(count): await process_frame

## The first shadow drawn under node (the layer keeps what it drew: a
## headless run keeps no MultiMesh instance data).
func _index(layer: Node3D, node: Node3D) -> int:
	var found: Array[int] = layer.shadows_of(node)
	return found[0] if not found.is_empty() else -1

## A pip's shadow is the same look: the shared shader, sized SHADOW_RADIUS.
func _check_pip() -> void:
	var pip: Node3D = SpiritVisual.new()
	root.add_child(pip)
	var shadow: MeshInstance3D = pip.ground_shadow
	_check((shadow.material_override as ShaderMaterial).shader == ContactShadows.SHADER and is_equal_approx((shadow.mesh as PlaneMesh).size.x, (SpiritVisual.SHADOW_RADIUS + SpiritVisual.SUN_REACH) * 2.0) and is_equal_approx(((shadow.material_override as ShaderMaterial).get_shader_parameter("shape") as Vector4).x + SpiritVisual.SHADOW_FADE, SpiritVisual.SHADOW_RADIUS), "A pip's shadow is the contact shadows' look, its contact spot as wide as before")
	# GL Compatibility reads instance uniforms from one shared texture by a
	# per-draw offset; on phones a pip rebuilt in a later turn read garbage
	# there and drew black or pink blocks inside its ring. Plain uniforms only,
	# and a strength that can only lose the shade when it is bad.
	var code := ContactShadows.SHADER.code
	_check(not "instance uniform" in code and code.contains("clamp(shadow_strength * weight, 0.0, 1.0)") and code.contains("if (!(dark > 0.0)) dark = 0.0;"), "The contact shadow reads no instance uniform and keeps its shade finite and in range")
	var shape: Vector4 = (shadow.material_override as ShaderMaterial).get_shader_parameter("shape")
	_check(is_finite(shape.x) and is_finite(shape.y) and shape.z > 0.0 and is_finite(shape.w), "A pip's shadow shape is finite with a real fade: %s" % shape)
	pip.free()

## A pip on a goal's centre stands on the seam of its two pads: each half still
## lifts it (First Steps' garden crest), and so does the disc past the pads.
func _check_goal_footing() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var at := Vector3(-4.5, 0, 1.3)
	var goal: RefCounted = Goal.build("crest", at, 0.6, holder)
	var top: float = float(Goal.DISC_TOPS.crest) - Goal.PAD_SINK + Pad.BOARD_TOP
	for slot: String in goal.pads:
		var rise: float = goal.pads[slot].footing(at)
		_check(is_equal_approx(rise, top), "The %s half lifts a pip on the goal's centre: %f" % [slot, rise])
	var back := at + Vector3(0, 0, -Goal.base_extent(0.6, "crest").y + 0.01)
	_check(is_equal_approx(goal.footing(back), float(Goal.DISC_TOPS.crest)), "The goal's disc lifts a pip past its pads")
	_check(goal.footing(at + Vector3(1.0, 0, 0)) == 0.0, "No lift off the goal")
	holder.free()

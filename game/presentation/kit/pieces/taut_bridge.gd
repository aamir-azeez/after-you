extends "res://presentation/kit/pieces/piece.gd"
## World kit: a crossing's deck that hangs slack while its crossing is shut and
## is pulled taut as it opens: every plank or rope deck a pad, plate, crank or
## lever opens and shuts (cooperative_world _pulls_deck), one rule for all of
## them. Shut, the deck sags between its banks along a curve its slack()
## deep in the middle (under the banks, dipping into the water where there is
## water), each plank, slat and stone dropped onto the curve and tilted to its
## slope, and each rail, rope and edge strip bent along it in short lengths.
## Opening, the ropes wind in: the sag eases out over SECONDS (Motion "inout")
## and the deck snaps level with a small bounce (Motion.arrival); shutting
## plays the same pull back, sagging down again.
## A crossing over a spillway (a pour's rock lip and the falling water) could never hang
## slack without dipping into them, so it is a gate instead (raise_leaves(), the world
## decides from the real geometry): shut, its two halves stand raised from their banks
## like a drawbridge, each turned up about its own bank's edge, and opening lowers them
## level, the same ease and the same snap, so they meet as one deck.
## A deck that sinks whole (set_whole) never sags: shut, every part drops the same depth, level, so a
## pontoon goes under its water rails and all, or a step lets down below its floor as one board.
## A deck sunk into water sways (set_sunk, sway_to): its middle slides a little across the crossing,
## slowly, as if the current moved it, from the world's clock, never the simulation's. Where its planks and
## ropes cut the water's surface (set_waterline) a thin broken foam line hugs each cut, re-placed on the deck's
## own curve every time the deck moves (kit/waterline_foam.gd, the one shared foam, one multimesh a deck): the same for every sunk deck.
##   var piece := TautBridge.build(deck, across_x, low, high)
##   piece.set_open(state.bridges[id], immediate)   # each snapshot
##   if piece.moving(): piece.advance(delta)       # each frame
## Only the deck's own parts move, and only while it changes; open, every
## part stands exactly as laid. Presentation only: the snapshot alone says
## when the crossing is walkable; an immediate call (a seek, a retry) or
## reduce motion snaps, so live play, the memory and a replay show the same.
## How long the ropes take to pull the deck taut, or to let it sag (s).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SECONDS := 0.9
## A deck sinking whole comes up at most this far (m) a second on average, so a deep one eases up over longer.
const WHOLE_RATE := 0.55
## How deep the slack deck's middle hangs under its ends: this share of the
## gap, at most SAG_MOST (m). The curve is level at both ends (a parabola eased level over the end FLAT of the gap, smooth to its bend), so
## the deck leaves each bank flush with its walking surface and only sags between the banks.
const SAG_SHARE := 0.4
const SAG_MOST := 1.1
## How much of the gap, at each end, the slack curve eases level over.
const FLAT := 0.3
## A sunk deck's middle slides this far (m) across the crossing at most, turning over SWAY_SECONDS. It is
## baked in the runs of the gap SWAY_EDGES cut (the first and last stay put on their banks), each lagging the one before.
const SWAY := 0.03
const SWAY_SECONDS := 7.0
const SWAY_EDGES := [0.2, 0.5, 0.8]
const SWAY_LAG := 0.9
## Foam where the deck cuts the water (kit/waterline_foam.gd draws it: lift, reach and pad are its), a cut shows once the deck hangs
## FOAM_FROM under where it would meet the surface and is whole FOAM_FADE (m) further. The curve is sampled
## FOAM_SAMPLES times along the gap to find where each part first and last goes under. A part this high (m) or
## lower over the planks' tops belongs to the plank band; a higher long part (a rope) cuts the water by itself.
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const FOAM_FROM := 0.01
const FOAM_FADE := 0.05
const FOAM_SAMPLES := 24
const BAND_TOP := 0.06
## How far (radians) a raised half stands turned up about its bank's edge while the gate is shut.
const RAISED := 0.6
## Every slack part between the banks hangs this much (m) under where it lies taut (eased in over
## its first few centimetres of sag, so a part at a bank stays flush), so a deck that shuts level
## with the water's surface sinks under it instead of z-fighting with it.
const SLACK_DROP := 0.008
## How far each side (a share of the gap) the curve is read for its slope.
const SLOPE_STEP := 0.002
## A bent length that would hang less than this (m) stays level as laid, so none is left a hair under a plane it lies on.
const HUNG_MIN := 0.0065
## A part this thin or thinner (m, a strip laid on a plank) stands off the plank THIN_LIFT (m) more
## while hung, as it tilts about its own middle.
const THIN := 0.01
const THIN_LIFT := 0.004
## How far (m) past level the deck bows up as it snaps taut, then settles.
const BOUNCE := 0.04
## A part at least this share of the gap long (a rail, a rope, an edge strip)
## bends along the curve in lengths of about BEND m, at most BENDS of them.
const LONG := 0.5
const BEND := 0.2
const BENDS := 24
## A bent length of an edge trim (BEND_TRIM to BEND_LINE across; a rope is already slimmer) is drawn
## BEND_THIN as wide, about its middle: sagged, it hangs through whatever stands under the
## deck, and a full width face would lie flat with that frame's faces.
const BEND_LINE := 0.06
const BEND_TRIM := 0.03
const BEND_THIN := 0.7
## A round rope (meta "round_line", kit/pieces/deck.gd) is never thinned: no flat face of it lies on a frame.

## A rope bridge unrolls: the pull runs along the gap from its low end, the planks behind it level and taut, the
## ones ahead still hanging slack; the pull's edge is UNROLL_BAND of the gap wide. The hand rope hangs
## from its posts and droops to within (1 - ROPE_DROOP) of its height over the deck while it is slack, and stands
## up to its height as the pull reaches it (kit/pieces/rope_rig.gd draws the ropes).
const UNROLL_BAND := 0.4
const ROPE_DROOP := 0.78
const RopeRig = preload("res://presentation/kit/pieces/rope_rig.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
## Material keys already worked out for this deck's bakes (StaticBatch._material_key).
var _look_keys: Dictionary = {}
## How many vertices each shape of the deck has, by the shape's instance id.
var _vertices: Dictionary = {}

## The deck this pulls (its node never moves; its parts do).
var deck: Node3D
var _across_x := true
## The gap's ends along the crossing, in deck-local metres.
var _low := 0.0
var _high := 1.0
## Whether the deck is a gate: its two halves stand raised while shut, never hanging.
var _raised := false
## How far (m) a deck that sinks whole drops while shut (negative: it sags), and whether that depth
## is still following water that moves (the deck stays unbaked until it settles).
var _whole := -1.0
var _settling := false
## How taut the deck is (0 slack, 1 taut) and where it is going.
var _taut := 0.0
var _target := 0.0
## The deck's short parts: {node, rest (its own transform), to_deck (its
## parent's transform in the deck), from_deck (its inverse), pivot (its middle, deck space), squeeze (its
## thickness over its length along the crossing), lift (m)}.
var _parts: Array = []
## The deck's long parts and the lengths each bends in while it sags:
## {node, multi (one MultiMeshInstance3D drawing every length), lengths: [{rest (deck space), pivot, squeeze, now (where it
## stands, kept here because a multimesh may not give its transforms back)}]}.
var _long: Array = []
## The deck's rope rigs (kit/pieces/rope_rig.gd), each {node, rig (its lines), rest (its mesh laid taut), mesh (the one drawn while it moves)}.
var _rigs: Array = []
## Holds the bent lengths, under the deck (the piece's root).
var _bends: Node3D
## The deck's child count when its parts were found: a part laid on it later
## (a hand rope) finds them again.
var _children := -1
## The deck's parts drawn as a few merged meshes while it stands still (taut or hung): _bake()
## folds every plank, rail and rope into one mesh (a surface per look; plain looks differing only in
## colour share one, as in the scenery fold), so a deck costs a draw per surface, not one per plank; any change unbakes it first. `_hidden` are the parts it hid.
var _merged: Array = []
var _hidden: Array = []
## Whether the deck is sunk into water and sways, and its baked runs that slide: [{node, run}].
var _swaying := false
var _slides: Array = []
## Where the water stands under the deck's origin (m below it; NAN: not told), the cuts the deck's parts can make
## in it [{lo, hi (across the crossing, deck-local m), h (m over the planks' tops), r (m the part's top stands over the middle it tilts about)}
## or, for a hand rope, {lo, hi, rail, side (its rig's height and place across the crossing)}], and what draws them: one
## multimesh, the placed cuts (parallel typed arrays below, no Dictionary per cut) and the clock it last drew.
var _water_drop := NAN
var _contacts: Array = []
var _waterline: RefCounted
## The placed cuts live in the shared foam (_waterline: where in deck space, its width across the crossing, how shown it is);
## each one's run and the slide it stands at (NAN: still) are kept here. Grown once and reused on every re-place.
var _cut_run := PackedInt32Array()
var _cut_slid := PackedFloat32Array()
## The curve's drop and slope at each of the foam's samples (kept, so re-placing the foam each frame allocates no array),
## and the places along the gap already worked out (_kept_place).
var _cut_hangs := PackedVector2Array()
var _places: Dictionary = {}
## How far (m) each run of the gap has slid as sway_to last put it, so a re-placed cut stands where the deck's runs do.
var _run_slid := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
## Whether sway_to last put them back where they are laid, with no foam placed since.
var still := false
## Counts each change of how deep the deck hangs, so what stands round it need not ask again while it is still.
var poses := 0
var _posed := NAN
## The sag the parts were last put at (NAN: as laid, unplaced), so a
## snapshot that changes nothing moves nothing.
var _shown := NAN

## Pulls `deck` (a crossing's deck node, along x when `across_x`, its gap
## low..high in deck-local metres along the crossing), slack until set_open.
static func build(pulled: Node3D, across_x: bool, low: float, high: float) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/taut_bridge.gd").new()
	piece._make(pulled, across_x, low, high)
	return piece

func _make(pulled: Node3D, across_x: bool, low: float, high: float) -> void:
	style = "taut"
	deck = pulled
	_across_x = across_x
	_low = minf(low, high)
	_high = maxf(maxf(low, high), _low + 0.01)
	# The root holds the bent lengths, at the deck's own origin.
	_bends = _root("SlackBends", Vector3.ZERO, deck, false)
	anchor = deck
	deck.visible = true
	_apply()

## How deep the slack deck's middle hangs (m); a gate never hangs.
func slack() -> float:
	if _whole >= 0.0 and not _raised: return _whole
	return 0.0 if _raised else minf((_high - _low) * SAG_SHARE, SAG_MOST)

## Makes the deck sink whole while shut, `depth` m under where it lies taut, every part alike; called
## again as the water under it moves (`settling` while it still moves, so the deck is not baked each frame).
func set_whole(depth: float, settling: bool = false) -> void:
	var changed := not is_equal_approx(depth, _whole) or settling != _settling
	_whole = maxf(depth, 0.0)
	_settling = settling
	if changed: _apply()

## Makes the deck a gate: shut, its halves stand raised from their banks, never hanging under them.
func raise_leaves() -> void:
	if _raised: return
	_raised = true
	_shown = NAN
	_apply()

func raised() -> bool:
	return _raised

## Whether the deck runs along x, and the gap's ends along it (deck-local m).
func runs_along_x() -> bool:
	return _across_x

func span() -> Vector2:
	return Vector2(_low, _high)

## The middles of its two banks (global), where it lands; none out of the tree.
func ends() -> Array:
	if not is_instance_valid(deck) or not deck.is_inside_tree(): return []
	return [_low, _high].map(func(along: float) -> Vector3: return deck.to_global(Vector3(along, 0, 0) if _across_x else Vector3(0, 0, along)))

## How far (m) the slack deck would hang at `along` (deck-local m along the crossing) were it not a
## gate: what the world measures against the rock and water under it.
func hang_at(along: float) -> float:
	if _whole >= 0.0: return _whole
	var length := _high - _low
	return minf(length * SAG_SHARE, SAG_MOST) * _bowl(clampf((along - _low) / length, 0.0, 1.0))

## Pulls the crossing taut or lets it sag; immediate (or reduce motion) snaps.
func set_open(on: bool, immediate: bool = false) -> void:
	_target = 1.0 if on else 0.0
	if immediate or reduced_motion:
		_taut = _target
		_stop_arrival()
	elif not on:
		_stop_arrival()
	_apply()

func is_open() -> bool:
	return _target > 0.5

## How far the ropes have wound in (0 slack, 1 taut): what a crank beside the bridge turns with.
func progress() -> float:
	return _taut

func moving() -> bool:
	return _taut != _target or _arriving() or _settling

## True only while the ropes wind (the pull itself): not the little bounce after it or a deck sinking
## with the water. The reel's sound follows this, so it ends with the pull.
func winding() -> bool:
	return _taut != _target

func advance(delta: float) -> void:
	if _taut != _target:
		# A deck sinking whole rises its full depth, so it takes longer the deeper it lies (WHOLE_RATE).
		_taut = move_toward(_taut, _target, maxf(delta, 0.0) / (maxf(SECONDS, _whole / WHOLE_RATE) if _whole >= 0.0 else SECONDS))
		if _taut == 1.0: _arrive(BOUNCE)
	else:
		_arrival_step(delta)
	_apply()

func moving_parts() -> Array[Node3D]:
	return [deck]

## How far (m) the deck's middle hangs under its ends now: negative while it
## bows up past level.
func sag() -> float:
	if _raised: return 0.0
	var bounce := Motion.arrival(_arrival_age, _arrival_size) if _arriving() else 0.0
	return slack() * (1.0 - Motion.ease("inout", _taut)) - bounce

## How far (m) the deck hangs at `along` (deck-local m along the crossing) now, and its slope there (rise per
## metre). Zero, and level, at both ends and past them (the deck's parts laid on a bank): the whole slack
## curve while shut, none of it behind the pull as it unrolls, bowed up past level in the bounce.
func drop_at(along: float) -> Vector2:
	# Sinking whole: every part the same depth, level, the ends too.
	if _whole >= 0.0: return Vector2(sag(), 0.0)
	return _drop_of(_place_of(along))

## What drop_at reads of the place `along`, which never changes: its share of the gap and those a step ahead and behind
## (for the slope), each with the sag's shape there (_bowl). Empty at the ends and past them.
func _place_of(along: float) -> PackedFloat64Array:
	var share := clampf((along - _low) / (_high - _low), 0.0, 1.0)
	if share <= 0.0 or share >= 1.0: return PackedFloat64Array()
	var ahead := minf(share + SLOPE_STEP, 1.0)
	var behind := maxf(share - SLOPE_STEP, 0.0)
	return PackedFloat64Array([share, _bowl(share), ahead, _bowl(ahead), behind, _bowl(behind)])

## _place_of for the few places the deck's own parts and the foam's samples lie at, kept: a moving deck asks for each every frame.
func _kept_place(along: float) -> PackedFloat64Array:
	if not _places.has(along): _places[along] = _place_of(along)
	return _places[along]

## drop_at at a place (_place_of): _hanging at its three shares, worked out together.
func _drop_of(place: PackedFloat64Array) -> Vector2:
	if _whole >= 0.0: return Vector2(sag(), 0.0)
	if place.is_empty(): return Vector2.ZERO
	var bounce := Motion.arrival(_arrival_age, _arrival_size) if _arriving() else 0.0
	var deep := slack()
	var front := _taut * (1.0 + UNROLL_BAND)
	var pulled := clampf((front - place[0]) / UNROLL_BAND, 0.0, 1.0)
	var here := place[1] * (deep * (1.0 - pulled * pulled * (3.0 - 2.0 * pulled)) - bounce)
	pulled = clampf((front - place[2]) / UNROLL_BAND, 0.0, 1.0)
	var ahead := place[3] * (deep * (1.0 - pulled * pulled * (3.0 - 2.0 * pulled)) - bounce)
	pulled = clampf((front - place[4]) / UNROLL_BAND, 0.0, 1.0)
	var behind := place[5] * (deep * (1.0 - pulled * pulled * (3.0 - 2.0 * pulled)) - bounce)
	# The slope from the curve itself (a centred difference), so the tilt always matches the drop.
	return Vector2(here, -(ahead - behind) / (2.0 * SLOPE_STEP * (_high - _low)))

## How far (m) the deck hangs at `share` (0..1 along the gap) with `bounce` m of overshoot.
func _hanging(share: float, bounce: float) -> float:
	return _bowl(share) * (slack() * _slackness(share) - bounce)

## How slack the deck is at `share` of the gap (1 shut, 0 behind the pull, in between at its edge): the pull's
## front runs at an even pace from the low end to past the high end as the ropes wind in.
func _slackness(share: float) -> float:
	var front := _taut * (1.0 + UNROLL_BAND)
	var behind := clampf((front - share) / UNROLL_BAND, 0.0, 1.0)
	return 1.0 - behind * behind * (3.0 - 2.0 * behind)

## The sag's shape at `share` (0..1 along the gap): a parabola, 1 at the middle, eased level at both
## ends by a window that is smooth to its second derivative (a quintic over the FLAT share of the
## gap), so the curve has neither a corner nor a jump in its bend where the flat end meets the sag.
func _bowl(share: float) -> float:
	var edge := minf(share, 1.0 - share)
	var ease_in := clampf(edge / FLAT, 0.0, 1.0)
	var window := ease_in * ease_in * ease_in * (ease_in * (ease_in * 6.0 - 15.0) + 10.0)
	return 4.0 * edge * (1.0 - edge) * window

## Every part where the sag now puts it: as laid once taut, else dropped onto
## the curve and tilted to it, the long ones in their bent lengths.
func _apply() -> void:
	_find_parts()
	# A gate's "depth" is how far (radians) its halves stand turned up; the bounce is a hanging deck's.
	var depth := RAISED * (1.0 - Motion.ease("inout", _taut)) if _raised else sag()
	var laid := is_zero_approx(depth)
	if depth != _posed:
		_posed = depth
		poses += 1
	if (laid and is_nan(_shown)) or depth == _shown:
		if not _is_baked() and not moving(): _bake()
		return
	unbake()
	_shown = NAN if laid else depth
	for long: Dictionary in _long:
		(long.node as Node3D).visible = laid
		(long.multi as Node3D).visible = not laid
	for part: Dictionary in _parts:
		var node: Node3D = part.node
		node.transform = part.rest if laid else (part.from_deck as Transform3D) * (_swung(part.pivot, depth) if _raised else _hung(part.pivot, depth, false, float(part.squeeze), float(part.lift))) * (part.to_deck as Transform3D) * (part.rest as Transform3D)
	for rig: Dictionary in _rigs:
		var lines: MeshInstance3D = rig.node
		lines.visible = true
		lines.mesh = rig.rest if laid else RopeRig.build(rig.rig, _rig_place.bind(depth), rig.mesh)
	if not laid:
		for long: Dictionary in _long:
			var multi := (long.multi as MultiMeshInstance3D).multimesh
			for index in range(long.lengths.size()):
				var length: Dictionary = long.lengths[index]
				length.now = (_swung(length.pivot, depth) if _raised else _hung(length.pivot, depth, true, float(length.squeeze))) * (length.rest as Transform3D)
				multi.set_instance_transform(index, length.now)
	_place_foam()
	if not moving(): _bake()

## Where a rope's point lies (deck space) with the deck `depth` hung or turned up: `up` m over the walk at `along`
## and `side` across; a hand rope (`droop` 1) hangs low over the deck while slack, the others stay as laid.
func _rig_place(along: float, up: float, side: float, droop: float, depth: float) -> Vector3:
	var laid_at := Vector3(along, up, side) if _across_x else Vector3(side, up, along)
	if _raised: return _swung(laid_at, depth) * laid_at
	var share := clampf((along - _low) / (_high - _low), 0.0, 1.0)
	var bounce := Motion.arrival(_arrival_age, _arrival_size) if _arriving() else 0.0
	var hang := _hanging(share, bounce)
	var window := clampf(minf(share, 1.0 - share) / FLAT, 0.0, 1.0)
	window = window * window * (3.0 - 2.0 * window)
	var height := up * (1.0 - ROPE_DROOP * droop * window * _slackness(share)) if up > 0.0 else up
	var settle := clampf(hang / (SLACK_DROP * 4.0), 0.0, 1.0)
	laid_at.y = height - SLACK_DROP * settle - hang
	return laid_at

func _is_baked() -> bool:
	return not _hidden.is_empty()

## Every visible part of the deck, merged into one mesh per look, in place of its own nodes.
func _bake() -> void:
	unbake()
	var groups: Dictionary = {}
	var sources: Array = []
	for part: Dictionary in _parts: sources.append([part.node, _run_of(float(part.pivot.x if _across_x else part.pivot.z))])
	for long: Dictionary in _long:
		sources.append([long.node, -1])
	for rig: Dictionary in _rigs: sources.append([rig.node, -1])
	for found: Array in sources:
		var mesh := found[0] as MeshInstance3D
		if mesh == null or not is_instance_valid(mesh) or not mesh.visible or mesh.mesh == null: continue
		if mesh.mesh.get_surface_count() != 1 or mesh.material_override == null or mesh.material_overlay != null: continue
		var group := _group(groups, mesh, int(found[1]))
		_append(group, mesh, _to_deck(mesh.get_parent()) * mesh.transform)
		_hidden.append(mesh)
	for long: Dictionary in _long:
		var multi := long.multi as MultiMeshInstance3D
		var source := long.node as MeshInstance3D
		if not multi.visible or source.mesh.get_surface_count() != 1 or source.material_override == null or source.material_overlay != null: continue
		var base := _to_deck(multi.get_parent()) * multi.transform
		for length: Dictionary in long.lengths:
			var group := _group(groups, source, _run_of(float(length.pivot.x if _across_x else length.pivot.z)))
			_append(group, source, base * (length.now as Transform3D))
		_hidden.append(multi)
	if groups.is_empty(): return
	# One merged mesh per run of the gap (always one unless the deck sways), a surface per look.
	var by_run: Dictionary = {}
	for group: Dictionary in groups.values():
		if not by_run.has(group.run): by_run[group.run] = []
		by_run[group.run].append(group)
	for run: int in by_run:
		var merged_mesh := ArrayMesh.new()
		var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for group: Dictionary in by_run[run]:
			var arrays: Array = (group.tool as SurfaceTool).commit_to_arrays()
			if group.palette:
				var colors := PackedColorArray()
				for tone: PackedColorArray in group.tones: colors.append_array(tone)
				arrays[Mesh.ARRAY_COLOR] = colors
			merged_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			merged_mesh.surface_set_material(merged_mesh.get_surface_count() - 1, group.material)
			shadow = group.shadow
		var merged := MeshInstance3D.new()
		merged.name = "Baked"
		merged.mesh = merged_mesh
		merged.cast_shadow = shadow
		_bends.add_child(merged)
		_merged.append(merged)
		# The first and last run stay on their banks; the middle ones slide (sway_to).
		if run > 0 and run < SWAY_EDGES.size(): _slides.append({"node": merged, "run": run})
	for mesh: Node3D in _hidden: mesh.visible = false

## The look's group in `groups` for `mesh` in `run` of the gap (always run 0 unless the deck sways).
func _group(groups: Dictionary, mesh: MeshInstance3D, run: int) -> Dictionary:
	var which := run if _swaying else 0
	var look := mesh.material_override as StandardMaterial3D
	# Plain looks that differ only in colour (kit/static_batch.gd) share a surface, coloured by vertex.
	# Only the kit's shared looks, which are never changed in place: a merged surface would miss it.
	var palette := look != null and Primitives.is_cached(look) and Primitives.is_plain(look) and not look.vertex_color_use_as_albedo and look.albedo_color.a >= 1.0 and look.next_pass == null
	var key := [StaticBatch._material_key(look, _look_keys, true) if palette else mesh.material_override.get_instance_id(), which]
	if not groups.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		groups[key] = {"tool": tool, "material": Primitives.palette_material(look) if palette else mesh.material_override, "shadow": mesh.cast_shadow, "run": which, "palette": palette, "tones": []}
	return groups[key]

## Adds `mesh`'s shape, placed at `at` (deck space), to its group, with its colour on a shared surface.
func _append(group: Dictionary, mesh: MeshInstance3D, at: Transform3D) -> void:
	(group.tool as SurfaceTool).append_from(mesh.mesh, 0, at)
	if not group.palette: return
	var tone := PackedColorArray()
	# Planks share a few shapes, and reading one's vertices back copies it.
	var shape := mesh.mesh.get_instance_id()
	if not _vertices.has(shape): _vertices[shape] = (mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	tone.resize(int(_vertices[shape]))
	tone.fill((mesh.material_override as StandardMaterial3D).albedo_color)
	(group.tones as Array).append(tone)

## Which run of the gap (0 to SWAY_EDGES.size()) the point `along` (deck-local m) lies in.
func _run_of(along: float) -> int:
	var share := clampf((along - _low) / (_high - _low), 0.0, 1.0)
	var run := 0
	for edge: float in SWAY_EDGES:
		if share >= edge: run += 1
	return run

## Sinks the deck into water, or lifts it out: a sunk deck bakes its middle in runs that slide (sway_to).
func set_sunk(on: bool) -> void:
	if on == _swaying: return
	_swaying = on
	if _is_baked():
		unbake()
		_bake()

func is_sunk() -> bool:
	return _swaying

## Slides a sunk deck's middle runs to where the world's clock `seconds` puts them (NAN: back where they
## are laid): a slow slide across the crossing, each run a little behind the one before it. Nothing else moves.
func sway_to(seconds: float) -> void:
	if is_nan(seconds) and still: return
	still = is_nan(seconds)
	for run in range(1, SWAY_EDGES.size()): _run_slid[run] = _slide(run, seconds)
	if _waterline != null:
		_waterline.set_clock(seconds)
		for index in range(_waterline.count):
			if not is_equal_approx(_run_slid[_cut_run[index]], _cut_slid[index]): _set_cut(index)
	for slide: Dictionary in _slides:
		var node: Node3D = slide.node
		if not is_instance_valid(node): continue
		var slid := _run_slid[slide.run]
		var to := Vector3(0.0, 0.0, slid) if _across_x else Vector3(slid, 0.0, 0.0)
		if not node.position.is_equal_approx(to): node.position = to

## Tells the deck where its water stands: `drop` (m) under the deck's origin (NAN: no water). Wherever the
## sagging deck's planks and ropes cut the surface, foam is drawn (a gate never hangs).
func set_waterline(drop: float) -> void:
	if is_equal_approx(drop, _water_drop) or (is_nan(drop) and is_nan(_water_drop)): return
	_water_drop = drop
	_place_foam()

## The deck's cuts of the surface, found from the very curve the planks and ropes are drawn on (_cut_height) as it
## stands now, mid-unroll too: for each part that can reach the water, the first place from the low bank where it
## is under the surface and the last place before the high bank, placed in the multimesh. Called again whenever the
## deck is re-placed, so the foam never leads or trails the planks.
func _place_foam() -> void:
	if _waterline == null: _waterline = WaterlineFoam.build(_bends, "Waterline", SWAY_SECONDS)
	still = false
	_waterline.clear()
	if not is_nan(_water_drop) and not _raised and not _contacts.is_empty():
		var length := _high - _low
		var level := -_water_drop
		_reserve_cuts(2 * _contacts.size())
		_cut_hangs.resize(FOAM_SAMPLES + 1)
		for step in range(FOAM_SAMPLES + 1): _cut_hangs[step] = _drop_of(_kept_place(_low + length * float(step) / float(FOAM_SAMPLES)))
		for contact: Dictionary in _contacts:
			var lowest := INF
			var from_low := -1
			var from_high := -1
			for step in range(FOAM_SAMPLES + 1):
				var height := _cut_height(contact, float(step) / float(FOAM_SAMPLES), _cut_hangs[step])
				lowest = minf(lowest, height)
				if height <= level:
					if from_low < 0: from_low = step
					from_high = step
			# How far under the surface the part's lowest point hangs: the foam fades in with it.
			var under := level - lowest
			if under <= FOAM_FROM or from_low <= 0 or from_high >= FOAM_SAMPLES: continue
			var width: float = float(contact.hi) - float(contact.lo)
			var centre := (float(contact.lo) + float(contact.hi)) * 0.5
			var shown := clampf((under - FOAM_FROM) / FOAM_FADE, 0.0, 1.0)
			for end in range(2):
				# The low end's cut is searched from the sample just under the water, the high end's from the one just over it.
				var above := float(from_low - 1) if end == 0 else float(from_high + 1)
				var below := float(from_low) if end == 0 else float(from_high)
				for step in range(8):
					var middle := (above + below) * 0.5
					if _cut_height(contact, middle / float(FOAM_SAMPLES), drop_at(_low + length * middle / float(FOAM_SAMPLES))) <= level: below = middle
					else: above = middle
				var share := below / float(FOAM_SAMPLES)
				# A tilted plank's top stands this far (m) along from where its middle meets the water.
				var inward := -float(contact.r) * sin(atan((drop_at(_low + length * share) as Vector2).y))
				var along := _low + length * share + inward
				var place := Vector3(along, WaterlineFoam.FOAM_LIFT - _water_drop, centre) if _across_x else Vector3(centre, WaterlineFoam.FOAM_LIFT - _water_drop, along)
				var index: int = _waterline.line(place, width, shown, SWAY_LAG * float(_run_of(along)), -PI * 0.5 if _across_x else 0.0)
				_cut_run[index] = _run_of(along)
				_cut_slid[index] = NAN
	# Every cut is drawn where its run stands in the sway now (_set_cut), so the foam never leads or trails the planks.
	_waterline.commit(false)
	for index in range(_waterline.count): _set_cut(index)

## Grows the cut buffers to hold `count` cuts (only the first time a deck needs that many: a re-place allocates nothing).
func _reserve_cuts(count: int) -> void:
	if _cut_run.size() >= count: return
	_cut_run.resize(count)
	_cut_slid.resize(count)

## How high (m over the deck's origin) the top of `contact` is drawn at `share` of the gap now (`hang` is the curve's
## drop_at there): a rope where its
## rig puts it, a plank band or rail where the curve drops it and its tilt lowers its top (_seen_drop).
func _cut_height(contact: Dictionary, share: float, hang: Vector2) -> float:
	if contact.has("rail"):
		return _rig_place(_low + (_high - _low) * share, float(contact.rail), float(contact.side), 1.0, 0.0).y
	return float(contact.h) - _seen_drop(float(contact.r), hang)

## Where the deck's cuts of the water are drawn now (deck space, slid with their run: a multimesh may not give its transforms back).
func waterline_cuts() -> Array[Vector3]:
	var placed: Array[Vector3] = []
	for index in range(_waterline.count if _waterline != null else 0):
		var slid: float = 0.0 if is_nan(_cut_slid[index]) else _cut_slid[index]
		placed.append((_waterline.at[index] as Vector3) + (Vector3(0.0, 0.0, slid) if _across_x else Vector3(slid, 0.0, 0.0)))
	return placed

## Puts the `index`th cut where it is drawn, slid as far as `seconds` into the sway puts its run (NAN: still).
func _set_cut(index: int) -> void:
	var slid := _run_slid[_cut_run[index]]
	_cut_slid[index] = slid
	var shift := Vector3(0.0, 0.0, slid) if _across_x else Vector3(slid, 0.0, 0.0)
	_waterline.place(index, shift)

## How far (m) the run of the gap `run` has slid across the crossing at `seconds` (NAN: not at all); the runs
## on the banks never move.
func _slide(run: int, seconds: float) -> float:
	if is_nan(seconds) or run <= 0 or run >= SWAY_EDGES.size(): return 0.0
	return SWAY * sin(TAU * seconds / SWAY_SECONDS - SWAY_LAG * float(run))

## Gives the deck its own parts back.
func unbake() -> void:
	for mesh: Node3D in _hidden:
		if is_instance_valid(mesh): mesh.visible = true
	_hidden.clear()
	for merged: Node in _merged: merged.free()
	_merged.clear()
	_slides.clear()

## The move (deck space) that hangs a part whose middle is `pivot` on the
## curve: dropped, tilted to the slope about its middle and, for a bent length
## (`stretch`), drawn out so the lengths still meet along the slope.
func _hung(pivot: Vector3, depth: float, stretch: bool, squeeze: float = 0.0, lift: float = 0.0) -> Transform3D:
	var hang := _drop_of(_kept_place(pivot.x if _across_x else pivot.z))
	# A bent length (a rail, an edge strip) that would hang under HUNG_MIN, in the first few centimetres at a bank, stays
	# exactly as laid: hung a few millimetres or tilted a hair, it would share a plane with the spirit shadow laid on
	# the deck and with a board's end.
	if stretch and hang.x < HUNG_MIN: return Transform3D.IDENTITY
	var tilt := atan(hang.y)
	var turn := Basis(Vector3.BACK, tilt) if _across_x else Basis(Vector3.RIGHT, -tilt)
	if stretch:
		# Narrowed by the thickness the tilt swings past the next length, as a plank is.
		var out := maxf(1.0 / maxf(cos(tilt), 0.2) - squeeze * absf(sin(tilt)) - 0.04 * minf(squeeze * 4.0, 1.0), 0.5)
		turn = turn * Basis.from_scale(Vector3(out, 1.0, 1.0) if _across_x else Vector3(1.0, 1.0, out))
	elif squeeze > 0.0:
		# A short part (a plank) tilted on the slope swings its corners past its
		# neighbours' (thickness x sin of the tilt): narrowed by that, so planks
		# never overlap and their end faces never z-fight.
		var narrow := maxf(1.0 - squeeze * absf(sin(tilt)), 0.5)
		turn = turn * Basis.from_scale(Vector3(narrow, 1.0, 1.0) if _across_x else Vector3(1.0, 1.0, narrow))
	# A part on a bank (no drop) stays exactly as laid; one at the bank's edge eases into SLACK_DROP.
	var settle := _settle(hang.x)
	return Transform3D(Basis.IDENTITY, Vector3(0.0, (lift - SLACK_DROP) * settle - hang.x, 0.0)) * Transform3D(turn, pivot - turn * pivot)

## How much of SLACK_DROP a part that hangs `hang` (m) has eased into.
static func _settle(hang: float) -> float:
	return clampf(hang / (SLACK_DROP * 4.0), 0.0, 1.0)

## How far (m) under its laid height the top of a part `thick` (m) over the middle it turns about is drawn where the
## curve's drop and slope are `hang` now: the curve's hang, the eased SLACK_DROP and what the tilt lowers the top by.
func _seen_drop(thick: float, hang: Vector2) -> float:
	return hang.x + SLACK_DROP * _settle(hang.x) + thick * (1.0 - cos(atan(hang.y)))

## The move (deck space) that turns the half a part lies in up by `angle` (radians) about its bank's
## edge, the whole half as one stiff leaf: parts and bent lengths alike, so none leaves its neighbour.
func _swung(pivot: Vector3, angle: float) -> Transform3D:
	var along := pivot.x if _across_x else pivot.z
	var near_low := along < (_low + _high) * 0.5
	var turned := angle if near_low else -angle
	var turn := Basis(Vector3.BACK, turned) if _across_x else Basis(Vector3.RIGHT, -turned)
	var hinge := _low if near_low else _high
	var edge := Vector3(hinge, 0.0, 0.0) if _across_x else Vector3(0.0, 0.0, hinge)
	return Transform3D(turn, edge - turn * edge)

## Finds the deck's parts (again, should one have been laid since), each put
## back as laid first.
func _find_parts() -> void:
	if deck.get_child_count() == _children: return
	_children = deck.get_child_count()
	for part: Dictionary in _parts:
		if is_instance_valid(part.node): (part.node as Node3D).transform = part.rest
	for long: Dictionary in _long:
		if is_instance_valid(long.node): (long.node as Node3D).visible = true
	for rig: Dictionary in _rigs:
		if is_instance_valid(rig.node): (rig.node as MeshInstance3D).mesh = rig.rest
	unbake()
	for length: Node in _bends.get_children():
		if _waterline == null or length != _waterline.node: length.free()
	var known: Dictionary = {}
	for part: Dictionary in _parts: known[part.node] = part.rest
	_parts.clear()
	_long.clear()
	_rigs.clear()
	_contacts.clear()
	_shown = NAN
	# The planks' band across the crossing (its lowest and highest edge, and its top), and the ropes over it.
	var band := Vector3(INF, -INF, -INF)
	var band_thick := 0.0
	for found: Node in deck.find_children("*", "GeometryInstance3D", true, false):
		var mesh := found as GeometryInstance3D
		if _bends.is_ancestor_of(mesh): continue
		if mesh.has_meta("rope_rig") and mesh is MeshInstance3D:
			var rig: Dictionary = mesh.get_meta("rope_rig")
			_rigs.append({"node": mesh, "rig": rig, "rest": mesh.get_meta("rope_rest"), "mesh": ArrayMesh.new()})
			# Each hand rope can cut the water where it hangs into it, as low as it droops.
			for side: int in [-1, 1]:
				var at := float(side) * float(rig.reach)
				_contacts.append({"lo": at - RopeRig.HAND, "hi": at + RopeRig.HAND, "rail": float(rig.rail), "side": at, "r": 0.0})
			continue
		var rest: Transform3D = known.get(mesh, mesh.transform)
		var to_deck := _to_deck(mesh.get_parent())
		var box: AABB = (to_deck * rest) * mesh.get_aabb()
		var from := box.position.x if _across_x else box.position.z
		var size := box.size.x if _across_x else box.size.z
		if size >= LONG * (_high - _low) and mesh is MeshInstance3D:
			var bent := _lengths(mesh as MeshInstance3D, to_deck * rest, from, size, _long.size())
			_long.append({"node": mesh, "multi": bent.multi, "lengths": bent.lengths})
			if box.get_center().y > BAND_TOP: _contacts.append({"lo": box.position.z if _across_x else box.position.x, "hi": box.end.z if _across_x else box.end.x, "h": box.get_center().y, "r": 0.0})
		else:
			var middle := from + size * 0.5
			if middle > _low and middle < _high and box.end.y <= BAND_TOP:
				band_thick = maxf(band_thick, box.end.y - box.get_center().y)
				band = Vector3(minf(band.x, box.position.z if _across_x else box.position.x), maxf(band.y, box.end.z if _across_x else box.end.x), maxf(band.z, box.end.y))
			_parts.append({"node": mesh, "rest": rest, "to_deck": to_deck, "from_deck": to_deck.affine_inverse(), "pivot": box.get_center(), "squeeze": minf(box.size.y / maxf(size, 0.01), 0.6), "lift": THIN_LIFT if box.size.y <= THIN else 0.0})
	if band.x < band.y: _contacts.push_front({"lo": band.x, "hi": band.y, "h": band.z, "r": band_thick})
	_place_foam()

## The `which`th long part's bent lengths under the deck, hidden: copies of
## its mesh in one MultiMeshInstance3D, each a stretch of it about BEND long (BENDS at most), at rest
## where that stretch lies. Returns {multi, lengths}.
func _lengths(mesh: MeshInstance3D, placed: Transform3D, from: float, size: float, which: int) -> Dictionary:
	var count := clampi(ceili(size / BEND), 2, BENDS)
	var lengths: Array = []
	for index in range(count):
		var start := from + size * float(index) / float(count)
		var squeeze := Basis.from_scale(Vector3(1.0 / float(count), 1.0, 1.0) if _across_x else Vector3(1.0, 1.0, 1.0 / float(count)))
		var shift := start - from / float(count)
		var rest := Transform3D(squeeze, Vector3(shift, 0.0, 0.0) if _across_x else Vector3(0.0, 0.0, shift)) * placed
		var line: AABB = rest * mesh.get_aabb()
		var across := line.size.z if _across_x else line.size.x
		if across >= BEND_TRIM and across <= BEND_LINE and not mesh.has_meta("round_line"):
			var middle := line.get_center().z if _across_x else line.get_center().x
			var thin := Basis.from_scale(Vector3(1.0, 1.0, BEND_THIN) if _across_x else Vector3(BEND_THIN, 1.0, 1.0))
			rest = Transform3D(thin, Vector3(0.0, 0.0, middle * (1.0 - BEND_THIN)) if _across_x else Vector3(middle * (1.0 - BEND_THIN), 0.0, 0.0)) * rest
		var box: AABB = rest * mesh.get_aabb()
		lengths.append({"rest": rest, "now": rest, "pivot": box.get_center(), "squeeze": minf(box.size.y / maxf(size / float(count), 0.01), 0.6)})
	var multi := MultiMeshInstance3D.new()
	multi.name = "Bend%d" % which
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh.mesh
	instances.instance_count = count
	for index in range(count): instances.set_instance_transform(index, (lengths[index].rest as Transform3D))
	multi.multimesh = instances
	multi.material_override = mesh.material_override
	multi.cast_shadow = mesh.cast_shadow
	multi.visible = false
	_bends.add_child(multi)
	return {"multi": multi, "lengths": lengths}

## Where the `which`th long part's bent lengths stand now (deck space).
func bent_lengths(which: int) -> Array[Transform3D]:
	var placed: Array[Transform3D] = []
	if which >= 0 and which < _long.size():
		for length: Dictionary in _long[which].lengths: placed.append(length.now)
	return placed

## `node`'s transform in the deck's space.
func _to_deck(node: Node) -> Transform3D:
	var placed := Transform3D.IDENTITY
	while node != null and node != deck:
		if node is Node3D: placed = (node as Node3D).transform * placed
		node = node.get_parent()
	return placed

extends RefCounted
## World kit: what else a goal waits for, beside its two pips (kit/pieces/
## goal.gd). A stage's goal may ask more than both pips standing at it (its
## goal_policy "when", core/journey/seven_mechanisms.gd predicate): an item
## carried or set down, a lever pulled (a lantern lit), a switch set, a light
## reaching its receiver, a pad held. Each such need gets a big token (about
## 40 cm across) on a sign over the goal's stand (above the bell's frame, the
## lantern's pole, the window's frame; a planter or crest gets a short post),
## leaning back to face the camera, clear of the plate and any pip: a dim slate
## drum with the need's own icon on it. It stays plain while the need is unmet
## and goes red, on the closing warning's beat, only while a pip stands on the
## plate (kit/pieces/goal.gd present_missing). A met need's drum turns cream
## with a tick in place of its icon. So a pip at the goal sees what is still
## missing, with no words, at phone size.
##
## A need on a piece the level draws (a selector at a value, a lever pulled, a
## pad held) shows a small copy of that very piece instead, built by its own
## kit in the style the world resolves for it and set to the wanted state
## (_miniature); a need no kit can copy keeps the icon below.
##
## Needs come from the definition alone: "all" is read as its parts, each a
## need; anything else ("any", "not", a leaf) is one need, met exactly when
## the rule says. Each kind of need has an icon (ICONS); a kind not listed
## gets DEFAULT_ICON. An item's icon is the item itself, in its style, fitted
## to the token (a seed, which only a world draws, a gold seed).
##
## Presentation only: it reads the snapshot with the rules' own predicate
## (pure, on the snapshot's mechanisms) and never feeds back. The sign hangs
## above walkable height, so it is no step-over obstacle and adds nothing to
## the goal's drawn footprint (kit/pieces/goal.gd drawn_radius).
## Set on every mesh of the sign: the journey placement does not count it as scenery.
const BUBBLE_CLEAR_META := &"bubble_clear"
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const Seven = preload("res://core/journey/seven_mechanisms.gd")
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const SelectorKit = preload("res://presentation/kit/pieces/selector.gd")
const LeverKit = preload("res://presentation/kit/pieces/lever.gd")
const PadKit = preload("res://presentation/kit/pieces/pad.gd")
## Need kind (the term's key) -> icon.
const ICONS := {"item_id": "item", "lever_id": "lamp", "signal_id": "lamp", "control_id": "dial", "pad_id": "ring"}
const DEFAULT_ICON := "stone"
## The token: its drum's radius and thickness, the gap between tokens'
## centres, how big its icon is drawn (the icons below are sized for a token
## ICON_BASE across), and how wide an item's model is fitted on it (m).
const TOKEN := 0.2
const TOKEN_HEIGHT := 0.03
const GAP := 0.5
const ICON_BASE := 0.07
const ITEM_FIT := 0.26
## How big a piece's copy is drawn on its token: its widest side (m).
const PIECE_FIT := 0.34
const SLATE := Color("6b7480")
const TICK := Color("3f8f5a")
## The sign's backing board past the tokens, and its thickness (m).
const BOARD_MARGIN := 0.06
const BOARD_THICK := 0.03
## The post under a sign that has no stand of its own: its radius.
const POST := 0.035

## Per need: {term, disc (the token that lights), icon, tick, met}.
var needs: Array[Dictionary] = []
## The whole sign, null when the goal waits for nothing more.
var sign_root: Node3D
var _stage: Dictionary = {}
var _open := false
var _piece_style := Callable()

## The needs of `when` (a goal_policy "when"), in order.
static func terms(when: Dictionary) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if when.is_empty(): return found
	if when.has("all"):
		for part: Variant in when.all:
			if part is Dictionary: found.append_array(terms(part))
		return found
	found.append(when)
	return found

## The icon a need shows.
static func icon(term: Dictionary) -> String:
	for key: String in ICONS:
		if term.has(key): return ICONS[key]
	return DEFAULT_ICON

## Builds the sign for each need of `stage`'s goal under `root` (the goal's
## root): its centre at `at` (root space), turned and leaned to face the
## camera (kit/view_fit.gd CAMERA_FROM), on a post down to the floor when
## `post` is set; `item_style` names an item's style (Callable(id) -> String),
## `piece_style` a piece's (Callable(slot, id) -> String, the world's own).
func build(stage: Dictionary, root: Node3D, at: Vector3, post: bool, item_style: Callable, piece_style: Callable = Callable()) -> void:
	_stage = stage
	_piece_style = piece_style
	_open = stage.get("pressure_pads", []).any(func(pad: Dictionary) -> bool: return str(pad.get("owner_slot", "")).is_empty())
	var list := terms(stage.get("goal_policy", {}).get("when", {}))
	if list.is_empty(): return
	var facing := ViewFit.CAMERA_FROM.normalized()
	sign_root = Node3D.new()
	var sign := sign_root
	sign.name = "GoalNeedSign"
	sign.position = at
	sign.rotation.y = atan2(facing.x, facing.z)
	root.add_child(sign)
	var board := Node3D.new()
	board.rotation.x = atan2(Vector2(facing.x, facing.z).length(), facing.y)
	sign.add_child(board)
	if post: Parts.cylinder(POST, at.y, Parts.TIMBER_DARK, Vector3(0, -at.y * 0.5, 0), sign)
	var wide := GAP * float(list.size() - 1) + TOKEN * 2.0 + BOARD_MARGIN * 2.0
	Parts.box(Vector3(wide, BOARD_THICK, TOKEN * 2.0 + BOARD_MARGIN * 2.0), Parts.TIMBER_DARK, Vector3(0, -BOARD_THICK * 0.5, 0), board)
	for index in range(list.size()):
		var term: Dictionary = list[index]
		var spot := Vector3((float(index) - float(list.size() - 1) * 0.5) * GAP, 0, 0)
		var disc := Parts.disc(TOKEN, TOKEN_HEIGHT, SLATE, spot + Vector3(0, TOKEN_HEIGHT * 0.5, 0), board, -1.0, 20)
		disc.name = "GoalNeed"
		var holder := Node3D.new()
		holder.name = "GoalNeedIcon"
		holder.position = spot + Vector3(0, TOKEN_HEIGHT, 0)
		holder.scale = Vector3.ONE * (TOKEN / ICON_BASE)
		board.add_child(holder)
		if not _miniature(term, holder): _icon(icon(term), term, Vector3.ZERO, holder, item_style)
		var tick := Node3D.new()
		tick.name = "GoalNeedTick"
		tick.position = spot + Vector3(0, TOKEN_HEIGHT, 0)
		tick.visible = false
		board.add_child(tick)
		var short := Parts.box(Vector3(0.1, 0.02, 0.04), TICK, Vector3(-0.06, 0.01, 0.045), tick)
		short.rotation.y = -PI / 4.0
		var long := Parts.box(Vector3(0.22, 0.02, 0.04), TICK, Vector3(0.05, 0.01, 0.0), tick)
		long.rotation.y = PI / 4.0
		needs.append({"term": term, "disc": disc, "icon": holder, "tick": tick, "met": false})
	# A bubble's placement ignores the sign (journey_world.gd _gather_scenery): it hangs
	# overhead and must not push a bubble over a spirit. Tagged parts stay unfolded.
	for part: Node in sign.find_children("*", "MeshInstance3D", true, false): part.set_meta(BUBBLE_CLEAR_META, true)

## Lights each need's token while `state` meets it; nothing when unchanged.
func present(state: Dictionary) -> void:
	if needs.is_empty() or not state.get("mechanisms") is Dictionary: return
	var players: Dictionary = state.get("players", {})
	var signals: Dictionary = state.get("optics", {}).get("signals", {})
	for need: Dictionary in needs:
		var met := Seven.predicate(need.term, _stage, players, state.mechanisms, signals, _open)
		if met == bool(need.met): continue
		need.met = met
		Parts.glow(need.disc, Parts.LIGHT, 1.0 if met else 0.0)
		(need.icon as Node3D).visible = not met
		(need.tick as Node3D).visible = met

## Whether every need is met as last shown.
func all_met() -> bool:
	return needs.all(func(need: Dictionary) -> bool: return bool(need.met))

## The parts that change (the tokens' discs, icons and ticks), kept whole by
## the static fold.
func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	for need: Dictionary in needs:
		parts.append(need.disc)
		parts.append(need.icon)
		parts.append(need.tick)
	return parts

## Builds a small copy of the piece `term` waits on under `holder` (which is
## scaled TOKEN / ICON_BASE), by the piece's own kit and style, at the wanted
## state, fitted to the token; an upright piece (lever, selector) stands up the
## sign's face, a pad lies on it. False when the stage has no such piece.
func _miniature(term: Dictionary, holder: Node3D) -> bool:
	if not _piece_style.is_valid(): return false
	var found := _piece_of(term)
	if found.is_empty(): return false
	var def: Dictionary = found.def
	var id := str(def.id)
	var values := Array(def.get("values", []))
	var index := values.find(term.get("value"))
	if found.slot == "selector" and index < 0: return false
	var mini := Node3D.new()
	mini.name = "GoalNeedPiece"
	holder.add_child(mini)
	var piece: RefCounted
	var upright := true
	match str(found.slot):
		"selector":
			piece = SelectorKit.build(str(_piece_style.call("selector", id)), Vector3.ZERO, mini, {"owner": str(def.get("owner_slot", "")), "id": "need-" + id, "values": values, "marks": values.map(func(_value: Variant) -> int: return 1)})
			piece.set_value(index, true)
		"lever":
			piece = LeverKit.build(str(_piece_style.call("lever", id)), Vector3.ZERO, mini, {"owner": str(def.get("owner_slot", ""))})
			piece.set_pulled(true, true)
		_:
			upright = false
			piece = PadKit.build(str(_piece_style.call("pad", id)), Vector3.ZERO, float(def.get("radius_cm", 40)) / 100.0, mini, {"owner": str(def.get("owner_slot", "")), "id": "need-" + id, "shadow": false})
			piece.set_held(true, true)
	piece.root.remove_from_group(ContactShadows.GROUP)
	var box := _bounds(mini)
	var widest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if widest <= 0.001:
		holder.remove_child(mini)
		mini.free()
		return false
	# Fitted to the token; the holder's scale is the icons', so undo it.
	var fit := PIECE_FIT * ICON_BASE / TOKEN / widest
	if upright: mini.rotation.x = -PI / 2.0
	mini.scale = Vector3.ONE * fit
	var centre := mini.basis * box.get_center()
	var depth := (box.size.z if upright else box.size.y) * fit
	mini.position = Vector3(-centre.x, -centre.y + depth * 0.5, -centre.z)
	return true

## The piece a need waits on, {slot, def}, or empty: a selector for a control's
## value, a lever for a lever pulled, a pad for a pad held.
func _piece_of(term: Dictionary) -> Dictionary:
	if term.has("control_id") or term.has("lever_id"):
		var key := "control_id" if term.has("control_id") else "lever_id"
		for list: String in ["controls", "levers"]:
			for def: Variant in _stage.get(list, []):
				if not def is Dictionary or str(def.get("id", "")) != str(term[key]): continue
				if str(def.get("kind", "")) == "selector": return {"slot": "selector", "def": def}
				if key == "lever_id" and list == "levers": return {"slot": "lever", "def": def}
	elif term.has("pad_id"):
		for def: Variant in _stage.get("pressure_pads", []):
			if def is Dictionary and str(def.get("id", "")) == str(term.pad_id): return {"slot": "pad", "def": def}
	return {}

## The union of `node`'s meshes' boxes in its own space (m).
static func _bounds(node: Node3D) -> AABB:
	var union := AABB()
	var first := true
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		var shape: Mesh = (mesh as MeshInstance3D).mesh
		if shape == null: continue
		var placed := Transform3D.IDENTITY
		var walk: Node = mesh
		while walk != node:
			placed = (walk as Node3D).transform * placed
			walk = walk.get_parent()
		var box: AABB = placed * shape.get_aabb()
		union = box if first else union.merge(box)
		first = false
	return union

func _icon(kind: String, term: Dictionary, at: Vector3, root: Node3D, item_style: Callable) -> void:
	match kind:
		"item":
			var id := str(term.item_id)
			var look := str(item_style.call(id)) if item_style.is_valid() else ""
			if look == "seed":
				Parts.sphere(0.035, Parts.GOLD, at + Vector3(0, 0.035, 0), root)
				return
			var item: RefCounted = CarriedItemKit.build(look, at, root, {"id": "need-" + id})
			# Fitted to the token whatever the item's own size; the holder's
			# scale is the icons' (TOKEN / ICON_BASE), so undo it.
			var fit := ITEM_FIT * ICON_BASE / TOKEN / maxf(_widest(item.root), 0.01)
			# Turned to the angle that reads best (carried_item.gd ICON_VIEW), then
			# centred over the token and set on it.
			var turn := CarriedItemKit.icon_basis(look)
			var seen: AABB = Transform3D(turn, Vector3.ZERO) * _bounds(item.root)
			item.root.basis = turn * Basis.from_scale(Vector3.ONE * fit)
			var centre := seen.get_center() * fit
			item.root.position = at + Vector3(-centre.x, -seen.position.y * fit, -centre.z)
		"lamp":
			Parts.box(Vector3(0.02, 0.06, 0.02), Parts.TIMBER_DARK, at + Vector3(0, 0.03, 0), root)
			Parts.sphere(0.035, Parts.LIGHT, at + Vector3(0, 0.08, 0), root)
		"dial":
			Parts.disc(0.045, 0.015, Parts.BRASS, at + Vector3(0, 0.0075, 0), root)
			Parts.box(Vector3(0.012, 0.006, 0.04), Parts.CREAM, at + Vector3(0, 0.018, -0.012), root)
		"ring":
			Parts.torus(0.04, 0.008, Parts.CREAM, at + Vector3(0, 0.008, 0), root)
		_:
			Parts.disc(0.03, 0.03, Parts.CREAM, at + Vector3(0, 0.015, 0), root, 0.022, 6)

## The widest side of `item`'s meshes (m, at scale 1).
static func _widest(item: Node3D) -> float:
	var widest := 0.0
	for mesh: Node in item.find_children("*", "MeshInstance3D", true, false):
		var shape: Mesh = (mesh as MeshInstance3D).mesh
		if shape == null: continue
		var placed := Transform3D.IDENTITY
		var node: Node = mesh
		while node != item:
			placed = (node as Node3D).transform * placed
			node = node.get_parent()
		var box: AABB = placed * shape.get_aabb()
		widest = maxf(widest, maxf(box.size.x, maxf(box.size.y, box.size.z)))
	return widest

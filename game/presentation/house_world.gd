extends "res://presentation/cooperative_world.gd"
## A cutaway house built on the shared physical world and snapshot presentation.
## The walls, windows and furniture never participate in movement or recording.
const TIMBER := Parts.HOME_TIMBER
const PLASTER := Parts.HOME_PLASTER
const FRAME := Parts.HOME_FRAME
const GLASS := Parts.GLASS
const WindowVisual = preload("res://presentation/house_window.gd")
var _house_windows: Dictionary = {}
var _house_memories: Node3D

func show_stage(stage: Dictionary) -> void:
	if str(stage.get("id", "")) == displayed_stage_id: return
	_house_windows.clear()
	await super.show_stage(stage)
	terrain.name = "HouseRooms"
	_update_house_windows()

func _has_completion_garden(stage_id: String) -> bool:
	return stage_id == "the-room-below"

func _uses_lower_cutaway() -> bool: return true

func _should_cutaway(raised: Node3D, state: Dictionary) -> bool:
	if not _completion_view: return super._should_cutaway(raised,state)
	# The receiver can finish in the sunroom while their partner remains below
	# the loft. Keep both spirits visible during the shared celebration.
	return Cutaway.anyone_below(raised,state)

func present_history(checkpoint: Dictionary) -> void:
	super.present_history(checkpoint)
	if is_instance_valid(_house_memories):
		_house_memories.get_parent().remove_child(_house_memories)
		_house_memories.queue_free()
	_house_memories = Node3D.new()
	_house_memories.name = "RememberedHouseRoutes"
	terrain.add_child(_house_memories)
	var shown_index := 0
	for index in range(chapter_definition.stages.size()):
		if chapter_definition.stages[index].id == displayed_stage_id: shown_index = index
	for index in range(mini(int(checkpoint.get("stage_index",0)),shown_index)):
		for pad: Dictionary in chapter_definition.stages[index].get("ball_pads",[]):
			var at := _at(pad)
			ring(float(pad.radius_cm)/100.0,Color("8f8a72"),at+Vector3(0,0.025,0),_house_memories)
	for route: Dictionary in chapter_definition.bridges+chapter_definition.get("stairs",[]):
		if route.id not in _latched_bridge_ids: continue
		# By the crossing as drawn (drawn_rect).
		var r := drawn_rect(route)
		var at := point([r[0]+12,r[3]+16])
		# A small fixed bracket replaces the idea of another live weight.
		box(Vector3(0.24,0.06,0.18),TIMBER,at+Vector3(0,0.03,0),_house_memories)
		box(Vector3(0.045,0.10,0.22),CREAM,at+Vector3(0,0.06,0),_house_memories)

func _shore(island: Dictionary, _color: Color) -> void:
	var room := Node3D.new()
	room.name = "HouseRoom_" + str(island.id)
	room.position.y = float(island.get("height_cm",0))/100.0
	room.set_meta("bounds", island.rect_cm.duplicate())
	terrain.add_child(room)
	_surface_nodes[str(island.id)] = room
	if room.position.y > 0.5: _upper_islands.append(room)
	var r := drawn_rect(island)
	var hole: Array = []
	for drop: Dictionary in current_level.get("drops", []):
		if drop.surface_id == island.id: hole = drop.rect_cm
	var shape: Array = []
	for drawn: Array in drawn_pieces(island): shape.append_array(WalkReach.minus(drawn, hole) if not hole.is_empty() else [drawn])
	for piece: Array in shape:
		var width := float(piece[2]-piece[0])/100.0
		var depth := float(piece[3]-piece[1])/100.0
		var at := point([(piece[0]+piece[2])*0.5,(piece[1]+piece[3])*0.5])
		box(Vector3(width,0.28,depth),TIMBER,at+Vector3(0,-0.14,0),room)
		for x in _plank_lines(int(piece[0]),int(piece[2])):
			box(Vector3(0.012,0.008,depth),FRAME,Vector3(float(x)/100.0,0.004,at.z),room)
	# The room's floor stays its first child, the mesh its cutaway fades first.
	ContactShadows.ground_cm(room, shape, 0.0, false)
	# The front stays entirely open. Low side skirting outlines the rooms
	# without suggesting a solid wall across a traversable threshold.
	var width := float(r[2]-r[0])/100.0
	var depth := float(r[3]-r[1])/100.0
	var middle := point([(r[0]+r[2])*0.5,(r[1]+r[3])*0.5])
	for side: int in [-1,1]:
		box(Vector3(0.06,0.12,depth),FRAME,middle+Vector3(side*width*0.5,0.06,0),room)
	var rear := Vector3(middle.x,0,float(r[1])/100.0)
	var window_width := minf(1.12,width*0.45)
	var pier := (width-window_width)*0.5
	box(Vector3(width,0.44,0.12),PLASTER,rear+Vector3(0,0.22,0),room)
	for side: int in [-1,1]:
		box(Vector3(pier,1.28,0.12),PLASTER,rear+Vector3(side*(window_width+pier)*0.5,0.64,0),room)
	box(Vector3(window_width,0.14,0.12),PLASTER,rear+Vector3(0,1.21,0),room)
	_house_windows[island.id] = WindowVisual.build(room,rear,window_width,FRAME,GLASS,CREAM)
	# Open roof rafters supply a house silhouette without covering the puzzle.
	var peak := rear+Vector3(0,1.95,-0.03)
	_bar_between(rear+Vector3(-width*0.52,1.28,-0.03),peak,0.065,FRAME,room)
	_bar_between(peak,rear+Vector3(width*0.52,1.28,-0.03),0.065,FRAME,room)

## The plank lines (cm) inside a floor piece from `low` to `high`: every
## PLANK_CM of the world's x, not of the piece, so pieces and rooms that join
## carry the same lines on, and none lies on a piece's edge where its
## neighbour would draw it again.
const PLANK_CM := 36
const PLANK_EDGE_CM := 3
static func _plank_lines(low: int, high: int) -> Array:
	var found: Array = []
	var x := (floori(float(low) / PLANK_CM) + 1) * PLANK_CM
	while x < high:
		if x - low >= PLANK_EDGE_CM and high - x >= PLANK_EDGE_CM: found.append(x)
		x += PLANK_CM
	return found

## A crossing's deck boards end on the floors' plank lines.
func _deck_cuts(deck_node: Node3D,across_x: bool,low: float,high: float) -> Array:
	var origin := deck_node.position.x if across_x else deck_node.position.z
	var cuts: Array = [low]
	for line: int in _plank_lines(roundi((origin+low)*100.0),roundi((origin+high)*100.0)): cuts.append(float(line)/100.0-origin)
	cuts.append(high)
	return cuts

func _deck_seam_at_end() -> bool: return false

func _build_obstacle(obstacle: Dictionary) -> void:
	# The bench footprint comes from the authored collision rectangle, so its
	# visible edges and the ball route always agree.
	var r: Array = obstacle.rect_cm
	var width := float(r[2]-r[0])/100.0
	var depth := float(r[3]-r[1])/100.0
	var at := point([(r[0]+r[2])*0.5,(r[1]+r[3])*0.5])
	at.y = _surface_height(str(obstacle.surface_id))
	var bench := Node3D.new()
	bench.name = "Bench"
	bench.position.y = at.y
	terrain.add_child(bench)
	ContactShadows.mark(bench)
	at.y = 0.0
	box(Vector3(width,0.09,depth),FRAME,at+Vector3(0,0.58,0),bench)
	for x: int in [-1,1]:
		for z: int in [-1,1]:
			box(Vector3(0.10,0.55,0.10),FRAME,at+Vector3(x*(width*0.5-0.08),0.28,z*(depth*0.5-0.08)),bench)
	box(Vector3(width-0.12,0.08,depth-0.12),TIMBER,at+Vector3(0,0.20,0),bench)
	box(Vector3(0.20,0.10,0.16),GOLD,at+Vector3(0.12,0.67,-0.12),bench)
	box(Vector3(0.32,0.025,0.20),CREAM,at+Vector3(-0.17,0.64,0.12),bench)

func _build_bridge(definition: Dictionary) -> void:
	super._build_bridge(definition)
	var r := drawn_rect(definition)
	var length := float(r[2]-r[0])/100.0
	var depth := float(r[3]-r[1])/100.0
	var at := point([(r[0]+r[2])*0.5,(r[1]+r[3])*0.5])
	# Long gaps read as connecting corridors; their retractable floors and
	# existing pulley weights still show the exact open/closed simulation state.
	# A side that stands by another crossing's rail (the stairs' beside the
	# passage under them) keeps its low wall, which its pip rests against, but
	# no post: the one rail there is that crossing's, not two a hand apart.
	# Its end frame then has no lintel either.
	var kept: Array = []
	for side: int in [-1,1]:
		var wall := Rect2(at.x-length*0.5,at.z+side*(depth*0.5+0.06)-0.06,length,0.12)
		if not _beside_crossing(definition,wall): kept.append(side)
		box(Vector3(length,0.16,0.09),PLASTER,at+Vector3(0,0.08,side*(depth*0.5+0.06)),terrain)
	var frame := Node3D.new()
	frame.name = "CorridorFrame"
	terrain.add_child(frame)
	for side: int in kept: box(Vector3(0.09,1.45,0.10),FRAME,at+Vector3(length*0.5,0.725,side*(depth*0.5+0.06)),frame)
	if kept.size() == 2: box(Vector3(0.10,0.09,depth+0.20),FRAME,at+Vector3(length*0.5,1.45,0),frame)
	ContactShadows.raised(frame)

## Whether another crossing's drawn rectangle comes within RAIL_CLEAR of `wall` (metres).
const RAIL_CLEAR := 0.25
func _beside_crossing(definition: Dictionary,wall: Rect2) -> bool:
	for other: Dictionary in current_level.bridges+current_level.get("stairs",[]):
		if other.id == definition.id: continue
		var r := drawn_rect(other)
		if Rect2(float(r[0])/100.0,float(r[1])/100.0,float(r[2]-r[0])/100.0,float(r[3]-r[1])/100.0).grow(RAIL_CLEAR).intersects(wall): return true
	return false

func present(state: Dictionary, immediate: bool = false) -> void:
	super.present(state,immediate)
	_update_house_windows()

func _update_house_windows() -> void:
	for id: String in _house_windows:
		var warm := id == "foyer" or (id in ["workshop","loft"] and (displayed_stage_id == "the-room-below" or _completion_view)) or (id == "sunroom" and displayed_stage_id == "the-room-below" and _completion_view)
		WindowVisual.present(_house_windows[id],warm,GOLD)

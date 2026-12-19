extends SceneTree
## Home input and wandering use real controls/camera, without changing a save.
const Stage = preload("res://presentation/home_stage.gd")
const World = preload("res://presentation/island_world.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const RunReactions = preload("res://presentation/run_reactions.gd")
const RunReactionPlayer = preload("res://presentation/run_reaction_player.gd")
const Track = preload("res://services/run_reaction_track.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")

## Stands in for the Wardrobe in the real app: on, and where it was opened from.
class WardrobeStub extends "res://presentation/wardrobe_flow.gd":
	var opened: Array[String] = []
	func available() -> bool: return true
	func show_wardrobe(from: String = "settings") -> void: opened.append(from)

class SoundProbe:
	extends "res://services/soundscape.gd"
	var greetings := 0
	func play_reunion() -> void:
		greetings += 1
		super.play_reunion()

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Stage._retained_view.clear()
	await _test_gestures_and_wander()
	Stage._retained_view.clear()
	await _test_real_menu()
	Stage._retained_view.clear()
	await _test_spirit_tap()
	Stage._retained_view.clear()
	await _test_real_spirit_tap()
	Stage._retained_view.clear()
	await _test_own_pip_tap()
	Stage._retained_view.clear()
	await _test_real_own_pip_tap()
	Stage._retained_view.clear()
	await _test_explore_zoom()
	Stage._retained_view.clear()
	await _test_tall_screen()
	Stage._retained_view.clear()
	await _test_record_chip_gap()
	Stage._retained_view.clear()
	await _test_own_look()
	Stage._retained_view.clear()
	await _test_rapid_reactions()
	Stage._retained_view.clear()
	await _test_exit_releases_bridge_reel()
	print("AFTER YOU HOME STAGE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _touch(stage: Control, index: int, point: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	stage._input(event)

func _drag(stage: Control, index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	stage._input(event)

# These events enter through the viewport, exercising engine input dispatch and
# the actual menu hierarchy. Desktop dispatch does not execute Android's Java
# gesture filter; that boundary also requires the native multi-pointer check.
func _push_touch(viewport: SubViewport, index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	viewport.push_input(event,true)

func _push_drag(viewport: SubViewport, index: int, before: Vector2, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = point-before
	viewport.push_input(event,true)

func _wheel(stage: Control, point: Vector2, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.position = point - stage.global_position
	event.button_index = button
	event.pressed = true
	stage._gui_input(event)

func _positions(world: Node3D) -> Dictionary:
	var result := {}
	for role: String in world.actors:
		result[role] = world.actors[role].position
	return result

func _test_gestures_and_wander() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.set_process(false)
	var definition: Dictionary = HomeLayout.LEVEL.duplicate(true)
	var definition_before := JSON.stringify(definition)
	world.load_level(definition)
	var original := _positions(world)
	var targets := world.actor_targets.duplicate()
	var camera_transform := world.camera.global_transform
	var camera_size := world.camera.size
	var camera_offsets := Vector2(world.camera.h_offset,world.camera.v_offset)
	var foreground := [true]
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(ui)
	var stage := Stage.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.configure(world,func() -> bool: return foreground[0])
	ui.add_child(stage)
	stage.set_process(false)
	await process_frame
	await process_frame
	stage._process(0.0)
	_check(stage._is_active() and world.home_presentation_owner==stage.get_instance_id(),"Only the active home stage owns home actor/camera presentation")
	# A settled screen stops laying out; any input it reads brings the layout back once.
	for warm in 4: stage._process(0.0)
	var laid: int = stage.layouts
	for frame in 60: stage._process(0.0)
	_check(stage.layouts == laid,"A settled Home stage does not lay out again every frame")
	stage._hint.text = "A different hint, long enough to measure again"
	stage._process(0.0)
	_check(stage.layouts == laid + 1 and stage._hint_width.has(stage._hint.text),"A changed hint text lays the stage out once")
	stage.zoom_target = Stage.DEFAULT_SIZE * 0.7
	stage._process(0.0)
	_check(stage.layouts == laid + 2 and stage._reset.visible,"A zoom away from the default shows Reset view at once")
	stage.zoom_target = Stage.DEFAULT_SIZE
	stage._process(0.0)
	_check(not stage._reset.visible,"and back to the default hides it again")
	laid = stage.layouts
	stage.size = Vector2(stage.size.x - 40.0, stage.size.y)
	stage._process(0.0)
	_check(stage.layouts > laid,"A resized screen lays out again")
	stage.size = Vector2(stage.size.x + 40.0, stage.size.y)
	stage._process(0.0)
	var point := stage._stage_rect().get_center()
	_touch(stage,0,point-Vector2(60,0),true)
	_drag(stage,0,point-Vector2(20,0))
	_check(stage.zoom_target==Stage.DEFAULT_SIZE,"A single finger does not zoom or consume a menu action")
	_touch(stage,1,point+Vector2(60,0),true)
	_drag(stage,1,point+Vector2(140,0))
	_check(stage.zoom_target<Stage.DEFAULT_SIZE,"Spreading two fingers zooms toward the spirits")
	_touch(stage,2,point,true)
	var span: float = stage._pinch_span
	_touch(stage,2,point,false)
	_check(stage._touches.size()==2 and stage._pinch_span==span,"An ignored third finger cannot reset an active pinch")
	_touch(stage,0,point,false,true)
	var stopped: float = stage.zoom_target
	_drag(stage,0,point-Vector2(300,0))
	_drag(stage,1,point+Vector2(300,0))
	_check(stage.zoom_target==stopped,"Canceled or stale drags cannot continue a two-finger gesture")
	stage._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(stage._touches.is_empty() and stage._pinch_span==0.0,"Backgrounding clears all captured touch IDs")
	stage._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_drag(stage,1,point)
	_check(stage.zoom_target==stopped,"Returning foreground requires a new pinch instead of reusing old fingers")
	stage.zoom_target=Stage.DEFAULT_SIZE
	stage._cancel_gesture()
	_touch(stage,0,Vector2(180,180),true)
	_touch(stage,1,point,true)
	_drag(stage,1,point+Vector2(100,0))
	_wheel(stage,Vector2(180,180),MOUSE_BUTTON_WHEEL_UP)
	_check(stage.zoom_target==Stage.DEFAULT_SIZE and stage._touches.size()==1,"Menu-side touches and scrolling cannot zoom the scenery")
	stage._cancel_gesture()
	for frame in range(60): _wheel(stage,point,MOUSE_BUTTON_WHEEL_UP)
	_check(stage.zoom_target==Stage.MIN_SIZE,"Repeated wheel zoom is bounded at a readable close view")
	for frame in range(90): _wheel(stage,point,MOUSE_BUTTON_WHEEL_DOWN)
	_check(stage.zoom_target==Stage.MAX_SIZE,"Repeated wheel zoom cannot send the island out of view")
	stage._zoom(NAN)
	stage._zoom(INF)
	stage._zoom(-1)
	_check(stage.zoom_target==Stage.MAX_SIZE,"Malformed gesture factors cannot corrupt the camera")
	stage._layout()
	var reset_point: Vector2 = stage._reset.get_global_rect().get_center()
	_touch(stage,2,reset_point,true)
	_check(not stage._touches.has(2),"Reset-view button is excluded from pinch ownership")
	stage._reset.pressed.emit()
	_check(stage.zoom_target==Stage.DEFAULT_SIZE and stage._exploration.pan==Vector2.ZERO,"Reset view returns pan and zoom to the initial framing")
	_touch(stage,0,point-Vector2(60,0),true)
	_touch(stage,1,point+Vector2(60,0),true)
	_drag(stage,0,point-Vector2(60,0)+Vector2(30,50))
	_drag(stage,1,point+Vector2(60,0)+Vector2(30,50))
	_check(not stage._exploration.pan.is_zero_approx(),"Moving both eligible home fingers pans the shared camera")
	stage._reset_view()
	_check(stage._exploration.pan==Vector2.ZERO and stage._touches.is_empty(),"Reset view also releases the previous gesture")
	var total_movement := {"a":0.0,"b":0.0}
	var all_bounded := true
	var all_separate := true
	var all_slow := true
	var all_on_screen := true
	for size: Vector2i in [Vector2i(1280,720),Vector2i(1600,720),Vector2i(1280,960)]:
		viewport.size=size
		await process_frame
		await process_frame
		for zoom: float in [Stage.DEFAULT_SIZE,Stage.MIN_SIZE,Stage.MAX_SIZE]:
			stage.zoom_size=zoom
			stage.zoom_target=zoom
			for frame in range(360):
				var before := _positions(world)
				stage._process(1.0/60.0)
				for role: String in world.actors:
					var position: Vector3 = world.actors[role].position
					var moved: float = before[role].distance_to(position)
					total_movement[role]+=moved
					all_bounded=all_bounded and stage._floor.has_point(Vector2(position.x,position.z)) and position.y==0.0
					all_slow=all_slow and moved<=Stage.WALK_SPEED/60.0+0.00001
					all_on_screen=all_on_screen and stage._goal_clear(role,position)
				all_separate=all_separate and world.actors.a.position.distance_to(world.actors.b.position)>=Stage.SEPARATION-0.00001
	_check(all_bounded,"Both spirits remain on the inset display island through varied sizes and zooms")
	_check(all_separate,"Wandering spirits never overlap one another")
	_check(all_slow,"Every wander step is bounded, with no route teleport or chase burst")
	_check(all_on_screen,"Spirits and their heads stay clear of the menu and screen edges")
	_check(total_movement.a>1.0 and total_movement.b>1.0,"Both spirits actually wander rather than remaining frozen behind a safety check")
	_check(JSON.stringify(definition)==definition_before and JSON.stringify(world.current_level)==definition_before,"Home wandering does not mutate authored gameplay data")
	world.reduced_motion=true
	var still := _positions(world)
	stage.zoom_target=Stage.MIN_SIZE
	for frame in range(120): stage._process(1.0/60.0)
	_check(_positions(world)==still and stage.zoom_size==Stage.MIN_SIZE,"Reduced motion disables automatic wandering and applies requested zoom without animation")
	world.reduced_motion=false
	foreground[0]=false
	for frame in range(120): stage._process(1.0/60.0)
	_check(_positions(world)==still and stage._touches.is_empty(),"A hidden or inactive owning screen cannot keep its background wandering or touch state alive")
	foreground[0]=true
	stage.free()
	_check(world.home_presentation_owner==0 and _positions(world)==original and world.actor_targets==targets,"Leaving home restores exact prior actor positions/targets and releases ownership")
	_check(world.camera.global_transform.is_equal_approx(camera_transform) and world.camera.size==camera_size and Vector2(world.camera.h_offset,world.camera.v_offset)==camera_offsets,"Leaving home restores camera transform and offsets for gameplay")
	var stale := Stage.new()
	stale.configure(world,func() -> bool: return true)
	ui.add_child(stale)
	stale.set_process(false)
	stale.zoom_size=Stage.MIN_SIZE
	stale._frame_camera()
	world.home_view=false
	world.load_level(HomeLayout.LEVEL)
	var loaded := _positions(world)
	stale.free()
	_check(world.home_presentation_owner==0 and _positions(world)==loaded,"Late home teardown cannot move actors from a newly loaded level")
	_check(world.camera.global_transform.is_equal_approx(camera_transform) and Vector2(world.camera.h_offset,world.camera.v_offset)==camera_offsets,"Starting gameplay after close zoom cannot inherit home camera translation or vertical offset")
	viewport.free()
	await process_frame

func _test_real_menu() -> void:
	var path := "user://home-stage-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	var viewport := SubViewport.new()
	viewport.size=Vector2i(1280,720)
	viewport.handle_input_locally=true
	root.add_child(viewport)
	var app := Main.new()
	app.saves=Storage.new(path)
	app.saves.data.settings.haptics=false
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await process_frame
	await process_frame
	var stage: Control=app.overlay.get_child(0)
	_check(stage.get_script()==Stage and app.mode=="home","The actual app mounts the home stage below the menu controls")
	stage.set_process(false)
	var saved_before_dispatch := FileAccess.get_file_as_bytes(path)
	var center: Vector2 = stage._stage_rect().get_center()
	var left := center-Vector2(60,0)
	var right := center+Vector2(60,0)
	_push_touch(viewport,0,left,true)
	_push_touch(viewport,1,right,true)
	_check(stage._touches.size()==2,"Viewport touch dispatch admits both stage fingers without calling the home handler directly")
	stage._process(1.0/60.0)
	_check(stage.zoom_target==Stage.DEFAULT_SIZE and not stage._reset.visible,"Touch presses without forwarded drag events cannot fake a successful pinch")
	# Both fingers move equally about a fixed centroid, including small steps.
	# This is the native gesture that can be filtered before reaching Godot.
	for step in range(10):
		var next_left := left-Vector2(4,0)
		var next_right := right+Vector2(4,0)
		_push_drag(viewport,0,left,next_left)
		_push_drag(viewport,1,right,next_right)
		left=next_left
		right=next_right
	_check(stage.zoom_target<Stage.DEFAULT_SIZE and stage.zoom_target>=Stage.MIN_SIZE,"Viewport-dispatched symmetric small drags zoom the actual home scene")
	stage._process(1.0/60.0)
	_check(stage._reset.is_visible_in_tree() and app.world.camera.size<Stage.DEFAULT_SIZE,"Dispatched pinch changes the real camera and reveals Reset view")
	_push_touch(viewport,1,right,false)
	_push_touch(viewport,0,left,false)
	_check(stage._touches.is_empty() and stage._pinch_span==0.0,"Viewport releases clear both captured IDs before later menu input")
	var released_zoom: float=stage.zoom_target
	_push_drag(viewport,0,left,left-Vector2(40,0))
	_push_drag(viewport,1,right,right+Vector2(40,0))
	_check(stage.zoom_target==released_zoom,"Late viewport drags after release cannot continue a pinch")
	_check(FileAccess.get_file_as_bytes(path)==saved_before_dispatch,"Actual viewport touch and camera presentation leave saved data byte-for-byte unchanged")
	left=center-Vector2(60,0)
	right=center+Vector2(60,0)
	_push_touch(viewport,0,left,true)
	_push_touch(viewport,1,right,true)
	_push_drag(viewport,0,left,left+Vector2(32,40))
	_push_drag(viewport,1,right,right+Vector2(32,40))
	_push_touch(viewport,1,right+Vector2(32,40),false)
	_push_touch(viewport,0,left+Vector2(32,40),false)
	for frame in range(180): stage._process(1.0/60.0)
	released_zoom=stage.zoom_target
	var retained_pan: Vector2=stage._exploration.pan
	var retained_frame: Transform3D=app.world.camera.global_transform
	var retained_size: float=app.world.camera.size
	var retained_offsets := Vector2(app.world.camera.h_offset,app.world.camera.v_offset)
	_check(released_zoom<Stage.DEFAULT_SIZE and not retained_pan.is_zero_approx(),"Navigation regression starts with a real viewport pinch and pan")
	var settings: Button=app.overlay.find_child("HomeSettings",true,false) as Button
	_check(is_instance_valid(settings) and settings.text.is_empty() and settings.accessibility_name=="Settings","Settings remains present on the actual home menu as its labelled cog")
	if is_instance_valid(settings):
		var point := settings.get_global_rect().get_center()
		_check(not stage._allowed(point),"The actual Settings hit area is outside home gesture ownership")
		var menu_point := Vector2(stage.global_position.x+12,point.y)
		_check(not stage._allowed(menu_point),"The menu margin remains outside the scene gesture area")
		_push_touch(viewport,0,menu_point,true)
		_push_touch(viewport,1,center,true)
		_push_drag(viewport,1,center,center+Vector2(40,0))
		_check(not stage._touches.has(0) and stage._touches.has(1) and stage.zoom_target==released_zoom,"A real menu-side touch cannot join a scene finger to zoom the home camera")
		_push_touch(viewport,1,center+Vector2(40,0),false)
		_push_touch(viewport,0,menu_point,false)
		var motion := InputEventMouseMotion.new()
		motion.position=point
		viewport.push_input(motion,true)
		for down: bool in [true,false]:
			var event := InputEventMouseButton.new()
			event.position=point
			event.button_index=MOUSE_BUTTON_LEFT
			event.pressed=down
			viewport.push_input(event,true)
		await process_frame
		_check(app.mode=="settings" and app.world.home_presentation_owner==0,"A real menu click opens Settings and disposes the home controller")
	app._show_home()
	await process_frame
	stage=app.overlay.get_child(0)
	stage.set_process(false)
	stage._process(0.0)
	_check(is_equal_approx(stage.zoom_target,released_zoom) and stage._exploration.pan.is_equal_approx(retained_pan) and stage._touches.is_empty(),"Returning from Settings keeps home pan and zoom without restoring captured fingers")
	_check(app.world.camera.global_transform.is_equal_approx(retained_frame) and is_equal_approx(app.world.camera.size,retained_size) and Vector2(app.world.camera.h_offset,app.world.camera.v_offset).is_equal_approx(retained_offsets),"Recreated home applies retained exploration once to the authored frame")
	for visit in range(3):
		app.settings_flow.show_settings()
		app._show_home()
		await process_frame
		stage=app.overlay.get_child(0)
		stage.set_process(false)
		stage._process(0.0)
	_check(app.world.camera.global_transform.is_equal_approx(retained_frame) and is_equal_approx(app.world.camera.size,retained_size),"Repeated menu navigation cannot accumulate retained camera offsets")
	stage._reset.pressed.emit()
	for frame in range(180): stage._process(1.0/60.0)
	app.settings_flow.show_settings()
	app._show_home()
	await process_frame
	stage=app.overlay.get_child(0)
	stage.set_process(false)
	_check(stage.zoom_target==Stage.DEFAULT_SIZE and stage._exploration.pan==Vector2.ZERO and not stage._reset.visible,"Reset view persists through later menu navigation")
	_check(FileAccess.get_file_as_bytes(path)==saved_before_dispatch,"Retaining and resetting home framing never changes gameplay saves")
	var save_before := FileAccess.get_file_as_bytes(path)
	stage._zoom(0.5)
	for frame in range(180): stage._process(1.0/60.0)
	_check(FileAccess.get_file_as_bytes(path)==save_before,"Home gestures and wandering do not write user saves")
	viewport.free()
	await process_frame
	await create_timer(0.15).timeout
	for suffix: String in ["",".tmp",".backup"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)

# Direct handler calls in engine order: _input first, then the stage's _gui_input.
func _stage_touch(stage: Control, index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	stage._input(event)
	var local := event.duplicate()
	local.position = point - stage.global_position
	stage._gui_input(local)

func _stage_tap(stage: Control, point: Vector2) -> void:
	_stage_touch(stage,0,point,true)
	_stage_touch(stage,0,point,false)

func _stage_mouse(stage: Control, point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = pressed
	stage._input(event)
	if button == MOUSE_BUTTON_LEFT:
		var local := event.duplicate()
		local.position = point - stage.global_position
		stage._gui_input(local)

func _spirit_point(world: Node3D, role: String) -> Vector2:
	return world.camera.unproject_position(world.actors[role].to_global(Vector3(0,0.55,0)))

func _calm(stage: Control, world: Node3D) -> void:
	# Natural reunions also smile; wait for any to finish before a fresh tap.
	for frame in range(600):
		if stage._greeting_left==0.0 and not world.actors.a.is_happy() and not world.actors.b.is_happy(): return
		stage._process(1.0/60.0)

## A tap on the player's own pip asks for the Wardrobe (own_pip_tapped); the
## friend's pip still greets; a refused ask greets as before; a drag, a
## two-finger pan or a tap during a greeting never asks.
func _test_own_pip_tap() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.set_process(false)
	world.load_level(HomeLayout.LEVEL)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(ui)
	var stage := Stage.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.configure(world,func() -> bool: return true)
	ui.add_child(stage)
	stage.set_process(false)
	await process_frame
	await process_frame
	stage._process(0.0)
	var asked := [0]
	var answer := [true]
	stage.own_pip_tapped = func() -> bool:
		asked[0] += 1
		return answer[0]
	_calm(stage,world)
	_stage_tap(stage,_spirit_point(world,"a"))
	_check(asked[0]==1 and stage._greeting_left==0.0,"A tap on your own pip opens the Wardrobe instead of greeting")
	_stage_tap(stage,_spirit_point(world,"b"))
	_check(asked[0]==1 and stage._greeting_left>0.0,"A tap on your friend's pip still greets")
	_stage_tap(stage,_spirit_point(world,"a"))
	_check(asked[0]==1,"A tap during a greeting never asks")
	_calm(stage,world)
	answer[0] = false
	_stage_tap(stage,_spirit_point(world,"a"))
	_check(asked[0]==2 and stage._greeting_left>0.0,"When the Wardrobe can't open (off, or Home not free) the tap greets as before")
	_calm(stage,world)
	answer[0] = true
	var point := _spirit_point(world,"a")
	_stage_touch(stage,0,point,true)
	_drag(stage,0,point+Vector2(40,0))
	_stage_touch(stage,0,point+Vector2(40,0),false)
	_check(asked[0]==2,"A drag that starts on your pip is a pan, never the Wardrobe")
	stage._reset_view()
	stage._process(1.0/60.0)
	_calm(stage,world)
	point = _spirit_point(world,"a")
	var other := point+Vector2(120,0) if stage._allowed(point+Vector2(120,0)) else point-Vector2(120,0)
	_stage_touch(stage,0,point,true)
	_stage_touch(stage,1,other,true)
	_drag(stage,0,point+Vector2(30,40))
	_drag(stage,1,other+Vector2(30,40))
	_stage_touch(stage,1,other+Vector2(30,40),false)
	_stage_touch(stage,0,point+Vector2(30,40),false)
	_check(asked[0]==2,"A two-finger pinch or pan from your pip never opens the Wardrobe")
	viewport.queue_free()
	await process_frame

## Through the real app and real viewport input: a tap on your own pip opens the
## Wardrobe from Home; a tap on your friend's pip greets and opens nothing.
func _test_real_own_pip_tap() -> void:
	var path := "user://home-own-pip-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	var viewport := SubViewport.new()
	viewport.size=Vector2i(1280,720)
	viewport.handle_input_locally=true
	root.add_child(viewport)
	var app := Main.new()
	app.saves=Storage.new(path)
	app.saves.data.settings.haptics=false
	app.saves.flush()
	var sound := SoundProbe.new()
	app.soundscape=sound
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await process_frame
	await process_frame
	var stub := WardrobeStub.new(app)
	var real: Node = app.wardrobe_flow
	app.wardrobe_flow = stub
	var stage: Control=app.overlay.get_child(0)
	stage.set_process(false)
	stage._process(1.0/60.0)
	_check(app._home_free_for_card(),"Home is free for a card before the tap")
	var point := _spirit_point(app.world,"a")
	_push_touch(viewport,0,point,true)
	_push_touch(viewport,0,point,false)
	_check(stub.opened==["home"] and sound.greetings==0,"A real tap on your own pip opens the Wardrobe from Home and does not greet: %s" % [stub.opened])
	_push_touch(viewport,0,_spirit_point(app.world,"b"),true)
	_push_touch(viewport,0,_spirit_point(app.world,"b"),false)
	_check(stub.opened.size()==1 and sound.greetings==1,"A real tap on your friend's pip greets and opens nothing")
	app.wardrobe_flow = real
	stub.free()
	viewport.free()
	await process_frame
	await create_timer(0.15).timeout
	for suffix: String in ["",".tmp",".backup"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)

func _test_spirit_tap() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.set_process(false)
	world.load_level(HomeLayout.LEVEL)
	var foreground := [true]
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(ui)
	var stage := Stage.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.configure(world,func() -> bool: return foreground[0])
	ui.add_child(stage)
	stage.set_process(false)
	await process_frame
	await process_frame
	stage._process(0.0)
	# Counts every reunion request; each check measures only its own handler calls.
	var sounds := [0]
	world.reunion.connect(func(): sounds[0] += 1)
	var a: Node3D = world.actors.a
	var b: Node3D = world.actors.b
	var point := _spirit_point(world,"a")
	_check(stage._allowed(point) and stage._spirit_near(point) and stage._spirit_near(_spirit_point(world,"b")),"Both spirits project to tappable points inside the home stage")
	var empty := Vector2.INF
	var area: Rect2 = stage._stage_rect().grow(-60)
	for corner: Vector2 in [area.position,Vector2(area.end.x,area.position.y),Vector2(area.position.x,area.end.y),area.end]:
		if stage._allowed(corner) and not stage._spirit_near(corner): empty = corner
	var before: int = sounds[0]
	_stage_tap(stage,empty)
	_check(empty.is_finite() and sounds[0]==before and stage._greeting_left==0.0 and not a.is_happy(),"Tapping empty scenery away from the spirits does nothing")
	before = sounds[0]
	_stage_tap(stage,point)
	_check(sounds[0]==before+1 and a.is_happy() and b.is_happy() and a.reunion_age==0.0 and b.reunion_age==0.0 and stage._greeting_left>0.0,"Tapping a spirit greets both spirits and requests the reunion sound once")
	var still := _positions(world)
	var highest := 0.0
	var sparkled := false
	var smiling := false
	for frame in range(18):
		stage._process(1.0/60.0)
		highest = maxf(highest,a.upper_body.position.y)
		sparkled = sparkled or (a.reunion_sparkles.visible and b.reunion_sparkles.visible)
		smiling = smiling or (a.expression()==&"happy" and b.expression()==&"happy")
	_check(highest>0.07 and sparkled and smiling,"The greeting reuses the reunion hop and sparkles with happy eyes")
	_check(_positions(world)==still,"Both spirits pause their wandering while they greet")
	var age: float = a.reunion_age
	before = sounds[0]
	_stage_tap(stage,_spirit_point(world,"b"))
	_check(sounds[0]==before and a.reunion_age==age,"Taps during an active greeting are ignored")
	for frame in range(ceili(Spirit.GREETING_DURATION*60.0)): stage._process(1.0/60.0)
	_check(not a.is_happy() and not b.is_happy() and a.expression()==&"normal" and not a.reunion_sparkles.visible and stage._greeting_left==0.0,"The greeting settles back to normal eyes within its short duration")
	var settled := _positions(world)
	for frame in range(300): stage._process(1.0/60.0)
	_check(_positions(world)!=settled,"Normal wandering resumes after the greeting")
	# Gestures that start on a spirit stay gestures.
	_calm(stage,world)
	point = _spirit_point(world,"a")
	before = sounds[0]
	_stage_touch(stage,0,point,true)
	_drag(stage,0,point+Vector2(40,0))
	_stage_touch(stage,0,point+Vector2(40,0),false)
	_check(sounds[0]==before and stage._greeting_left==0.0,"A one-finger drag that starts on a spirit is not a tap")
	stage._reset_view()
	var other := point+Vector2(120,0) if stage._allowed(point+Vector2(120,0)) else point-Vector2(120,0)
	_stage_touch(stage,0,point,true)
	_stage_touch(stage,1,other,true)
	_drag(stage,0,point+Vector2(30,40))
	_drag(stage,1,other+Vector2(30,40))
	_stage_touch(stage,1,other+Vector2(30,40),false)
	_stage_touch(stage,0,point+Vector2(30,40),false)
	_check(not stage._exploration.pan.is_zero_approx() and sounds[0]==before and stage._greeting_left==0.0,"A two-finger pan that starts on a spirit pans instead of greeting")
	stage._reset_view()
	stage._process(1.0/60.0)
	_calm(stage,world)
	point = _spirit_point(world,"a")
	before = sounds[0]
	_stage_mouse(stage,point,MOUSE_BUTTON_RIGHT,true)
	var motion := InputEventMouseMotion.new()
	motion.position = point+Vector2(50,30)
	stage._input(motion)
	_stage_mouse(stage,point+Vector2(50,30),MOUSE_BUTTON_RIGHT,false)
	_check(not stage._exploration.pan.is_zero_approx() and sounds[0]==before and stage._greeting_left==0.0,"A right-button drag from a spirit pans the view without greeting")
	stage._reset_view()
	stage._process(1.0/60.0)
	_calm(stage,world)
	point = _spirit_point(world,"a")
	before = sounds[0]
	_stage_mouse(stage,point,MOUSE_BUTTON_LEFT,true)
	motion = InputEventMouseMotion.new()
	motion.position = point+Vector2(60,0)
	stage._input(motion)
	_stage_mouse(stage,point+Vector2(60,0),MOUSE_BUTTON_LEFT,false)
	_check(sounds[0]==before and stage._greeting_left==0.0,"A moving mouse press is not a tap")
	_stage_touch(stage,0,point,true)
	_check(stage._tap.get("index",-1)==0,"A press on a spirit starts a tap candidate without consuming the touch")
	if stage._tap.has("msec"): stage._tap.msec -= Stage.TAP_MAX_MSEC+100
	_stage_touch(stage,0,point,false)
	_check(sounds[0]==before and stage._greeting_left==0.0,"A long press on a spirit is not a tap")
	var cover := Button.new()
	ui.add_child(cover)
	cover.position = point-Vector2(40,40)
	cover.size = Vector2(80,80)
	stage.set_header_actions([cover])
	_stage_tap(stage,point)
	_check(sounds[0]==before and stage._greeting_left==0.0,"A header action over a spirit keeps its own input")
	stage.set_header_actions([])
	cover.free()
	_stage_mouse(stage,point,MOUSE_BUTTON_LEFT,true)
	_stage_mouse(stage,point,MOUSE_BUTTON_LEFT,false)
	_check(sounds[0]==before+1 and a.is_happy() and stage._greeting_left>0.0,"A desktop click on a spirit also greets")
	_calm(stage,world)
	world.reduced_motion = true
	var facing: float = a.facing_target
	still = _positions(world)
	before = sounds[0]
	_stage_tap(stage,_spirit_point(world,"a"))
	var calm := true
	smiling = false
	for frame in range(30):
		stage._process(1.0/60.0)
		calm = calm and a.upper_body.position==Vector3.ZERO and b.upper_body.position==Vector3.ZERO and not a.reunion_sparkles.visible and not b.reunion_sparkles.visible
		smiling = smiling or (a.expression()==&"happy" and b.expression()==&"happy")
	_check(sounds[0]==before+1 and calm and smiling and a.facing_target==facing and _positions(world)==still,"Reduced Motion greets with still happy eyes only: no hop, sparkles or turn")
	for frame in range(ceili(Spirit.GREETING_DURATION*60.0)+2): stage._process(1.0/60.0)
	_check(not a.is_happy() and a.expression()==&"normal" and stage._greeting_left==0.0,"Reduced Motion happy eyes also return to normal")
	world.reduced_motion = false
	foreground[0] = false
	before = sounds[0]
	_stage_tap(stage,_spirit_point(world,"a"))
	_check(sounds[0]==before and stage._greeting_left==0.0,"An inactive or backgrounded home ignores taps")
	foreground[0] = true
	stage._process(1.0/60.0)
	_calm(stage,world)
	before = sounds[0]
	_stage_touch(stage,0,_spirit_point(world,"a"),true)
	stage._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	stage._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_stage_touch(stage,0,_spirit_point(world,"a"),false)
	_check(sounds[0]==before and stage._tap.is_empty() and stage._greeting_left==0.0,"Backgrounding during a press discards the pending tap")
	_stage_tap(stage,_spirit_point(world,"a"))
	stage._process(1.0/60.0)
	_check(sounds[0]==before+1 and a.is_happy() and b.is_happy(),"A fresh tap after the previous greeting works again")
	stage.free()
	_check(not a.is_happy() and not b.is_happy() and a.expression()==&"normal" and not a.reunion_sparkles.visible and a.upper_body.position==Vector3.ZERO and world.home_presentation_owner==0,"Leaving home mid-greeting clears the greeting and releases ownership")
	before = sounds[0]
	_check(not world.greet_home_spirits() and sounds[0]==before,"Without an owning home stage the world refuses a greeting")
	world.home_view = false
	_check(not world.greet_home_spirits(),"Gameplay views never accept the home greeting")
	viewport.free()
	await process_frame

func _test_real_spirit_tap() -> void:
	var path := "user://home-tap-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	var viewport := SubViewport.new()
	viewport.size=Vector2i(1280,720)
	viewport.handle_input_locally=true
	root.add_child(viewport)
	var app := Main.new()
	app.saves=Storage.new(path)
	app.saves.data.settings.haptics=false
	app.saves.flush()
	var sound := SoundProbe.new()
	app.soundscape=sound
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await process_frame
	await process_frame
	var stage: Control=app.overlay.get_child(0)
	stage.set_process(false)
	stage._process(1.0/60.0)
	var saved := FileAccess.get_file_as_bytes(path)
	var point := _spirit_point(app.world,"a")
	_push_touch(viewport,0,point,true)
	_push_touch(viewport,0,point,false)
	_check(sound.greetings==1 and app.world.actors.a.is_happy() and app.world.actors.b.is_happy(),"A real viewport tap on a spirit greets both and plays the reunion sound once")
	stage._process(1.0/60.0)
	_push_touch(viewport,0,point,true)
	_push_touch(viewport,0,point,false)
	_check(sound.greetings==1,"The real app debounces a second tap during the greeting")
	var journey: Control = app.overlay.find_child("HomeFullJourney",true,false)
	if is_instance_valid(journey) and journey.is_visible_in_tree():
		_check(not stage._allowed(journey.get_global_rect().get_center()),"Full Journey keeps its own input")
	app.settings_flow.show_settings()
	await process_frame
	_check(app.mode=="settings" and not app.world.actors.a.is_happy() and not app.world.actors.a.reunion_sparkles.visible,"Leaving Home mid-greeting cleans up the spirits")
	_check(FileAccess.get_file_as_bytes(path)==saved,"Greeting the spirits never writes the save")
	viewport.free()
	await process_frame
	await create_timer(0.15).timeout
	for suffix: String in ["",".tmp",".backup"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)

func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text==text: return node
	for child: Node in node.get_children():
		var found := _find_button(child,text)
		if found!=null: return found
	return null

func _push_wheel(viewport: SubViewport, point: Vector2, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = true
	viewport.push_input(event,true)

func _push_magnify(viewport: SubViewport, point: Vector2, factor: float) -> void:
	var event := InputEventMagnifyGesture.new()
	event.position = point
	event.factor = factor
	viewport.push_input(event,true)

func _push_click(viewport: SubViewport, point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	viewport.push_input(motion,true)
	for down: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event,true)

func _settle(stage: Control) -> void:
	for frame in range(120): stage._process(1.0/60.0)

## Explore's close follow zooms with real viewport pinches, a trackpad magnify
## and the wheel, within its own bounds; it never pans off the walking spirit,
## and Reset view and Back each return the view they promise.
func _test_explore_zoom() -> void:
	var path := "user://home-stage-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	var viewport := SubViewport.new()
	viewport.size=Vector2i(1280,720)
	viewport.handle_input_locally=true
	root.add_child(viewport)
	var app := Main.new()
	app.saves=Storage.new(path)
	app.saves.data.settings.haptics=false
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await process_frame
	await process_frame
	var stage: Control=app.overlay.get_child(0)
	stage.set_process(false)
	var camera: Camera3D=app.world.camera
	# Home's own view before Explore, which Back must give back.
	stage._zoom(0.8)
	stage._exploration.pan_pixels(Vector2(60,-40))
	var home_zoom: float=stage.zoom_target
	var home_pan: Vector2=stage._exploration.pan
	_check(not stage._react.visible,"React is hidden on plain Home")
	stage._explore_button.pressed.emit()
	_settle(stage)
	_check(stage.is_exploring() and stage.zoom_target==Stage.EXPLORE_SIZE and is_equal_approx(camera.size,Stage.EXPLORE_SIZE) and not stage._reset.visible,"Explore opens at its close follow with Reset view hidden")
	_check(stage._react.visible,"React shows once Explore is open")
	var spirit: Node3D=app.world.actors.a
	var center: Vector2=stage._stage_rect().get_center()
	var left := center-Vector2(60,0)
	var right := center+Vector2(60,0)
	_push_touch(viewport,0,left,true)
	_push_touch(viewport,1,right,true)
	_check(stage._touches.size()==2,"Both Explore fingers are admitted through real viewport dispatch")
	# Spreading while both fingers also drift down: a pinch and a pan together.
	for step in range(10):
		var next_left := left+Vector2(-5,3)
		var next_right := right+Vector2(5,3)
		_push_drag(viewport,0,left,next_left)
		_push_drag(viewport,1,right,next_right)
		left=next_left
		right=next_right
	var spread: float=stage.zoom_target
	_check(spread<Stage.EXPLORE_SIZE and spread>=Stage.EXPLORE_MIN_SIZE,"Spreading two fingers in Explore zooms in")
	_check(is_equal_approx(stage.zoom_size,spread),"The pinch moves the camera with the fingers, with no easing behind them")
	stage._process(1.0/60.0)
	_check(is_equal_approx(camera.size,spread) and stage._reset.is_visible_in_tree(),"The real camera follows the pinch and Reset view appears")
	_check(stage._explore_view.pan==Vector2.ZERO and stage._exploration.pan==home_pan and stage._stage_rect().grow(-40).has_point(camera.unproject_position(spirit.global_position)),"Finger drift never pans Explore off the spirit or moves Home's own view")
	# One finger lifts mid-pinch: the other alone cannot zoom.
	_push_touch(viewport,1,right,false)
	_push_drag(viewport,0,left,left-Vector2(80,0))
	left-=Vector2(80,0)
	_check(stage._touches.size()==1 and stage.zoom_target==spread,"A finger lifting mid-pinch stops the zoom; the other alone does nothing")
	# A new second finger picks up from where it lands, with no jump.
	right=center+Vector2(140,0)
	_push_touch(viewport,1,right,true)
	_check(stage._touches.size()==2 and stage.zoom_target==spread,"A new second finger rebases the pinch without a jump")
	for step in range(10):
		var next_left := left+Vector2(6,0)
		var next_right := right-Vector2(6,0)
		_push_drag(viewport,0,left,next_left)
		_push_drag(viewport,1,right,next_right)
		left=next_left
		right=next_right
	_check(stage.zoom_target>spread,"Pinching two fingers together zooms back out")
	# Far past both ends: the close and far limits hold exactly.
	for step in range(40):
		var next_left := left-Vector2(12,0)
		var next_right := right+Vector2(12,0)
		_push_drag(viewport,0,left,next_left)
		_push_drag(viewport,1,right,next_right)
		left=next_left
		right=next_right
	stage._process(1.0/60.0)
	_check(stage.zoom_target==Stage.EXPLORE_MIN_SIZE and is_equal_approx(camera.size,Stage.EXPLORE_MIN_SIZE),"Explore cannot zoom in past its close limit")
	for step in range(80):
		var next_left := left.move_toward(center,12)
		var next_right := right.move_toward(center,12)
		if next_right.x-next_left.x<40: break
		_push_drag(viewport,0,left,next_left)
		_push_drag(viewport,1,right,next_right)
		left=next_left
		right=next_right
	stage._process(1.0/60.0)
	_check(stage.zoom_target==Stage.EXPLORE_MAX_SIZE and is_equal_approx(camera.size,Stage.EXPLORE_MAX_SIZE),"Explore cannot zoom out past Home's resting view")
	_push_touch(viewport,1,right,false)
	_push_touch(viewport,0,left,false)
	_check(stage._touches.is_empty(),"Releasing both fingers ends the pinch")
	# Reset view, clicked for real, eases back to the close follow.
	var reset_point: Vector2=stage._reset.get_global_rect().get_center()
	_check(stage._reset.is_visible_in_tree() and not stage._allowed(reset_point),"Reset view shows in Explore, outside its gesture area")
	_push_click(viewport,reset_point)
	_check(stage.zoom_target==Stage.EXPLORE_SIZE,"Reset view in Explore returns to the close follow")
	_settle(stage)
	_check(is_equal_approx(camera.size,Stage.EXPLORE_SIZE) and not stage._reset.visible,"The camera settles at Explore's view and Reset view hides again")
	# Fingers that start on Explore's controls never join a camera gesture.
	var stick: Control=stage._stick
	for control: Control in [stick,stage._keepsake_box,stage._explore_back]:
		var on_ui := control.get_global_rect().get_center()
		_push_touch(viewport,0,on_ui,true)
		_push_touch(viewport,1,center,true)
		_push_drag(viewport,1,center,center+Vector2(90,0))
		_check(not stage._touches.has(0) and stage.zoom_target==Stage.EXPLORE_SIZE,"A finger starting on %s cannot join a pinch" % control.name)
		_push_touch(viewport,1,center+Vector2(90,0),false)
		# Canceled, so Back is not tapped: a real touch release presses it.
		var lift := InputEventScreenTouch.new()
		lift.index = 0
		lift.position = on_ui
		lift.canceled = true
		viewport.push_input(lift,true)
		_check(stage.is_exploring() and stage._touches.is_empty(),"Explore stays open with no finger left tracked")
	# Walking with the joystick while pinching with two other fingers.
	var stick_point := stick.get_global_rect().get_center()
	_push_touch(viewport,0,stick_point,true)
	_push_drag(viewport,0,stick_point,stick_point+Vector2(40,0))
	left=center-Vector2(50,0)
	right=center+Vector2(50,0)
	_push_touch(viewport,1,left,true)
	_push_touch(viewport,2,right,true)
	_push_drag(viewport,1,left,left-Vector2(30,0))
	_push_drag(viewport,2,right,right+Vector2(30,0))
	_check(stick.touch_id==0 and stick.value.x>0.5 and stage.zoom_target<Stage.EXPLORE_SIZE,"A pinch works while the joystick is held, and the joystick keeps its finger")
	for index: int in [2,1,0]: _push_touch(viewport,index,center,false)
	_check(stick.touch_id==-1 and stage._touches.is_empty(),"Lifting every finger releases the joystick and the pinch")
	stage._reset_view()
	_settle(stage)
	# Desktop: a trackpad magnify follows the gesture at once; wheel steps ease in.
	_push_magnify(viewport,center,1.25)
	_check(stage.zoom_target<Stage.EXPLORE_SIZE and is_equal_approx(stage.zoom_size,stage.zoom_target),"A trackpad magnify zooms Explore in with the gesture")
	_push_magnify(viewport,center,0.6)
	_check(stage.zoom_target>Stage.EXPLORE_SIZE,"A trackpad magnify zooms Explore out")
	stage._reset_view()
	_settle(stage)
	_push_wheel(viewport,center,MOUSE_BUTTON_WHEEL_UP)
	var wheel_in: float=stage.zoom_target
	_check(wheel_in<Stage.EXPLORE_SIZE and stage.zoom_size>wheel_in,"The mouse wheel zooms Explore in, easing toward the step")
	_settle(stage)
	_check(is_equal_approx(camera.size,wheel_in) and stage.zoom_size==wheel_in,"A settled wheel step stops changing the camera")
	for step in range(3): _push_wheel(viewport,center,MOUSE_BUTTON_WHEEL_DOWN)
	_check(stage.zoom_target>Stage.EXPLORE_SIZE,"The mouse wheel zooms Explore out")
	app.world.reduced_motion=true
	_push_wheel(viewport,center,MOUSE_BUTTON_WHEEL_UP)
	stage._process(1.0/60.0)
	_check(stage.zoom_size==stage.zoom_target and is_equal_approx(camera.size,stage.zoom_target),"With reduced motion Explore still zooms, without easing")
	app.world.reduced_motion=false
	# Back gives Home its own view back; the next Explore starts fresh.
	stage._explore_back.pressed.emit()
	_settle(stage)
	_check(not stage.is_exploring() and is_equal_approx(stage.zoom_target,home_zoom) and stage._exploration.pan==home_pan and is_equal_approx(camera.size,home_zoom),"Back returns Home's zoom and pan from before Explore")
	_check(not stage._react.visible,"React is hidden again after Explore ends")
	# A gesture straight after a mode change, while the camera still eases,
	# stays inside the new mode's bounds.
	stage._zoom(100.0)
	_settle(stage)
	stage._explore_button.pressed.emit()
	_push_magnify(viewport,center,0.6)
	stage._process(1.0/60.0)
	_check(stage.zoom_size>=Stage.EXPLORE_MIN_SIZE and stage.zoom_size<=Stage.EXPLORE_MAX_SIZE and camera.size<=Stage.EXPLORE_MAX_SIZE+0.001,"Zooming out just after Explore opens cannot pass Explore's far limit")
	_push_magnify(viewport,center,3.0)
	stage._explore_back.pressed.emit()
	_push_magnify(viewport,center,1.5)
	stage._process(1.0/60.0)
	_check(stage.zoom_size>=Stage.MIN_SIZE and stage.zoom_size<=Stage.MAX_SIZE and camera.size>=Stage.MIN_SIZE-0.001,"Zooming in just after Back cannot pass Home's close limit")
	home_zoom=stage.zoom_target
	stage._explore_button.pressed.emit()
	_check(stage.zoom_target==Stage.EXPLORE_SIZE,"Each Explore starts at the close follow")
	_push_magnify(viewport,center,1.5)
	_check(stage.zoom_target<Stage.EXPLORE_SIZE,"The fresh Explore zooms again")
	# Home closing mid-Explore keeps Home's view, not Explore's zoom.
	app.settings_flow.show_settings()
	app._show_home()
	await process_frame
	stage=app.overlay.get_child(0)
	stage.set_process(false)
	_check(not stage.is_exploring() and is_equal_approx(stage.zoom_target,home_zoom) and stage._exploration.pan.is_equal_approx(home_pan),"Leaving Home mid-Explore keeps Home's view from before it")
	viewport.free()
	await process_frame
	await create_timer(0.15).timeout
	for suffix: String in ["",".tmp",".backup"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)

## A 4:3 tablet keeps the base width and grows taller: Home grows its camera so
## the stage shows the island as wide as at 16:9, centred on the same stage, and
## the 16:9 and phone frames keep zoom_size itself.
## Leaving Home while the bridge winds lets its reel go at once: nothing
## reports the bridge after the stage is gone.
func _test_exit_releases_bridge_reel() -> void:
	var viewport := SubViewport.new()
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.set_process(false)
	world.load_level(HomeLayout.LEVEL)
	var stage := Stage.new()
	stage.configure(world,func() -> bool: return true)
	viewport.add_child(stage)
	stage.set_process(false)
	world.note_motion("drawbridge","drawbridge",1)
	_check(world._mechanism_motion.has("drawbridge"),"The bridge reports winding while Home shows")
	viewport.remove_child(stage)
	stage.free()
	_check(not world._mechanism_motion.has("drawbridge"),"Leaving Home releases the bridge reel at once")
	viewport.free()

func _test_tall_screen() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.set_process(false)
	world.load_level(HomeLayout.LEVEL)
	var stage := Stage.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.configure(world,func() -> bool: return true)
	viewport.add_child(stage)
	stage.set_process(false)
	for size: Vector2i in [Vector2i(1280,720),Vector2i(1560,720),Vector2i(1280,960),Vector2i(1280,800)]:
		viewport.size = size
		await process_frame
		await process_frame
		stage._frame_camera()
		var rect: Rect2 = stage._stage_rect()
		var across: float = world.camera.size*rect.size.x/float(size.y)
		if size.x*9 >= size.y*16:
			_check(is_equal_approx(world.camera.size,stage.zoom_size),"Home keeps its authored camera size at %s" % size)
		else:
			_check(world.camera.size>stage.zoom_size and is_equal_approx(across,stage.zoom_size*(1280.0-470.0-24.0)/720.0),"A tall screen shows the island as wide as 16:9 does at %s" % size)
		_check(is_equal_approx(world.camera.h_offset,-(rect.get_center().x-float(size.x)*0.5)*world.camera.size/float(size.y)),"The island stays centred on the stage at %s" % size)
	# A cutout inset on a 16:9 phone narrows the stage but never zooms Home out.
	viewport.size = Vector2i(1280,720)
	stage.offset_left = 44
	await process_frame
	await process_frame
	stage._frame_camera()
	_check(is_equal_approx(world.camera.size,stage.zoom_size),"A side inset at 16:9 keeps Home's authored camera size")
	viewport.free()

## The record chip sits one button gap under Explore while Reset view is hidden,
## and one gap under Reset view once it shows (Reset view hides at Home's base view).
func _test_record_chip_gap() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.set_process(false)
	world.load_level(HomeLayout.LEVEL)
	var stage := Stage.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.configure(world,func() -> bool: return true)
	viewport.add_child(stage)
	stage.set_process(false)
	await process_frame
	await process_frame
	var explore_bottom: float = stage._explore_button.position.y + stage._explore_button.size.y
	stage._reset_view()
	stage._layout()
	_check(not stage._reset.visible and is_equal_approx(stage._record_pill.position.y, explore_bottom + Stage.PILL_GAP),"With Reset view hidden the record chip sits one gap under Explore")
	stage.zoom_target = Stage.DEFAULT_SIZE * 0.5
	stage._layout()
	var reset_bottom: float = stage._reset.position.y + stage._reset.size.y
	_check(stage._reset.visible and is_equal_approx(stage._record_pill.position.y, reset_bottom + Stage.PILL_GAP),"With Reset view shown the record chip sits one gap under Reset view")
	viewport.free()

## Both Home pips wear the player's look, as in a solo chapter: from the
## wardrobe's first read, at once when the look changes (a pending look put
## on offline too), only in items the server offers, and Home shown again
## keeps the items it already wore. A level built after Home wears nothing.
## Rapid taps on Home's React pill go through the chapters' reaction player and
## pill rules: the same taps on a turn's pill, wired as the chapter screen wires
## it, give the same track and the same pill on every frame.
func _test_rapid_reactions() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.set_process(false)
	world.load_level(HomeLayout.LEVEL.duplicate(true))
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(ui)
	var stage := Stage.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.configure(world,func() -> bool: return true)
	ui.add_child(stage)
	stage.set_process(false)
	await process_frame
	await process_frame
	_check(stage._is_active(), "Home is active for its reactions")
	var home: Control = stage._react
	var turn := RunReactionPlayer.new()
	turn.begin("p0")
	var pill := RunReactions.new()
	ui.add_child(pill)
	var tick := [0]
	pill.reacted.connect(func(face: String) -> void:
		if turn.react(tick[0], face): turn.show_pill(pill, tick[0]))
	var same := true
	var refused_in_cooldown := true
	for frame in range(1300):
		stage._process(0.05)
		tick[0] = stage._react_tick()
		turn.show_pill(pill, tick[0])
		# Five taps in one frame on each pill, every fourth frame, and the faces card.
		if frame % 4 == 0:
			for tap in range(5):
				home.quick.pressed.emit()
				pill.quick.pressed.emit()
			home.toggle_faces()
			pill.toggle_faces()
			refused_in_cooldown = refused_in_cooldown and (home.can_send() or not home.faces_open())
			home.close_faces()
			pill.close_faces()
		same = same and stage._reactions.live.track() == turn.live.track() and home.disabled == pill.disabled and home.modulate.a == pill.modulate.a
	var track: Array = stage._reactions.live.track()
	var spaced := true
	for index in range(1, track.size()): spaced = spaced and int(track[index].tick) - int(track[index-1].tick) >= Track.COOLDOWN_TICKS
	_check(same, "Rapid taps on Home make the same track and pill as the same taps in a turn")
	_check(track.size() == Track.MAX_PER_TURN and spaced, "Home keeps a turn's cooldown between faces and its cap: %s" % [track])
	# No frame ran in the loop, so every bubble shown is still there: one per face kept, none for a refused tap.
	var bubbles := stage.get_children().filter(func(node: Node) -> bool: return node is EndReactions.Bubble)
	_check(bubbles.size() == track.size(), "Each face Home keeps shows one bubble over its pip, and refused taps show none: %d" % bubbles.size())
	_check(refused_in_cooldown and home.disabled and home.modulate.a < 1.0, "Home's faces card stays shut while the cooldown runs, and the pill rests once the cap is reached")
	viewport.free()
	await process_frame

func _test_own_look() -> void:
	var server := "https://home-look.example.test"
	var me := "dddddddddddddddddddddd"
	var tag := Crypto.new().generate_random_bytes(8).hex_encode()
	var path := "user://home-look-"+tag+".json"
	var wardrobe_path := "user://home-look-wardrobe-"+tag+".json"
	var wardrobe: RefCounted = Wardrobe.new(wardrobe_path)
	Wardrobe.use_shared(wardrobe)
	var worn := {"hat": "daisy", "body": "tide", "leaf": "gold_leaf"}
	var offered := ["daisy", "tide", "gold_leaf"]
	var view := func(look: Dictionary, offer: Array) -> Dictionary:
		return {"name_price": 0.0, "wardrobe": {"items": offered, "packs": [], "look": look, "look_revision": 1.0,
			"offered": offer, "offered_packs": [], "sets": {}, "unlocked": []}}
	var viewport := SubViewport.new()
	viewport.size=Vector2i(1280,720)
	root.add_child(viewport)
	var app := Main.new()
	app.saves=Storage.new(path)
	app.saves.data.settings.haptics=false
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await process_frame
	await process_frame
	var actors: Dictionary = app.world.actors
	_check(actors.a.outfit().is_empty() and actors.b.outfit().is_empty(),"Home pips wear the default look while the wardrobe is off")
	wardrobe.scope_source = func() -> Dictionary: return {"server": server, "owner": me}
	wardrobe.set_enabled(server, me, true)
	wardrobe.note_view(server, me, view.call(worn, offered))
	_check(actors.a.outfit()==worn and actors.b.outfit()==worn,"Both Home pips wear the player's look once the wardrobe reads it: %s %s" % [actors.a.outfit(), actors.b.outfit()])
	var hat: Node = actors.a.head.find_child("Wear",true,false)
	_check(hat!=null,"The hat is on the own pip's head")
	app._show_home()
	await process_frame
	_check(app.world.actors.a==actors.a and actors.a.outfit()==worn and is_instance_valid(hat) and actors.a.head.find_child("Wear",true,false)==hat,"Home shown again keeps the items it already wore")
	# A look put on away from Home (the Wardrobe page, a chapter's end) shows once Home is back.
	app.mode = "wardrobe"
	wardrobe.put_on(server, me, {"body": "tide"}, 500)
	_check(actors.a.outfit()==worn,"Away from Home the island's pips are left as they are")
	app._show_home()
	await process_frame
	_check(actors.a.outfit()=={"body": "tide"} and actors.b.outfit()=={"body": "tide"},"Home shown again wears the look put on away from it: %s" % [actors.a.outfit()])
	wardrobe.put_on(server, me, {"hat": "daisy"}, 1000)
	_check(actors.a.outfit()=={"hat": "daisy"} and actors.b.outfit()=={"hat": "daisy"},"A look put on (pending, offline too) shows on both Home pips at once")
	wardrobe.note_view(server, me, view.call({"hat": "daisy"}, ["tide"]))
	_check(actors.a.outfit().is_empty() and actors.b.outfit().is_empty(),"An item the server no longer offers comes off the Home pips")
	wardrobe.note_view(server, me, view.call(worn, offered))
	_check(actors.a.outfit()=={"hat": "daisy"} and actors.b.outfit()=={"hat": "daisy"},"The item offered again shows again")
	wardrobe.set_enabled(server, me, false)
	_check(actors.a.outfit().is_empty() and actors.b.outfit().is_empty(),"The wardrobe turned off takes the look off the Home pips")
	wardrobe.set_enabled(server, me, true)
	app.world.load_level(HomeLayout.LEVEL)
	_check(app.world.actors.a.outfit().is_empty() and app.world.actors.b.outfit().is_empty(),"A level built after Home wears nothing of Home's look")
	viewport.free()
	await process_frame
	await create_timer(0.15).timeout
	Wardrobe.use_shared(null)
	Catalog.set_offered([])
	for file: String in [path, wardrobe_path]:
		for suffix: String in ["",".tmp",".backup"]:
			if FileAccess.file_exists(file+suffix): DirAccess.remove_absolute(file+suffix)

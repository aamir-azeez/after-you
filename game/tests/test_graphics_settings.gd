extends SceneTree
## Settings > Graphics: the Look cards (Battery, Balanced, Pretty, Custom) and the
## Frame rate row (30 fps, 60 fps, Unlimited), each saved and applied at once.
## A card sets its quality and frame rate together; Custom shows six knobs and
## any knob puts the Look on Custom; the rail reads "Balanced - 60 fps"; and a
## labelled Reset graphics in the title row goes back to the Look suggested for
## this phone and asks first. Checked at a small 960x540 display.
const Main = preload("res://main.gd")
const Save = preload("res://services/local_save.gd")
const Flow = preload("res://presentation/settings_flow.gd")
const Backdrop = preload("res://presentation/kit/space_backdrop.gd")
const Policy = preload("res://services/graphics_policy.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := "user://graphics-settings-%d.json" % Time.get_ticks_usec()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960,540)
	viewport.handle_input_locally = true
	root.add_child(viewport)
	var app := Main.new()
	app.saves = Save.new(path)
	app.saves.data.settings.haptics = false
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.settings_flow.show_settings()
	await process_frame
	await process_frame
	var graphics := app.overlay.find_child("category_graphics",true,false) as Button
	_check(graphics != null and viewport.get_visible_rect().encloses(graphics.get_global_rect()),"Graphics is reachable at the top of compact Settings")
	await _click(viewport,graphics)
	await process_frame
	_check(app.settings_flow.showing(Flow.GRAPHICS) and _card(app,"balanced").button_pressed,"The graphics page starts with the saved Balanced card")
	_check(_summary(app) == "Balanced · 60 fps","The rail names the Look and the frame rate")
	# The cards, as the board draws them.
	var titles := {"low": "Battery", "balanced": "Balanced", "high": "Pretty", "custom": "Custom"}
	for value: String in titles:
		var card := _card(app,value)
		_check(card != null and _label_in(card,titles[value]),"The %s card is there with its name" % titles[value])
	_check(_label_in(_card(app,"low"),PlayerCopy.SETTINGS_LOOK_BATTERY_NOTE) and _label_in(_card(app,"balanced"),PlayerCopy.SETTINGS_LOOK_BALANCED_NOTE) and _label_in(_card(app,"high"),PlayerCopy.SETTINGS_LOOK_PRETTY_NOTE) and _label_in(_card(app,"custom"),PlayerCopy.SETTINGS_LOOK_CUSTOM_NOTE),"Each card has its one caption line")
	for value: String in ["low","balanced","high"]:
		var zoom := _card(app,value).find_child("Closeup",true,false) as Control
		_check(zoom != null and zoom.get("texture") is Texture2D and zoom.size.x > 60.0 and zoom.size.y > 30.0,"The %s card has its close-up picture" % value)
	_check(_card(app,"custom").find_child("Closeup",true,false) == null,"Custom has no picture")
	_check(_label_in(_card(app,"low"),"Shadows: none · 3x close-up") and _label_in(_card(app,"balanced"),"Shadows: soft · 3x close-up") and _label_in(_card(app,"high"),"Edges: smooth (2x) · 3x close-up"),"Each close-up carries its small label")
	_check(_card(app,"balanced").find_child("Suggested",true,false) != null and _card(app,"low").find_child("Suggested",true,false) == null and _card(app,"high").find_child("Suggested",true,false) == null,"Only the suggested card says For this phone")
	_check(_checked(app,"balanced") and not _checked(app,"low") and not _checked(app,"high") and not _checked(app,"custom"),"Only the selected card has its check")
	_check(app.overlay.find_child("look_shadows",true,false) == null,"The knobs stay hidden until Custom")
	var reset := app.overlay.find_child("ResetGraphics",true,false) as Button
	_check(reset != null and reset.visible and reset.text == "Reset graphics" and reset.icon != null,"Graphics has a labelled Reset graphics in its title row")
	_check(reset != null and reset.disabled,"Reset graphics is greyed at the suggested Look and 60 fps")
	_check(_detailed(app),"Home's backdrop starts in full detail for Battery to thin out")
	# Each card saves its quality with its frame rate and applies at once.
	for value: String in ["low","high","balanced","low"]:
		var card := _card(app,value)
		await _reveal(card)
		_check(viewport.get_visible_rect().encloses(card.get_global_rect()),"Each card fits the small display (%s)" % value)
		await _click(viewport,card)
		var saved := Save.new(path)
		saved.load_data()
		var fps := "30" if value == "low" else "60"
		_check(saved.data.settings.graphics_quality==value and saved.data.settings.frame_rate==fps and card.button_pressed,"Tapping %s persists its quality and %s fps and shows it selected" % [value,fps])
		for other: String in titles:
			_check(_card(app,other).button_pressed == (other == value) and _checked(app,other) == (other == value),"Only the chosen card looks selected (%s, %s)" % [value,other])
		_check(_button(app,fps + " fps").button_pressed,"The frame rate row follows the card (%s)" % fps)
		_check(_summary(app) == "%s · %s fps" % [titles[value],fps],"The rail follows (%s)" % value)
		_check(viewport.scaling_3d_scale==1.0 and viewport.msaa_3d==(Viewport.MSAA_2X if value=="high" else Viewport.MSAA_DISABLED),"Main applies the card to the 3D viewport at once, every quality at full scale here (%s)" % value)
		_check(_detailed(app)==(value!="low"),"Main applies the card to the world's effects (%s)" % value)
		_check(not app.world.sun.shadow_enabled,"No card runs the sun's shadow pass on Home")
		_check(reset.disabled == (value == "balanced"),"Reset graphics is offered whenever Graphics is off its defaults (%s)" % value)
		_check(app.overlay.find_child("look_shadows",true,false) == null,"No knobs under a ready-made card (%s)" % value)
	# A failed save puts the old card back.
	app.saves.read_only = true
	await _reveal(_card(app,"high"))
	await _click(viewport,_card(app,"high"))
	_check(_card(app,"low").button_pressed and not _card(app,"high").button_pressed and _checked(app,"low") and not _checked(app,"high") and viewport.msaa_3d==Viewport.MSAA_DISABLED and not _detailed(app),"A failed save restores the old visible card and rendering")
	app.saves.read_only = false
	# Custom: six knobs, starting as the card the player was on; any knob keeps the Look on Custom.
	await _reveal(_card(app,"custom"))
	await _click(viewport,_card(app,"custom"))
	var kept := Save.new(path)
	kept.load_data()
	_check(kept.data.settings.graphics_quality == "custom" and kept.data.settings.frame_rate == "30" and Policy.custom_knobs(kept.data.settings) == Policy.KNOBS.low,"Custom keeps what the player saw (Battery's look, 30 fps)")
	_check(_summary(app) == "Custom · 30 fps" and _checked(app,"custom"),"The rail and the check follow Custom")
	for id: String in ["look_full_size","look_edges","look_shadows","look_water","look_trails","look_lights"]:
		var row := app.overlay.find_child(id,true,false) as Control
		_check(row != null and row.is_visible_in_tree(),"Custom shows the %s knob" % id)
	await _tap_row(viewport,app,"look_lights")
	var lights := Save.new(path)
	lights.load_data()
	_check(lights.data.settings.graphics_quality == "custom" and Policy.custom_knobs(lights.data.settings).lights and not Policy.custom_knobs(lights.data.settings).shadows,"A knob is saved on Custom and leaves the others")
	_check(_detailed(app),"Fireflies and tufts bring the sky's detail back")
	await _tap_row(viewport,app,"look_lights")
	_check(not _detailed(app) and not Policy.custom_knobs(app.saves.data.settings).lights,"and turning them off thins it again")
	await _reveal(_button(app,"Full"))
	await _click(viewport,_button(app,"Full"))
	_check(Policy.custom_knobs(app.saves.data.settings).full_size and _button(app,"Full").button_pressed,"Sharpness is a Standard or Full choice")
	await _reveal(_card(app,"balanced"))
	await _click(viewport,_card(app,"balanced"))
	_check(app.overlay.find_child("look_shadows",true,false) == null and app.saves.data.settings.frame_rate == "60" and app.saves.data.settings.graphics_quality == "balanced","Picking a card again hides the knobs and sets its frame rate")
	# From a ready-made card a knob (through the flow) makes it Custom with that card's values changed.
	_check(app.settings_flow.set_knob("edges",true) and app.saves.data.settings.graphics_quality == "custom" and Policy.custom_knobs(app.saves.data.settings) == {"full_size": false, "edges": true, "shadows": true, "water": true, "trails": true, "lights": true},"A knob on Balanced is Custom with Balanced's values and that change")
	app.settings_flow.refresh()
	await process_frame
	await process_frame
	_check(app.overlay.find_child("look_edges",true,false) != null,"The knobs open when the Look turns Custom")
	# Frame rate: its own row; Unlimited is never a card's.
	var frames: Node = root.get_node_or_null("FramePolicy")
	_check(frames != null,"The frame policy is there")
	_check(app.overlay.find_child("UnlimitedFrameRate",true,false) == null,"The old Unlimited switch is gone")
	for row: Array in [["30 fps","30",30],["Unlimited","unlimited",0],["60 fps","60",60],["Unlimited","unlimited",0]]:
		var option := _button(app,row[0])
		await _reveal(option)
		_check(viewport.get_visible_rect().encloses(option.get_global_rect()),"The frame rate choice fits the small display: "+row[0])
		await _click(viewport,option)
		var reloaded := Save.new(path)
		reloaded.load_data()
		_check(option.button_pressed and reloaded.data.settings.frame_rate == row[1] and reloaded.data.settings.unlimited_frame_rate == (row[1] == "unlimited"), "Choosing %s is saved, with the older builds' switch to match" % row[0])
		_check(reloaded.data.settings.graphics_quality == "custom","Choosing a frame rate leaves the Look alone")
		_check(frames.play_fps == row[2], "Choosing %s sets play's rate at once" % row[0])
	_check(_summary(app) == "Custom · Unlimited","The rail names Unlimited")
	app.saves.read_only = true
	await _click(viewport,_button(app,"30 fps"))
	_check(_button(app,"Unlimited").button_pressed and not _button(app,"30 fps").button_pressed and frames.play_fps == 0, "A failed save keeps Unlimited, as saved")
	app.saves.read_only = false
	for invalid: Variant in [null, 1, "true", [], {}]:
		var settings: Dictionary = Save.defaults().settings
		settings.frame_rate = invalid
		_check(Policy.frame_rate(settings) == "60", "A saved %s is read as 60" % str(invalid))
	# Reset graphics asks first; Cancel keeps the choices, Reset puts back the suggested Look and its rate.
	_check(not reset.disabled,"Custom and Unlimited can be reset")
	await _reveal(reset)
	await _click(viewport,reset)
	var confirm := app.ui.find_child("ResetConfirm",true,false)
	_check(confirm != null and _label_in(confirm,PlayerCopy.SETTINGS_RESET_GRAPHICS_CONFIRM),"Reset graphics asks: Reset graphics to default?")
	_check(confirm != null and _button_in(confirm,"Cancel") != null and _button_in(confirm,"Reset") != null,"with Cancel and Reset")
	if confirm != null: _button_in(confirm,"Cancel").pressed.emit()
	await process_frame
	_check(app.saves.data.settings.graphics_quality == "custom" and app.saves.data.settings.frame_rate == "unlimited","Cancel keeps the choices")
	await _click(viewport,reset)
	confirm = app.ui.find_child("ResetConfirm",true,false)
	if confirm != null: _button_in(confirm,"Reset").pressed.emit()
	await process_frame
	var after := Save.new(path)
	after.load_data()
	_check(after.data.settings.graphics_quality == "balanced" and after.data.settings.frame_rate == "60" and not after.data.settings.unlimited_frame_rate and not after.data.settings.has(Policy.CUSTOM_KEY),"Reset puts back Balanced and 60 fps, saved, and drops Custom's knobs")
	_check(_card(app,"balanced").button_pressed and _button(app,"60 fps").button_pressed and not _card(app,"low").button_pressed and frames.play_fps == 60 and viewport.scaling_3d_scale == 1.0 and _detailed(app) and app.overlay.find_child("look_edges",true,false) == null,"and shows and applies it")
	_check(reset.disabled and (confirm == null or not is_instance_valid(confirm) or confirm.is_queued_for_deletion()),"Reset closes its card and greys again")
	await _click(viewport,reset)
	_check(app.ui.find_child("ResetConfirm",true,false) == null,"A greyed Reset asks nothing")
	# On a phone the suggestion marked Battery, Reset goes there, and the tag moves.
	var marked: Dictionary = app.saves.data.settings.duplicate(true)
	marked["graphics_suggested"] = "battery"
	_check(app.saves.update_values({"settings": marked}),"The suggestion saves with the settings")
	app.settings_flow.show_settings(Flow.GRAPHICS)
	await process_frame
	_check(_card(app,"low").find_child("Suggested",true,false) != null and _card(app,"balanced").find_child("Suggested",true,false) == null,"For this phone moves to Battery when the phone suggested it")
	reset = app.overlay.find_child("ResetGraphics",true,false) as Button
	_check(not reset.disabled,"Balanced is off the suggested default now")
	await _click(viewport,reset)
	confirm = app.ui.find_child("ResetConfirm",true,false)
	if confirm != null: _button_in(confirm,"Reset").pressed.emit()
	await process_frame
	_check(app.saves.data.settings.graphics_quality == "low" and app.saves.data.settings.frame_rate == "30" and _card(app,"low").button_pressed,"Reset returns to the suggested Battery at 30 fps")
	await _reveal(_card(app,"high"))
	await _reveal(_card(app,"high"))
	await _click(viewport,_card(app,"high"))
	app.settings_flow.show_settings(Flow.EVERYDAY)
	await process_frame
	await _click(viewport,app.overlay.find_child("category_graphics",true,false))
	_check(_card(app,"high").button_pressed,"Reopening Graphics retains its chosen card")
	app.settings_flow.show_graphics_settings()
	_check(app.settings_flow.showing(Flow.GRAPHICS) and _card(app,"high").button_pressed,"The Graphics entry point opens on Graphics")
	await _reveal(_card(app,"low"))
	await _click(viewport,_card(app,"low"))
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(app.mode=="home","Android Back from Graphics goes where Done goes: Home")
	_check(viewport.scaling_3d_scale==1.0 and not _detailed(app),"Returning Home preserves the Battery card")
	viewport.queue_free()
	await process_frame
	for suffix: String in ["",".tmp",".backup"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	print("GRAPHICS SETTINGS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _tap_row(viewport: SubViewport, app: Node, id: String) -> void:
	var row := app.overlay.find_child(id,true,false) as Control
	await _reveal(row)
	await _click(viewport,row)

## A Look card by its saved quality: low, balanced, high or custom.
func _card(app: Node, value: String) -> Button:
	return app.overlay.find_child("Option_" + value,true,false) as Button

func _checked(app: Node, value: String) -> bool:
	var card := _card(app,value)
	var check := card.get_node_or_null("Check") as Control if card != null else null
	return check != null and check.visible

func _summary(app: Node) -> String:
	var item: Node = app.overlay.find_child("category_graphics",true,false)
	return (item.find_child("Summary",true,false) as Label).text if item != null else ""

func _detailed(app: Node) -> bool:
	return Backdrop.detailed(app.world.environment)

func _button(app: Node, label: String) -> Button:
	return _button_in(app.overlay,label)

func _button_in(node: Node, label: String) -> Button:
	for button: Button in node.find_children("*","Button",true,false):
		if button.text==label: return button
	return null

func _label_in(node: Node, text: String) -> bool:
	return node.find_children("*","Label",true,false).any(func(label: Label) -> bool: return label.text == text)

func _reveal(control: Control) -> void:
	if control == null: return
	var parent: Node = control.get_parent()
	while parent != null and not parent is ScrollContainer: parent = parent.get_parent()
	if parent is ScrollContainer:
		(parent as ScrollContainer).ensure_control_visible(control)
		await process_frame

func _click(viewport: SubViewport, button: Control) -> void:
	if button == null: return
	for pressed: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		viewport.push_input(event,true)
	await process_frame

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

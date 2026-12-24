extends "res://tests/test_scroll_lists.gd"
const Completion = preload("res://presentation/chapter_completion.gd")
const Keepsakes = preload("res://services/home_keepsakes.gd")
const KeepsakeCatalog = preload("res://services/home_keepsake_catalog.gd")
const RelayLobbyFlow = preload("res://presentation/relay_lobby_flow.gd")
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Hub = preload("res://presentation/room_hub_screen.gd")
const WorldPicker = preload("res://presentation/world_picker.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
## The game's units for each window the closing line must fit, as [size, side,
## top, side, bottom insets, name]. The project stretches canvas items and keeps
## 720 units of height, so 1600x738 and 800x360 windows are about 1561 and 1600
## units wide. An iPhone in landscape (2556x1179 with 186 px side insets and a
## 63 px home bar, as in test_big_screens.gd) is 1561x720 with 114 and 38 units.
const COMING_SOON_SCREENS := [
	[Vector2i(1561,720), Vector4.ZERO, "1600x738"],
	[Vector2i(1280,720), Vector4.ZERO, "1280x720"],
	[Vector2i(1600,720), Vector4.ZERO, "800x360"],
	[Vector2i(1561,720), Vector4(114,0,114,38), "an iPhone in landscape"],
]

class Routes extends Main:
	var routed: Array = []
	var toasts: Array[String] = []
	var owned := false
	var free_only := false
	func _full_journey_access() -> bool: return owned
	func _paid_content_hidden() -> bool: return free_only or super._paid_content_hidden()
	func _toast(text: String) -> void: toasts.append(text)
	func _news(text: String) -> void: toasts.append(text)
	func _open_chapter_preview(scene: String, _replay_context: Dictionary = {}, _hard: Dictionary = {}) -> void: routed.append("free:"+scene)
	func _open_premium_chapter(scene: String, _replay_context: Dictionary = {}, _hard: Dictionary = {}) -> void: routed.append("premium:"+scene)
	func _new_relay_lobby_flow() -> RelayLobbyFlow: return RoutesLobby.new(self)
	func _show_friends(_report: Callable = Callable(), _platform: bool = true, _overview_host: bool = false) -> void: routed.append("friends")

## Records where a chapter's Play with your friend leads, instead of opening rooms.
class RoutesLobby extends RelayLobbyFlow:
	func open_lobby(key: String = "") -> bool:
		host.routed.append("together:"+key)
		return false

func _run() -> void:
	var path := "user://chapter-picker-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	var storage := Storage.new(path)
	storage.data.settings.haptics=false
	# A save from a launch after the one-time settings change (LocalSave.settle_settings), so startup writes nothing.
	storage.data[Storage.SETTINGS_MIGRATION_KEY]=Storage.SETTINGS_MIGRATION
	storage.data[Changelog.TIP_KEY] = Changelog.current_version()  # the What's new tip already shown, so startup writes nothing
	_check(storage.flush(),"Use an isolated muted save")
	var saved := FileAccess.get_file_as_string(path)
	var viewport := SubViewport.new()
	viewport.size=Vector2i(1280,720)
	viewport.handle_input_locally=true
	root.add_child(viewport)
	var app := Routes.new()
	app.saves=storage
	app.home_keepsakes=Keepsakes.new(path+"-keepsakes")
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.home_keepsakes.cancel_backfill()
	_test_completion()
	for size: Vector2i in [Vector2i(1280,720),Vector2i(960,540)]:
		viewport.size=size
		await _home_offer(app,viewport)
		await _picker(app,viewport)
		if size==Vector2i(1280,720):
			await _locked_chain(app,viewport)
	await _coming_soon(app,viewport)
	_check(FileAccess.get_file_as_string(path)==saved,"Menu visits and route clicks preserve the gameplay save")
	viewport.queue_free()
	await _settle()
	await create_timer(0.15).timeout
	for basename: String in [path,path+"-keepsakes"]:
		for suffix: String in ["",".tmp",".backup"]:
			if FileAccess.file_exists(basename+suffix): DirAccess.remove_absolute(basename+suffix)
	print("PICKER FLOWS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

## Where a card's play button goes: the scene its chapter opens
## (Chapters.solo_scene), through the premium gate for a premium chapter.
static func _route(card_key: String) -> String:
	return ("premium:" if _paid(card_key) else "free:")+Chapters.solo_scene(card_key)

## A Full Journey chapter to a player without it: premium, or priced in Fruits
## (a price shows the same lock and caption while the server sells no levels).
static func _paid(key: String) -> bool:
	return Chapters.descriptor(key).premium or Unlocks.price(key) > 0

## Offered chapters, each with its own Solo card.
static func _solo_keys() -> Array[String]:
	var result: Array[String] = []
	for key: String in Chapters.offered_keys():
		if not Chapters.solo_scene(key).is_empty(): result.append(key)
	return result

func _test_completion() -> void:
	var earned: Array[Dictionary] = []
	for chapter: String in KeepsakeCatalog.CHAPTERS:
		var places := KeepsakeCatalog.chapter_places(chapter)
		for index in range(places.size()):
			earned.append({"id":places[index],"solo":index<places.size()-1,"friend":true})
		var marks := Completion.chapters(earned)
		_check(not marks[chapter].solo,"A partial chapter is never marked complete: "+chapter)
		_check(marks[chapter].friend,"Friend progress is independent of the solo tick: "+chapter)
		earned[-1].solo=true
		_check(Completion.chapters(earned)[chapter].solo,"Completing every authored stage earns the chapter tick: "+chapter)
	_check(not Completion.chapters([])[Chapters.FIRST_STEPS].solo,"A fresh profile shows no invented completion")

func _home_offer(app: Node, viewport: SubViewport) -> void:
	app.owned=false
	app._show_home()
	app.home_keepsakes.cancel_backfill()
	await _settle()
	var offer: Button=app.overlay.get_node("HomeFullJourney")
	var screen := Rect2(Vector2.ZERO,Vector2(viewport.size))
	var stage: Control=app.home_stage_view
	stage._zoom(0.8)
	stage._process(0.0)
	_check(stage._reset.is_visible_in_tree(),"Exploring home reveals Reset view while the purchase offer is present")
	_check(offer.visible and screen.encloses(offer.get_global_rect()),"Unowned home shows a bounded Full Journey entry")
	_check(offer.get_global_rect().position.x>viewport.size.x*0.65,"The purchase entry occupies the top-right corner")
	var friends: Button=app.overlay.find_child("HomeFriends",true,false)
	_check(friends.is_visible_in_tree() and screen.encloses(friends.get_global_rect()),"Friends has a visible home navigation entry")
	var solo: Button=app.overlay.find_child("HomeSolo",true,false)
	_check(solo != null and solo.text == "Play Solo" and friends.get_parent() == solo.get_parent(),"Play Solo and Friends are rows of one Home column")
	_check(friends.get_global_rect().size.x >= 48 and friends.get_global_rect().size.y >= 48 and friends.tooltip_text == "Friends" and friends.icon != null and solo.icon != null,"Play Solo and Friends keep their icons and full touch targets")
	_check(absf(solo.size.x-friends.size.x) <= 1.0 and solo.get_global_rect().end.y <= friends.get_global_rect().position.y,"Play Solo sits above Friends, as wide")
	var routes_before: int=app.routed.size()
	_pointer(viewport,friends.get_global_rect().get_center(),true)
	_pointer(viewport,friends.get_global_rect().get_center(),false)
	_check(app.routed.size()==routes_before+1 and app.routed[-1]=="friends","The home Friends click dispatches the existing Friends entry")
	for button: Button in app.overlay.find_children("*","Button",true,false):
		if button==offer or not button.visible: continue
		_check(not offer.get_global_rect().intersects(button.get_global_rect()),"Home purchase entry does not overlap another action")
		_check(screen.encloses(button.get_global_rect()),"Home actions remain entirely visible on a short landscape screen")
	await _reset_beside_offer(app,viewport,screen)
	var inset := Rect2(Vector2(48,18),Vector2(viewport.size)-Vector2(80,42))
	app._apply_safe_area(inset)
	await _settle()
	await _reset_beside_offer(app,viewport,inset)
	app._apply_safe_area(screen)
	await _settle()
	_pointer(viewport,offer.get_global_rect().get_center(),true)
	_pointer(viewport,offer.get_global_rect().get_center(),false)
	await _settle()
	_check(app.mode=="paywall" and app.overlay.find_child("FullJourneyGallery",true,false)!=null,"Actual home tap opens the existing gallery and gated purchase flow")
	app.owned=true
	app._show_home()
	app.home_keepsakes.cancel_backfill()
	await _settle()
	_check(not app.overlay.get_node("HomeFullJourney").visible,"An existing owner is not prompted to buy again")
	var cog_place: Rect2=app.overlay.find_child("HomeSettings",true,false).get_global_rect()
	_check(cog_place.end.x<=480.0,"An owner keeps the Settings cog in the menu panel")
	stage=app.home_stage_view
	stage._zoom(0.8)
	stage._process(0.0)
	var owned_reset_y: float=stage._reset.global_position.y
	app.owned=false
	app._service_home_keepsakes(0.2)
	stage._process(0.0)
	_check(app.overlay.get_node("HomeFullJourney").visible,"A changed access state refreshes the current home entry")
	_check(app.overlay.find_child("HomeSettings",true,false).get_global_rect().is_equal_approx(cog_place),"The cog stays put in the panel when the offer shows")
	# Reset view sits beside Explore, or under the offer where the two would meet.
	_check(stage._reset.global_position.y>=owned_reset_y and not stage._reset.get_global_rect().intersects(app.overlay.get_node("HomeFullJourney").get_global_rect()) and not stage._reset.get_global_rect().intersects(app.overlay.find_child("HomeSettings",true,false).get_global_rect()),"An offer appearing while home is explored leaves Reset view reachable")
	app.owned=true
	app._service_home_keepsakes(0.2)
	stage._process(0.0)
	_check(not app.overlay.get_node("HomeFullJourney").visible,"A confirmed unlock removes the current home prompt")
	_check(app.overlay.find_child("HomeSettings",true,false).get_global_rect().is_equal_approx(cog_place),"The cog stays in the panel after an unlock")
	_check(is_equal_approx(stage._reset.global_position.y,owned_reset_y),"Reset returns to its original place after the offer hides")
	_pointer(viewport,stage._reset.get_global_rect().get_center(),true)
	_pointer(viewport,stage._reset.get_global_rect().get_center(),false)
	_check(is_equal_approx(stage.zoom_target,stage.DEFAULT_SIZE),"Reset view also receives real clicks after an unlock")
	app.owned=false

func _reset_beside_offer(app: Node, viewport: SubViewport, safe: Rect2) -> void:
	var stage: Control=app.home_stage_view
	var offer: Button=app.overlay.get_node("HomeFullJourney")
	stage._zoom(0.8)
	stage._process(0.0)
	var reset: Button=stage._reset
	_check(reset.is_visible_in_tree() and not reset.get_global_rect().intersects(offer.get_global_rect()),"Zoomed home keeps Reset view clear of Full Journey")
	_check(safe.encloses(reset.get_global_rect()) and safe.encloses(offer.get_global_rect()),"Both home actions fit the current safe area")
	_check(not stage._allowed(reset.get_global_rect().get_center()) and not stage._allowed(offer.get_global_rect().get_center()),"Home actions cannot capture scenery gestures")
	var friends: Button=app.overlay.find_child("HomeFriends",true,false)
	_check(safe.encloses(friends.get_global_rect()) and not friends.get_global_rect().intersects(offer.get_global_rect()) and not friends.get_global_rect().intersects(reset.get_global_rect()) and not stage._allowed(friends.get_global_rect().get_center()),"Friends stays in the cutout-safe navigation area and outside home gestures")
	var cog: Button=app.overlay.find_child("HomeSettings",true,false)
	_check(cog != null and safe.encloses(cog.get_global_rect()) and not cog.get_global_rect().intersects(offer.get_global_rect()) and not reset.get_global_rect().intersects(cog.get_global_rect()) and not stage._allowed(cog.get_global_rect().get_center()),"The Settings cog stays clear of the offer and Reset view and outside home gestures")
	_pointer(viewport,reset.get_global_rect().get_center(),true)
	_pointer(viewport,reset.get_global_rect().get_center(),false)
	await _settle()
	stage._process(0.0)
	_check(app.mode=="home" and is_equal_approx(stage.zoom_target,stage.DEFAULT_SIZE) and stage._exploration.pan.is_zero_approx() and not reset.visible,"Actual Reset click resets the camera without opening the purchase screen")


## The keys the picker lists for Play Solo: free chapters first, one line per chapter.
static func _expected_keys() -> Array[String]:
	var items: Array[Dictionary] = []
	for key: String in Chapters.offered_keys():
		if not Chapters.solo_scene(key).is_empty(): items.append(ChapterArt.entry(key))
	var result: Array[String] = []
	for item: Dictionary in WorldPicker.one_per_chapter(ChapterArt.shown_order(items)): result.append(str(item.key))
	return result

func _tap(viewport: SubViewport, control: Control) -> void:
	_pointer(viewport,control.get_global_rect().get_center(),true)
	_pointer(viewport,control.get_global_rect().get_center(),false)

func _picker(app: Node, viewport: SubViewport) -> void:
	app.home_keepsakes._earned.clear()
	for id: String in KeepsakeCatalog.chapter_places(Chapters.FIRST_STEPS):
		app.home_keepsakes._earned[id]={"solo":true,"friend":false}
	for id: String in KeepsakeCatalog.chapter_places(Chapters.RELAY):
		app.home_keepsakes._earned[id]={"solo":false,"friend":true}
	var context := " at "+str(viewport.size)
	app.journey_flow.show_journey()
	await _settle()
	var picker: Control = app.journey_flow.picker
	_check(picker != null and picker.get_script() == WorldPicker and picker.config.mode == "solo","Play Solo uses the world picker"+context)
	_check(picker.state == "worlds" and picker.covers.size() == 2,"It opens on the two volumes"+context)
	var back := _find_button(app.overlay,"Back")
	_check(back != null and Rect2(Vector2.ZERO,Vector2(viewport.size)).encloses(back.get_global_rect()) and not back.has_theme_font_override("font"),"A labelled Back, its weight from the shared theme"+context)
	Driver.contents(picker)
	await _settle()
	_check(await _await_pictures(app.overlay) == 0,"Every shown picture fills in"+context)
	var keys: Array[String] = []
	for row: Control in picker.rows: keys.append(str(row.get_meta("chapter_key")))
	_check(keys == _expected_keys(),"Free chapters come first, then the Lighthouse leads every other Full Journey chapter, one line each"+context)
	for row: Control in picker.rows:
		var key := str(row.get_meta("chapter_key"))
		var premium: bool = _paid(key)
		var locked := premium
		var tick := row.find_child("ChapterDone",true,false) as Control
		var complete: bool = key == Chapters.FIRST_STEPS
		_check((row.find_child("RowLock",true,false) != null) == locked and row.get_meta("full_journey_locked",false) == locked,"Only locked Full Journey lines carry a lock: "+key)
		_check(tick != null and tick.visible == complete,"Only a chapter completed solo shows the tick: "+key)
		var title := row.find_child("Title",true,false) as Label
		_check(title != null and not title.text.is_empty(),"Every line names its chapter: "+key)
		# Opening a line by a tap shows its picture, caption and Play, and starts nothing.
		var head := row.find_child("ChapterLine",true,false) as Button
		picker._scroll.ensure_control_visible(row)
		await _settle()
		var before: int = app.routed.size()
		_tap(viewport,head)
		await _settle()
		await _settle()
		var play := row.find_child("WorldPlay",true,false) as Button
		_check(app.routed.size() == before and play != null and picker.rows[picker.selected] == row,"A tap on a line opens it and nothing starts: "+key+context)
		if play == null: continue
		var art := row.find_child("LevelPicture",true,false) as CanvasItem
		_check((art.self_modulate == ChapterArt.LOCKED_PICTURE_TINT and art.material != null and float(art.material.get_shader_parameter("saturation")) <= 0.35) if locked else (art.self_modulate == Color.WHITE and art.material == null),"Locked art is dimmed and desaturated; free art is untouched: "+key)
		var caption := row.find_child("Caption",true,false) as Label
		# A chapter priced in Fruits says why it is locked, as every locked card does.
		var access := "Full Journey" if Chapters.descriptor(key).premium else Unlocks.reason(key, app._chapter_unlocks(), true) if locked else "Free to play"
		_check(caption.text.begins_with(access),"The caption says free or Full Journey: "+key)
		_check(play.accessibility_name == title.text+(" · "+access if locked else " · Solo") and play.get_meta("completion_variant") == "solo","Play is named and keeps this chapter's solo identity: "+key)
		var at: int = picker.rows.find(row)
		if at > 0: _check(picker._scroll.get_global_rect().grow(1.0).encloses(picker.rows[at-1].get_global_rect()) or picker._scroll.scroll_vertical == 0,"The line above the opened one stays whole in view: "+key+context)
		picker._scroll.ensure_control_visible(row)
		await _settle()
		before = app.routed.size()
		_pointer(viewport,play.get_global_rect().get_center(),true)
		_check(app.routed.size() == before,"A press waits for release: "+key)
		_pointer(viewport,play.get_global_rect().get_center(),false)
		_check(app.routed.size() == before+1 and app.routed[-1] == _route(key),"A real tap on Play opens this chapter solo: "+key+context)
	# A finish that lands while the page is up marks it without redrawing.
	var relay_row: Control = picker.row_for(Chapters.RELAY)
	var title_before: Rect2 = (relay_row.find_child("Title",true,false) as Control).get_global_rect()
	for id: String in KeepsakeCatalog.chapter_places(Chapters.RELAY):
		app.home_keepsakes._earned[id].solo=true
	app._service_home_keepsakes(0.2)
	await _settle()
	for row: Control in picker.rows:
		var key := str(row.get_meta("chapter_key"))
		_check((row.find_child("ChapterDone",true,false) as Control).visible == (key in [Chapters.FIRST_STEPS,Chapters.RELAY]),"A completed backfill updates ticks without reopening the picker: "+key)
	_check((relay_row.find_child("Title",true,false) as Control).get_global_rect().is_equal_approx(title_before),"A tick appearing never reflows its title")
	# Owning the Full Journey removes every locked treatment when the journey redraws.
	app.owned=true
	app.journey_flow.show_journey()
	await _settle()
	picker = app.journey_flow.picker
	Driver.contents(picker)
	await _settle()
	for row: Control in picker.rows:
		var owned_key := str(row.get_meta("chapter_key"))
		if not _paid(owned_key): continue
		var owned_play := Driver.button(picker,owned_key)
		await _settle()
		var owned_art := row.find_child("LevelPicture",true,false) as CanvasItem
		_check(row.find_child("RowLock",true,false) == null and owned_art.self_modulate == Color.WHITE and owned_art.material == null and owned_play.accessibility_name.ends_with(" · Solo"),"An owned Full Journey line has no lock styling: "+owned_key)
	var before_owned: int = app.routed.size()
	Driver.button(picker,Chapters.LIGHTHOUSE).pressed.emit()
	_check(app.routed.size()==before_owned+1 and app.routed[-1]==_route(Chapters.LIGHTHOUSE),"An owned chapter's Play keeps its callback")
	app.owned=false

## A chapter the chain has not reached: its line shows the lock, its opened line
## says which chapter opens it, Play says so too and opens nothing, and the idle
## warm ups leave it alone. Uses the player's real progress: First Steps and
## Relay Isles finished, so the next chapter is open and the one after is not.
func _locked_chain(app: Node, viewport: SubViewport) -> void:
	app.owned = true
	app.real = true
	var unlocks: Dictionary = app._chapter_unlocks()
	var chain := Unlocks.chain()
	var open_key := chain[2]
	var locked_key := chain[3]
	_check(Unlocks.reached(open_key,unlocks) and not Unlocks.reached(locked_key,unlocks),"Two finished chapters open the third and not the fourth")
	app.journey_flow.show_journey()
	await _settle()
	var picker: Control = app.journey_flow.picker
	var play := Driver.button(picker,locked_key)
	await _settle()
	var row: Control = picker.row_for(locked_key)
	var note: Label = row.find_child("Caption",true,false)
	var reason := Unlocks.reason(locked_key,unlocks,true)
	_check(row.find_child("RowLock",true,false) != null and row.get_meta("full_journey_locked",false),"A chapter not reached yet shows a lock")
	_check(note != null and note.text.begins_with(reason) and reason == PlayerCopy.CHAPTER_LOCKED_NOTE % Unlocks.title(open_key),"Its line says which chapter opens it: "+(note.text if note != null else ""))
	_check(reason in str(play.accessibility_name),"Its button names the reason")
	_check(picker.row_for(open_key).find_child("RowLock",true,false) == null,"The next chapter is open")
	picker._scroll.ensure_control_visible(row)
	await _settle()
	var before: int = app.routed.size()
	_tap(viewport,play)
	_check(app.routed.size() == before and not app.toasts.is_empty() and app.toasts[-1] == Unlocks.reason(locked_key,unlocks),"A tap on it opens nothing and says which chapter opens it")
	var warmed: Array[String] = app.journey_flow.openable_chapters()
	_check(not locked_key in warmed and open_key in warmed and app.journey_flow.next_solo_chapter() == open_key,"Idle warm ups take the next open chapter and never a locked one")
	for id: String in KeepsakeCatalog.chapter_places(open_key): app.home_keepsakes._earned[id] = {"solo":true,"friend":false}
	app.journey_flow.refresh_marks()
	await _settle()
	await _settle()
	var redrawn: Control = app.journey_flow.picker
	_check(redrawn != null and redrawn.state == "flora" and redrawn.row_for(locked_key) != null and redrawn.row_for(locked_key).find_child("RowLock",true,false) == null and redrawn.row_for(chain[4]).find_child("RowLock",true,false) != null,"New marks open the next chapter on the open page, and only that one")
	for id: String in KeepsakeCatalog.chapter_places(open_key): app.home_keepsakes._earned.erase(id)
	app.real = false

## The closing "more chapters" line on every flow's picker, Play Solo (Hard chip
## on and off, and a build that sells nothing) and Play with a friend: the last
## item of the list after the chapters, in the caption look, taking no taps,
## scrolling with the list, and whole inside the list and the safe area at its
## end, at each COMING_SOON_SCREENS size.
func _coming_soon(app: Node, viewport: SubViewport) -> void:
	var blank := WorldPickerConfig.new()
	blank.start = WorldPicker.FLORA
	var empty := WorldPicker.new(blank)
	empty.size = Vector2(800,400)
	root.add_child(empty)
	await _settle()
	_check(empty.coming_soon != null and not empty.coming_soon.visible,"A picker with no chapters shows no more chapters line")
	empty.free()
	for screen: Array in COMING_SOON_SCREENS:
		var units: Vector2i = screen[0]
		var inset: Vector4 = screen[1]
		viewport.size = units
		var safe := Rect2(inset.x,inset.y,units.x-inset.x-inset.z,units.y-inset.y-inset.w)
		var context := " at "+str(screen[2])
		SafeArea.simulate(safe if inset != Vector4.ZERO else Rect2())
		app._apply_safe_area(safe)
		for page: Array in [[false,false,"Play Solo"],[true,false,"Play Solo on Hard"],[false,true,"Play Solo with nothing sold"]]:
			app.saves.data.settings.hard_chip = page[0]
			app.free_only = page[1]
			app.journey_flow.show_journey()
			await _settle()
			Driver.contents(app.journey_flow.picker)
			await _settle()
			await _settle()
			await _check_coming_soon(app.journey_flow.picker,safe,str(page[2])+context)
		app.saves.data.settings.hard_chip = false
		app.free_only = false
		var hub := Hub.new()
		hub.set_chapters(app.room_hub_flow.together_chapters())
		viewport.add_child(hub)
		await _settle()
		hub.open_chapter_picker()
		await _settle()
		await _settle()
		await _check_coming_soon(hub._picker,SafeArea.rect(viewport),"Play with a friend"+context)
		hub.queue_free()
		await _settle()
	SafeArea.simulate(Rect2())
	viewport.size = Vector2i(1280,720)
	app._apply_safe_area(Rect2(Vector2.ZERO,Vector2(viewport.size)))
	await _settle()

func _check_coming_soon(picker: Control, bounds: Rect2, context: String) -> void:
	var line: Label = picker.coming_soon if picker != null else null
	_check(line != null and line.visible and line.text == PlayerCopy.CHAPTERS_COMING_SOON,"The chapter list closes with the more chapters line: "+context)
	if line == null: return
	var scroll: ScrollContainer = picker._scroll
	var list: Control = picker.rows[0].get_parent()
	_check(scroll.is_ancestor_of(line) and line.get_parent().get_parent() == list and line.get_parent().get_index() == list.get_child_count()-1,"The line is the list's last item, after the chapters: "+context)
	_check(line.get_theme_font_size("font_size") == 18 and line.get_theme_color("font_color") == Color("9dbeb4") and line.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and line.mouse_filter == Control.MOUSE_FILTER_IGNORE,"The line takes the caption look, centred, and never takes a tap: "+context)
	var bar := scroll.get_v_scroll_bar()
	scroll.scroll_vertical = 0
	await _settle()
	var top := line.get_global_rect()
	scroll.scroll_vertical = int(bar.max_value)
	await _settle()
	var rect := line.get_global_rect()
	var view := scroll.get_global_rect()
	_check(is_equal_approx(top.position.y-rect.position.y,float(scroll.scroll_vertical)),"The line scrolls with the chapters: "+context)
	var last_row := 0.0
	for row: Control in picker.rows: last_row = maxf(last_row,row.get_global_rect().end.y)
	_check(rect.position.y >= last_row+12.0,"The line sits clear below the last chapter (%.1f, ends %.1f): %s" % [rect.position.y,last_row,context])
	_check(view.grow(0.5).encloses(rect) and bounds.grow(0.5).encloses(rect),"At the list's end the whole line shows inside the list and the safe area (%s in %s, %s): %s" % [rect,view,bounds,context])
	var width := line.get_theme_font("font").get_string_size(line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
	_check(line.get_line_count() == 1 and width <= rect.size.x,"The line fits on one line: "+context)
	scroll.scroll_vertical = 0
	await _settle()

extends "res://tests/test_friends_navigation.gd"
## The pop-up (presentation/toast.gd): its queue, Reduce motion, safe area
## and layer, and Friends news through it: no View on Friends, View elsewhere,
## and a View that waits while play is in the way.
const ExpiredGames = preload("res://services/expired_games.gd")
const Toast = preload("res://presentation/toast.gd")
const Copy = preload("res://presentation/player_copy.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const ToastSpot = preload("res://presentation/toast_spot.gd")
const DownloadToast = preload("res://presentation/download_toast.gd")
const StampPage = preload("res://presentation/stamp_book/stamp_page.gd")
## A synthetic friend who sends this player a request.
const ASKER := "QQQQQQQQQQQQQQQQQQQQQQ"
var reduced := false
var requested := false

## A download that never lands, for the bar.
class Coming:
	extends Node
	signal arrived(id: String)
	signal failed(id: String)
	func coming(_id: String) -> bool: return true
	func has_file(_id: String) -> bool: return false
	func progress(_id: String) -> float: return 0.4

class FreshMain:
	extends "res://main.gd"
	func _new_relay_session() -> RefCounted:
		var session := super._new_relay_session()
		session._store = preload("res://tests/test_relay_online.gd").MemoryStore.new()
		return session

func _run() -> void:
	await _component()
	await _spot()
	await _turns()
	await _in_app()
	print("TOAST: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _toast() -> Toast:
	ToastSpot.reset()
	var toast := Toast.new()
	toast.reduced_motion = func() -> bool: return reduced
	root.add_child(toast)
	toast.set_process(false)
	return toast

func _component() -> void:
	var toast := _toast()
	await process_frame
	_check(toast.layer > 50 and toast.layer > 60 and toast.layer < 100,"The pop-up draws above Friends (50) and the room hub (60), under the version badge")
	_check(toast.card.mouse_filter == Control.MOUSE_FILTER_IGNORE and toast.label.mouse_filter == Control.MOUSE_FILTER_IGNORE,"The card lets taps through to the screen under it")
	toast.post("Plain line")
	_check(toast.visible and toast.text == "Plain line" and not toast._action.visible and not toast._icon_disc.visible and toast.label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER,"A plain line keeps today's centred look")
	_check(is_equal_approx(toast.card.size.x,Toast.WIDTH) and is_equal_approx(toast.card.size.y,Toast.HEIGHT) and is_equal_approx(toast.card.position.y,ToastSpot.TOP),"It keeps today's size and spot")
	toast.dismiss()
	var pressed := [0]
	toast.post("New friend request",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 1)
	_check(toast.text == "New friend request" and toast._action.visible and toast._action.text == "View" and toast._icon_disc.visible and toast.label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT,"Friend news gets the icon, left text and its View")
	_check(toast._action.mouse_filter == Control.MOUSE_FILTER_STOP and toast._bar.visible,"Only View takes taps, and the bar shows the time left")
	# A second line waits for the first to leave, then shows after a short pause.
	toast.post("Error line")
	_check(toast.text == "New friend request" and toast.waiting_lines().size() == 1,"A second line waits while the first shows")
	toast._process(Toast.SHOW_SEC + 0.1)
	_check(toast.showing() and toast.text == "New friend request" and toast._fade < 0,"The first fades out before the next shows")
	toast._process(Toast.FADE_SEC * 2.0)
	_check(not toast.showing() and toast.waiting_lines().size() == 1,"Nothing shows in the pause between them")
	ToastSpot.tick(ToastSpot.PAUSE_SEC - 0.1)
	_check(not toast.showing(),"The pause holds the next line back")
	ToastSpot.tick(0.2)
	_check(toast.showing() and toast.text == "Error line" and not toast._action.visible and toast.waiting_lines().is_empty(),"The waiting line shows after the pause")
	toast.post("Error line")
	_check(toast.waiting_lines().is_empty() and toast.text == "Error line","The line showing posted again only starts over")
	# The same line twice while waiting shows once.
	toast.post("Dup line",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 10)
	toast.post("Dup line",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 10)
	_check(toast.waiting_lines().size() == 1,"The same line posted twice while waiting is kept once")
	# No line is dropped, however many wait.
	toast.post("Wait 2")
	toast.post("Wait 3")
	toast.post("Wait 4")
	toast.post("Wait 5")
	_check(toast.waiting_lines().map(func(entry: Dictionary) -> String: return entry.text) == ["Dup line", "Wait 2", "Wait 3", "Wait 4", "Wait 5"],"Every line waits, in the order it came")
	_check(not ToastSpot.is_free(toast.get_viewport()),"The spot is not free while lines wait")
	# A waiting line keeps its View for when it shows.
	toast.drop_actions()
	_check(toast.waiting_lines().size() == 4 and toast.waiting_lines().all(func(entry: Dictionary) -> bool: return entry.action_text.is_empty()),"Dropping action lines keeps the plain waiting lines")
	toast.dismiss()
	_check(toast.waiting_lines().is_empty() and not toast.visible,"Dismiss closes the pop-up and forgets the waiting lines")
	toast.post("Plain line")
	toast.post("Room available",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 100)
	_spin(toast,Toast.SHOW_SEC + Toast.FADE_SEC * 2.0 + ToastSpot.PAUSE_SEC + 0.3)
	_check(toast.text == "Room available" and toast._action.visible,"A View line that waited shows with its View")
	toast._action.pressed.emit()
	_check(not toast.visible and pressed[0] == 100,"View runs its own line's action and closes the pop-up")
	toast.post("New friend request",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 1)
	toast._action.pressed.emit()
	toast._action.pressed.emit()
	_check(pressed[0] == 101 and not toast.visible,"View runs once")
	# A View closes its line; the line behind it shows after the pause.
	toast.post("First",Toast.FRIENDS_ICON,"View",func() -> void: pass)
	toast.post("Behind")
	toast._action.pressed.emit()
	_check(not toast.visible and toast.waiting_lines().size() == 1,"View closes its line and the next waits")
	ToastSpot.tick(ToastSpot.PAUSE_SEC + 0.1)
	_check(toast.text == "Behind","The line behind shows after the pause")
	# The hub takes a plain line for its own notice; the next waiting line follows.
	toast.dismiss()
	toast.post("Room unavailable")
	toast.post("New friend request",Toast.FRIENDS_ICON,"View",func() -> void: pass)
	_check(toast.take_plain() == "Room unavailable" and not toast.showing(),"The hub takes the plain line")
	ToastSpot.tick(ToastSpot.PAUSE_SEC + 0.1)
	_check(toast.showing() and toast.text == "New friend request" and toast._action.visible and toast.take_plain() == "","The waiting View line shows next and is never taken as a plain notice")
	toast.dismiss()
	toast.post("Room available",Toast.FRIENDS_ICON,"View",func() -> void: pass)
	toast.drop_actions()
	_check(not toast.visible,"Dropping action lines closes a View line that shows")
	# Motion: a fade and a draining bar, or neither with Reduce motion.
	reduced = false
	toast.post("Fading",Toast.FRIENDS_ICON)
	_check(toast.visible and toast._root.modulate.a < 0.01 and toast._bar.visible,"Without Reduce motion the pop-up fades in")
	toast._process(Toast.FADE_SEC * 2.0)
	_check(toast._root.modulate.a > 0.99,"The fade in ends")
	toast._process(Toast.SHOW_SEC)
	_check(toast.visible and toast._fade < 0,"It fades out at the end")
	toast._process(Toast.FADE_SEC * 2.0)
	_check(not toast.visible,"The fade out ends hidden")
	reduced = true
	toast.post("Still",Toast.FRIENDS_ICON)
	_check(toast.visible and toast._root.modulate.a > 0.99 and not toast._bar.visible,"With Reduce motion it shows at once without the draining bar")
	var placed := toast.card.position
	toast._process(1.0)
	_check(toast.card.position == placed and not toast._bar.visible,"With Reduce motion nothing moves while it shows")
	toast._process(Toast.SHOW_SEC)
	_check(not toast.visible,"With Reduce motion it goes at once")
	reduced = false
	# A left camera cutout, in the screen's own pixels (as test_cutout_full_bleed does).
	var native := toast.get_viewport().get_screen_transform() * toast.get_viewport().get_visible_rect()
	SafeArea.simulate(Rect2(native.position + Vector2(native.size.x * 0.1, 0), native.size - Vector2(native.size.x * 0.1, 0)))
	toast.post("Under a cutout")
	var safe := SafeArea.rect(toast.get_viewport())
	_check(safe != toast.get_viewport().get_visible_rect() and safe.encloses(toast.card.get_global_rect()) and is_equal_approx(toast.card.position.y,safe.position.y + ToastSpot.TOP) and is_equal_approx(toast.card.get_global_rect().get_center().x,safe.get_center().x),"It keeps inside the safe area under a camera cutout: safe %s card %s" % [safe,toast.card.get_global_rect()])
	SafeArea.simulate(Rect2())
	toast.dismiss()
	toast.post("A long line that wraps ".repeat(8))
	_check(toast.card.size.y > Toast.HEIGHT and toast.label.get_line_count() >= 2,"A long line grows the card instead of spilling out")
	toast.queue_free()
	await process_frame

## Runs the pop-up's own clock for `seconds` in small steps.
func _spin(toast: Toast,seconds: float) -> void:
	for _i in int(ceilf(seconds / 0.05)):
		toast._process(0.05)
		ToastSpot.tick(0.05)

func _in_app() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	var path := "user://toast-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	var app := FreshMain.new()
	app.saves = Save.new(path)
	app.saves.data.settings.haptics = false
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.api.queue_free()
	var api := _api()
	root.remove_child(api)
	app.add_child(api)
	app.api = api
	app.identity_read_state = Main.IdentityReadState.LOADED
	app.identity_data = {"player_id":HOST,"device_token":"synthetic-device-token"}
	app._show_home()
	await process_frame
	_check(app.toast.get_parent() == app and app.toast.layer > 60,"Main's pop-up is its own layer above Friends and the hub")
	# Home: the pop-up is centred in the island beside the menu, clear of everything to tap there.
	app.toast.post("Pick a username to play online.")
	await process_frame
	await process_frame
	var avatar: Rect2 = app.home_menu_view.home_avatar.get_global_rect()
	var card: Rect2 = app.toast.card.get_global_rect()
	_check(avatar.has_area() and not card.intersects(avatar),"On Home the pop-up is clear of the avatar badge: card %s avatar %s" % [card, avatar])
	_on_spot(app, app.toast.card, "Home")
	_clear_of_buttons(app, app.toast.card, "Home")
	app.toast.dismiss()
	await process_frame
	# The duel toasts' New duel with Duels already up goes to the flow's own start.
	var open_duels := OpenDuels.new(app)
	var real_duels: Node = app.duels_flow
	app.duels_flow = open_duels
	app._show_expired_game(ExpiredGames.OTHER_GAVE_UP, {"about": "d".repeat(32)})
	ToastSpot.tick(ToastSpot.PAUSE_SEC + 0.1)
	await process_frame
	_check(app.toast.showing() and app.toast._action.visible, "the give-up is told with its button: '%s' %s" % [app.toast.text, app.toast.showing()])
	app.toast._action.pressed.emit()
	await process_frame
	_check(open_duels.started == 1 and not app.toast.waiting(), "New duel with Duels up starts one: %d, kept %s" % [open_duels.started, app.toast.waiting()])
	# Friends up does not swallow the tap: it closes first.
	var open_friends := OpenFriends.new(app)
	var real_friends: Node = app.friends_flow
	app.friends_flow = open_friends
	app._show_expired_game(ExpiredGames.OTHER_GAVE_UP, {"about": "e".repeat(32)})
	ToastSpot.tick(ToastSpot.PAUSE_SEC + 0.1)
	await process_frame
	app.toast._action.pressed.emit()
	await process_frame
	_check(not open_friends.up and open_duels.started == 2, "New duel over Friends closes it and starts one: friends %s, started %d" % [open_friends.up, open_duels.started])
	app.friends_flow = real_friends
	open_friends.free()
	app.duels_flow = real_duels
	open_duels.free()
	app.toast.dismiss()
	ToastSpot.tick(ToastSpot.PAUSE_SEC + 0.1)
	await process_frame
	app.saves.data.settings.reduced_motion = true
	_check(app.toast._reduced(),"Main's pop-up follows the Reduce motion setting")
	app.saves.data.settings.reduced_motion = false
	# Friends: its lines go to the pop-up, news without View.
	await app._show_friends()
	await process_frame
	_check(app.friends_flow.is_open() and app.toast.layer > app.friends_flow.screen.layer,"The pop-up draws above the open Friends screen")
	app.friends_flow.screen.notice.emit("New friend request",true)
	_check(app.toast.showing() and app.toast.text == "New friend request" and not app.toast._action.visible and app.toast._icon_disc.visible,"On Friends a new request shows without View, since its row is on the page")
	_on_spot(app, app.toast.card, "Friends")
	await process_frame
	await process_frame
	_check(app.toast.card.get_global_rect().grow(0.5).encloses(app.toast.label.get_global_rect()),"On Friends its line sits inside the card: card %s line %s" % [app.toast.card.get_global_rect(),app.toast.label.get_global_rect()])
	app.friends_flow.screen.notice.emit("Friends unavailable",false)
	_check(app.toast.text == "Friends unavailable" and not app.toast._icon_disc.visible and app.toast.waiting_lines().size() == 1 and app.toast.waiting_lines()[0].text == "New friend request","A refused tap says why at once, ahead of the news, which comes back after it")
	app.toast.dismiss()
	app.friends_flow.screen.close()
	await process_frame
	_check(app.mode == "home" and not app.friends_flow.is_open(),"Back on Home")
	# Elsewhere: View opens Friends.
	app.notification_flow._friends_news("New friend request")
	var view_card: Rect2 = app.toast.card.get_global_rect()
	_check(app.toast.showing() and app.toast._action.visible and app.toast._action.text == Copy.FRIENDS_VIEW and app.toast.card.position.y >= ToastSpot.TOP and not view_card.intersects(app.home_menu_view.home_avatar.get_global_rect()),"On Home a request offers View in the usual spot, clear of the avatar")
	app.toast._action.pressed.emit()
	for _i in 4: await process_frame
	_check(app.friends_flow.is_open() and app.mode == "friends","View opens Friends")
	app.friends_flow.screen.close()
	await process_frame
	# In play: View waits quietly and opens Friends after.
	app.notification_flow._friends_news("New friend request")
	app.relay_child = Node3D.new()
	app.toast._action.pressed.emit()
	await process_frame
	app.notification_flow.service_friends()
	await process_frame
	_check(not app.friends_flow.is_open() and not app.toast.showing() and app.toast.waiting(),"View during play waits without a line")
	app.relay_child.free()
	app.relay_child = null
	app.notification_flow.service_friends()
	for _i in 4: await process_frame
	_check(app.friends_flow.is_open(),"Friends opens once play is over")
	app.friends_flow.screen.close()
	await process_frame
	# A View from an older identity does nothing.
	app.notification_flow._friends_news("New friend request")
	app.relay_identity_epoch += 1
	app.toast._action.pressed.emit()
	app.notification_flow.service_friends()
	for _i in 3: await process_frame
	_check(not app.friends_flow.is_open() and not app.toast.waiting(),"A View from before an identity change does nothing")
	# With a room open the news shows as the same pop-up with View, behind any line showing.
	app.toast.dismiss()
	app.relay_child = Node3D.new()
	app.toast.post("First line")
	app.notification_flow._friends_news("Sam sent a friend request")
	_check(app.toast.text == "First line" and app.toast.waiting_lines().size() == 1 and app.toast.waiting_lines()[0].action_text == Copy.FRIENDS_VIEW,"Friends news in a room waits its turn behind the line showing")
	_spin(app.toast,Toast.SHOW_SEC + Toast.FADE_SEC * 2.0 + ToastSpot.PAUSE_SEC + 0.3)
	_check(app.toast.showing() and app.toast.text == "Sam sent a friend request" and app.toast._action.visible,"Then it shows with View in the room")
	app.relay_child.free()
	app.relay_child = null
	# A live request hint on another screen reads the list once and offers View.
	app.toast.dismiss()
	requested = true
	friend_clock = Time.get_ticks_msec() + 600000
	app.friends_client.clock_ms = func() -> int: return friend_clock
	var reads := _friend_reads(api)
	app.live_connection.friends_changed.emit(true)
	app.notification_flow.service_friends()
	for _i in 3: await process_frame
	_check(_friend_reads(api) == reads and not app.toast.showing(),"An early friends hint (a shared room) reads nothing off Friends")
	app.live_connection.friends_changed.emit(false)
	app.notification_flow.service_friends()
	for _i in 4: await process_frame
	app.notification_flow.service_notices()
	_check(_friend_reads(api) == reads + 1 and app.toast.showing() and app.toast.text.ends_with("wants to be friends") and app.toast._action.visible,"A request hint off Friends reads the list once, names the friend and offers View")
	app.live_connection.friends_changed.emit(false)
	app.notification_flow.service_friends()
	for _i in 3: await process_frame
	_check(_friend_reads(api) == reads + 1,"A second hint waits for the list's own floor")
	await _screens(app)
	var screen: Viewport = app.get_viewport()
	_check(ToastSpot.free_part(screen) == Callable(app._home_island_area), "Main gives the spot its free part")
	app.queue_free()
	await process_frame
	_check(ToastSpot.free_part(screen).is_null(), "A freed Main lets the spot's free part go")
	viewport.queue_free()
	await process_frame
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)

## The Duels flow while its screen is up, recording the toast button's taps.
class OpenDuels extends "res://presentation/duels/duels_flow.gd":
	var started := 0
	func is_open() -> bool: return true
	func start_new() -> void: started += 1

## The Friends flow while its screen is up.
class OpenFriends extends "res://presentation/friends_flow.gd":
	var up := true
	func is_open() -> bool: return up
	func close() -> void: up = false

func _friend_reads(api: FakeApi) -> int:
	return api.calls.filter(func(call: Dictionary) -> bool: return call.path == "/v1/friends" and call.method == HTTPClient.METHOD_GET).size()

func _server(request: Dictionary, api: FakeApi) -> Dictionary:
	if request.path == "/v1/friends" and requested:
		return _ok({"schema_version":1,"friend_code":request.owner,"refresh_after_seconds":30,"shared_room":null,"friends":[{"player_id":ASKER,"request_id":"R".repeat(22),"status":"incoming","online":false,"join_available":false,"expires_after_seconds":0}]})
	return super._server(request,api)

## Centred in the room the spot gives, its top edge TOP under the safe top.
func _on_spot(app: Node, card: Control, place: String) -> void:
	var space := ToastSpot.room(card.get_viewport())
	var safe := SafeArea.rect(card.get_viewport())
	var rect := card.get_global_rect()
	_check(absf(rect.get_center().x - space.get_center().x) <= 1.0 and is_equal_approx(rect.position.y, safe.position.y + ToastSpot.TOP) and safe.encloses(rect), "%s: the pop-up is on the spot: card %s room %s safe %s (%s)" % [place, rect, space, safe, app.mode])
	var island: Rect2 = app._home_island_area()
	_check(island.has_area() == (app.mode == "home") and (not island.has_area() or (island.position.x >= 480.0 and island.encloses(rect))), "%s: only Home keeps it off its menu: %s in %s" % [place, rect, island])

func _clear_of_buttons(screen: Node, card: Control, place: String) -> void:
	var rect := card.get_global_rect()
	var covered: Array[String] = []
	for button: Node in screen.find_children("*", "BaseButton", true, false):
		if card.is_ancestor_of(button) or not button.is_visible_in_tree() or button.name.begins_with("Toast"): continue
		if rect.intersects((button as Control).get_global_rect()): covered.append("%s %s '%s' in %s" % [button.name, (button as Control).get_global_rect(), button.get("text"), button.get_parent().get_path()])
	_check(covered.is_empty(), "%s: the card %s covers no button: %s" % [place, rect, covered])

func _bar_up(parent: Node) -> DownloadToast:
	var downloads := Coming.new()
	parent.add_child(downloads)
	var bar := DownloadToast.new()
	bar.wait = func() -> void: pass
	parent.add_child(bar)
	bar.follow("Getting this level's music", "music", "Hide", downloads)
	return bar

## Every page, a narrow and a wide phone, a cutout, and both cards up at once.
func _screens(app: Node) -> void:
	app.toast.dismiss()
	app._show_home()
	for _i in 3: await process_frame
	var viewport: Viewport = app.get_viewport()
	var window: Variant = viewport.size
	app.toast.post("A line that stays up while the pages change")
	var bar := _bar_up(app)
	for _i in 3: await process_frame
	var pages: Array = [
		["Home", func() -> void: app._show_home()],
		["Settings", func() -> void: app.settings_flow.show_settings()],
		["the room hub", func() -> void: app.room_hub_flow.show_rooms()],
		["Friends", func() -> void: app._show_friends()],
		["Home again", func() -> void:
			app.friends_flow.screen.close()
			app._show_home()]]
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		viewport.size = size
		for cut: bool in [false, true]:
			if cut:
				var native := viewport.get_screen_transform() * viewport.get_visible_rect()
				SafeArea.simulate(Rect2(native.position + Vector2(native.size.x * 0.08, 0), native.size * Vector2(0.92, 0.95)))
			for page: Array in pages:
				page[1].call()
				SafeArea.poll(self)
				for _i in 4: await process_frame
				var place := "%s %s cut %s" % [page[0], size, cut]
				_on_spot(app, app.toast.card, place)
				_check(not bar.on_spot() and not bar.card.is_visible_in_tree() and ToastSpot.waiting(bar.card).size() == 1, "%s: the bar waits its turn, never a second card" % place)
			SafeArea.simulate(Rect2())
			SafeArea.poll(self)
	viewport.size = window
	for _i in 4: await process_frame
	# Nothing is placed while nothing changes.
	for _i in 20: await process_frame
	var placed := ToastSpot.placements
	for _i in 20: await process_frame
	_check(ToastSpot.placements == placed, "Idle frames place nothing: %d more" % (ToastSpot.placements - placed))
	app.toast.dismiss()
	ToastSpot.tick(ToastSpot.PAUSE_SEC + 0.1)
	for _i in 2: await process_frame
	_check(bar.on_spot() and bar.card.is_visible_in_tree(), "After the pause the bar has the spot")
	_on_spot(app, bar.card, "the bar on Home")
	_clear_of_buttons(app, bar.card, "the bar on Home")
	bar.close()
	placed = ToastSpot.placements
	app._show_home()
	for _i in 4: await process_frame
	_check(ToastSpot.placements == placed, "With nothing up, a page change places nothing")
	bar.queue_free()

## The spot by itself: freed or empty free parts, very narrow screens, no safe area, a level.
func _spot() -> void:
	var owner := Node.new()
	var gone := Callable(owner, "get_child_count")
	owner.free()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var toast := Toast.new()
	viewport.add_child(toast)
	toast.set_process(false)
	for part: Callable in [Callable(), gone, func() -> Variant: return null, func() -> Rect2: return Rect2(), func() -> Rect2: return Rect2(1200, 0, 80, 720)]:
		ToastSpot.set_free_part(viewport, part)
		toast.dismiss()
		toast.post("Still on screen")
		_check(is_equal_approx(toast.card.get_global_rect().get_center().x, 640.0) and toast.card.position.y == ToastSpot.TOP, "A free part that is freed, empty or a sliver leaves the whole screen: %s" % toast.card.get_global_rect())
	ToastSpot.set_free_part(viewport, Callable())
	for size: Vector2i in [Vector2i(640, 360), Vector2i(400, 225)]:
		viewport.size = size
		toast.dismiss()
		toast.post("Sam wants to play", Toast.FRIENDS_ICON, "Yes", func() -> void: pass, Callable(), func() -> void: pass, "No")
		for _i in 3: await process_frame
		var screen := Rect2(Vector2.ZERO, Vector2(size))
		_check(screen.encloses(toast._yes.get_global_rect()) and screen.encloses(toast._no.get_global_rect()), "On a %s screen both buttons can be tapped: %s %s" % [size, toast._yes.get_global_rect(), toast._no.get_global_rect()])
	viewport.size = Vector2i(1280, 720)
	toast.dismiss()
	# A second screen has a spot and a queue of its own.
	var other := SubViewport.new()
	root.add_child(other)
	var there := Toast.new()
	other.add_child(there)
	there.set_process(false)
	toast.post("News here")
	there.say("Refused there")
	_check(toast.showing() and there.showing() and toast.waiting_lines().is_empty() and there.waiting_lines().is_empty(), "Each screen holds its own card")
	other.free()
	# A newer answer to a tap takes the older one's place for good; the news still comes back.
	toast.dismiss()
	toast.post("News here")
	toast.say("First refusal")
	toast.say("Second refusal")
	_check(toast.text == "Second refusal" and toast.waiting_lines().map(func(entry: Dictionary) -> String: return entry.text) == ["News here"], "Only the news waits behind the newer refusal: %s" % [toast.waiting_lines()])
	# A purchase result is never dropped: interrupted or still waiting, it comes back.
	toast.dismiss()
	toast.say("Paid, not unlocked", true)
	toast.say("Third refusal")
	toast.say("Fourth refusal")
	_check(toast.text == "Fourth refusal" and toast.waiting_lines().map(func(entry: Dictionary) -> String: return entry.text) == ["Paid, not unlocked"], "A kept result waits behind newer refusals: %s" % [toast.waiting_lines()])
	toast.say("Second result", true)
	_check(toast.text == "Second result" and toast.waiting_lines().map(func(entry: Dictionary) -> String: return entry.text) == ["Paid, not unlocked"], "and behind a newer result, while the refusal goes: %s" % [toast.waiting_lines()])
	toast.free()
	# A level: its turn buttons and timer stay clear, both cards up.
	var key := "conservatory@2"
	var level: Node = load(Registry.solo_scene(key)).instantiate()
	viewport.add_child(level)
	for _i in 4: await process_frame
	ToastSpot.reset()
	var bar := _bar_up(viewport)
	for _i in 3: await process_frame
	_check(bar.on_spot(), "On a level the bar is up during a download")
	_clear_of_buttons(level, bar.card, "A level's bar")
	var line := Toast.new()
	viewport.add_child(line)
	line.post("Sam sent a friend request", Toast.FRIENDS_ICON, "View", func() -> void: pass)
	_check(not line.showing() and bar.card.is_visible_in_tree(), "The bar slides out before the line shows")
	for _i in 3000:
		if line.showing(): break
		await process_frame
	for _i in 3: await process_frame
	_check(line.showing() and not bar.on_spot() and not bar.card.is_visible_in_tree(), "Only the line is up")
	_clear_of_buttons(level, line.card, "A level's line")
	var ready_panel: Control = level.find_child("RoomActionsPanel", true, false)
	_check(line.card.global_position.y >= ready_panel.get_global_rect().end.y, "On a level it sits under the ready panel and its Record button: %s %s" % [line.card.get_global_rect(), ready_panel.get_global_rect()])
	ready_panel.hide()
	for _i in 2: await process_frame
	_check(line.card.global_position.y == ToastSpot.TOP, "With the panel gone it goes back up to the spot")
	viewport.queue_free()
	await process_frame
	await process_frame

func _pause_out() -> void:
	ToastSpot.tick(ToastSpot.PAUSE_SEC + 0.1)

## One card at a time: the download bar, refusals and the redo note take their turns.
func _turns() -> void:
	ToastSpot.reset()
	var toast := Toast.new()
	toast.reduced_motion = func() -> bool: return true
	root.add_child(toast)
	toast.set_process(false)
	var bar := _bar_up(root)
	bar.reduced_motion = true
	for _i in 2: await process_frame
	_check(bar.on_spot() and bar.card.is_visible_in_tree(), "Alone, the download bar has the spot")
	var spot_top := bar.card.global_position.y
	toast.post("Sam sent a friend request", Toast.FRIENDS_ICON)
	_check(not bar.card.is_visible_in_tree() and not toast.showing(), "The bar goes first")
	ToastSpot.tick(ToastSpot.SLIDE_SEC + 0.1)
	_check(toast.showing() and not bar.on_spot() and toast.card.position.y == spot_top, "Then the line has its turn in the same spot")
	bar.progress_of = func(_id: String) -> float: return 0.75
	bar._process(0.1)
	toast.dismiss()
	_check(not bar.card.is_visible_in_tree(), "The short pause comes first")
	_pause_out()
	_check(bar.on_spot() and bar.card.is_visible_in_tree() and is_equal_approx(bar.progress(), 0.75), "The bar comes back with its real progress")
	# A refusal is ahead of everything waiting, and what it interrupts comes back.
	toast.post("First news")
	ToastSpot.tick(ToastSpot.SLIDE_SEC + 0.1)
	toast.post("Second news")
	toast.say("You are offline")
	_check(toast.text == "You are offline" and toast.showing(), "A refused tap shows its reason at once")
	toast.say("Still updating")
	_check(toast.text == "Still updating" and toast.waiting_lines().map(func(e: Dictionary) -> String: return e.text) == ["First news", "Second news"], "A newer reason takes the older one's place; the news waits")
	toast.dismiss()
	_pause_out()
	_check(bar.on_spot(), "With nothing else the bar is back")
	toast.say("You are offline")
	_check(toast.showing() and not bar.card.is_visible_in_tree(), "A refusal does not wait for the bar to slide")
	# Finished, or sent to the background, while it was away: it does not come back.
	bar.close()
	toast.dismiss()
	_pause_out()
	_check(not bar.showing() and not ToastSpot.holds(bar.card) and toast.waiting_lines().is_empty(), "A download that ended does not come back")
	bar = _bar_up(root)
	bar.reduced_motion = true
	bar.button.pressed.emit()
	_check(not bar.showing(), "Sent to the background, it goes")
	# The redo note (any card) waits for the spot and its own time starts there.
	_pause_out()
	toast.post("Sam sent a friend request")
	var note := PanelContainer.new()
	note.visible = false
	root.add_child(note)
	var shown := [0]
	ToastSpot.ask({"card": note, "rank": ToastSpot.NORMAL, "fit": Callable(), "show": func() -> void:
		note.visible = true
		shown[0] += 1, "hide": func(_urgent: bool) -> bool:
		note.visible = false
		return true})
	_check(shown[0] == 0 and not note.visible, "The note waits while a line has the spot")
	toast.dismiss()
	_pause_out()
	_check(shown[0] == 1 and note.visible and not toast.showing(), "Then it has its turn")
	toast.post("Behind the note")
	_check(not toast.showing(), "A line waits for the note")
	note.free()
	_pause_out()
	_check(toast.showing() and toast.text == "Behind the note", "A card that is freed gives up the spot")
	# A card that slides: up and off, then back.
	toast.dismiss()
	_pause_out()
	bar = _bar_up(root)
	for _i in 2: await process_frame
	toast.post("Slide over")
	for _i in 60:
		if not bar.card.is_visible_in_tree(): break
		await process_frame
	_check(not bar.card.is_visible_in_tree() and bar.offset.y < 0.0, "The bar slides up and out")
	# The stamp book has its stamps right under the spot: the bar waits while it is open, a line still shows, and the
	# bar comes back once the book has closed.
	toast.dismiss()
	_pause_out()
	_check(bar.on_spot(), "The bar is back on its spot")
	var book := StampPage.new(null, [], Callable())
	root.add_child(book)
	for _i in 3: await process_frame
	_check(not bar.on_spot() and bar.showing(), "With the stamp book open the bar steps aside")
	_pause_out()
	_check(not bar.on_spot(), "and stays away")
	toast.post("Saved")
	_check(toast.showing(), "A line still shows over the book")
	toast.dismiss()
	_pause_out()
	_check(not bar.on_spot(), "and brings no bar back after it")
	book.queue_free()
	for _i in 3: await process_frame
	_pause_out()
	_check(bar.on_spot(), "The bar is back once the book has closed")
	bar.close()
	bar.queue_free()
	toast.queue_free()
	await process_frame
	ToastSpot.reset()

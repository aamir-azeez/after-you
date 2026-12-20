extends "res://tests/test_friends_navigation.gd"
## The pop-up (presentation/toast.gd): its queue, Reduce motion, safe area
## and layer, and Friends news through it: no View on Friends, View elsewhere,
## and a View that waits while play is in the way.
const Toast = preload("res://presentation/toast.gd")
const Copy = preload("res://presentation/player_copy.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
## A synthetic friend who sends this player a request.
const ASKER := "QQQQQQQQQQQQQQQQQQQQQQ"
var reduced := false
var requested := false

class FreshMain:
	extends "res://main.gd"
	func _new_relay_session() -> RefCounted:
		var session := super._new_relay_session()
		session._store = preload("res://tests/test_relay_online.gd").MemoryStore.new()
		return session

func _run() -> void:
	await _component()
	await _in_app()
	print("TOAST: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _toast() -> Toast:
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
	_check(is_equal_approx(toast.card.size.x,Toast.WIDTH) and is_equal_approx(toast.card.size.y,Toast.HEIGHT) and is_equal_approx(toast.card.position.y,Toast.TOP),"It keeps today's size and spot")
	toast.dismiss()
	var pressed := [0]
	toast.post("New friend request",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 1)
	_check(toast.text == "New friend request" and toast._action.visible and toast._action.text == "View" and toast._icon_disc.visible and toast.label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT,"Friend news gets the icon, left text and its View")
	_check(toast._action.mouse_filter == Control.MOUSE_FILTER_STOP and toast._bar.visible,"Only View takes taps, and the bar shows the time left")
	# A second line waits for the first to leave, then shows after a short pause.
	toast.post("Error line")
	_check(toast.text == "New friend request" and toast._queue.size() == 1,"A second line waits while the first shows")
	toast._process(Toast.SHOW_SEC + 0.1)
	_check(toast.showing() and toast.text == "New friend request" and toast._fade < 0,"The first fades out before the next shows")
	toast._process(Toast.FADE_SEC * 2.0)
	_check(not toast.showing() and toast._queue.size() == 1,"Nothing shows in the pause between them")
	toast._process(Toast.PAUSE_SEC - 0.1)
	_check(not toast.showing(),"The pause holds the next line back")
	toast._process(0.2)
	_check(toast.showing() and toast.text == "Error line" and not toast._action.visible and toast._queue.is_empty(),"The waiting line shows after the pause")
	toast.post("Error line")
	_check(toast._queue.is_empty() and toast.text == "Error line","The line showing posted again only starts over")
	# The same line twice while waiting shows once.
	toast.post("Dup line",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 10)
	toast.post("Dup line",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 10)
	_check(toast._queue.size() == 1,"The same line posted twice while waiting is kept once")
	# The cap holds and drops the oldest.
	toast.post("Wait 2")
	toast.post("Wait 3")
	toast.post("Wait 4")
	_check(toast._queue.size() == Toast.QUEUE_MAX and toast._queue[0].text == "Wait 2" and toast._queue[-1].text == "Wait 4","At most QUEUE_MAX wait and the oldest extra is dropped")
	# A waiting line keeps its View for when it shows.
	toast.drop_actions()
	_check(toast._queue.size() == Toast.QUEUE_MAX and toast._queue.all(func(entry: Dictionary) -> bool: return entry.action_text.is_empty()),"Dropping action lines keeps the plain waiting lines")
	toast.dismiss()
	_check(toast._queue.is_empty() and not toast.visible,"Dismiss closes the pop-up and forgets the waiting lines")
	toast.post("Plain line")
	toast.post("Room available",Toast.FRIENDS_ICON,"View",func() -> void: pressed[0] += 100)
	_spin(toast,Toast.SHOW_SEC + Toast.FADE_SEC * 2.0 + Toast.PAUSE_SEC + 0.3)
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
	_check(not toast.visible and toast._queue.size() == 1,"View closes its line and the next waits")
	toast._process(Toast.PAUSE_SEC + 0.1)
	_check(toast.text == "Behind","The line behind shows after the pause")
	# The hub takes a plain line for its own notice; the next waiting line follows.
	toast.dismiss()
	toast.post("Room unavailable")
	toast.post("New friend request",Toast.FRIENDS_ICON,"View",func() -> void: pass)
	_check(toast.take_plain() == "Room unavailable" and not toast.showing(),"The hub takes the plain line")
	toast._process(Toast.PAUSE_SEC + 0.1)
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
	# Header row and safe area.
	toast.in_header = func() -> bool: return true
	toast.post("New friend request",Toast.FRIENDS_ICON)
	_check(is_equal_approx(toast.card.position.y,Toast.HEADER_TOP) and toast.card.size.x <= Toast.HEADER_WIDTH,"With a header row it sits in that row")
	await process_frame
	await process_frame
	_check(toast.card.get_global_rect().grow(0.5).encloses(toast.label.get_global_rect()) and toast.card.get_global_rect().grow(0.5).encloses(toast._icon_disc.get_global_rect()),"Its icon and line sit inside the card in the header row: card %s line %s" % [toast.card.get_global_rect(),toast.label.get_global_rect()])
	toast.in_header = Callable()
	# A left camera cutout, in the screen's own pixels (as test_cutout_full_bleed does).
	var native := toast.get_viewport().get_screen_transform() * toast.get_viewport().get_visible_rect()
	SafeArea.simulate(Rect2(native.position + Vector2(native.size.x * 0.1, 0), native.size - Vector2(native.size.x * 0.1, 0)))
	toast._place()
	var safe := SafeArea.rect(toast.get_viewport())
	_check(safe != toast.get_viewport().get_visible_rect() and safe.encloses(toast.card.get_global_rect()) and is_equal_approx(toast.card.position.y,safe.position.y + Toast.TOP) and is_equal_approx(toast.card.get_global_rect().get_center().x,safe.get_center().x),"It keeps inside the safe area under a camera cutout: safe %s card %s" % [safe,toast.card.get_global_rect()])
	SafeArea.simulate(Rect2())
	toast.dismiss()
	toast.post("A long line that wraps ".repeat(8))
	_check(toast.card.size.y > Toast.HEIGHT and toast.label.get_line_count() >= 2,"A long line grows the card instead of spilling out")
	toast.queue_free()
	await process_frame

## Runs the pop-up's own clock for `seconds` in small steps.
func _spin(toast: Toast,seconds: float) -> void:
	for _i in int(ceilf(seconds / 0.05)): toast._process(0.05)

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
	# Home: a pop-up sits below the avatar badge, never over it (the Home avatar's rect).
	app.toast.post("Pick a username to play online.")
	await process_frame
	await process_frame
	var avatar: Rect2 = app.home_menu_view.home_avatar.get_global_rect()
	var card: Rect2 = app.toast.card.get_global_rect()
	_check(avatar.has_area() and not card.intersects(avatar) and card.position.y >= avatar.end.y,"On Home the pop-up sits below the avatar badge: card %s avatar %s" % [card, avatar])
	app.toast.dismiss()
	await process_frame
	app.saves.data.settings.reduced_motion = true
	_check(app.toast._reduced(),"Main's pop-up follows the Reduce motion setting")
	app.saves.data.settings.reduced_motion = false
	# Friends: its lines go to the pop-up, in the header row, news without View.
	await app._show_friends()
	await process_frame
	_check(app.friends_flow.is_open() and app.toast.layer > app.friends_flow.screen.layer,"The pop-up draws above the open Friends screen")
	app.friends_flow.screen.notice.emit("New friend request",true)
	_check(app.toast.showing() and app.toast.text == "New friend request" and not app.toast._action.visible and app.toast._icon_disc.visible,"On Friends a new request shows without View, since its row is on the page")
	_check(is_equal_approx(app.toast.card.position.y,Toast.HEADER_TOP),"On Friends it sits in the header row")
	await process_frame
	await process_frame
	_check(app.toast.card.get_global_rect().grow(0.5).encloses(app.toast.label.get_global_rect()),"On Friends its line sits inside the card: card %s line %s" % [app.toast.card.get_global_rect(),app.toast.label.get_global_rect()])
	app.friends_flow.screen.notice.emit("Friends unavailable",false)
	_check(app.toast.text == "New friend request" and app.toast._queue.size() == 1 and not app.toast._queue[0].icon,"A Friends error waits behind the news and keeps the plain look")
	app.toast.dismiss()
	app.friends_flow.screen.close()
	await process_frame
	_check(app.mode == "home" and not app.friends_flow.is_open(),"Back on Home")
	# Elsewhere: View opens Friends.
	app.notification_flow._friends_news("New friend request")
	var view_card: Rect2 = app.toast.card.get_global_rect()
	_check(app.toast.showing() and app.toast._action.visible and app.toast._action.text == Copy.FRIENDS_VIEW and app.toast.card.position.y >= Toast.TOP and not view_card.intersects(app.home_menu_view.home_avatar.get_global_rect()),"On Home a request offers View in the usual spot, clear of the avatar")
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
	_check(app.toast.text == "First line" and app.toast._queue.size() == 1 and app.toast._queue[0].action_text == Copy.FRIENDS_VIEW,"Friends news in a room waits its turn behind the line showing")
	_spin(app.toast,Toast.SHOW_SEC + Toast.FADE_SEC * 2.0 + Toast.PAUSE_SEC + 0.3)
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
	app.queue_free()
	await process_frame
	viewport.queue_free()
	await process_frame
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)

func _friend_reads(api: FakeApi) -> int:
	return api.calls.filter(func(call: Dictionary) -> bool: return call.path == "/v1/friends" and call.method == HTTPClient.METHOD_GET).size()

func _server(request: Dictionary, api: FakeApi) -> Dictionary:
	if request.path == "/v1/friends" and requested:
		return _ok({"schema_version":1,"friend_code":request.owner,"refresh_after_seconds":30,"shared_room":null,"friends":[{"player_id":ASKER,"request_id":"R".repeat(22),"status":"incoming","online":false,"join_available":false,"expires_after_seconds":0}]})
	return super._server(request,api)

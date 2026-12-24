extends SceneTree
## The one gate in front of every online button (services/online_gate.gd, drawn by
## presentation/offline_hold.gd, cards from presentation/platform_games_flow.gd):
## - not signed in to the platform (the rule on, not exempt): online buttons stay in place, greyed,
##   and a tap opens the Sign in card; signing in lights them up with no restart; a button that works
##   offline (Friends) greys only for this reason;
## - offline: the same greyed look, and a tap says to check the connection (no card);
## - the GitHub APK: the same look, and a tap opens the Google Play card, with no sign-in;
## - a write refused 403 platform_required opens the same card;
## - exempt (testers, the reviewer): never greyed.
const Gate = preload("res://services/online_gate.gd")
const Connectivity = preload("res://services/connectivity.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Flow = preload("res://presentation/platform_games_flow.gd")

class FakeSettings extends Node:
	signal closed
	func refresh() -> void: pass

## Just what the flow's cards need from Main.
class FakeHost extends Node:
	var ui := Control.new()
	var mode := "home"
	var settings_flow := FakeSettings.new()
	var toasts: Array = []
	func _init() -> void:
		ui.name = "UI"
		ui.size = Vector2(1280, 720)
		add_child(ui)
		add_child(settings_flow)
	func _toast(text: String) -> void: toasts.append(text)
	func _news(text: String) -> void: toasts.append(text)
	func _report(report: Callable, text: String) -> void:
		if report.is_valid(): report.call(text)
		else: toasts.append(text)

class FakeProvider extends RefCounted:
	func available() -> bool: return true

## The platform service as the gate and the flow read it.
class FakePlatform extends Node:
	signal changed
	var provider := FakeProvider.new()
	var required := false
	var has_provider_ := true
	var link := false
	var sign_ins := 0
	var refused := 0
	var sign_in_code := ""
	func platform_required() -> bool: return required
	func linked() -> bool: return link
	func has_provider() -> bool: return has_provider_
	func signed_in() -> bool: return link
	func waiting_for_choice() -> bool: return false
	func display_name() -> String: return "Play Games"
	func platform_gate() -> String: return "pass" if link or not required else "sign_in"
	func server_refused() -> void: refused += 1
	func sign_in_now() -> void:
		sign_ins += 1
		link = true
		changed.emit()

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _button(parent: Node, hold: int, said: Array = []) -> Button:
	var button := Button.new()
	button.size = Vector2(200, 60)
	parent.add_child(button)
	var say := func(text: String) -> void: said.append(text)
	match hold:
		0: OfflineHold.hold_online(button, say)
		1: OfflineHold.hold_platform(button, say)
		2: OfflineHold.hold(button, say)
	return button

func _tap(button: Button) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = Vector2(100, 30)
		button.gui_input.emit(event)
	for _frame in range(3): await process_frame

func _modal(host: Node, name: String) -> Node:
	return host.ui.get_node_or_null(name)

func _grey(button: Button) -> bool:
	return button.disabled and OfflineHold.held(button) and button.is_visible_in_tree()

func _run() -> void:
	var online := Connectivity.new()
	Connectivity.use_shared(online)
	var gate := Gate.new()
	gate.channel = func() -> String: return "play"
	Gate.use_shared(gate)
	var host := FakeHost.new()
	root.add_child(host)
	var platform := FakePlatform.new()
	host.add_child(platform)
	var flow: Node = Flow.new(host)
	flow.service = platform
	host.add_child(flow)
	# What Flow.attach does.
	gate.bind(platform, flow.show_card)

	var said: Array = []
	var play := _button(host, 0, said)
	var duels := _button(host, 0)
	var apk := _button(host, 0)
	var rule_card := _button(host, 0)
	var friends := _button(host, 1)
	var offline_only := _button(host, 2)
	var solo := Button.new()
	solo.size = Vector2(200, 60)
	host.add_child(solo)
	_check(not play.disabled and not friends.disabled and not offline_only.disabled and gate.reason() == Gate.OPEN, "The rule off and online: every button works")

	# Not signed in: greyed in place, and a tap asks to sign in.
	platform.required = true
	platform.changed.emit()
	_check(gate.reason() == Gate.SIGN_IN, "The rule on and no link: the reason is the sign-in")
	for button: Button in [play, duels, friends]: _check(_grey(button), "Not signed in, %s is greyed and stays where it is" % button.text)
	_check(not offline_only.disabled and not solo.disabled, "A button for offline use and Solo are left alone")
	await _tap(play)
	var card := _modal(host, "PlatformSignInModal")
	_check(card != null and platform.sign_ins == 0, "A tap on a greyed button opens the Sign in card, and signs in nothing yet")
	if card != null:
		card.find_child("ModalConfirm", true, false).pressed.emit()
		for _frame in range(5): await process_frame
	_check(platform.sign_ins == 1 and platform.link, "Sign in starts the platform sign-in")
	for button: Button in [play, duels, friends]: _check(not button.disabled and not OfflineHold.held(button), "After signing in %s lights up, no restart" % button.text)

	# The server turned a write down (403 platform_required): the same card.
	platform.link = false
	platform.changed.emit()
	_check(_grey(duels), "Unlinked again, the buttons grey again")
	flow.server_refused()
	for _frame in range(3): await process_frame
	var refusal := _modal(host, "PlatformSignInModal")
	_check(platform.refused == 1 and refusal != null, "A refused write checks the rule again and opens the same card")
	if refusal != null:
		refusal.find_child("ModalCancel", true, false).pressed.emit()
		for _frame in range(5): await process_frame
	_check(platform.sign_ins == 1 and _grey(duels), "Not now leaves the buttons greyed")

	# Offline: the same look, the connection message, no card.
	online.force(false)
	_check(gate.reason() == Gate.OFFLINE and _grey(duels) and _grey(offline_only) and _grey(friends), "Offline every held button is greyed")
	await _tap(rule_card)
	_check(_modal(host, "PlatformSignInModal") == null and host.toasts.is_empty(), "Offline a tap opens no sign-in card")
	var offline_said: Array = []
	var offline_tap := _button(host, 0, offline_said)
	await _tap(offline_tap)
	_check(offline_said == [PlayerCopy.OFFLINE_NEEDS_CONNECTION], "Offline a tap says to check the connection")
	online.force(true)
	_check(_grey(duels) and not offline_only.disabled, "Back online only the platform rule is left")

	# The GitHub APK: the same look, and the Google Play card instead of a sign-in.
	gate.channel = func() -> String: return "github"
	platform.changed.emit()
	_check(gate.reason() == Gate.STORE and _grey(apk), "In the GitHub APK the reason is the store version")
	var signins_before := platform.sign_ins
	await _tap(apk)
	var store := _modal(host, "PlatformStoreModal")
	_check(store != null and platform.sign_ins == signins_before and _modal(host, "PlatformSignInModal") == null, "A tap in the APK says online play needs the Google Play version, with no sign-in")
	_check(store != null and store.find_child("ModalConfirm", true, false).text == PlayerCopy.PLATFORM_GAMES_STORE_OK, "The card has one OK")
	if store != null:
		store.find_child("ModalConfirm", true, false).pressed.emit()
		for _frame in range(5): await process_frame
	_check(_grey(apk), "and the buttons stay greyed")

	# A desktop or test build with no platform provider, on a server that requires one: the same
	# look and card as the APK, never a sign-in (it could not succeed here).
	gate.channel = func() -> String: return "dev"
	platform.has_provider_ = false
	platform.required = true
	platform.changed.emit()
	# A tap gap separates two taps on one button (OfflineHold), so the second one waits it out.
	await create_timer(OfflineHold.TAP_GAP_MS / 1000.0 + 0.1).timeout
	signins_before = platform.sign_ins
	_check(gate.reason() == Gate.STORE and _grey(apk), "A build with no platform provider is greyed when the server requires one")
	await _tap(apk)
	_check(_modal(host, "PlatformStoreModal") != null and platform.sign_ins == signins_before and _modal(host, "PlatformSignInModal") == null, "Its tap says to get the app from a store, with no sign-in")
	var desk := _modal(host, "PlatformStoreModal")
	if desk != null:
		desk.find_child("ModalConfirm", true, false).pressed.emit()
		for _frame in range(5): await process_frame
	# With the provider back, the same build signs in as before.
	platform.has_provider_ = true
	platform.changed.emit()
	_check(gate.reason() == Gate.SIGN_IN, "With a platform provider the rule asks to sign in, as before")

	# Exempt (a tester, the reviewer): the rule never applies, so nothing greys.
	gate.channel = func() -> String: return "play"
	platform.required = false
	platform.changed.emit()
	_check(gate.reason() == Gate.OPEN and not duels.disabled and not friends.disabled, "An exempt player is never greyed")

	Connectivity.use_shared(null)
	Gate.use_shared(null)
	host.queue_free()
	await process_frame
	print("ONLINE GATE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

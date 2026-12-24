extends SceneTree
## What a failed save left only in memory is written when the app goes away (services/waiting_saves.gd), in every scene:
## the test has no Main, as while a solo level is open.
const WaitingSaves = preload("res://services/waiting_saves.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")

const SERVER := "https://pollen.example.test"
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	WaitingSaves.ensure(self)
	WaitingSaves.ensure(self)
	await process_frame
	WaitingSaves.ensure(self)
	await process_frame
	var keepers := root.get_children().filter(func(node: Node) -> bool: return node.get_script() == WaitingSaves)
	_check(keepers.size() == 1 and keepers[0].name == WaitingSaves.NODE_NAME, "One node under the root, however often it is asked for")
	var keeper: Node = keepers[0]
	_case("leaves the screen", func() -> void: root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED))
	_case("is closed", func() -> void: root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST))
	_case("quits by itself", func() -> void: root.remove_child(keeper))
	for node: Node in keepers: node.free()
	PollenWallet.use_shared(null)
	print("WAITING SAVES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _case(what: String, leave: Callable) -> void:
	var good := "user://waiting-saves-%d.json" % Time.get_ticks_usec()
	var store: RefCounted = PollenWallet.new(good)
	PollenWallet.use_shared(store)
	store.set_enabled(SERVER, ME, true)
	store.path = "user://missing-folder-%d/wallet.json" % Time.get_ticks_usec()
	store.queue_claim(SERVER, ME, ROOM, "a".repeat(64))
	_check(store.unsaved(), "The claim's save failed")
	store.path = good
	leave.call()
	_check(not store.unsaved() and PollenWallet.new(good).claims(SERVER, ME).size() == 1, "When the app %s the claim is written, and a restart still has it" % what)
	for file: String in DirAccess.get_files_at("user://"):
		if file.begins_with(good.get_file()): DirAccess.remove_absolute("user://" + file)

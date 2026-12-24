extends SceneTree
## Deleting the account clears the app's Saved Games (services/platform_games/platform_games.gd,
## erase_backups): every slot (progress, room history, shared replays, duel runs, photos) is
## deleted, the slots still to clear are written down first so a failure or a signed-out phone
## finishes at the next sign-in, a repeat or crossed call changes nothing, the phone writes no
## Saved Games until a new identity exists, and the native provider asks for the delete with the
## plugin's own words. Fake provider and account; every file is the test's own.
const Service = preload("res://services/platform_games/platform_games.gd")
const GamesProvider = preload("res://services/platform_games/games_provider.gd")
const NativeProvider = preload("res://services/platform_games/native_games_provider.gd")
const SaveBundle = preload("res://services/platform_games/cloud_save_bundle.gd")
const ReplayBundle = preload("res://services/platform_games/cloud_replay_bundle.gd")
const CloudSync = preload("res://services/platform_games/cloud_save_sync.gd")

const OWNER := "PPPPPPPPPPPPPPPPPPPPPP"
const NEWER := "NNNNNNNNNNNNNNNNNNNNNN"
const KEY_A := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const KEY_B := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

class FakeProvider extends "res://services/platform_games/games_provider.gd":
	var deleted: Array = []
	var answers: Dictionary = {}
	var opens := 0
	var up := true
	## The account signed in on the platform itself, whatever the game last heard.
	var platform_key := KEY_A
	## Runs while a delete is in flight (an account switch in the middle of a slot).
	var during: Callable = Callable()
	func kind() -> String: return PLAY_GAMES
	func available() -> bool: return up
	func authenticate(_interactive: bool) -> Dictionary: return {"ok": true, "signed_in": true, "player_key": platform_key}
	func snapshot_open(_name: String) -> Dictionary:
		opens += 1
		return {"ok": false, "code": "failed"}
	func snapshot_delete(name: String) -> Dictionary:
		await Engine.get_main_loop().process_frame
		if during.is_valid(): during.call()
		var answer: Dictionary = answers.get(name, {"ok": true})
		if answer.ok: deleted.append(name)
		return answer.duplicate()

## Keeps slots like the platform does (an open makes the slot) and holds an open back until `gate`.
class SlowProvider extends FakeProvider:
	signal gate
	var slots := {}
	var open_name := ""
	func snapshot_open(name: String) -> Dictionary:
		opens += 1
		await gate
		open_name = name
		if not slots.has(name): slots[name] = PackedByteArray()
		return {"ok": true, "handle": "1", "data": slots[name]}
	func snapshot_commit(_handle: String, bytes: PackedByteArray, _description: String) -> Dictionary:
		slots[open_name] = bytes
		return {"ok": true}
	func snapshot_discard(_handle: String) -> Dictionary: return {"ok": true}
	func snapshot_delete(name: String) -> Dictionary:
		slots.erase(name)
		return await super(name)

class Progress extends RefCounted:
	func ready() -> bool: return true
	func at_home() -> bool: return true
	func stamp() -> String: return "one"
	func collect() -> Dictionary:
		var bundle: Dictionary = SaveBundle.empty()
		bundle.completed["first-light"] = true
		return bundle
	func apply(_merged: Dictionary) -> bool: return true

class FakeAccount extends RefCounted:
	var identity := "ready"
	var player := OWNER
	func api() -> Node: return null
	func identity_state() -> String: return identity
	func player_id() -> String: return player
	func cloud_sources() -> RefCounted: return null

class FakeNative extends Object:
	signal games_result(request_id: String, operation: String, payload_json: String)
	signal games_error(request_id: String, operation: String, code: String)
	signal games_account_changed(payload_json: String)
	var calls: Array = []
	var reply := "ok"
	func games_available() -> bool: return true
	func games_snapshot_delete(name: String, request_id: String) -> void:
		calls.append(name)
		if reply == "ok": games_result.emit.call_deferred(request_id, "snapshot_delete", JSON.stringify({"deleted": true}))
		elif reply == "wrong": games_result.emit.call_deferred(request_id, "snapshot_delete", JSON.stringify({"deleted": false}))
		else: games_error.emit.call_deferred(request_id, "snapshot_delete", "Some platform text")

var checks := 0
var failures := 0
var _dir := ""

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _all_slots() -> Array:
	var names: Array = range(SaveBundle.OVERFLOW_SLOTS + 1).map(SaveBundle.slot_name)
	for index: int in ReplayBundle.SLOTS: names.append(ReplayBundle.slot_name(index))
	return names

func _service(provider: RefCounted, account: RefCounted, name: String, signed_in: bool = true, key: String = KEY_A) -> Node:
	var service: Node = Service.new()
	service.configure(provider, _dir.path_join(name + ".json"))
	root.add_child(service)
	service.attach(account)
	if signed_in:
		service.sign_in = Service.SignIn.SIGNED_IN
		service._player_key = key
	return service

func _sign_in_as(service: Node, key: String) -> void:
	service.sign_in = Service.SignIn.SIGNED_IN
	service._player_key = key

func _left(service: Node) -> Array:
	return service.state.cloud(Service.ERASE_KEY, {}).get("left", [])

func _run() -> void:
	_dir = "user://erase-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_dir)
	await _every_slot()
	await _backup_still_running()
	await _failures_and_retry()
	await _signed_out_then_back()
	await _crossed_calls()
	await _hold_and_lift_cases()
	await _other_account_is_never_touched()
	await _unavailable_provider_and_failed_write()
	await _native()
	for name: String in DirAccess.get_files_at(_dir): DirAccess.remove_absolute(_dir.path_join(name))
	DirAccess.remove_absolute(_dir)
	print("PLATFORM GAMES ERASE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _every_slot() -> void:
	var provider := FakeProvider.new()
	var service := _service(provider, FakeAccount.new(), "all")
	await service.erase_backups(OWNER)
	var expected := _all_slots()
	_check(expected.size() == 17 and provider.deleted == expected, "All seventeen slots are deleted: progress and its six overflow slots, six history, four photo")
	_check(provider.opens == 0, "Nothing is read or rewritten on the way")
	_check(service.erase_pending() and _left(service).is_empty(), "The marker stays, with nothing left to clear")
	_check(not service._cloud_allowed(), "No Saved Games are written after the deletion")
	var again := Service.new()
	again.configure(FakeProvider.new(), _dir.path_join("all.json"))
	_check(again.erase_pending(), "The marker survives a restart")
	again.free()
	service.queue_free()

## One slot fails and the rest still go; a network or sign-in code stops the round. A repeat
## clears only what is left.
## A backup the platform is slow to answer when the account goes, and still under way once the wait is over: nothing is
## cleared behind it, it writes nothing back, and the next sign-in clears the slots.
func _backup_still_running() -> void:
	var provider := SlowProvider.new()
	provider.slots[SaveBundle.SLOT] = PackedByteArray()
	var service := _service(provider, FakeAccount.new(), "running")
	service.erase_wait_ms = 0
	service.cloud.set_sources(Progress.new())
	service.cloud.run()
	await process_frame
	_check(service.cloud.busy and provider.opens == 1, "The backup waits on the platform")
	await service.erase_backups(OWNER)
	_check(provider.deleted.is_empty() and _left(service) == _all_slots(), "No slot is cleared while a backup could still write it")
	provider.gate.emit()
	while service.cloud.busy: await process_frame
	_check(provider.slots[SaveBundle.SLOT].is_empty() and service.cloud.last_code == "held" and not service.cloud.due(), "The running backup stops without writing")
	await service._run_erase()
	_check(provider.slots.is_empty() and provider.deleted == _all_slots() and _left(service).is_empty(), "The next go clears every slot, and none comes back")
	service.free()

func _failures_and_retry() -> void:
	var provider := FakeProvider.new()
	var service := _service(provider, FakeAccount.new(), "fail")
	provider.answers[ReplayBundle.slot_name(2)] = {"ok": false, "code": "failed"}
	await service.erase_backups(OWNER)
	_check(provider.deleted.size() == _all_slots().size() - 1 and _left(service) == [ReplayBundle.slot_name(2)], "A slot that fails stays on the list and the others go")
	provider.answers[ReplayBundle.slot_name(2)] = {"ok": true}
	provider.deleted.clear()
	await service.erase_backups(OWNER)
	_check(provider.deleted == [ReplayBundle.slot_name(2)] and _left(service).is_empty(), "The repeat deletes only the slot that was left")
	var offline := FakeProvider.new()
	var phone := _service(offline, FakeAccount.new(), "offline")
	offline.answers[CloudSync.SLOT] = {"ok": false, "code": "offline"}
	await phone.erase_backups(OWNER)
	_check(offline.deleted.is_empty() and _left(phone).size() == _all_slots().size(), "Offline stops the round at once and keeps every slot")
	service.queue_free()
	phone.queue_free()

## Signed out at deletion: the list is written, nothing is asked, and the next sign-in finishes it
## (_after_sign_in starts with _resume_erase).
func _signed_out_then_back() -> void:
	var provider := FakeProvider.new()
	var service := _service(provider, FakeAccount.new(), "out", false)
	# The account linked to the deleted friend code is the one whose slots go, whoever signs in first.
	service.state.remember_link("play_games", KEY_A, OWNER)
	await service.erase_backups(OWNER)
	_check(provider.deleted.is_empty() and _left(service).size() == _all_slots().size() and not service._cloud_allowed(), "Signed out: nothing is asked and nothing is written")
	_sign_in_as(service, KEY_A)
	await service._resume_erase()
	_check(provider.deleted == _all_slots() and _left(service).is_empty(), "The next sign-in deletes every slot")
	service.queue_free()

## A second tap or a retry while the first still runs deletes each slot once.
func _crossed_calls() -> void:
	var provider := FakeProvider.new()
	var service := _service(provider, FakeAccount.new(), "crossed")
	service.erase_backups(OWNER)
	service.erase_backups(OWNER)
	service._resume_erase()
	for _frame in range(40): await process_frame
	_check(provider.deleted == _all_slots(), "Crossed calls delete every slot exactly once")
	service.queue_free()
	var desktop := Service.new()
	root.add_child(desktop)
	await desktop.erase_backups(OWNER)
	_check(not desktop.erase_pending(), "A phone with no platform games does nothing")
	var bad := _service(FakeProvider.new(), FakeAccount.new(), "bad-owner")
	await bad.erase_backups("short")
	_check(not bad.erase_pending(), "An id that is not a player id starts nothing")
	desktop.queue_free()
	bad.queue_free()

## Saved Games stay off until an identity other than the deleted one is ready.
func _hold_and_lift_cases() -> void:
	var account := FakeAccount.new()
	var service := _service(FakeProvider.new(), account, "hold")
	service.state.set_cloud({Service.ERASE_KEY: {"owner": OWNER, "left": []}})
	await service._resume_erase()
	_check(service.erase_pending(), "The same player id keeps the hold")
	account.identity = "missing"
	await service._resume_erase()
	_check(service.erase_pending(), "No identity keeps the hold")
	account.identity = "ready"
	account.player = NEWER
	await service._resume_erase()
	_check(not service.erase_pending(), "A new identity lifts it")
	service.queue_free()

## A01: an unfinished erase for account A never deletes anything on account B, whether B signs in
## first, switches in the middle of a slot, or the marker comes from an older build with no account.
func _other_account_is_never_touched() -> void:
	var provider := FakeProvider.new()
	var service := _service(provider, FakeAccount.new(), "other", false)
	service.state.remember_link("play_games", KEY_A, OWNER)
	await service.erase_backups(OWNER)
	var told: Array = []
	service.notice.connect(func(text: String) -> void: told.append(text))
	_sign_in_as(service, KEY_B)
	await service._resume_erase()
	_check(provider.deleted.is_empty() and _left(service).size() == _all_slots().size(), "Another account signing in deletes nothing and the marker keeps every slot")
	_check(told.size() == 1 and "different" in told[0], "and a toast says why: %s" % [told])
	await service._resume_erase()
	_check(told.size() == 1, "The toast is told once a sign-in")
	_check(service.state.cloud(Service.ERASE_KEY).get("player_key") == KEY_A, "The marker still names account A")
	_sign_in_as(service, KEY_A)
	await service._resume_erase()
	_check(provider.deleted == _all_slots() and _left(service).is_empty(), "Account A signing back in finishes its own work")
	service.queue_free()
	# B switches in while a slot is being deleted: that slot is not counted and nothing more goes.
	var racing := FakeProvider.new()
	var phone := _service(racing, FakeAccount.new(), "racing")
	racing.during = func() -> void:
		_sign_in_as(phone, KEY_B)
	await phone.erase_backups(OWNER)
	_check(racing.deleted.size() == 1 and _left(phone).size() == _all_slots().size(), "A switch during a slot stops the round and counts nothing as done")
	phone.queue_free()
	# The platform changed accounts and the game has not heard (Android says nothing): nothing goes from B.
	var unheard := FakeProvider.new()
	unheard.platform_key = KEY_B
	var unaware := _service(unheard, FakeAccount.new(), "unheard")
	await unaware.erase_backups(OWNER)
	_check(unheard.deleted.is_empty() and _left(unaware) == _all_slots(), "An account switch the game never heard of deletes nothing")
	unheard.platform_key = KEY_A
	await unaware._run_erase()
	_check(unheard.deleted == _all_slots(), "and the work goes on once the marked account is back")
	unaware.queue_free()
	# A marker from an older build names no account: nothing is deleted, and a new identity drops it.
	var legacy_provider := FakeProvider.new()
	var legacy := _service(legacy_provider, FakeAccount.new(), "legacy")
	legacy.state.set_cloud({Service.ERASE_KEY: {"owner": OWNER, "left": _all_slots()}})
	await legacy._resume_erase()
	_check(legacy_provider.deleted.is_empty() and legacy.erase_pending(), "An older marker with no account deletes nothing")
	var account: RefCounted = legacy._account
	account.player = NEWER
	await legacy._resume_erase()
	_check(legacy_provider.deleted.is_empty() and not legacy.erase_pending(), "and is dropped once a new identity is in place, still deleting nothing")
	legacy.queue_free()
	# Signed in as B on a phone whose marker names A, with a new friend code: B's own saves are not held back.
	var held := _service(FakeProvider.new(), FakeAccount.new(), "held", false)
	held.state.remember_link("play_games", KEY_A, OWNER)
	await held.erase_backups(OWNER)
	_sign_in_as(held, KEY_B)
	_check(held.erase_blocks_cloud(), "The same friend code still holds every account back")
	held._account.player = NEWER
	_check(not held.erase_blocks_cloud(), "A new friend code lets another account's saves go on")
	_sign_in_as(held, KEY_A)
	_check(held.erase_blocks_cloud(), "while the marked account stays held until its slots are gone")
	held.queue_free()

## A04: the marker is written whatever the provider's state, and a marker that cannot be saved is reported.
func _unavailable_provider_and_failed_write() -> void:
	var down := FakeProvider.new()
	down.up = false
	var service := _service(down, FakeAccount.new(), "down", false)
	var written: bool = await service.erase_backups(OWNER)
	_check(written and service.erase_pending() and _left(service).size() == _all_slots().size() and down.deleted.is_empty(), "A provider that is not available still gets its marker")
	_check(service.state.cloud(Service.ERASE_KEY).get("player_key") == "", "and with no known account it deletes nothing later")
	var restart := Service.new()
	restart.configure(FakeProvider.new(), _dir.path_join("down.json"))
	_check(restart.erase_pending(), "The marker is in the file for the next launch")
	restart.free()
	service.queue_free()
	var unwritable := FakeProvider.new()
	var broken := _service(unwritable, FakeAccount.new(), "broken")
	broken.state.path = _dir.path_join("no-such-folder/state.json")
	var ok: bool = await broken.erase_backups(OWNER)
	_check(not ok and unwritable.deleted.is_empty(), "A marker that cannot be written is reported and nothing is deleted without it")
	broken.queue_free()

func _native() -> void:
	var native := FakeNative.new()
	var provider := NativeProvider.new(native, GamesProvider.PLAY_GAMES, self)
	var answer: Dictionary = await provider.snapshot_delete(CloudSync.SLOT)
	_check(answer.get("ok", false) and native.calls == [CloudSync.SLOT], "The plugin is asked once with the slot name")
	native.reply = "wrong"
	answer = await provider.snapshot_delete(CloudSync.SLOT)
	_check(not answer.get("ok", true) and answer.get("code") == "failed", "An answer that is not deleted: true is a failure")
	native.reply = "error"
	answer = await provider.snapshot_delete(CloudSync.SLOT)
	_check(not answer.get("ok", true) and answer.get("code") == "failed", "Platform text never reaches the game")
	native.free()

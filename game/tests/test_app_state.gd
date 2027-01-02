extends SceneTree

const Driver = preload("res://tests/world_picker_driver.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const Storage = preload("res://services/local_save.gd")
const Typed = preload("res://services/typed_values.gd")
const Purchases = preload("res://services/purchases.gd")
const Main = preload("res://tests/unlocked_main.gd")
const RecoveryDetails = preload("res://services/recovery_details.gd")
const FakeApi = preload("res://tests/fake_rooms_api.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const WrongTypes = preload("res://tests/wrong_types.gd")
const TEST_SAVED_PLAYER := "SSSSSSSSSSSSSSSSSSSSSS"
const TEST_RECOVERY_PLAYER := "RRRRRRRRRRRRRRRRRRRRRR"
const TEST_DEVICE_TOKEN := "DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"
const TEST_RECOVERY_CODE := "CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC"

class TestSecrets:
	extends Node
	signal completed(id: String, operation: String, payload: Dictionary)
	signal failed(id: String, operation: String, code: String)
	var read_response: Dictionary={"ok":false}
	var pending_read_response: Dictionary={"ok":true,"payload":{"found":false,"value":null}}
	var calls: Array=[]
	var writes: Array=[]
	var values: Dictionary={}
	var fail_write_names: Array=[]
	var fail_remove := false
	func is_available() -> bool:
		return true
	func get_secret(name: String) -> String:
		var id := "read-"+str(calls.size())
		calls.append({"operation":"get","name":name})
		_finish_read.call_deferred(id,(pending_read_response if name=="recovery_pending" else read_response).duplicate(true))
		return id
	func _finish_read(id: String, response: Dictionary) -> void:
		if response.get("ok",false):
			completed.emit(id,"get",response.payload)
		else:
			failed.emit(id,"get","secure_storage_unavailable")
	func put_secret(name: String, value: String) -> String:
		var id := "write-"+str(calls.size())
		calls.append({"operation":"put","name":name})
		if name in fail_write_names:
			_finish_error.call_deferred(id,"put")
			return id
		writes.append({"name":name,"value":value})
		values[name]=value
		_finish_write.call_deferred(id)
		return id
	func _finish_write(id: String) -> void:
		completed.emit(id,"put",{"stored":true})
	func remove_secret(name: String) -> String:
		var id := "remove-"+str(calls.size())
		calls.append({"operation":"remove","name":name})
		if fail_remove:
			_finish_error.call_deferred(id,"remove")
		else:
			values.erase(name)
			_finish_remove.call_deferred(id)
		return id
	func _finish_remove(id: String) -> void:
		completed.emit(id,"remove",{"removed":true})
	func _finish_error(id: String, operation: String) -> void:
		failed.emit(id,operation,"secure_storage_unavailable")

class DelayedHostingApi:
	extends Node
	var player_id := "hosting-player"
	var device_token := "synthetic-hosting-token"
	var busy := false
	var during_request: Callable
	func configured() -> bool:
		return true
	func request_json(_method: int, _path: String, _body: Dictionary={}, _still: Callable = Callable()) -> Dictionary:
		busy=true
		if during_request.is_valid():
			during_request.call()
		await get_tree().process_frame
		busy=false
		return {"ok":true,"data":{"status":"verified","full_journey":true}}

class StoreProbe:
	extends Node
	var active := false
	var buys: Array = []
	var restores := 0
	func is_available() -> bool: return false
	func has_entitlement() -> bool: return active
	func purchase(offering: String, package_id: String) -> String:
		buys.append([offering, package_id])
		return "test-buy"
	func restore() -> String:
		restores += 1
		return "test-restore"

var checks := 0
var failures := 0
var paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_save_generations()
	_test_store_offers()
	_test_mute_switch_migration()
	await _test_identity_and_entitlement()
	for path: String in paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path+suffix):
				DirAccess.remove_absolute(path+suffix)
	await create_timer(0.15).timeout
	print("AFTER YOU APP STATE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures>0 else 0)

func _temporary_path() -> String:
	var path := "user://state-test-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	paths.append(path)
	return path

func _write(path: String, data: Variant) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(data if data is String else JSON.stringify(data))
	file.close()

func _test_save_generations() -> void:
	var path := _temporary_path()
	var store := Storage.new(path)
	store.load_data()
	_check(store.fresh and store.data.settings.assistance and not store.read_only and Storage.NEW_PLAYER_SETTINGS.assistance == false,"Missing save starts with complete defaults and is marked fresh for the new player settings")
	var quiet: Dictionary = store.data.settings.duplicate(true)
	quiet.photo_prompts=false
	_check(store.update_values({"settings":quiet}),"A settings change persisted")
	var still: Dictionary = quiet.duplicate(true)
	still.haptics=false
	_check(store.update_values({"settings":still}),"A second change persisted")
	var restored := Storage.new(path)
	restored.load_data()
	_check(not restored.data.settings.haptics and restored.data.generation==2,"Current save reloads settings and generation")
	_write(path,"{ interrupted")
	restored.load_data()
	_check(restored.loaded_from==path+".backup" and not restored.data.settings.photo_prompts and restored.data.settings.haptics,"Corrupted primary recovers valid previous generation")
	var good_backup := FileAccess.get_file_as_string(path+".backup")
	_check(restored.flush(),"Recovered backup can become a new valid primary")
	_check(FileAccess.get_file_as_string(path+".backup")==good_backup,"A flush over a corrupted primary never copies it over the good backup")
	var next := restored.data.duplicate(true)
	next.generation+=1
	next["pending_turn"]={"idempotency_key":"kept-after-crash"}
	_write(path+".tmp",next)
	restored.load_data()
	_check(restored.loaded_from==path+".tmp" and restored.data.pending_turn.idempotency_key=="kept-after-crash","Fully written interrupted replacement preserves newest pending submission")
	_check(restored.flush(),"The newest interrupted generation becomes the primary")
	var whole := FileAccess.get_file_as_string(path)
	# A write cut off while its new copy was written leaves half a copy beside the whole save.
	_write(path+".tmp","{\"version\":1,\"gen")
	restored.load_data()
	_check(restored.loaded_from==path and restored.last_error.is_empty() and restored.data.pending_turn.idempotency_key=="kept-after-crash","A half-written copy beside a whole save is skipped for the save")
	_check(restored.flush() and FileAccess.get_file_as_string(path+".backup")==whole and not FileAccess.file_exists(path+".tmp"),"The next flush copies the whole save to the backup and leaves no copy beside it")
	var future := {"version":99,"private_future_data":"do-not-overwrite"}
	_write(path,future)
	restored.load_data()
	_check(restored.read_only and not restored.flush(),"Future save version cannot be downgraded")
	_check(FileAccess.get_file_as_string(path)==JSON.stringify(future),"Future save bytes remain intact")
	var old_path := _temporary_path()
	_write(old_path,{"version":1,"settings":{"photo_prompts":false},"attempts":{},"completed":{},"room":{}})
	var old := Storage.new(old_path)
	old.load_data()
	_check(not old.data.settings.photo_prompts and old.data.settings.assistance,"Older partial settings gain defaults without losing preferences")
	var unavailable := Storage.new("user://missing-test-parent-"+Crypto.new().generate_random_bytes(8).hex_encode()+"/journey.json")
	_check(not unavailable.update_values({"settings":quiet}),"Unwritable save reports failure")
	_check(unavailable.data.settings.photo_prompts,"Failed transaction rolls back in-memory commitment")
	_test_failed_flush_leaves_no_tmp()
	_test_save_field_types()

## The old Sound and Music switches became sliders: a switch that was off leaves its sliders at 0,
## the old keys are dropped, and the result is saved.
func _test_mute_switch_migration() -> void:
	var cases := {
		"sound off": [{"sound": false}, [0.0, 0.0, 0.0]],
		"music off": [{"music": false}, [0.0, 1.0, 1.0]],
		"both off": [{"sound": false, "music": false}, [0.0, 0.0, 0.0]],
		"sound on": [{"sound": true, "music": true}, [1.0, 1.0, 1.0]],
		"sound off, levels kept elsewhere": [{"sound": true, "music": false, "sound_volume": 0.4}, [0.0, 0.4, 1.0]],
	}
	for name: String in cases:
		var path := _temporary_path()
		var settings: Dictionary = cases[name][0].duplicate()
		_write(path,{"version":1,"settings_migration":1,"settings":settings,"attempts":{},"completed":{},"room":{}})
		var store := Storage.new(path)
		store.load_data()
		_check(store.settle_settings(),"%s: the first start of this build folds the switches" % name)
		var levels: Array = cases[name][1]
		var got := [float(store.data.settings.music_volume),float(store.data.settings.sound_volume),float(store.data.settings.ambience_volume)]
		_check(is_equal_approx(got[0],levels[0]) and is_equal_approx(got[1],levels[1]) and is_equal_approx(got[2],levels[2]),"%s: the sliders read %s" % [name,got])
		_check(not store.data.settings.has("sound") and not store.data.settings.has("music") and store.data[Storage.SETTINGS_MIGRATION_KEY]==Storage.SETTINGS_MIGRATION,"%s: the old keys are gone and the save is marked" % name)
		var again := Storage.new(path)
		again.load_data()
		_check(not again.data.settings.has("sound") and not again.data.settings.has("music") and is_equal_approx(float(again.data.settings.music_volume),levels[0]) and not again.settle_settings(),"%s: it was written once and does not run again" % name)
	# An older save with no migration mark gets both changes, in order.
	var unmarked := _temporary_path()
	_write(unmarked,{"version":1,"settings":{"sound":false},"attempts":{},"completed":{},"room":{}})
	var first := Storage.new(unmarked)
	first.load_data()
	_check(first.settle_settings() and not first.data.settings.assistance and is_equal_approx(float(first.data.settings.sound_volume),0.0),"An unmarked save gets the older change and the fold")
	# A new install has no switches and nothing to fold.
	var fresh := Storage.new(_temporary_path())
	fresh.load_data()
	_check(fresh.fresh and fresh.settle_settings() and is_equal_approx(float(fresh.data.settings.music_volume),1.0) and not fresh.data.settings.has("sound"),"A new install starts with full sliders and no old keys")

func _test_failed_flush_leaves_no_tmp() -> void:
	var path := _temporary_path()
	var store := Storage.new(path)
	store.load_data()
	var quiet: Dictionary = store.data.settings.duplicate(true)
	quiet.photo_prompts=false
	_check(store.update_values({"settings":quiet}),"The first generation saves")
	var still: Dictionary = quiet.duplicate(true)
	still.haptics=false
	# A directory where the backup belongs makes the backup copy fail after
	# the new generation was already written to the tmp file.
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(path+".backup"))
	_check(not store.update_values({"settings":still}),"A flush whose backup copy fails reports failure")
	_check(not FileAccess.file_exists(path+".tmp"),"A failed flush removes its tmp generation")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".backup"))
	var reopened := Storage.new(path)
	reopened.load_data()
	_check(reopened.loaded_from==path and reopened.data.settings.haptics,"The refused change does not apply after a restart")

func _test_save_field_types() -> void:
	for value: Variant in [0, 7, 1.0, -3, 9007199254740991.0]:
		_check(Typed.whole_number(value), "A whole number: %s" % [value])
	for value: Variant in [1.5, INF, NAN, "1", [1], {}, null, true]:
		_check(not Typed.whole_number(value), "Not a whole number: %s" % [value])
	# [a, b, expected]: Godot's == where it can compare the two kinds, else false.
	for row: Array in [
		[1, 1, true], [1, 1.0, true], [1, 2, false], [1, "1", false], [1, true, false], [1, null, false], [1, [1], false], [1, {"a": 1}, false],
		["1", "1", true], ["1", &"1", true], ["1", "2", false], ["1", 1.0, false], ["1", [1], false], ["1", null, false],
		[true, true, true], [true, false, false], [true, 1, false], [true, "true", false],
		[null, null, true], [null, {}, false], [null, PackedByteArray([1]), false],
		[[1], [1], true], [[1], [1.0], false], [[1], ["1"], false], [[1], {"a": 1}, false],
		[{"a": 1}, {"a": 1}, true], [{"a": 1}, {"a": "1"}, false],
		[PackedByteArray([1]), PackedByteArray([1]), true], [PackedByteArray([1]), [1], false],
	]:
		_check(Typed.equal(row[0], row[1]) == row[2] and Typed.equal(row[1], row[0]) == row[2], "equal(%s, %s) is %s" % row)
	for row: Array in [[{"a": 3.0}, {"a": 3}, true], [[1], [1.0], true], [{"a": 1}, "a", false], [[1], {"a": 1}, false], [null, null, true], ["x", &"x", true]]:
		_check(Typed.same(row[0], row[1]) == row[2], "same(%s, %s) is %s" % row)
	_check(Typed.as_int(4.0) == 4 and Typed.as_int(-2) == -2 and Typed.as_int("4", -1) == -1 and Typed.as_int([4], -1) == -1 and Typed.as_int(4.5, -1) == -1 and Typed.as_int(INF, -1) == -1, "as_int reads only whole numbers")
	_check(Typed.as_dict({"a": 1}) == {"a": 1} and Typed.as_dict([1]).is_empty() and Typed.as_dict("x").is_empty(), "as_dict reads only dictionaries")
	_check(Typed.valid_id("Ab-_0123456789abcdefgh"), "valid_id reads a 22 character server id")
	for value: Variant in ["Ab-_0123456789abcdefg", "Ab-_0123456789abcdefgh\n", "Ab-_0123456789abcdefg\n", "Ab-_0123456789abcdef/h", "Ab-_0123456789abcdef=h", "", 22, null, ["Ab-_0123456789abcdefgh"]]:
		_check(not Typed.valid_id(value), "valid_id refuses %s" % [JSON.stringify(value)])
	_check(Typed.as_int(float(1 << 52)) == 1 << 52 and Typed.as_int(1e300, -1) == -1 and Typed.as_int(-1e300, -1) == -1 and RoomsApi.json_int(1e300) == -1 and RoomsApi.json_int(1e300, 7) == 7, "as_int and json_int read no number past 2^53")
	for value: Variant in [0, 0.0, 7, 7.0]:
		_check(Typed.valid_generation(value), "A save generation: %s" % [value])
	for value: Variant in [-1, 1.5, INF, "2", [1], {}, null]:
		_check(not Typed.valid_generation(value), "Not a save generation: %s" % [value])
	var path := _temporary_path()
	var store := Storage.new(path)
	var good := {"version":1,"generation":3,"settings":{"photo_prompts":false},"attempts":{},"completed":{},"room":{}}
	_write(path+".backup",good)
	for odd: Dictionary in [{"version":1,"generation":[1]}, {"version":1,"generation":{}}, {"version":1,"generation":-1}, {"version":[2]}, {"version":{}}, {"version":true}]:
		var bytes := JSON.stringify(odd)
		_write(path,bytes)
		store.load_data()
		_check(store.loaded_from==path+".backup" and not store.data.settings.photo_prompts and not store.read_only,"A primary with odd version or generation types is skipped for the backup: %s" % [bytes])
		_check(FileAccess.get_file_as_string(path)==bytes,"Loading leaves the odd primary unchanged: %s" % [bytes])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".backup"))
	_write(path,JSON.stringify({"version":1,"generation":[1]}))
	store.load_data()
	_check(store.read_only and store.last_error==PlayerCopy.LOCAL_SAVE_34FCC2945DC1,"A primary with a list generation and no other copy is held read-only")

func _test_store_offers() -> void:
	var play := {"purchase_mode":"google_play","entitlement_id":"full_journey_play"}
	var offer := {"current_id":"journey","offerings":[{"id":"journey","packages":[
		{"id":"lifetime","type":"LIFETIME","product_id":Purchases.PLAY_PRODUCT,"price":"AED 18.99"},
		{"id":"$rc_annual","type":"ANNUAL","product_id":"after_you_full_journey_yearly:yearly","price":"AED 36.99"},
		{"id":"$rc_monthly","type":"MONTHLY","product_id":"after_you_full_journey_monthly:monthly","price":"AED 3.69"}]}]}
	var chosen: Dictionary=Purchases.select_subscription_offer(offer,play)
	var packages: Array=chosen.get("packages",[])
	_check(chosen.get("offering_id")=="journey" and packages.size()==2 and packages[0].id=="$rc_monthly" and packages[0].period=="month" and packages[0].price=="AED 3.69" and packages[0].offering_id=="journey" and packages[1].id=="$rc_annual" and packages[1].period=="year" and packages[1].price=="AED 36.99","Native offer shape keeps the monthly then yearly package IDs and exact store-formatted prices")
	_check(not packages.any(func(item: Dictionary) -> bool: return item.type=="LIFETIME"),"The old one-time package is never offered again")
	_check(Purchases.select_subscription_offer(offer,{"purchase_mode":"github","entitlement_id":"full_journey"}).is_empty(),"Play subscription products are never offered by the GitHub build")
	offer.offerings[0].packages[2].product_id="some_other_product"
	packages=Purchases.select_subscription_offer(offer,play).get("packages",[])
	_check(packages.size()==1 and packages[0].period=="year","A package the entitlement check would not admit is left out")
	offer.offerings[0].packages.remove_at(1)
	_check(Purchases.select_subscription_offer(offer,play).is_empty(),"No admitted subscription package means no offer")
	offer.offerings[0].packages[1].product_id="after_you_full_journey_monthly"
	offer.current_id="missing"
	_check(Purchases.select_subscription_offer(offer,play).is_empty(),"Noncurrent offering is not selected silently")

func _test_identity_and_entitlement() -> void:
	var app := Main.new()
	app.saves=Storage.new(_temporary_path())
	root.add_child(app)
	app.config.purchase_mode = "google_play"
	app.config.entitlement_id = "full_journey_play"
	app.purchases._configuration = {"purchase_mode":"google_play","entitlement_id":"full_journey_play"}
	app.set_process(false)
	app.set_physics_process(false)
	await process_frame
	_check(root.has_node("WaitingSaves"),"Main starts what saves waiting claims as the app goes away, in a solo level too")
	app.config["revenuecat_public_key"]=""
	var fake := FakeApi.new()
	app.add_child(fake)
	app.api=fake
	fake.player_id=""
	fake.device_token=""
	var storage := TestSecrets.new()
	app.add_child(storage)
	app.secrets=storage
	storage.completed.connect(app._secret_completed)
	storage.failed.connect(app._secret_failed)
	await process_frame
	await _test_identity_reads(app,fake,storage)
	await _test_paid_paywall(app)
	await _test_hosting_access(app,fake)
	await _test_recovery_interruptions(app,fake,storage)
	app.queue_free()
	await process_frame

func _test_identity_reads(app: Node, api: Node, storage: TestSecrets) -> void:
	_check(not await app._ensure_identity() and api.calls.is_empty(),"An unchecked identity never permits automatic replacement")
	var invalid_responses := [
		{"ok":false},
		{"ok":true,"payload":{"found":true,"value":"{ interrupted"}},
		{"ok":true,"payload":{"found":true,"value":JSON.stringify({"player_id":"existing","device_token":123})}},
		{"ok":true,"payload":{"found":false,"value":"unexpected saved value"}},
		{"ok":true,"payload":{"value":null}},
	]
	for index: int in range(invalid_responses.size()):
		storage.read_response=invalid_responses[index]
		app._load_saved_identity()
		await process_frame
		_check(not app.identity_loading and app.identity_read_state==Main.IdentityReadState.FAILED,"Failed or malformed secure read %d remains distinct from missing" % index)
		_check(not await app._ensure_identity() and api.calls.is_empty() and storage.writes.is_empty(),"Secure read failure %d sends no identity creation and overwrites nothing" % index)
	app.settings_flow.show_settings("account")
	_check(_find_button(app.overlay,"Create online identity")==null and _find_button(app.overlay,"Check saved identity")!=null and _find_button(app.overlay,"Recover a previous identity")!=null,"Failed identity read exposes retry/recovery instead of replacement")
	var identity := {"player_id":TEST_SAVED_PLAYER,"device_token":TEST_DEVICE_TOKEN,"recovery_code":TEST_RECOVERY_CODE}
	storage.read_response={"ok":true,"payload":{"found":true,"value":JSON.stringify(identity)}}
	await app.account_flow.retry_saved_identity()
	_check(app.identity_read_state==Main.IdentityReadState.LOADED and app.api.player_id==TEST_SAVED_PLAYER,"Retry restores the existing stored identity")
	_check(await app._ensure_identity() and api.calls.is_empty() and storage.writes.is_empty(),"Restored identity is reused without account creation or storage writes")
	api.player_id=""
	api.device_token=""
	app.identity_data={}
	storage.read_response={"ok":true,"payload":{"found":false,"value":null}}
	app._load_saved_identity()
	await process_frame
	_check(app.identity_read_state==Main.IdentityReadState.MISSING,"Explicit missing storage is recognized as a fresh installation")
	api.responses=[{"ok":true,"data":identity}]
	_check(await app._ensure_identity() and api.calls.size()==1 and api.calls[0].path=="/v1/identity" and storage.writes.size()==1,"Confirmed absence permits exactly one persisted new identity")
	_check(app.identity_read_state==Main.IdentityReadState.LOADED,"Persisted creation transitions to loaded state")
	api.player_id=""
	api.device_token=""
	app.identity_read_state=Main.IdentityReadState.FAILED
	api.calls.clear()
	storage.writes.clear()
	api.responses=[{"ok":true,"data":{"player_id":TEST_SAVED_PLAYER,"recovered":true}}]
	await app.account_flow.recover_identity(TEST_SAVED_PLAYER,TEST_RECOVERY_CODE)
	_check(api.calls.size()==1 and api.calls[0].path=="/v1/identity/recover" and storage.writes.size()==2,"Explicit recovery secures its proposal and resulting identity after a failed secure read")
	_check(app.identity_restart_required and app.identity_read_state==Main.IdentityReadState.LOADED,"Recovered identity is secured and requires restart before reuse")

func _test_paid_paywall(app: Node) -> void:
	var original_store: Node = app.purchases
	var probe := StoreProbe.new()
	app.add_child(probe)
	app.purchases = probe
	app.identity_restart_required = false
	app.identity_loading = false
	app.identity_busy = false
	app.store_flow.store_configured = true
	app.api.player_id = TEST_SAVED_PLAYER
	app.api.device_token = TEST_DEVICE_TOKEN
	app.store_flow.store_owner = TEST_SAVED_PLAYER
	# The recovery above marked its purchases to be read again; this part starts with none waiting.
	app.saves.update_values({}, [app.store_flow.RESTORE_SYNC_KEY])
	var saved: Dictionary = app.saves.data.duplicate(true)
	app.journey_flow.show_journey()
	# The chooser card names the chapter once and its play button opens it solo;
	# its visible Full Journey line stays gold while the chapter is locked.
	var locked: Button = Driver.button(app.journey_flow.picker,"long-way-home@4")
	var paid_card: Node = app.journey_flow.picker.tile_for("long-way-home@4")
	var marker: Control = paid_card.find_child("TileLock",true,false) if paid_card != null else null
	_check(locked != null and _find_label(paid_card,"Long Way Home") != null and marker != null and locked.accessibility_name.contains("Full Journey") and paid_card.get_meta("full_journey_locked",false) and marker.is_visible_in_tree(),"Unowned Long Way Home is marked as Full Journey in the actual chooser")
	locked.pressed.emit()
	_check(app.mode == "paywall" and _find_label(app.overlay,"Full Journey") != null,"Long Way Home opens the purchase offer instead of loading saved premium content")
	app.store_flow.purchase_completed("offer","get_offerings",{"current_id":"journey","offerings":[{"id":"journey","packages":[{"id":"$rc_monthly","type":"MONTHLY","product_id":"after_you_full_journey_monthly:monthly","price":"€0.99"},{"id":"$rc_annual","type":"ANNUAL","product_id":"after_you_full_journey_yearly:yearly","price":"€9.99"}]}]})
	var monthly_button := app.overlay.find_child("Subscribe_month",true,false) as Button
	var yearly_button := app.overlay.find_child("Subscribe_year",true,false) as Button
	_check(monthly_button != null and yearly_button != null and monthly_button.accessibility_name == "Subscribe · €0.99 a month" and yearly_button.accessibility_name == "Subscribe · €9.99 a year" and _find_label(app.overlay,"€0.99 a month") != null and _find_label(app.overlay,"€9.99 a year") != null,"Paywall shows both subscription packages with the exact store-supplied price per period")
	_check(_find_label(app.overlay,PlayerCopy.SUBSCRIPTION_TERMS_PLAY) != null and _find_label(app.overlay,PlayerCopy.SUBSCRIPTION_PURPOSE) != null and _find_button(app.overlay,"Restore purchases") != null,"Paywall states the renewal terms, how to cancel, what it pays for, and keeps Restore")
	var yearly: Dictionary = app.store_flow.purchase_offer.packages[1]
	app.store_flow._buy_full_journey({"offering_id":"journey","id":"$rc_lifetime","price":"€2.49"})
	_check(probe.buys.is_empty() and not app.store_flow.store_action_pending,"A package that is not on screen cannot start a checkout")
	yearly_button.pressed.emit()
	app.store_flow._buy_full_journey(yearly)
	_check(probe.buys == [["journey","$rc_annual"]] and app.store_flow.store_action_pending,"Repeated taps cannot open a second checkout; selected SDK offering/package are used")
	app.store_flow.purchase_failed("test-buy","purchase_package","cancelled","",true)
	_check(not app.store_flow.store_action_pending and not probe.active and app.overlay.find_child("Subscribe_year",true,false) != null,"Cancelled checkout leaves Long Way Home locked and allows an explicit retry")
	app.store_flow._buy_full_journey(yearly)
	app.store_flow.purchase_failed("stale-configure","configure","unavailable","",false)
	_check(app.store_flow.store_action_pending,"An unrelated configure failure cannot release an active checkout")
	probe.active = true
	app.store_flow.purchase_completed("test-buy","purchase_package",{})
	_check(_entry_button(app) != null and app.overlay.find_child("Subscribe_year",true,false) == null,"SDK entitlement replaces checkout with the way into the levels")
	app.store_flow._buy_full_journey(yearly)
	_check(probe.buys.size() == 2,"Already entitled users are never sent to another purchase")
	app.journey_flow.show_journey()
	locked = Driver.button(app.journey_flow.picker,"long-way-home@4")
	paid_card = app.journey_flow.picker.tile_for("long-way-home@4")
	marker = paid_card.find_child("TileLock",true,false) if paid_card != null else null
	_check(paid_card != null and locked != null and marker == null and not paid_card.get_meta("full_journey_locked",true),"Owned Long Way Home has no locked marker")
	probe.active = false
	app.journey_flow.open_solo_chapter("long-way-home@4")
	_check(app.mode == "paywall","A previously unlocked entry checks entitlement again after revocation")
	app.identity_loading = true
	app.store_flow.restore_purchases()
	app.store_flow.restore_purchases()
	_check(probe.restores == 0 and app.store_flow.store_action_pending,"Two Restore taps while identity loads reserve one request")
	app.identity_loading = false
	await process_frame
	_check(probe.restores == 1,"The coalesced Restore begins once identity is ready")
	_check(probe.restores == 1 and app.store_flow.store_action_pending,"Restore uses the existing store controller")
	app.store_flow.purchase_completed("test-restore","restore_purchases",{})
	_check(not app.store_flow.store_action_pending and _entry_button(app) == null,"Restore without an entitlement never grants Long Way Home access")
	probe.active = true
	await app.store_flow.restore_purchases()
	app.store_flow.purchase_completed("test-restore","restore_purchases",{})
	_check(_entry_button(app) != null,"Restored active entitlement shows the way into the levels")
	app.store_flow.store_configured = false
	app.store_flow.store_configure_request = "verified-setup"
	app.store_flow.purchase_offer = {}
	app.store_flow.purchase_completed("verified-setup","configure",{})
	_check(_entry_button(app) != null,"Verified admission after configuration can enter without requesting a store offering")
	app.store_flow.show_paywall()
	app.store_flow.purchase_completed("verified-refresh","get_customer_info",{})
	_check(_entry_button(app) != null,"An explicitly refreshed admission restores the entry action without an offering")
	app._show_home()
	app.store_flow.purchase_completed("late-buy","purchase_package",{})
	_check(app.mode == "home","A late checkout result does not pull the player into another screen")
	app.identity_loading = true
	app.store_flow.restore_purchases()
	app.journey_flow.show_journey()
	app.identity_loading = false
	await process_frame
	_check(probe.restores == 2 and not app.store_flow.store_action_pending,"Leaving a pending identity wait cancels the unstarted Restore")
	app.store_flow.store_configured = false
	app.store_flow.store_configure_request = "setup"
	await app.store_flow.restore_purchases()
	_check(app.store_flow.restore_requested and probe.restores == 2,"Restore waits for its existing SDK configuration")
	app._show_home()
	app.store_flow.purchase_completed("setup","configure",{})
	_check(not app.store_flow.restore_requested and not app.store_flow.store_action_pending and probe.restores == 2,"Leaving during configuration also cancels the queued Restore")
	app._show_home()
	app.identity_restart_required = true
	app.journey_flow.open_solo_chapter("long-way-home@4")
	_check(app.mode == "home","Recovery/restart hold prevents using the previous identity's unlock")
	_check(app.saves.data == saved,"Viewing, cancelling, restoring and holding purchases never changes recorded gameplay")
	# A finished buy or restore whose identity changed meanwhile still says so and drops the waiting card.
	for gone: Array in [["purchase_package",PlayerCopy.PURCHASE_PAID_NOT_UNLOCKED],["restore_purchases",PlayerCopy.MAIN_5FE98B59E6BA]]:
		app.toast.dismiss()
		app.toast.text = ""
		app.store_flow.store_action_pending = true
		app.store_flow.store_action_request = "gone"
		app.identity_loading = true
		app.store_flow.purchase_completed("gone",gone[0],{})
		app.identity_loading = false
		_check(not app.store_flow.store_action_pending and app.toast.text == gone[1],"%s finishing with the account not ready says so: %s" % [gone[0],app.toast.text])
		app._toast("Synthetic later refusal.")
		_check(app.toast.waiting_lines().any(func(entry: Dictionary) -> bool: return entry.text == gone[1]),"and a later refusal does not drop it")
	# Full Journey ending while the app is open says so once.
	app.toast.dismiss()
	app.toast.text = ""
	app._full_journey_was_owned = true
	probe.active = false
	app._customer_info_changed({})
	_check(app.toast.text == PlayerCopy.FULL_JOURNEY_ENDED,"Full Journey going away says it ended: %s" % app.toast.text)
	app.toast.dismiss()
	app.toast.text = ""
	app._customer_info_changed({})
	_check(app.toast.text.is_empty(),"and says it only once")
	app.identity_restart_required = false
	app.purchases = original_store
	probe.queue_free()
	await process_frame

func _test_hosting_access(app: Node, api: Node) -> void:
	app.identity_restart_required=false
	api.player_id="hosting-player"
	api.device_token="synthetic-hosting-token"
	app.store_flow.store_owner="hosting-player"
	api.calls.clear()
	app.purchases.customer_info={"schema_version":1,"mode":"google_play","entitlements":{"full_journey_play":{"active":true,"store":"PLAY_STORE","product_id":"after_you_full_journey"}}}
	var original_entitlement: Dictionary=app.purchases.customer_info.duplicate(true)
	app.settings_flow.show_settings("account")
	_check(_find_button(app.overlay,"Check hosting access")!=null,"Authenticated account exposes a hosting verification action")
	var restore := _find_button(app.overlay,"Restore purchases")
	_check(restore!=null and restore.pressed.is_connected(app.store_flow.restore_purchases),"Fully unlocked player can restore purchases from Account through the purchase controller")
	app.mode="paywall"
	app.store_flow.purchase_completed("synthetic-offer","get_offerings",{"current_id":"journey","offerings":[{"id":"journey","packages":[{"id":"$rc_monthly","type":"MONTHLY","product_id":"after_you_full_journey_monthly:monthly","price":"€0.99"},{"id":"$rc_annual","type":"ANNUAL","product_id":"after_you_full_journey_yearly:yearly","price":"€9.99"}]}]})
	restore=_find_button(app.overlay,"Restore purchases")
	_check(restore!=null and restore.pressed.is_connected(app.store_flow.restore_purchases),"Fetched offering retains a working restore action after replacing the loading card")
	# The check answers under its row in Settings > Account & recovery.
	app.settings_flow.show_settings("account")
	var hosting_box: VBoxContainer = app.settings_flow.detail("hosting_access")
	_check(hosting_box != null,"Account & recovery has the hosting access row's answer box")
	for access: bool in [false,true]:
		api.responses=[{"ok":true,"data":{"status":"verified","full_journey":access,"environment":"test-store","checked_at":"2026-09-14T00:00:00Z"}}]
		await app.account_flow.check_hosting_access(hosting_box)
		var expected := "Full Journey confirmed" if access else "Introductory hosting"
		_check(_find_label(app.overlay,expected)!=null,"Verified hosting %s shows the correct server result" % str(access))
		var line: String = PlayerCopy.MAIN_632FFB4BA5D4 if access else PlayerCopy.MAIN_5DCCD071AE03
		if access or app._play_store_enabled(): _check(_find_label(app.overlay,line % ChapterUnlocks.hostable_count(access))!=null,"Verified hosting %s says how many islands it hosts" % str(access))
		_check(api.calls[-1].method==HTTPClient.METHOD_GET and api.calls[-1].path=="/v1/entitlement" and api.calls[-1].body.is_empty(),"Hosting check uses the authenticated read endpoint without sending purchase claims")
	var unknown_responses := [
		{"ok":true,"data":{"status":"unconfigured","full_journey":false}},
		{"ok":true,"data":{"status":"unavailable","full_journey":false}},
		{"ok":false,"status":0},
		{"ok":false,"status":401},
		{"ok":true,"data":{"status":"verified","full_journey":"true"}},
		{"ok":true,"data":{"status":"unexpected","full_journey":true}},
		{"ok":false,"status":503,"data":{"status":"verified","full_journey":true}},
	]
	for index: int in range(unknown_responses.size()):
		api.responses=[unknown_responses[index]]
		await app.account_flow.check_hosting_access(hosting_box)
		_check(_find_label(app.overlay,PlayerCopy.MAIN_618916283742)!=null and _find_label(app.overlay,"Introductory hosting")==null,"Unavailable or malformed hosting result %d remains unknown, not a purchase denial" % index)
	_check(app.purchases.customer_info==original_entitlement,"Server verification never erases or modifies the SDK purchase entitlement")
	var before: int=api.calls.size()
	api.player_id=""
	api.device_token=""
	app.identity_read_state=Main.IdentityReadState.MISSING
	await app.account_flow.check_hosting_access(hosting_box)
	_check(api.calls.size()==before,"Hosting check without identity performs no request or anonymous account creation")
	api.player_id="hosting-player"
	await app.account_flow.check_hosting_access(hosting_box)
	_check(api.calls.size()==before,"Hosting check without device credential is also held")
	api.device_token="synthetic-hosting-token"
	app.identity_loading=true
	await app.account_flow.check_hosting_access(hosting_box)
	_check(api.calls.size()==before,"Hosting check waits for an active identity load")
	app.identity_loading=false
	app.identity_restart_required=true
	await app.account_flow.check_hosting_access(hosting_box)
	_check(api.calls.size()==before,"Hosting check cannot use a previous identity after recovery")
	app.identity_restart_required=false
	var delayed := DelayedHostingApi.new()
	app.add_child(delayed)
	app.api=delayed
	var asked := [0]
	delayed.during_request=func(): asked[0]+=1
	app.account_flow.check_hosting_access(hosting_box)
	_check((app.overlay.find_child("hosting_access",true,false) as Button).disabled,"Check hosting access rests while its answer is on the way")
	await app.account_flow.check_hosting_access(hosting_box)
	_check(asked[0]==1,"A second tap while checking sends no second request")
	for i in range(3): await process_frame
	_check(not (app.overlay.find_child("hosting_access",true,false) as Button).disabled and _find_label(app.overlay,"Full Journey confirmed")!=null,"Once answered, the row can check again")
	delayed.during_request=func(): app._show_home()
	await app.account_flow.check_hosting_access(hosting_box)
	_check(app.mode=="home" and _find_label(app.overlay,"Full Journey confirmed")==null,"Late hosting response does not replace a screen the player navigated to")
	app.api=api
	delayed.queue_free()

func _reset_recovery_case(app: Node, api: Node, storage: TestSecrets) -> void:
	app.pending_recovery={}
	app.account_flow.recovery_replace_allowed=false
	app.identity_restart_required=false
	app.identity_busy=false
	app.identity_loading=false
	# A finished read that found no saved recovery: a new one may start.
	app.identity_read_state=Main.IdentityReadState.FAILED
	app.recovery_read_failed=false
	app.identity_request=""
	app.recovery_read_request=""
	app.identity_data={}
	api.player_id=""
	api.device_token=""
	api.calls.clear()
	api.responses.clear()
	storage.calls.clear()
	storage.writes.clear()
	storage.values={"player_identity":JSON.stringify({"player_id":"old-player","device_token":"old-synthetic-device-token"})}
	storage.fail_write_names=[]
	storage.fail_remove=false
	storage.pending_read_response={"ok":true,"payload":{"found":false,"value":null}}
	storage.read_response={"ok":true,"payload":{"found":true,"value":storage.values.player_identity}}

func _restart_with_recovery(app: Node, api: Node, storage: TestSecrets) -> void:
	app.pending_recovery={}
	app.identity_restart_required=false
	app.identity_loading=false
	app.identity_data={}
	api.player_id=""
	api.device_token=""
	storage.calls.clear()
	storage.pending_read_response={"ok":true,"payload":{"found":true,"value":storage.values.recovery_pending}}
	app._load_saved_identity()
	await process_frame

func _test_recovery_interruptions(app: Node, api: Node, storage: TestSecrets) -> void:
	_reset_recovery_case(app,api,storage)
	for input: Array in [["short",TEST_RECOVERY_CODE],[TEST_RECOVERY_PLAYER,"mistyped"],[TEST_RECOVERY_PLAYER,"+".repeat(43)],["",""],["",TEST_RECOVERY_CODE],[TEST_RECOVERY_PLAYER,""]]:
		app.toast.dismiss()
		app.toast.text = ""
		await app.account_flow.recover_identity(input[0],input[1])
		_check(api.calls.is_empty() and storage.writes.is_empty() and app.pending_recovery.is_empty() and not app.identity_restart_required,"Mistyped recovery input is rejected before creating, persisting or sending a proposal")
		_check(app.toast.text == PlayerCopy.MAIN_C1B99419085A,"Mistyped or empty recovery input says what to check: %s" % [input])
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,TEST_RECOVERY_CODE)
	var original: Dictionary=api.calls[0].body.duplicate(true)
	var pending: Dictionary=JSON.parse_string(storage.values.recovery_pending)
	_check(pending.request==original and RecoveryDetails.valid_pending(pending),"Lost recovery response retains the exact secured rotation proposal")
	for variant: Dictionary in WrongTypes.variants(pending, 1):
		if variant.path == "schema_version":
			_check(not RecoveryDetails.valid_pending(variant.value),"A pending recovery with a wrongly typed version is refused")
	for field: String in ["player_id","recovery_code","idempotency_key"]:
		var invalid: Dictionary=pending.duplicate(true)
		invalid.request[field]="short"
		_check(not RecoveryDetails.valid_pending(invalid),"Stored recovery %s must match the backend's exact field format" % field)
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,"B".repeat(43))
	_check(api.calls.size()==1 and app.pending_recovery.request==pending.request and app.pending_recovery.schema_version==pending.schema_version and JSON.parse_string(storage.values.recovery_pending)==pending,"Ambiguous recovery cannot be replaced by a different code or proposal")
	_check(original.next_device_token.length()==43 and Marshalls.base64_to_raw(original.next_device_token.replace("-","+").replace("_","/")+"=").size()==32 and original.next_device_token!=original.next_recovery_code,"Rotation generates separate 32-byte base64url credentials")
	_check(storage.calls[0].operation=="put" and storage.calls[0].name=="recovery_pending" and not storage.values.player_identity.contains(original.next_device_token),"Pending proposal is saved before posting and unacknowledged credentials never replace the identity")
	_check(not JSON.stringify(app.saves.data).contains(original.next_device_token) and not JSON.stringify(app.saves.data).contains(original.recovery_code),"Recovery secrets never enter the ordinary local save")
	await _restart_with_recovery(app,api,storage)
	_check(app.pending_recovery==pending and app.identity_read_state==Main.IdentityReadState.RECOVERY_PENDING and storage.calls.size()==1 and storage.calls[0].name=="recovery_pending","Restart gives pending recovery priority over possibly revoked stored identity")
	_check(not await app._ensure_identity() and api.calls.size()==1 and api.player_id.is_empty(),"Unfinished recovery blocks ordinary identity use and new account creation")
	api.responses=[{"ok":true,"data":{"player_id":TEST_RECOVERY_PLAYER,"recovered":true}}]
	await app.account_flow.resume_pending_recovery()
	_check(api.calls.size()==2 and api.calls[1].body==original,"Retry after restart uses identical old code, idempotency key and proposed credentials")
	var stored: Dictionary=JSON.parse_string(storage.values.player_identity)
	_check(stored=={"player_id":TEST_RECOVERY_PLAYER,"device_token":original.next_device_token,"recovery_code":original.next_recovery_code} and not storage.values.has("recovery_pending"),"Ack finalizes only the pre-saved credentials, then removes the pending recovery")
	_check(app.identity_restart_required and app.pending_recovery.is_empty(),"Completed recovery requires restart and leaves no pending rotation")

	_reset_recovery_case(app,api,storage)
	storage.fail_write_names=["recovery_pending"]
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,TEST_RECOVERY_CODE)
	var unsent: Dictionary=app.pending_recovery.duplicate(true)
	_check(api.calls.is_empty() and not storage.values.has("recovery_pending"),"Failed secure proposal write prevents the recovery POST entirely")
	storage.fail_write_names=[]
	api.responses=[{"ok":true,"data":{"player_id":TEST_RECOVERY_PLAYER,"recovered":true}}]
	await app.account_flow.resume_pending_recovery()
	_check(api.calls.size()==1 and api.calls[0].body==unsent.request,"Storage retry preserves the original in-memory rotation before sending it")

	_reset_recovery_case(app,api,storage)
	storage.fail_write_names=["player_identity"]
	api.responses=[{"ok":true,"data":{"player_id":TEST_RECOVERY_PLAYER,"recovered":true}}]
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,TEST_RECOVERY_CODE)
	original=api.calls[0].body.duplicate(true)
	_check(storage.values.has("recovery_pending") and JSON.parse_string(storage.values.player_identity).player_id=="old-player","Identity-write failure after server acceptance keeps the secured proposal for restart")
	await _restart_with_recovery(app,api,storage)
	storage.fail_write_names=[]
	storage.fail_remove=true
	api.responses=[{"ok":true,"data":{"player_id":TEST_RECOVERY_PLAYER,"recovered":true}}]
	await app.account_flow.resume_pending_recovery()
	_check(api.calls[1].body==original and storage.values.has("recovery_pending") and JSON.parse_string(storage.values.player_identity).device_token==original.next_device_token,"Failed pending cleanup retains exact retry state after the new identity was saved")
	storage.fail_remove=false
	var before: int=api.calls.size()
	await app.account_flow.retry_identity_storage()
	_check(api.calls.size()==before and not storage.values.has("recovery_pending") and app.pending_recovery.is_empty(),"Secure cleanup retry finishes an acknowledged rotation without another network request")

	_reset_recovery_case(app,api,storage)
	api.responses=[{"ok":true,"data":{"player_id":"different-player","recovered":true}}]
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,TEST_RECOVERY_CODE)
	_check(storage.values.has("recovery_pending") and JSON.parse_string(storage.values.player_identity).player_id=="old-player","Mismatched recovery ack cannot overwrite the stored identity")
	original=api.calls[0].body.duplicate(true)
	api.responses=[{"ok":true,"data":{"player_id":TEST_RECOVERY_PLAYER,"device_token":"unexpected-server-generated-secret"}}]
	await app.account_flow.resume_pending_recovery()
	_check(api.calls[-1].body==original and storage.values.has("recovery_pending") and JSON.parse_string(storage.values.player_identity).player_id=="old-player","Legacy secret-bearing response is rejected instead of discarding the persisted proposal")

	_reset_recovery_case(app,api,storage)
	var mismatch := {"ok":false,"status":409,"code":"recovery_request_mismatch"}
	api.responses=[mismatch]
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,TEST_RECOVERY_CODE)
	original=api.calls[0].body.duplicate(true)
	_check(app.account_flow.recovery_replace_allowed and _find_button(app.overlay,"Use a different recovery code")!=null,"Definitively rejected mismatched rotation offers entry of a current recovery code")
	api.responses=[mismatch]
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,TEST_RECOVERY_CODE)
	_check(api.calls.size()==2 and api.calls[1].body==original,"Using the same old code still retries its exact rejected proposal")
	storage.fail_write_names=["recovery_pending"]
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,"B".repeat(43))
	_check(api.calls.size()==2 and JSON.parse_string(storage.values.recovery_pending).request==original,"Replacement recovery cannot send until its new proposal securely overwrites the rejected one")
	var replacement: Dictionary=app.pending_recovery.request.duplicate(true)
	storage.fail_write_names=[]
	api.responses=[{"ok":true,"data":{"player_id":TEST_RECOVERY_PLAYER,"recovered":true}}]
	await app.account_flow.resume_pending_recovery()
	_check(api.calls.size()==3 and api.calls[2].body==replacement and replacement.recovery_code=="B".repeat(43) and replacement.idempotency_key!=original.idempotency_key and app.pending_recovery.is_empty(),"Different current code can complete recovery after definitive mismatch rejection")

	for malformed: Dictionary in [{"ok":false},{"ok":true,"payload":{"found":true,"value":"{ malformed pending"}}]:
		_reset_recovery_case(app,api,storage)
		storage.pending_read_response=malformed
		app._load_saved_identity()
		await process_frame
		_check(app.identity_read_state==Main.IdentityReadState.FAILED and storage.calls.size()==1 and not await app._ensure_identity() and api.calls.is_empty(),"Unreadable pending recovery blocks fallback to old credentials or a fresh identity")

	_reset_recovery_case(app,api,storage)
	var legacy: Dictionary=pending.duplicate(true)
	legacy.request.player_id="mistyped-id"
	storage.pending_read_response={"ok":true,"payload":{"found":true,"value":JSON.stringify(legacy)}}
	app._load_saved_identity()
	await process_frame
	app.settings_flow.show_settings("account")
	_check(api.calls.is_empty() and _find_button(app.overlay,"Recover a previous identity")!=null,"Malformed older queued input is never retried and leaves explicit recovery available")
	api.responses=[{"ok":true,"data":{"player_id":TEST_RECOVERY_PLAYER,"recovered":true}}]
	await app.account_flow.recover_identity(TEST_RECOVERY_PLAYER,TEST_RECOVERY_CODE)
	_check(api.calls.size()==1 and app.pending_recovery.is_empty() and Typed.valid_id(api.calls[0].body.player_id),"User can correct old malformed input with a valid explicitly requested recovery")

func _find_label(node: Node, text: String) -> Label:
	if node is Label and node.text==text:
		return node
	for child: Node in node.get_children():
		var found := _find_label(child,text)
		if found!=null:
			return found
	return null

## A button by its text, or a Settings row by the label it reads out.
## The bought page's way on: the button of the one level that has its own there, or while that is held back the chapters'.
func _entry_button(app: Node) -> Button:
	var pick := ChapterUnlocks.store_pick()
	return _find_button(app.overlay,PlayerCopy.FULL_JOURNEY_TO_CHAPTERS if pick.is_empty() else str(ChapterIndex.data(pick).store_button))

func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node.text==text or (node.text.is_empty() and node.accessibility_name==text)):
		return node
	for child: Node in node.get_children():
		var found := _find_button(child,text)
		if found!=null:
			return found
	return null

func _check(condition: bool, description: String) -> void:
	checks+=1
	if not condition:
		failures+=1
		push_error("FAIL: "+description)

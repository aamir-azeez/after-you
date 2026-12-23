extends SceneTree
const Flow = preload("res://presentation/reaction_photo_flow.gd")
const Strip = preload("res://presentation/reaction_photo_strip.gd")
const Preview = preload("res://relay_preview.gd")
const Session = preload("res://services/relay_online_session.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Copy = preload("res://presentation/player_copy.gd")
const Resume = preload("res://services/photo_capture_resume.gd")
const Polaroid = preload("res://presentation/photo_polaroid_card.gd")
const OWNER := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "40173cc9d5bee436613f7a"
const KEY := "accepted-gameplay-key"
const HASH := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const PHOTO := "11111111111111111111111111111111"

class Host:
	extends Control
	var mode := ""
	var card: Control
	var overlays := 0
	func _photo_overlay() -> Control:
		if is_instance_valid(card):
			remove_child(card)
			card.queue_free()
		overlays += 1
		card = Control.new()
		card.size = Vector2(1280, 720)
		add_child(card)
		return card
	func _card(title: String, body: String) -> VBoxContainer:
		var stack := VBoxContainer.new()
		_photo_overlay().add_child(stack)
		stack.add_child(_label(title))
		stack.add_child(_label(body))
		return stack
	func _button(text: String, action: Callable, _primary: bool = true) -> Button:
		var button := Button.new()
		button.text = text
		button.pressed.connect(action)
		return button
	func _label(text: String, _size: int = 20) -> Label:
		var label := Label.new()
		label.text = text
		return label
	## Finds a card button by its words or its node name (icon buttons have no words).
	func has_button(text: String) -> bool:
		return button_named(text) != null
	func button_named(text: String) -> Button:
		if not is_instance_valid(card): return null
		for child: Node in card.find_children("*", "Button", true, false):
			if child.is_queued_for_deletion(): continue
			if (child as Button).text == text or child.name == text:
				return child
		return null
	func title() -> String:
		var label: Label = card.find_child("PhotoTitle", true, false) if is_instance_valid(card) else null
		return label.text if label != null else ""
	func line() -> String:
		var label: Label = card.find_child("PhotoLine", true, false) if is_instance_valid(card) else null
		return label.text if label != null else ""
	func photo_shown() -> bool:
		var view: TextureRect = card.find_child("LocalReactionPreview", true, false) if is_instance_valid(card) else null
		return view != null and view.visible and view.texture != null

class Capture:
	extends Node
	signal kept(id: String, metadata: Dictionary)
	signal skipped(id: String)
	signal bytes_ready(id: String, metadata: Dictionary, bytes: PackedByteArray)
	signal completed(id: String, operation: String, result: Dictionary)
	signal failed(id: String, operation: String, code: String)
	signal release_read
	var count := 0
	var sequence := 0
	var invalidations := 0
	var available := true
	var bytes := PackedByteArray()
	var metadata: Dictionary = {}
	var hold_read := false
	var reads := 0
	var recovered: Dictionary = {"recovered": false}
	var forgets: Array[String] = []
	var before_open_ids: Array[String] = []
	func is_available() -> bool:
		return available
	func capture(before_open: Callable = Callable()) -> String:
		count += 1
		sequence += 1
		var id := "capture-%d" % sequence
		if before_open.is_valid():
			before_open_ids.append(id)
			before_open.call(id)
		return id
	func recovered_photo() -> String:
		sequence += 1
		var key := "recovered-%d" % sequence
		_emit_completed.call_deferred(key, "recovered", recovered.duplicate(true))
		return key
	func forget_recovered(id: String) -> String:
		sequence += 1
		var key := "forget-%d" % sequence
		forgets.append(id)
		var matched: bool = recovered.get("recovered") == true and recovered.photo.photo_id == id
		if matched: recovered = {"recovered": false}
		_emit_completed.call_deferred(key, "forget_recovered", {"forgotten": matched})
		return key
	func _emit_completed(key: String, operation: String, result: Dictionary) -> void:
		completed.emit(key, operation, result)
	func read_photo(_id: String) -> String:
		sequence += 1
		var key := "read-%d" % sequence
		_emit_read.call_deferred(key)
		return key
	func _emit_read(key: String) -> void:
		reads += 1
		if hold_read:
			hold_read = false
			await release_read
		bytes_ready.emit(key, metadata.duplicate(true), bytes.duplicate())
	func discard_photo(_id: String) -> String:
		sequence += 1
		var key := "discard-%d" % sequence
		_emit_discard.call_deferred(key)
		return key
	func _emit_discard(key: String) -> void:
		completed.emit(key, "discard", {"discarded": true})
	func invalidate() -> void:
		invalidations += 1

class PhotoController:
	extends RefCounted
	signal release
	var last_error := ""
	var last_code := ""
	var read_targets: Array[String] = []
	var read_active := false
	var read_collisions := 0
	var uploads := 0
	var deletes := 0
	var cleanups := 0
	var skips := 0
	var chooses := 0
	var checks := 0
	var hold_open := false
	var hold_read := false
	var fail_upload := false
	var fail_open := false
	var generation := 0
	var selection_value: Dictionary = {}
	var pending_value: Dictionary = {}
	var metadata: Dictionary = {}
	var bytes := PackedByteArray()
	var bound := false
	func last_open_diagnostic() -> Dictionary:
		return {"phase": "receipt", "http_status": 0, "code": "photo_unavailable"}
	func open_owned_turn(_room: String, _key: String) -> bool:
		if hold_open:
			hold_open = false
			await release
		bound = not fail_open
		last_error = "Photo service unavailable." if fail_open else ""
		return not fail_open
	func target() -> Dictionary:
		return {"room_id": ROOM, "turn_id": "t0-0-a", "recording_hash": HASH, "owner_player_id": OWNER, "gameplay_key": KEY} if bound else {}
	func selection_context() -> Dictionary:
		return {"generation": generation}
	func choose_local(value: Dictionary, context: Dictionary) -> bool:
		if context != selection_context() or not bound:
			return false
		chooses += 1
		selection_value = value.duplicate(true)
		return true
	func choose_recovered(value: Dictionary, expected: Dictionary) -> bool:
		var opened := target()
		if opened.is_empty() or opened.room_id != expected.get("room_id") or opened.turn_id != expected.get("turn_id") or opened.recording_hash != expected.get("recording_hash"):
			return false
		return choose_local(value, selection_context())
	func selection() -> Dictionary:
		return selection_value.duplicate(true)
	func pending() -> Dictionary:
		return pending_value.duplicate(true)
	func photo_metadata() -> Dictionary:
		return metadata.duplicate(true)
	func image_bytes() -> PackedByteArray:
		return bytes.duplicate() if not metadata.is_empty() else PackedByteArray()
	func cleanup_count() -> int:
		return 0
	func busy() -> bool:
		return false
	func refresh_photo() -> bool:
		return true
	func skip_local() -> bool:
		skips += 1
		selection_value = {}
		return true
	func upload_selected() -> bool:
		uploads += 1
		if fail_upload:
			pending_value = {"operation": "photo_upload", "held": false}
			last_error = "Photo reply interrupted."
			return false
		selection_value = {}
		metadata = {"sha256": HASH}
		return true
	func reconcile() -> bool:
		checks += 1
		pending_value = {}
		selection_value = {}
		metadata = {"sha256": HASH}
		return true
	func delete_photo() -> bool:
		deletes += 1
		metadata = {}
		return true
	func abandon_rejected_request() -> bool:
		pending_value = {}
		return true
	func cleanup_local() -> bool:
		cleanups += 1
		return true
	func invalidate_identity() -> void:
		generation += 1
		bound = false
	func read_shared(_room: String, _turn: String, _hash: String) -> Dictionary:
		if read_active:
			read_collisions += 1
			last_code = "request_busy"
			return {}
		read_active = true
		read_targets.append(_turn)
		if hold_read:
			hold_read = false
			await release
		read_active = false
		last_code = ""
		return {"photo": {"sha256": HASH}, "bytes": bytes.duplicate()}

class PhotoSession:
	extends RefCounted
	var coordinator: RefCounted
	var last_error := ""
	var key := KEY
	var epoch := 1
	var created := 0
	var capabilities: Dictionary = {"photo_uploads_enabled": true}
	func turn_tries_supported() -> bool: return false
	func create_photo_controller(_io: Callable) -> RefCounted:
		created += 1
		return PhotoController.new()
	func local_photo_key(_room: String, _turn: String, _hash: String) -> String:
		return key
	func remember_photo_receipt(_receipt: Dictionary) -> bool:
		return true
	func photo_identity() -> Dictionary:
		return {"ready": true, "player_id": OWNER, "epoch": epoch}
	func busy() -> bool:
		return false
	func mutations_enabled() -> bool:
		return true
	func photo_request_busy() -> bool:
		return busy()

class GameCoordinator:
	extends RefCounted
	var accepted := true
	var commits := 0
	func poll_live_draft_save() -> bool: return true
	func finish_live_draft_save() -> bool: return true
	func playback_context() -> Dictionary:
		return {"kind":"ordinary","room_id":ROOM,"owner":OWNER,"epoch":1}
	func pending() -> Dictionary:
		return {}
	func snapshot() -> Dictionary: return {"room_id": ROOM, "branch": 0}
	func stage_id() -> String: return ""
	func role() -> String: return "a"
	func checkpoint() -> Dictionary: return {}
	func prior_recording() -> Dictionary: return {}
	func commit(_review: Dictionary, _tries: int = 0, _face: String = "", _track: Array = []) -> bool:
		commits += 1
		return accepted
	func last_receipt() -> Dictionary:
		return {"operation": "turns", "room_id": ROOM, "turn_id": "t0-0-a", "recording_hash": HASH, "idempotency_key": KEY}

class Offer:
	extends Node
	var active := false
	var offers := 0
	var continuation: Callable
	var resumes: Array[String] = []
	var backs := 0
	func back() -> bool:
		backs += 1
		return active
	func offer(_receipt: Dictionary, callback: Callable, _automatic: bool = false, _resume: Dictionary = {}) -> void:
		offers += 1
		active = true
		continuation = callback
	func open_owned(reference: Dictionary, callback: Callable, _resume: Dictionary = {}) -> void:
		offer(reference, callback)
	func resume_for_room(room_id: String, _callback: Callable, _can_open: Callable = Callable()) -> bool:
		resumes.append(room_id)
		return false
	func invalidate() -> void:
		active = false

class TestPreview:
	extends "res://relay_preview.gd"
	var continued := 0
	var waiting := 0
	var photo_clears := 0
	var photo_loads := 0
	func _ready() -> void:
		pass
	func _card(_title: String, _body: String) -> VBoxContainer:
		var card := VBoxContainer.new()
		add_child(card)
		return card
	func _button(text: String, callback: Callable, _primary: bool = true) -> Button:
		var button := Button.new()
		button.text = text
		button.pressed.connect(callback)
		return button
	func _after_accept() -> void:
		continued += 1
	func _show_online_waiting(_send_tapped: bool = false) -> void:
		waiting += 1
	func _clear_reaction_view() -> void:
		photo_clears += 1
	func _load_replay_photos() -> void:
		photo_loads += 1

class Memory:
	extends RefCounted
	var values: Dictionary = {}
	func load_scope(scope: String) -> Dictionary:
		return {"ok": true, "found": values.has(scope), "value": values.get(scope, {}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> Dictionary:
		values[scope] = value.duplicate(true)
		return {"ok": true}

class Api:
	extends Node
	var busy := false
	var player_id := OWNER
	var device_token := "synthetic-not-a-credential"
	var base_url := "https://synthetic.invalid"

class PairCoordinator:
	extends RefCounted
	var room: Dictionary = {}
	var start: Dictionary = {}
	var invalidated := false
	func snapshot() -> Dictionary:
		return room.duplicate(true)
	func checkpoint() -> Dictionary:
		return start.duplicate(true)
	# Already nested with its proof, so the room coordinator returns it as is.
	func full_checkpoint() -> Dictionary:
		return checkpoint()
	func invalidate_identity() -> void:
		invalidated = true

	func chapter_key() -> String:
		return "relay-isles@3"

var checks := 0
var failures := 0
var continuations := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _prompt()
	await _restored_preview()
	await _card_fit()
	await _frame_fit()
	await _strip()
	await _accepted_hook()
	await _back_on_card()
	await _back_in_room()
	_session_references()
	print("After You reaction photo presentation: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _resume_store() -> RefCounted:
	var store: RefCounted = Resume.new("user://test-reaction-photo-resume")
	store.erase_owner(OWNER)
	return store

func _receipt() -> Dictionary:
	return {"room_id": ROOM, "idempotency_key": KEY, "turn_id": "t0-0-a", "recording_hash": HASH}

func _continued() -> void:
	continuations += 1

func _synthetic() -> PackedByteArray:
	var image := Image.create(24, 32, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.6, 0.4))
	return image.save_jpg_to_buffer(0.7)

func _metadata(bytes: PackedByteArray) -> Dictionary:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return {"status": "kept", "photo_id": PHOTO, "mime": "image/jpeg", "width": 24, "height": 32, "byte_count": bytes.size(), "sha256": digest.finish().hex_encode(), "metadata_removed": true, "uploaded": false}

func _prompt() -> void:
	var host := Host.new()
	root.add_child(host)
	var capture := Capture.new()
	capture.bytes = _synthetic()
	capture.metadata = _metadata(capture.bytes)
	var controller := PhotoController.new()
	controller.bytes = capture.bytes
	var session := PhotoSession.new()
	var flow := Flow.new()
	flow.capture_override = capture
	flow.controller_override = controller
	flow.resume_store = _resume_store()
	flow.configure(host, session)
	host.add_child(flow)
	_check(capture.count == 0 and controller.uploads == 0, "constructing photo flow opens no camera or upload")
	await flow.offer(_receipt(), _continued)
	_check(host.mode == "photo" and host.has_button(Copy.PHOTO_TAKE) and host.has_button(Copy.PHOTO_SKIP), "confirmed receipt opens the polaroid card with Take photo and Skip")
	_check(host.title() == Copy.PHOTO_ASK_TITLE and not host.photo_shown() and host.card.find_child("PhotoPlaceholder", true, false).visible, "Before the photo the polaroid is empty, with the camera placeholder")
	_check(host.card.find_children("*", "ScrollContainer", true, false).is_empty(), "The photo card never scrolls")
	_check(controller.skips == 1 and controller.uploads == 0, "optional journal retained without uploading")
	flow._open_camera()
	_check(capture.count == 1 and controller.uploads == 0, "explicit camera button only opens camera")
	var request: String = flow._capture_request
	var waiting: Dictionary = flow.resume_store.entry_for_room(OWNER, ROOM)
	_check(capture.before_open_ids == [request] and waiting.get("request_id") == request and waiting.turn_id == "t0-0-a" and waiting.photo.is_empty(), "The turn this camera is for is saved before the camera request is sent")
	capture.kept.emit(request, capture.metadata)
	await process_frame
	await process_frame
	await process_frame
	_check(flow.resume_store.entries(OWNER).is_empty() and capture.forgets == [PHOTO], "Once the turn journal holds the photo, the restart safety net lets go of it")
	_check(controller.chooses == 1 and controller.uploads == 0, "native Use keeps local selection without upload")
	_check(host.has_button(Copy.PHOTO_SEND) and not host.button_named("PhotoSend").disabled, "Send with turn is the explicit upload action after the camera")
	_check(host.card.find_child("PhotoActions", true, false).get_child(0).name == "PhotoSend", "Send with turn leads the action row after the camera")
	_check(host.has_button("PhotoRetake") and host.has_button(Copy.PHOTO_NOT_NOW) and not host.has_button(Copy.PHOTO_SKIP), "Kept photo offers retake and Not now (keeps it), never a second keep decision")
	_check(not host.has_button("Keep on device & continue") and not host.has_button("Share photo with this room"), "The old separate Share step and keep-on-device choice are gone")
	_check(host.photo_shown() and host.title() == Copy.PHOTO_READY_TITLE, "kept local photo shown inside the polaroid before Send")
	_check(host.card.find_child("PolaroidDate", true, false) == null, "A kept photo without a capture time has no date on the strip")
	controller.fail_upload = true
	await flow._share()
	_check(controller.uploads == 1 and host.has_button(Copy.PHOTO_CHECK) and host.title() == Copy.PHOTO_PENDING_TITLE, "photo failure exposes exact reconcile action")
	_check(host.has_button(Copy.PHOTO_NOT_NOW), "photo failure still offers game continuation")
	await flow._reconcile()
	_check(controller.checks == 1 and controller.cleanups == 1, "confirmed photo receipt triggers bounded cleanup")
	_check(host.has_button(Copy.PHOTO_DONE) and not host.has_button(Copy.PHOTO_SKIP), "Confirmed upload shows Done, never Skip")
	_check(host.title() == Copy.PHOTO_SENT_TITLE and host.photo_shown() and host.has_button("PhotoRemove"), "Confirmed shared photo has explicit success heading, the photo and a remove link")
	flow._confirm_delete()
	_check(controller.deletes == 0 and host.has_button("PhotoRemoveConfirm") and host.has_button(Copy.PHOTO_KEEP), "shared photo removal has explicit confirmation")
	await flow._delete()
	_check(controller.deletes == 1, "explicit removal does not need gameplay commit")
	flow._continue()
	_check(continuations == 1 and not flow.active, "Skip/continue leaves optional flow")
	await flow.offer(_receipt(), _continued)
	flow._open_camera()
	request = flow._capture_request
	flow._continue()
	capture.kept.emit(request, capture.metadata)
	await process_frame
	_check(controller.chooses == 1 and continuations == 2, "late camera callback after navigation cannot attach another photo")
	_check(flow.resume_store.entry_for_room(OWNER, ROOM).get("request_id") == request, "Leaving while the camera is open keeps the turn's resume entry for a restart")
	await flow.offer(_receipt(), _continued)
	flow._open_camera()
	capture.skipped.emit(flow._capture_request)
	_check(flow.resume_store.entries(OWNER).is_empty() and host.has_button(Copy.PHOTO_TAKE), "An explicit camera cancel clears the entry and returns to the card")
	flow._open_camera()
	capture.failed.emit(flow._capture_request, "capture", "photo_unavailable")
	_check(flow.resume_store.entries(OWNER).is_empty() and host.line() == Copy.REACTION_PHOTO_FLOW_156243CB54D5 and host.has_button(Copy.PHOTO_TAKE), "A lost camera result is a visible problem with a retake, never a silent Skip")
	flow._continue()
	continuations -= 1
	controller.hold_open = true
	flow.offer(_receipt(), _continued)
	await process_frame
	flow._continue()
	controller.release.emit()
	await process_frame
	_check(not flow.active and continuations == 3, "Skip while receipt request waits ignores late response")
	session.key = ""
	flow.open_owned({"room_id": ROOM, "turn_id": "t0-0-a", "recording_hash": HASH}, _continued)
	_check(not host.has_button(Copy.PHOTO_TRY_AGAIN) and host.has_button(Copy.PHOTO_SKIP), "missing historical key gives honest continue path")
	flow.invalidate()
	_check(not flow.active and flow._local_preview.is_empty(), "identity invalidation removes optional local pixels")
	host.queue_free()
	await process_frame

func _restored_preview() -> void:
	var host := Host.new()
	root.add_child(host)
	var capture := Capture.new()
	capture.bytes = _synthetic()
	capture.metadata = _metadata(capture.bytes)
	var controller := PhotoController.new()
	controller.selection_value = capture.metadata.duplicate(true)
	var session := PhotoSession.new()
	var flow := Flow.new()
	flow.capture_override = capture
	flow.controller_override = controller
	flow.resume_store = _resume_store()
	flow.configure(host, session)
	host.add_child(flow)
	await flow.offer(_receipt(), Callable())
	_check(capture.reads == 1 and capture.count == 0 and controller.chooses == 0 and controller.uploads == 0, "restored selection reads exact native cache without recapture or upload")
	_check(host.photo_shown() and not host.button_named("PhotoSend").disabled, "restored valid JPEG is visibly previewed before Send becomes available")
	var saved_selection: Dictionary = controller.selection()
	capture.bytes = PackedByteArray([1, 2, 3])
	await flow._refresh_card(flow._generation)
	_check(not host.photo_shown() and host.button_named("PhotoSend").disabled, "changed or missing cached bytes cannot offer blind Send")
	await flow._share()
	_check(controller.uploads == 0 and controller.selection() == saved_selection and host.has_button("PhotoRetake") and host.has_button(Copy.PHOTO_NOT_NOW), "direct Send is guarded while unavailable selection remains recoverable by retake or later sending")
	capture.bytes = _synthetic()
	capture.metadata.width = 25
	await flow._refresh_card(flow._generation)
	_check(flow._local_preview.is_empty(), "read metadata mismatch cannot reuse a previous preview")
	capture.metadata = _metadata(capture.bytes)
	for capabilities: Dictionary in [{}, {"photo_uploads_enabled": false}]:
		session.capabilities = capabilities
		controller.metadata = {"sha256": HASH}
		await flow._refresh_card(flow._generation)
		_check(not flow._local_preview.is_empty() and host.button_named("PhotoSend").disabled and host.button_named("PhotoRetake").disabled, "absent or false capability leaves readable preview but disables new sending/capture")
		_check(host.button_named("PhotoSend").tooltip_text == Copy.REACTION_PHOTO_FLOW_E4147F1F1B98 and host.line().ends_with(Copy.PHOTO_UPLOADS_OFF), "Disabled uploads explain themselves in the tooltip and the card line")
		await flow._share()
		flow._open_camera()
		_check(controller.uploads == 0 and capture.count == 0 and host.has_button("PhotoRemove"), "disabled uploads cannot be bypassed; existing photo removal remains available")
		await flow._delete()
	_check(controller.deletes == 2, "deletion works when upload capability is absent or disabled")
	session.capabilities = {"photo_uploads_enabled": true}
	capture.hold_read = true
	flow._refresh_card(flow._generation)
	await process_frame
	flow._continue()
	capture.release_read.emit()
	await process_frame
	await process_frame
	_check(not flow.active and flow._local_preview.is_empty() and controller.uploads == 0, "late restored cache read after Skip cannot resurrect pixels or upload")
	_check(controller.selection() == saved_selection, "Continuing preserves the exact locally kept photo for later sharing")
	await flow.offer(_receipt(), Callable())
	_check(not host.button_named("PhotoSend").disabled and controller.uploads == 0, "Reopening a kept photo restores Send without silently uploading")
	flow.invalidate()
	host.queue_free()
	await process_frame

## The polaroid card fits landscape phones without scrolling. Under canvas_items/expand the
## canvas is 720 units tall from 800x360 (1600x720 units) to 1560x720 and 1280x720.
func _card_fit() -> void:
	var line := Copy.PHOTO_RECOVERED_LINE + "\n" + Copy.REACTION_PHOTO_FLOW_05242B763D6D + "\n" + Copy.PHOTO_UPLOADS_OFF
	for logical: Vector2 in [Vector2(1560, 720), Vector2(1280, 720), Vector2(1600, 720), Vector2(800, 420)]:
		var stage := Control.new()
		stage.size = logical
		root.add_child(stage)
		var card: Control = Polaroid.new()
		stage.add_child(card)
		card.build(Copy.PHOTO_MISSING_TITLE, line)
		card.add_primary(Copy.PHOTO_SEND, func(): pass, "send")
		card.add_icon("retake", Copy.PHOTO_RETAKE, func(): pass)
		card.add_secondary(Copy.PHOTO_NOT_NOW, func(): pass)
		card.add_extra(Copy.PHOTO_REMOVE, func(): pass)
		card.add_switch(Copy.PHOTO_ASK_TOGGLE, true)
		var status: Label = card.add_status()
		status.text = Copy.REACTION_PHOTO_FLOW_A2E7A1295771
		status.visible = true
		card.show_photo(_synthetic())
		for _i: int in 4: await process_frame
		var panel: Control = card._panel
		var drawn: Vector2 = panel.size * panel.scale
		var inside := Rect2(Vector2.ZERO, logical).grow(-Polaroid.EDGE + 1.0)
		var placed := Rect2(panel.get_global_position(), drawn) # The scaled origin, around the centre pivot.
		_check(card.find_children("*", "ScrollContainer", true, false).is_empty() and inside.encloses(placed), "Longest photo card fits %s without scrolling: %s" % [str(logical), str(placed)])
		if logical.y >= 720.0:
			_check(panel.scale == Vector2.ONE and drawn.x <= Polaroid.CARD_WIDTH, "Phone canvas %s needs no shrinking" % str(logical))
		else:
			_check(panel.scale.x < 1.0, "A smaller canvas shrinks the whole card instead of scrolling")
		var paper: Control = card.paper
		_check(is_equal_approx(paper.rotation_degrees, Polaroid.TILT_DEGREES) and card.photo_view.visible, "The polaroid holds the photo at its still tilt")
		stage.queue_free()
	var calm := Control.new()
	calm.size = Vector2(1280, 720)
	root.add_child(calm)
	var still: Control = Polaroid.new()
	still.reduced_motion = true
	calm.add_child(still)
	still.build(Copy.PHOTO_READY_TITLE, Copy.PHOTO_READY_LINE)
	still.show_photo(_synthetic(), true)
	_check(is_equal_approx(still.paper.rotation_degrees, Polaroid.TILT_DEGREES) and still.paper.scale == Vector2.ONE, "Reduced motion keeps the polaroid still when a photo lands")
	var moving: Control = Polaroid.new()
	calm.add_child(moving)
	moving.build(Copy.PHOTO_READY_TITLE, Copy.PHOTO_READY_LINE)
	moving.show_photo(_synthetic(), true)
	_check(moving.paper.scale != Vector2.ONE, "With motion on, a new photo settles into the polaroid")
	calm.queue_free()
	await process_frame

func _frame_fit() -> void:
	var old_size := root.size
	root.size = Vector2i(1280, 720)
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 12
	camera.position = Vector3(0, 0, 10)
	scene.add_child(camera)
	camera.make_current()
	var actor := Node3D.new()
	scene.add_child(actor)
	var session := PhotoSession.new()
	var controller := PhotoController.new()
	var strip := Strip.new()
	strip.controller_override = controller
	strip.configure(session)
	root.add_child(strip)
	var references := [{"room_id": ROOM, "turn_id": "t0-0-a", "recording_hash": HASH, "own": true, "player_slot": "p0"}]
	await process_frame
	for dimensions: Vector2i in [Vector2i(96, 96), Vector2i(60, 120), Vector2i(120, 60)]:
		var image := Image.create(dimensions.x, dimensions.y, false, Image.FORMAT_RGB8)
		image.fill(Color(0.2, 0.6, 0.4))
		controller.bytes = image.save_jpg_to_buffer(0.7)
		await strip.show_turns(references)
		_check(strip.get_child_count() == 1, "A valid photo creates one frame for " + str(dimensions))
		if strip.get_child_count() != 1: continue
		var bubble: Control = strip.get_child(0)
		var pictures: Array = bubble.get_children().filter(func(child: Node): return child is TextureRect)
		_check(pictures.size() == 1, "Photo frame contains exactly one image")
		if pictures.size() != 1: continue
		var picture: TextureRect = pictures[0]
		var pixels := picture.texture.get_size()
		var thumbnail := picture.texture.get_image()
		_check(thumbnail.get_pixel(0, 0).a == 0.0 and thumbnail.get_pixel(thumbnail.get_width() - 1, thumbnail.get_height() - 1).a == 0.0 and thumbnail.get_pixel(thumbnail.get_width() / 2, thumbnail.get_height() / 2).a == 1.0, "Only rounded thumbnail corners become transparent; the image center stays opaque")
		_check(bubble.size == pixels + Vector2(8, 8) and picture.position == Vector2(4, 4) and picture.size == pixels, "Frame fits actual image pixels with equal four-pixel padding for " + str(dimensions))
		_check(picture.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and absf(pixels.x / pixels.y - float(dimensions.x) / dimensions.y) < 0.02, "Square, portrait and landscape images retain their complete aspect ratio")
		_check(bubble.size.x <= Strip.BUBBLE_SIZE.x and bubble.size.y <= Strip.BUBBLE_SIZE.y, "Fitted photo stays inside the existing HUD size limit")
		strip.position_over_spirits(camera, {"p0": actor}, Rect2(0, 0, 1280, 720))
		var anchor := strip.get_global_transform_with_canvas().affine_inverse() * camera.unproject_position(actor.global_position + Vector3(0, 1.5, 0))
		_check(bubble.visible and bubble.position.is_equal_approx(anchor - Vector2(bubble.size.x * 0.5, bubble.size.y + 12)), "Fitted frame follows the spirit using its own dimensions")
		var tails: Array = bubble.get_children().filter(func(child: Node): return child is Polygon2D)
		_check(tails.size() == 1 and tails[0].polygon[2] == Vector2(bubble.size.x * 0.5, bubble.size.y + 7), "Photo pointer stays centered beneath each fitted frame")
	strip.queue_free()
	scene.queue_free()
	root.size = old_size
	await process_frame

func _strip() -> void:
	var session := PhotoSession.new()
	var controller := PhotoController.new()
	controller.bytes = _synthetic()
	var strip := Strip.new()
	strip.controller_override = controller
	strip.configure(session)
	root.add_child(strip)
	var references := [{"room_id": ROOM, "turn_id": "t0-0-a", "recording_hash": HASH, "own": true, "player_slot": "p1"}, {"room_id": ROOM, "turn_id": "t0-0-b", "recording_hash": HASH, "own": false, "player_slot": "p0"}]
	await strip.show_turns(references)
	_check(strip.visible and strip.get_child_count() == 2, "verified replay can show compact own and partner images")
	_check(strip.get_child(0).get_node("EditPhoto") is Button and not strip.get_child(0).get_node("EditPhoto").disabled, "own photo edits enabled after read batch releases transport")
	_check(strip.get_child(1).mouse_filter == Control.MOUSE_FILTER_IGNORE and strip.get_child(1).get_node_or_null("EditPhoto") == null, "partner bubble never intercepts pointer input")
	await _bubble_placement(strip)
	var reads_before := controller.read_targets.size()
	controller.hold_read = true
	strip.show_turns(references)
	await process_frame
	var superseded: Array = references.duplicate(true)
	superseded[0].turn_id = "t0-1-a"
	superseded[1].turn_id = "t0-1-b"
	strip.show_turns(superseded)
	var latest: Array = references.duplicate(true)
	latest[0].turn_id = "t1-1-a"
	latest[1].turn_id = "t1-1-b"
	strip.show_turns(latest)
	_check(controller.read_targets.size() == reads_before + 1 and strip.get_child_count() == 0, "new replay coalesces behind the old transport owner without another read")
	controller.release.emit()
	await process_frame
	_check(controller.read_collisions == 0 and controller.read_targets.slice(reads_before) == ["t0-0-a", "t1-1-a", "t1-1-b"], "old request drains before only the latest exact replay context is read")
	_check(strip.get_child_count() == 2 and strip.get_child(0).get_meta("reference").turn_id == "t1-1-a", "queued current photos appear without requiring another replay or refresh")
	controller.hold_read = true
	strip.show_turns(references)
	await process_frame
	strip.clear()
	controller.release.emit()
	await process_frame
	_check(strip.get_child_count() == 0 and not strip.visible, "late thumbnail after stage navigation cannot reappear")
	controller.hold_read = true
	strip.show_turns(references)
	await process_frame
	session.epoch += 1
	controller.release.emit()
	await process_frame
	_check(strip.get_child_count() == 0, "changed identity epoch suppresses late replay photo")
	var now := [0]
	strip.clock_ms = func() -> int: return now[0]
	controller.hold_read = true
	strip.show_turns(references)
	await process_frame
	strip.show_turns(latest)
	reads_before = controller.read_targets.size()
	now[0] = Strip.WAIT_LIMIT_MS + 1
	controller.release.emit()
	await process_frame
	_check(not strip._draining and strip.get_child_count() == 0 and controller.read_targets.size() == reads_before, "expired queued context is dropped after old owner drains, with no retries")
	controller.bytes = PackedByteArray()
	await strip.show_turns(references)
	_check(strip.get_child_count() == 0, "missing photos show no floating placeholders for either player")
	reads_before = controller.read_targets.size()
	var invalid: Array = references.duplicate(true)
	invalid[0].erase("player_slot")
	await strip.show_turns(invalid)
	invalid[0].player_slot = "p0"
	await strip.show_turns(invalid)
	_check(controller.read_targets.size() == reads_before, "missing or ambiguous player slots cannot fetch or misattribute a bubble")
	strip.queue_free()
	await process_frame

func _bubble_placement(strip: Control) -> void:
	var old_size := root.size
	root.size = Vector2i(1280, 720)
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 12
	camera.position = Vector3(0, 0, 10)
	scene.add_child(camera)
	camera.make_current()
	var p0 := Node3D.new()
	var p1 := Node3D.new()
	scene.add_child(p0)
	scene.add_child(p1)
	var own_badge := Label3D.new()
	own_badge.text = "You"
	own_badge.set_meta("replay_role_badge", true)
	p1.add_child(own_badge)
	var hidden_badge := Label3D.new()
	hidden_badge.set_meta("replay_role_badge", true)
	hidden_badge.hide()
	p0.add_child(hidden_badge)
	var unrelated := Label3D.new()
	unrelated.text = "Unrelated hint"
	p1.add_child(unrelated)
	p0.position.x = -2
	p1.position.x = 2
	var actors := {"p0": p0, "p1": p1}
	strip.position = Vector2(80, 20)
	strip.scale = Vector2(1.25, 1.25)
	var safe := Rect2(0, 0, 900, 500)
	await process_frame
	strip.position_over_spirits(camera, actors, safe)
	var own: Control = strip.get_child(0)
	var partner: Control = strip.get_child(1)
	var projected := strip.get_global_transform_with_canvas().affine_inverse() * camera.unproject_position(p1.global_position + Vector3(0, 1.5, 0))
	_check(own.visible and partner.visible and own.position.is_equal_approx(projected - Vector2(own.size.x * 0.5, own.size.y + 12)), "real camera projection follows verified p1 despite reference order and scaled/inset canvas")
	_check(own.position.x > partner.position.x and own.size.x <= Strip.BUBBLE_SIZE.x and own.size.y <= Strip.BUBBLE_SIZE.y, "fitted photo frames follow distinct physical spirits inside their HUD limits")
	_check(not own_badge.visible and not hidden_badge.visible and unrelated.visible, "visible bubble suppresses only its tagged role badge, preserving unrelated labels")
	strip.position_over_spirits(camera, actors, safe)
	_check(not own_badge.visible, "repeated positioning does not replace original badge visibility with temporary hidden state")
	var edits: Array = []
	strip.edit_requested.connect(func(reference: Dictionary): edits.append(reference))
	own.get_node("EditPhoto").pressed.emit()
	_check(edits.size() == 1 and edits[0].player_slot == "p1" and edits[0].turn_id == "t0-0-a", "own bubble click retains exact accepted turn identity")
	var blocked: Array[Rect2] = [Rect2(own.position, own.size)]
	strip.position_over_spirits(camera, actors, safe, blocked)
	_check(not own.visible and partner.visible, "bubble hides instead of covering an essential HUD control")
	_check(own_badge.visible and not hidden_badge.visible, "HUD exclusion restores exact prior role visibility for only the hidden bubble")
	p1.position.x = 100
	strip.position_over_spirits(camera, actors, safe)
	_check(not own.visible, "off-screen spirit has no edge-clamped misleading photo")
	_check(own_badge.visible, "offscreen photo cannot leave its role badge suppressed")
	p1.position = Vector3(2, 0, 20)
	strip.position_over_spirits(camera, actors, safe)
	_check(not own.visible, "spirit behind camera cannot display photo")
	p1.position = p0.position
	strip.position_over_spirits(camera, actors, safe)
	_check(own.visible and not partner.visible, "overlapping spirit photos do not cover one another")
	_check(not own_badge.visible and not hidden_badge.visible, "hidden-by-default partner badge remains hidden when its bubble is obscured")
	strip.hide()
	_check(own_badge.visible and not hidden_badge.visible and strip._hidden_badges.is_empty(), "hiding replay photo overlay restores exact badge state immediately")
	strip.show()
	strip.position_over_spirits(camera, actors, safe)
	strip.clear()
	_check(own_badge.visible and not hidden_badge.visible and strip._hidden_badges.is_empty(), "clearing or changing replay context restores labels without enabling previously hidden badges")
	scene.queue_free()
	root.size = old_size
	await process_frame

func _accepted_hook() -> void:
	var preview := TestPreview.new()
	preview.set_process(false)
	preview.set_physics_process(false)
	var session := PhotoSession.new()
	var coordinator := GameCoordinator.new()
	session.coordinator = coordinator
	var offer := Offer.new()
	preview.online_session = session
	preview.journey = coordinator
	preview.reaction_photos = offer
	preview.add_child(offer)
	root.add_child(preview)
	await preview._accept()
	_check(coordinator.commits == 1 and offer.offers == 1 and preview.continued == 0, "real accept hook offers photo only after confirmed game commit")
	offer.continuation.call()
	_check(preview.continued == 1 and coordinator.commits == 1, "photo continuation cannot recommit gameplay")
	coordinator.accepted = false
	await preview._accept()
	_check(offer.offers == 1 and preview.waiting == 1, "unconfirmed game request never offers photo")
	var card := VBoxContainer.new()
	preview.add_child(card)
	preview.room_page.add_room_action(card, "photo")
	_check(card.get_child_count() == 1 and card.get_child(0).text == "Photo for your last contribution", "own photo can be revisited before partner finishes replay pair")
	preview.overlay = Control.new()
	preview.add_child(preview.overlay)
	preview.hud = Control.new()
	preview.add_child(preview.hud)
	preview.mode = "replay"
	preview._replay_context = coordinator.playback_context()
	preview.running = true
	preview.replay_pair_index = 0
	var prior_clears := preview.photo_clears
	preview._edit_replay_photo({"room_id": ROOM, "turn_id": "t0-0-a", "recording_hash": HASH})
	_check(preview.photo_clears == prior_clears + 1, "opening photo edit immediately clears previous replay pixels")
	offer.continuation.call()
	_check(preview.photo_loads == 1 and preview.running and preview.mode == "replay", "return after remove/replace reloads current thumbnails without resetting replay")
	preview.identity_invalidated()
	_check(not offer.active, "existing main identity hook invalidates child photo flow")
	preview.queue_free()
	await process_frame

## Android Back or Esc on the photo card answers the card the way its own secondary button does.
func _back_on_card() -> void:
	var host := Host.new()
	root.add_child(host)
	var capture := Capture.new()
	capture.bytes = _synthetic()
	capture.metadata = _metadata(capture.bytes)
	var controller := PhotoController.new()
	controller.bytes = capture.bytes
	var flow := Flow.new()
	flow.capture_override = capture
	flow.controller_override = controller
	flow.resume_store = _resume_store()
	flow.configure(host, PhotoSession.new())
	host.add_child(flow)
	_check(not flow.back(), "Back is not the photo card's while no card is open")
	var before := continuations
	await flow.offer(_receipt(), _continued)
	_check(flow.back() and not flow.active and continuations == before + 1 and controller.uploads == 0, "Back on the first card is Skip: the game goes on and nothing is sent")
	await flow.offer(_receipt(), _continued)
	flow._open_camera()
	capture.kept.emit(flow._capture_request, capture.metadata)
	for _i: int in 3: await process_frame
	_check(host.has_button(Copy.PHOTO_SEND), "A kept photo waits with Send with turn")
	_check(flow.back() and not flow.active and continuations == before + 2 and controller.uploads == 0 and controller.selection().photo_id == PHOTO, "Back on the kept photo is Not now: the photo stays with the turn, unsent")
	await flow.offer(_receipt(), _continued)
	controller.metadata = {"sha256": HASH}
	flow._show_card()
	flow._confirm_delete()
	_check(host.has_button("PhotoRemoveConfirm"), "The remove question is open")
	_check(flow.back() and flow.active and controller.deletes == 0 and host.has_button("PhotoRemove") and not host.has_button("PhotoRemoveConfirm"), "Back on the remove question keeps the photo and returns to the card")
	flow._terms_screen = CanvasLayer.new()
	flow.add_child(flow._terms_screen)
	var shown: Control = host.card
	_check(flow.back() and flow.active and host.card == shown and continuations == before + 2, "Back over the photo rules screen is left to that screen")
	flow._terms_screen.free()
	flow._continue()
	controller.metadata = {}
	host.queue_free()
	await process_frame

## Back in the room while the photo card is open stays in the room.
func _back_in_room() -> void:
	var preview := TestPreview.new()
	preview.set_process(false)
	preview.set_physics_process(false)
	var offer := Offer.new()
	preview.online_session = PhotoSession.new()
	preview.journey = GameCoordinator.new()
	preview.reaction_photos = offer
	preview.add_child(offer)
	root.add_child(preview)
	var left: Array[bool] = []
	preview.closed.connect(func(): left.append(true))
	preview.mode = "photo"
	offer.active = true
	preview.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(offer.backs == 1 and left.is_empty() and not preview._leaving, "Android Back on the photo card goes to the card, not out of the room")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	preview._unhandled_key_input(escape)
	_check(offer.backs == 2 and left.is_empty() and not preview._leaving, "Esc on the photo card goes to the card, not out of the room")
	preview.mode = "ready"
	_check(not preview._photo_back() and offer.backs == 2, "Outside the photo card Back keeps its usual meaning")
	preview.queue_free()
	await process_frame

func _session_references() -> void:
	var api := Api.new()
	var memory := Memory.new()
	var photo_store := Memory.new()
	var session := Session.new(api, func() -> Dictionary: return {"ready": true, "player_id": OWNER, "epoch": 1}, memory)
	session.photo_store = photo_store
	# Establish the existing lobby identity without any network request.
	_check(session.photo_identity().player_id == OWNER and session._ready(), "session photo identity uses existing owner readiness")
	session.capabilities = {"photo_uploads_enabled": true} # after the bind, which clears capabilities
	var coordinator := PairCoordinator.new()
	var a: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v2/relay-a.json"))
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v2/relay-b.json"))
	coordinator.start = {"stage_index": 1, "proof": {"a": a, "b": b, "previous_checkpoint": {"stage_index": 0}}}
	coordinator.room = {"room_id": ROOM, "branch": 4, "host_id": OWNER, "guest_id": GUEST, "completed_pair_ids": ["p1-0"]}
	session.coordinator = coordinator
	var references: Array = session.replay_photo_turns(0, {"a": a, "b": b})
	_check(references.size() == 2 and references[0].turn_id == "t1-0-a", "replay photos bind retained pair branch rather than latest room branch")
	_check(references[0].own and not references[1].own, "photo ownership follows stable player slots")
	_check(references[0].player_slot == a.player_slot and references[1].player_slot == b.player_slot, "bubble slots come from exact verified recordings, never role order")
	var changed: Dictionary = b.duplicate(true)
	changed.recording_hash = HASH
	_check(session.replay_photo_turns(0, {"a": a, "b": changed}).is_empty(), "unverified replacement pair cannot select photos")
	var scope := "turn-photo-v1:" + OWNER + ":" + ROOM + ":t1-0-a"
	photo_store.values[scope] = {"schema_version": 1, "target": {"room_id": ROOM, "owner_player_id": OWNER, "turn_id": "t1-0-a", "recording_hash": a.recording_hash, "gameplay_key": KEY}}
	_check(session.local_photo_key(ROOM, "t1-0-a", a.recording_hash) == KEY, "local journal locates exact accepted receipt for later own edit")
	_check(session.local_photo_key(ROOM, "t1-0-a", HASH) == "", "local receipt lookup rejects another recording hash")
	var controller: RefCounted = session.create_photo_controller(Callable())
	controller._owner = OWNER
	session.invalidate_identity()
	_check(controller._owner == "" and coordinator.invalidated, "session invalidation retires registered photo and gameplay controllers")
	_check(memory.values.is_empty(), "photo lookup does not alter gameplay/lobby storage")
	api.free()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

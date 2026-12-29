extends Node
## Account & recovery: what Settings > Account & recovery shows and does
## inline (recovery details, the hosting access check, Photo transfer and
## Reports), identity recovery and online identity deletion with its device
## cleanup.
##
## Main hosts it as a child and keeps the identity itself. The flow reads and
## writes Main's identity state and services through this host contract (read
## at call time, so Main or a test can swap a service):
## - services: api, secrets, saves, purchases, relay_session,
##   hosting_notification_preferences, friend_nicknames, config, store_flow
##   (restore_purchases, add_store_elsewhere with
##   Settings' button)
## - identity: IdentityReadState, identity_read_state, identity_data,
##   identity_loading, identity_busy, identity_restart_required,
##   pending_recovery, pending_recovery_unusable, recovery_read_failed,
##   deleted_identity_owner, _ensure_identity,
##   _load_saved_identity, _invalidate_relay_identity, _await_secret,
##   _play_store_enabled
## - screen: mode
## - settings_flow (flow to flow): view_token, view_current, refresh. Its rows
##   table (presentation/settings_rows.gd) calls this flow's panel_state and
##   inline actions, which draw into the box under their row.
## - card kit: _card, _label, _paragraph, _button, _back_button, _toast
## - node: get_tree (frames and Close After You), add_child (the photo cleanup
##   node stays Main's child)
## Its own screens (recovery, deletion, cleanup) go back to Settings through
## settings_requested, which Main opens on Account & recovery.
## Main asks holds_back() before Android Back or Escape.
##
## A phone that has a friend code replaces it only after the player kept its recovery details
## (recovery_kept): Recover identity asks first, and so does Play Games / Game Center's "Use the
## linked one" (presentation/platform_games_flow.gd).
##
## Recovery codes and device tokens never reach a log or the ordinary save;
## their formats live in RecoveryDetails. Every reveal and copy of the code goes
## through `guard` (services/recovery_guard.gd): the phone's screen lock first,
## Android's private screen while it shows. Main calls application_paused() and
## application_resumed() so shown details hide when the app goes to the background.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RecoveryGuard = preload("res://services/recovery_guard.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const RecoveryDetails = preload("res://services/recovery_details.gd")
const DeletedPhotos = preload("res://services/deleted_identity_photo_cleanup.gd")
const DeletedCaches = preload("res://services/deleted_identity_cache_cleanup.gd")
const DeletedAck = preload("res://services/deleted_identity_ack.gd")
const DeletedAsk = preload("res://services/deleted_identity_ask.gd")
const Typed = preload("res://services/typed_values.gd")
const DeletedStores = preload("res://services/deleted_identity_stores.gd")
const SettingsKit = preload("res://presentation/settings_kit.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const KeyboardLift = preload("res://presentation/kit/keyboard_lift.gd")
const CREAM := UiTokens.CREAM
const MUTED := Color("9dbeb4")
## Main's mode on each screen of this flow. "account" is the delete confirmation.
const MODE_ACCOUNT := "account"
const MODE_ACCOUNT_LOADING := "account_loading"
const MODE_RECOVERY_DETAILS := "recovery_details"
const MODE_RECOVERY_FORM := "recovery_form"
## Recover identity on a phone that has a friend code: keep its recovery details first.
const MODE_RECOVERY_KEEP := "recovery_keep"
const MODE_RECOVERY := "recovery"
## The warning before a saved recovery is stopped, and the stop itself.
const MODE_RECOVERY_DISCARD := "recovery_discard"
const MODE_IDENTITY_DELETING := "identity_deleting"
const MODE_ACCOUNT_CLEANUP := "account_cleanup"

signal settings_requested
signal photo_transfer_requested
signal safety_requested

var host: Node
var recovery_replace_allowed := false
var recovery_copy_busy := false
var recovery_acknowledged := false
## The in-memory proposal was made in this session and has not been sent yet.
var recovery_unsent := false
## Secure storage holds a request the server refused for good (or a later
## proposal that was never sent). Cleared once a new proposal is stored.
var recovery_stored_refused := false
var recovery_discard_busy := false
var deletion_cleanup_busy := false
var deletion_photo_cleanup: Node
var deletion_cache_cleanup: RefCounted
## True while Check hosting access waits for the server; its row rests meanwhile.
var hosting_check_busy := false
## The recovery code's screen lock, private screen and clipboard clean-up.
var guard: RefCounted
## True while the Settings recovery row waits for the screen lock.
var recovery_reveal_busy := false
## The Settings box (and its row) showing the details, hidden again on pause.
var _shown_detail: WeakRef
var _shown_row: WeakRef
## The friend code whose recovery details the player kept this session (copied, or shown and
## confirmed): only it may be replaced by a recovery or a restore.
var _kept_player := ""
## The keep step showed the details on screen (its "I kept it" waits for that or a copy).
var _keep_shown := false
## The deletion being cleaned up was refused, not confirmed (DeletedAsk).
var deletion_unreachable := false

func _init(main: Node = null) -> void:
	host = main
	guard = RecoveryGuard.new(main)

## Deletion and its device cleanup cannot be left with Back.
func holds_back() -> bool:
	return host.mode == MODE_IDENTITY_DELETING or deletion_cleanup_busy

## Which Account & recovery rows Settings shows: "cleanup" (a deleted
## identity's device cleanup is unfinished), "pending" (a recovery waits),
## "restart" (the app must reopen), "ready" (an identity), "missing" (none
## yet), "unread" (a saved one could not be read) or "offline" (no service).
func panel_state() -> String:
	if host.saves.data.has(DeletedPhotos.MARKER_KEY) or not host.deleted_identity_owner.is_empty(): return "cleanup"
	if not host.pending_recovery.is_empty(): return "pending"
	if host.identity_restart_required: return "restart"
	if not host.api.player_id.is_empty(): return "ready"
	if host.api.configured() and host.secrets.is_available():
		return "missing" if host.identity_read_state == host.IdentityReadState.MISSING else "unread"
	return "offline"

## The saved identity has not been read yet (cleanup offers to check it).
func identity_unread() -> bool:
	return host.identity_read_state not in [host.IdentityReadState.LOADED, host.IdentityReadState.MISSING] and not host.identity_loading

func _back_to_account() -> void:
	settings_requested.emit()

func create_identity() -> void:
	if await host._ensure_identity(Callable(), false): _back_to_account()

func open_photo_transfer() -> void:
	photo_transfer_requested.emit()

func open_safety() -> void:
	safety_requested.emit()

func retry_saved_identity() -> void:
	host._load_saved_identity()
	host.mode=MODE_ACCOUNT_LOADING
	var card: VBoxContainer = host._card()
	card.add_child(host._label(PlayerCopy.MAIN_199D5695599E,30,CREAM,true))
	card.add_child(host._back_button("Back",_back_to_account,false,host.BACK_LOOK))
	var deadline := Time.get_ticks_msec()+10000
	while host.identity_loading and Time.get_ticks_msec()<deadline:
		await host.get_tree().process_frame
	if host.mode==MODE_ACCOUNT_LOADING:
		_back_to_account()

static func _fill(detail: VBoxContainer, items: Array) -> void:
	for child: Node in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	for item: Control in items: detail.add_child(item)
	detail.visible = not items.is_empty()

## Check hosting access: asks the server once, and shows its answer in
## `detail`, the box under the row. One check at a time.
func check_hosting_access(detail: VBoxContainer) -> void:
	if hosting_check_busy: return
	# Checking an existing purchase must not create or replace an identity.
	if host.identity_restart_required or host.identity_loading or host.identity_busy:
		host._toast(PlayerCopy.MAIN_3A0D8776E06F)
		return
	if host.api.player_id.is_empty() or host.api.device_token.is_empty():
		host._toast(PlayerCopy.MAIN_F64C9883094A)
		return
	if not is_instance_valid(detail): return
	_fill(detail, [SettingsKit.detail_text(PlayerCopy.SETTINGS_HOSTING_CHECKING, true), SettingsKit.detail_text(PlayerCopy.MAIN_65352AE6EE21)])
	var view: int = host.settings_flow.view_token()
	var player_id: String=host.api.player_id
	hosting_check_busy = true
	host.settings_flow.refresh()
	var response: Dictionary=await host.api.request_json(HTTPClient.METHOD_GET,"/v1/entitlement")
	hosting_check_busy = false
	# A late response must not pull the player out of another screen or apply
	# the previous identity's purchase result after account recovery.
	if not host.settings_flow.view_current(view) or not is_instance_valid(detail) or player_id!=host.api.player_id or host.identity_restart_required:
		return
	host.settings_flow.refresh()
	show_hosting_access(detail, response)

## The server's answer, in the box under the hosting access row.
func show_hosting_access(detail: VBoxContainer, response: Dictionary) -> void:
	if not is_instance_valid(detail): return
	var items: Array = []
	var data: Variant=response.get("data")
	var verified: bool=Typed.equal(response.get("ok",false), true) and data is Dictionary and Typed.equal(data.get("status"), "verified") and data.get("full_journey") is bool
	var elsewhere := false
	if verified and data.full_journey:
		items.append(SettingsKit.detail_text("Full Journey confirmed",true))
		items.append(SettingsKit.detail_text(PlayerCopy.MAIN_632FFB4BA5D4 % ChapterUnlocks.hostable_count(true)))
	elif verified:
		items.append(SettingsKit.detail_text("Introductory hosting",true))
		if host._play_store_enabled():
			items.append(SettingsKit.detail_text(PlayerCopy.MAIN_5DCCD071AE03 % ChapterUnlocks.hostable_count(false)))
		else:
			elsewhere = true
	else:
		items.append(SettingsKit.detail_text(PlayerCopy.MAIN_618916283742,true))
		items.append(SettingsKit.detail_text(PlayerCopy.MAIN_AA2B015D5D95))
	# Server verification describes hosting only. It never changes or clears
	# the separate RevenueCat SDK entitlement used for local solo play.
	_fill(detail, items)
	if elsewhere:
		host.store_flow.add_store_elsewhere(detail, SettingsKit.detail_button)
		detail.visible = detail.get_child_count() > 0

## The recovery details row: after the phone's screen lock, shows the identity
## and its recovery code in place, with Copy; a second tap hides them again.
func toggle_recovery_details(detail: VBoxContainer, row: Control) -> void:
	if detail.visible:
		_hide_recovery_row(detail, row)
		return
	if recovery_reveal_busy: return
	recovery_reveal_busy = true
	var view: int = host.settings_flow.view_token()
	var answer: int = await guard.unlock()
	recovery_reveal_busy = false
	if answer != RecoveryGuard.ALLOWED:
		if answer == RecoveryGuard.REFUSED: host._toast(PlayerCopy.RECOVERY_LOCKED)
		return
	# The prompt may have outlived this Settings view; the unlock holds, so the
	# next tap on the redrawn row shows them without asking again.
	if not host.settings_flow.view_current(view) or not is_instance_valid(detail) or not is_instance_valid(row) or detail.visible: return
	var player := str(host.identity_data.get("player_id",""))
	var code := str(host.identity_data.get("recovery_code",""))
	var items: Array = [SettingsKit.detail_text(PlayerCopy.MAIN_4E6353EBBDB9,true), SettingsKit.detail_text(PlayerCopy.MAIN_B1B6CAA8087E)]
	for entry: Array in [["Identity",player],["Recovery code",code]]:
		items.append(SettingsKit.detail_text(entry[0]))
		items.append(SettingsKit.detail_field(entry[1]))
	var copy := SettingsKit.detail_button("Copy recovery details",func(): copy_recovery_details(player,code))
	copy.disabled = not _copyable(player, code)
	items.append(copy)
	_fill(detail, items)
	guard.protect(detail)
	_shown_detail = weakref(detail)
	_shown_row = weakref(row)
	var label := row.find_child("Label", true, false) as Label
	if label != null: label.text = PlayerCopy.SETTINGS_RECOVERY_DETAILS_HIDE

func _hide_recovery_row(detail: VBoxContainer, row: Control) -> void:
	_fill(detail, [])
	var label := row.find_child("Label", true, false) as Label if is_instance_valid(row) else null
	if label != null: label.text = PlayerCopy.SETTINGS_RECOVERY_DETAILS

## The app went to the background: shown details hide (so the app switcher's
## picture never holds them) and the next look asks for the screen lock again.
func application_paused() -> void:
	guard.lock()
	var detail: Variant = _shown_detail.get_ref() if _shown_detail != null else null
	if detail is VBoxContainer and detail.visible:
		_hide_recovery_row(detail, _shown_row.get_ref() if _shown_row != null else null)
	if host.mode == MODE_RECOVERY_DETAILS: _recovery_details_card(false)
	if host.mode == MODE_RECOVERY_KEEP: _keep_card(false)

func application_resumed() -> void:
	guard.resumed()

static func _copyable(player: String, code: String) -> bool:
	return Typed.valid_id(player) and RecoveryDetails.field_matches(code,RecoveryDetails.SECRET_PATTERN)

## Recovery details on a screen of their own, for the recovery steps that
## happen outside Settings (a restart, a storage failure, a new identity).
## The phone's screen lock comes first; without it the current screen stays.
func show_recovery_details() -> void:
	var screen: String = host.mode
	var answer: int = await guard.unlock()
	if answer != RecoveryGuard.ALLOWED:
		if answer == RecoveryGuard.REFUSED: host._toast(PlayerCopy.RECOVERY_LOCKED)
		return
	if host.mode != screen: return
	_recovery_details_card(true)

## shown false: the same screen with the two fields empty, after the app went to
## the background, and a button to show them again.
func _recovery_details_card(shown: bool) -> void:
	host.mode=MODE_RECOVERY_DETAILS
	var card: VBoxContainer = host._card(680)
	card.add_child(host._label(PlayerCopy.MAIN_4E6353EBBDB9,32,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_B1B6CAA8087E,580))
	var player := str(host.identity_data.get("player_id",""))
	var code := str(host.identity_data.get("recovery_code",""))
	for entry: Array in [["Identity",player],["Recovery code",code]]:
		card.add_child(host._label(entry[0],18,MUTED))
		var field := LineEdit.new()
		field.text=entry[1] if shown else ""
		field.editable=false
		field.custom_minimum_size=Vector2(580,48)
		card.add_child(field)
	if not shown:
		card.add_child(host._button(PlayerCopy.SETTINGS_RECOVERY_DETAILS,show_recovery_details,false))
	var copy: Button = host._button("Copy recovery details",func(): copy_recovery_details(player,code))
	copy.disabled=not _copyable(player,code)
	card.add_child(copy)
	card.add_child(host._back_button("Back",_back_to_account,false,host.BACK_LOOK))
	if shown: guard.protect(card)

## The one copy of the recovery details, for every screen that offers it (here and
## platform_games_flow's choice): the screen lock first, then the native copy. True
## once the details are on the clipboard.
func copy_recovery_details(player: String, code: String) -> bool:
	if recovery_copy_busy:
		return false
	if not _copy_allowed(player, code):
		host._toast(PlayerCopy.MAIN_6F5191162022)
		return false
	recovery_copy_busy=true
	var result: Dictionary=await guard.copy(player,code,_copy_allowed.bind(player,code))
	recovery_copy_busy=false
	var copied: bool=result.get("ok",false) and Typed.equal(result.get("payload",{}).get("copied"), true)
	if copied:
		host._toast(PlayerCopy.MAIN_B3745871EB1C)
	elif result.get("code","")==RecoveryGuard.NOT_CONFIRMED:
		host._toast(PlayerCopy.RECOVERY_LOCKED)
	elif result.get("code","")==RecoveryGuard.NOT_CURRENT:
		host._toast(PlayerCopy.MAIN_6F5191162022)
	elif result.get("code","")!=RecoveryGuard.WAITING_CODE:
		host._toast(PlayerCopy.MAIN_A77FFD68F5E6)
	return copied

## These are the current, final recovery details (no unconfirmed rotation pending).
func _copy_allowed(player: String, code: String) -> bool:
	return not host.identity_busy and (host.pending_recovery.is_empty() or _can_copy_acknowledged_recovery()) and player==host.identity_data.get("player_id","") and code==host.identity_data.get("recovery_code","") and Typed.valid_id(player) and RecoveryDetails.field_matches(code,RecoveryDetails.SECRET_PATTERN)

func _can_copy_acknowledged_recovery() -> bool:
	# If secure storage fails after the server confirms rotation, the new code
	# is already current. Let the player copy it from the recovery error screen.
	var request: Dictionary=host.pending_recovery.get("request",{})
	return recovery_acknowledged and not request.is_empty() and host.identity_data.get("player_id")==request.get("player_id") and host.identity_data.get("recovery_code")==request.get("next_recovery_code") and host.identity_data.get("device_token")==request.get("next_device_token")

## Whether this phone's friend code may be replaced: it has none, or its recovery details were kept.
func recovery_kept() -> bool:
	var player := str(host.identity_data.get("player_id",""))
	return host.api.player_id.is_empty() or (not _kept_player.is_empty() and _kept_player == player)

## Copies this phone's recovery details through the one guarded copy; a confirmed copy counts as kept.
func keep_recovery_details() -> bool:
	var player := str(host.identity_data.get("player_id",""))
	var copied := await copy_recovery_details(player,str(host.identity_data.get("recovery_code","")))
	if copied: _kept_player = player
	return copied

## Recover identity on a phone that has a friend code: its recovery details first (shown behind the
## screen lock, or copied), then "I kept it", then the form.
func show_keep_current_code() -> void:
	_keep_shown = false
	_keep_card(false)

## The keep step's card; `shown` puts the details on it (after the screen lock).
func _keep_card(shown: bool) -> void:
	host.mode=MODE_RECOVERY_KEEP
	_keep_shown = _keep_shown or shown
	var card: VBoxContainer = host._card(680)
	card.add_child(host._label(PlayerCopy.RECOVERY_KEEP_TITLE,32,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.RECOVERY_KEEP_BODY,580))
	var player := str(host.identity_data.get("player_id",""))
	var code := str(host.identity_data.get("recovery_code",""))
	if shown:
		for entry: Array in [["Identity",player],["Recovery code",code]]:
			card.add_child(host._label(entry[0],18,MUTED))
			var field := LineEdit.new()
			field.text=entry[1]
			field.editable=false
			field.custom_minimum_size=Vector2(580,48)
			card.add_child(field)
	else:
		card.add_child(host._button(PlayerCopy.SETTINGS_RECOVERY_DETAILS,_show_kept_code,false))
	var copy: Button = host._button("Copy recovery details",func():
		if await keep_recovery_details() and host.mode==MODE_RECOVERY_KEEP: _keep_card(false))
	copy.disabled=not _copyable(player,code)
	card.add_child(copy)
	var kept: Button = host._button(PlayerCopy.RECOVERY_KEEP_CONFIRM,func():
		if host.mode!=MODE_RECOVERY_KEEP or not (_keep_shown or recovery_kept()): return
		_kept_player=player
		show_recovery_form())
	kept.name="RecoveryKept"
	kept.disabled=not (_keep_shown or recovery_kept())
	card.add_child(kept)
	card.add_child(host._back_button("Back",_back_to_account,false,host.BACK_LOOK))
	if shown: guard.protect(card)

func _show_kept_code() -> void:
	var answer: int = await guard.unlock()
	if answer != RecoveryGuard.ALLOWED:
		if answer == RecoveryGuard.REFUSED: host._toast(PlayerCopy.RECOVERY_LOCKED)
		return
	if host.mode == MODE_RECOVERY_KEEP: _keep_card(true)

func show_recovery_form() -> void:
	# A friend code on this phone is replaced only once its recovery details were kept.
	if host.pending_recovery.is_empty() and not recovery_kept():
		show_keep_current_code()
		return
	host.mode=MODE_RECOVERY_FORM
	var card: VBoxContainer = host._card()
	card.add_child(host._label("Welcome back.",34,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_01C351256351))
	var player := LineEdit.new()
	player.name="RecoveryIdentity"
	player.placeholder_text="Identity"
	player.custom_minimum_size.y=48
	var code := LineEdit.new()
	code.name="RecoveryCode"
	code.placeholder_text="Recovery code"
	code.secret=true
	code.custom_minimum_size.y=48
	KeyboardLift.attach(player)
	KeyboardLift.attach(code)
	var status: Label = host._paragraph(PlayerCopy.MAIN_41C32AF5A224)
	status.name="RecoveryImportStatus"
	card.add_child(host._button("Paste recovery details",func(): import_recovery_details(DisplayServer.clipboard_get(),player,code,status),false))
	card.add_child(player)
	card.add_child(code)
	# Also accept the system Paste action in either field. Android may flatten
	# line breaks in a LineEdit; the local parser accepts that copied format.
	for field: LineEdit in [player,code]:
		field.text_changed.connect(func(text: String):
			if not RecoveryDetails.parse(text).is_empty():
				import_recovery_details(text,player,code,status)
		)
	card.add_child(status)
	card.add_child(host._button("Recover identity",func(): recover_identity(player.text.strip_edges(),code.text.strip_edges())))
	card.add_child(host._back_button("Cancel",_back_to_account,false))
	# The pasted code sits in the form, so it gets the private screen too. It stays
	# on a pause: the player may leave to fetch the code.
	guard.protect(card)

## Fills the form from pasted details, then takes them off the clipboard.
func import_recovery_details(text: String, player: LineEdit, code: LineEdit, status: Label) -> void:
	var details: Dictionary=RecoveryDetails.parse(text)
	if details.is_empty():
		status.text=PlayerCopy.MAIN_B3DD2F6125BC
		return
	guard.clear_clip(details.recovery_code)
	player.text=details.player_id
	code.text=details.recovery_code
	player.release_focus()
	code.release_focus()
	status.text=PlayerCopy.MAIN_06D48BA3672C

## A new recovery may start only once the saved recovery read has answered:
## an unseen saved request could be the only copy of new credentials.
func recovery_start_allowed() -> bool:
	return not host.identity_loading and not host.recovery_read_failed and host.identity_read_state!=host.IdentityReadState.UNCHECKED

func recover_identity(player: String, code: String) -> void:
	if not recovery_start_allowed():
		host._toast(PlayerCopy.MAIN_45D3B02F91EE)
		return
	if host.identity_busy:
		return
	if host.pending_recovery.is_empty() and not recovery_kept():
		show_keep_current_code()
		return
	# Empty fields get the same note as mistyped ones, so the tap is never silent.
	if not Typed.valid_id(player) or not RecoveryDetails.field_matches(code,RecoveryDetails.SECRET_PATTERN):
		host._toast(PlayerCopy.MAIN_C1B99419085A)
		return
	if not host.pending_recovery.is_empty():
		var old: Dictionary=host.pending_recovery.request
		if old.player_id==player and old.recovery_code==code:
			await resume_pending_recovery()
			return
		if not recovery_replace_allowed:
			_show_pending_recovery(PlayerCopy.MAIN_0E6D79FAEEC9)
			return
	# The next credentials are generated locally, and their full proposal must
	# be secured before the server can invalidate the previous credentials.
	recovery_acknowledged=false
	host.pending_recovery={"schema_version":1,"request":{"player_id":player,"recovery_code":code,"idempotency_key":RoomsApi.new_key(),"next_device_token":RecoveryDetails.new_secret(),"next_recovery_code":RecoveryDetails.new_secret()}}
	recovery_replace_allowed=false
	recovery_unsent=true
	# Storing this proposal replaces an unusable saved one; if storing fails,
	# the next read finds the unusable one again.
	host.pending_recovery_unusable=false
	await resume_pending_recovery()

func resume_pending_recovery() -> void:
	if host.identity_loading or host.identity_busy or not RecoveryDetails.valid_pending(host.pending_recovery):
		return
	host._invalidate_relay_identity()
	host.identity_busy=true
	host.identity_restart_required=true
	host.identity_read_state=host.IdentityReadState.RECOVERY_PENDING
	host.mode=MODE_RECOVERY
	var card: VBoxContainer = host._card()
	card.add_child(host._label("Finishing your recovery…",32,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_B49D9361392F))
	var secured: Dictionary=await host._await_secret(host.secrets.put_secret("recovery_pending",JSON.stringify(host.pending_recovery)))
	if not secured.ok or not Typed.equal(secured.get("payload",{}).get("stored"), true):
		host.identity_busy=false
		_show_pending_recovery(PlayerCopy.MAIN_189E8206D026)
		return
	recovery_stored_refused=false
	var request: Dictionary=host.pending_recovery.request.duplicate(true)
	# From here the server may rotate to these credentials even if no answer
	# arrives, so only its definitive refusal lets the player drop them.
	recovery_unsent=false
	var response: Dictionary=await host.api.request_json(HTTPClient.METHOD_POST,"/v1/identity/recover",request)
	var data: Variant=response.get("data")
	if not response.get("ok",false) or not data is Dictionary or not data.get("recovered") is bool or data.recovered!=true or not Typed.equal(data.get("player_id"), request.player_id):
		host.identity_busy=false
		recovery_replace_allowed=(response.get("status")==401 and response.get("code")=="invalid_recovery") or (response.get("status")==409 and response.get("code")=="recovery_request_mismatch")
		recovery_stored_refused=recovery_replace_allowed
		_show_pending_recovery(PlayerCopy.MAIN_BDE96F64E602 if recovery_replace_allowed else PlayerCopy.MAIN_3A8CB7C5D89F)
		return
	recovery_acknowledged=true
	host.identity_data={"player_id":request.player_id,"device_token":request.next_device_token,"recovery_code":request.next_recovery_code}
	host.purchases.customer_info={}
	await persist_recovered_identity()

func _show_pending_recovery(message: String) -> void:
	host.mode=MODE_RECOVERY
	var card: VBoxContainer = host._card()
	card.add_child(host._label("Recovery is waiting.",32,CREAM,true))
	card.add_child(host._paragraph(message))
	card.add_child(host._button("Retry saved recovery",resume_pending_recovery))
	if recovery_replace_allowed:
		card.add_child(host._button("Use a different recovery code",show_recovery_form,false))
	if can_discard_recovery():
		card.add_child(host._button(PlayerCopy.RECOVERY_DISCARD,confirm_discard_recovery,false))
	card.add_child(host._back_button("Back to account",_back_to_account,false,host.BACK_LOOK))

## True when the saved recovery can be dropped without losing an identity: the
## server refused it for good (bad or used code, deleted identity, different
## proposal), it never left this device, or it was saved in a form the server
## never accepts. A request sent without an answer may already have rotated
## the identity, and then it holds the only copy of the new credentials, so
## only Retry is offered for it.
func can_discard_recovery() -> bool:
	if recovery_acknowledged or host.identity_busy or host.identity_loading or recovery_discard_busy: return false
	if not host.pending_recovery.is_empty(): return recovery_replace_allowed or recovery_unsent
	return host.pending_recovery_unusable

## Warns once that the identity being recovered keeps its rooms and friends.
func confirm_discard_recovery() -> void:
	if not can_discard_recovery(): return
	host.mode=MODE_RECOVERY_DISCARD
	var card: VBoxContainer = host._card()
	card.add_child(host._label(PlayerCopy.RECOVERY_DISCARD_TITLE,30,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.RECOVERY_DISCARD_WARNING))
	card.add_child(host._button(PlayerCopy.RECOVERY_DISCARD_CONFIRM,discard_pending_recovery))
	card.add_child(host._back_button("Back",_back_to_account,false,host.BACK_LOOK))

## Removes the saved recovery from secure storage first; only then forgets it
## here and reads this device's identity again as a fresh start would: its own
## identity if it has one, otherwise a new anonymous identity. A failed removal
## changes nothing and can be tried again.
func discard_pending_recovery() -> void:
	if not can_discard_recovery(): return
	recovery_discard_busy=true
	host.identity_busy=true
	host.mode=MODE_RECOVERY_DISCARD
	var card: VBoxContainer = host._card()
	card.add_child(host._label(PlayerCopy.MAIN_199D5695599E,30,CREAM,true))
	# The stored request is known dead when the server refused it or it cannot
	# be read as one. An unsent proposal was not confirmed as stored, so
	# storage still holds the earlier request: removed if it was refused,
	# otherwise kept for the reload below to find again.
	if host.pending_recovery.is_empty() or recovery_stored_refused:
		var removed: Dictionary=await host._await_secret(host.secrets.remove_secret("recovery_pending"))
		if not removed.get("ok",false) or not removed.get("payload") is Dictionary or not Typed.equal(removed.payload.get("removed"), true):
			host.identity_busy=false
			recovery_discard_busy=false
			_show_discard_failure()
			return
	host.identity_busy=false
	host.pending_recovery={}
	host.pending_recovery_unusable=false
	recovery_replace_allowed=false
	recovery_unsent=false
	recovery_stored_refused=false
	recovery_acknowledged=false
	# Nothing changed on the server, so no restart is needed. The reload works
	# out again whether one is (an unfinished deletion keeps its own hold).
	host.identity_restart_required=false
	host.identity_data={}
	host.api.player_id=""
	host.api.device_token=""
	host.identity_read_state=host.IdentityReadState.UNCHECKED
	host._load_saved_identity()
	var deadline := Time.get_ticks_msec()+10000
	while host.identity_loading and Time.get_ticks_msec()<deadline:
		await host.get_tree().process_frame
	if host.identity_read_state==host.IdentityReadState.MISSING:
		await host._ensure_identity(Callable(), false)
	recovery_discard_busy=false
	if host.mode==MODE_RECOVERY_DISCARD: _back_to_account()

func _show_discard_failure() -> void:
	host.mode=MODE_RECOVERY
	var card: VBoxContainer = host._card()
	card.add_child(host._label("Recovery is waiting.",32,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.RECOVERY_DISCARD_FAILED))
	card.add_child(host._button(PlayerCopy.RECOVERY_DISCARD_CONFIRM,discard_pending_recovery))
	card.add_child(host._back_button("Back to account",_back_to_account,false,host.BACK_LOOK))

func persist_recovered_identity() -> void:
	# The server has acknowledged recovery. Remove only the old local binding,
	# before replacing its encrypted identity; a retry still has its exact key.
	var persisted: Dictionary=await host._await_secret(host.secrets.put_secret("player_identity",JSON.stringify(host.identity_data)))
	if not persisted.ok or not Typed.equal(persisted.get("payload",{}).get("stored"), true):
		host.identity_busy=false
		_show_recovery_storage_failure()
		return
	var removed: Dictionary=await host._await_secret(host.secrets.remove_secret("recovery_pending"))
	host.identity_busy=false
	if not removed.ok or not Typed.equal(removed.get("payload",{}).get("removed"), true):
		_show_recovery_storage_failure()
		return
	host.pending_recovery={}
	recovery_replace_allowed=false
	# Its purchases are read again once the store is set up for it after the restart.
	host.store_flow.sync_after_restore(str(host.identity_data.get("player_id","")))
	_finish_identity_change()

func _show_recovery_storage_failure() -> void:
	var card: VBoxContainer = host._card()
	card.add_child(host._label(PlayerCopy.MAIN_4156CE133C4E,30,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_2B7F40AEE179))
	card.add_child(host._button("Retry secure storage",retry_identity_storage))
	card.add_child(host._button("Show new recovery details",show_recovery_details,false))

func retry_identity_storage() -> void:
	if host.identity_busy or host.identity_data.is_empty():
		return
	host.identity_busy=true
	await persist_recovered_identity()

func _finish_identity_change() -> void:
	host.identity_read_state=host.IdentityReadState.LOADED
	host.identity_restart_required=true
	host.purchases.customer_info={}
	# Recovery is not proof of a pending turn's receipt. Keep its body/key so
	# reopening the same identity can reconcile it against the shared room.
	host.saves.update_values({"room":{}})
	var card: VBoxContainer = host._card()
	card.add_child(host._label(PlayerCopy.MAIN_983DDFD98433,32,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_C93C27D9AB17))
	card.add_child(host._button("Show new recovery details",show_recovery_details,false))
	card.add_child(host._button("Close After You",func(): host.get_tree().quit()))

func confirm_delete_identity(message: String="") -> void:
	if host.identity_busy or deletion_cleanup_busy: return
	host.mode=MODE_ACCOUNT
	var card: VBoxContainer = host._card()
	card.add_child(host._label(PlayerCopy.MAIN_4335B260B3E1,30,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_6FD20F7D08FA))
	if not message.is_empty(): card.add_child(host._paragraph(message))
	card.add_child(host._button("Delete identity and shared rooms",delete_identity))
	card.add_child(host._back_button("Keep my identity",_back_to_account,false))

func delete_identity() -> void:
	if host.identity_busy or not await host._ensure_identity(Callable(), false):
		return
	host._invalidate_relay_identity()
	host.identity_busy = true
	host.mode=MODE_IDENTITY_DELETING
	var card: VBoxContainer = host._card()
	card.add_child(host._label("Deleting online identity…",30,CREAM,true))
	var activity := ProgressBar.new()
	activity.name="IdentityDeletionActivity"
	activity.custom_minimum_size.y=14
	activity.show_percentage=false
	activity.indeterminate=not bool(host.saves.data.settings.get("reduced_motion",false))
	card.add_child(activity)
	var asked: bool = DeletedAsk.standing(host.api, host.saves)
	if not asked:
		# Only a credential the server accepts now leaves the note a later refusal is read by. A refused one still asks:
		# an unfinished deletion refuses everything but itself.
		var known: Dictionary=await host.api.request_json(HTTPClient.METHOD_GET,"/v1/identity")
		if known.ok: DeletedAsk.note(host.api, host.saves)
		elif not DeletedAsk.refused(known):
			host.identity_busy = false
			confirm_delete_identity(str(known.error))
			return
	var response: Dictionary=await host.api.request_json(HTTPClient.METHOD_DELETE,"/v1/identity")
	deletion_unreachable = asked and DeletedAsk.refused(response)
	if not response.ok and not deletion_unreachable:
		host.identity_busy = false
		confirm_delete_identity(str(response.error))
		return
	# Only this positive response confirms the deletion. A missing profile, authentication failure, or ordinary
	# identity recovery does not; a refused retry of an earlier ask clears this phone only (DeletedAsk).
	host.deleted_identity_owner=host.api.player_id
	host.identity_restart_required=true
	await clear_deleted_identity()
	host.identity_busy = false

func clear_deleted_identity() -> void:
	if deletion_cleanup_busy:
		return
	var owner: String = host.deleted_identity_owner
	if host.saves.data.has(DeletedPhotos.MARKER_KEY):
		owner=DeletedPhotos.marker_owner(host.saves.data[DeletedPhotos.MARKER_KEY])
	if not DeletedPhotos.valid_owner(owner) or (not host.identity_data.is_empty() and not Typed.equal(host.identity_data.get("player_id"), owner)):
		_show_deleted_identity_cleanup(PlayerCopy.MAIN_58F37D557118)
		return
	if host.identity_loading or host.identity_read_state not in [host.IdentityReadState.LOADED,host.IdentityReadState.MISSING]:
		_show_deleted_identity_cleanup(PlayerCopy.MAIN_143D1D0DB2C5)
		return
	if not DeletedAck.permitted(host.saves, owner):
		_show_deleted_identity_cleanup(PlayerCopy.MAIN_6D018CBB9D68)
		return
	deletion_cleanup_busy=true
	host.identity_restart_required=true
	host.deleted_identity_owner=owner
	# A retry after a restart keeps the way it was decided.
	var unreachable: bool = DeletedAsk.unreachable(host.saves, owner) if host.saves.data.has(DeletedPhotos.MARKER_KEY) else deletion_unreachable
	var decided: Dictionary = {DeletedPhotos.MARKER_KEY:{"schema_version":1,"owner":owner}}
	if unreachable and not host.saves.data.has(DeletedPhotos.MARKER_KEY): decided.merge(DeletedAsk.changes(host.api, true))
	# Owner-only tombstone survives a restart; credentials remain in Keystore.
	# Persist it before any destructive local action, including the native cache.
	if not host.saves.update_values(decided, [] if unreachable else [DeletedAsk.KEY]):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(_unfinished(PlayerCopy.MAIN_9C9B9DFD3CC2, unreachable))
		return
	_show_deleted_identity_cleanup(PlayerCopy.photo_words(PlayerCopy.MAIN_88E7AC6A1F3D, PlayerCopy.MAIN_88E7AC6A1F3D_NO_PHOTOS),false)
	if not is_instance_valid(deletion_photo_cleanup):
		deletion_photo_cleanup=DeletedPhotos.new()
		if host.relay_session != null:
			deletion_photo_cleanup.store=host.relay_session.photo_store
		host.add_child(deletion_photo_cleanup)
	var photos: Dictionary=await deletion_photo_cleanup.clear_owner(owner)
	if not photos.get("ok",false):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(_unfinished(PlayerCopy.photo_words(PlayerCopy.MAIN_7EE42FB6B934, PlayerCopy.MAIN_7EE42FB6B934_NO_PHOTOS), unreachable))
		return
	if deletion_cache_cleanup == null: deletion_cache_cleanup = DeletedCaches.new()
	var caches: Dictionary = deletion_cache_cleanup.erase_owner(owner)
	if not caches.get("ok", false):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(PlayerCopy.MAIN_35527882CDA5)
		return
	# Best effort: the deleted player's replays and photos leave Play Games or Game Center saved games.
	# The marker that names what is left is written first; without it the cleanup stops here and retries.
	# An account that may live on another phone keeps them.
	if not unreachable and not await host.platform_games_flow.erase_backups(owner):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(PlayerCopy.ACCOUNT_CLEANUP_CLOUD_MARKER)
		return
	if not host.saves.update_values({"room":{}},["pending_turn","room_draft"]):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(PlayerCopy.photo_words(PlayerCopy.MAIN_949AD8CB8BF2, PlayerCopy.MAIN_949AD8CB8BF2_NO_PHOTOS))
		return
	# A refused credential has nothing to acknowledge.
	var acknowledged: Dictionary = {"ok": true} if unreachable else await DeletedAck.finish(host.api, host.saves, owner)
	if not acknowledged.get("ok", false):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(PlayerCopy.MAIN_BCC9D85CF2C1)
		return
	if not host.hosting_notification_preferences.clear_owner(owner,host.api.base_url):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(_unfinished(PlayerCopy.photo_words(PlayerCopy.MAIN_3820D398892A, PlayerCopy.MAIN_3820D398892A_NO_PHOTOS), unreachable))
		return
	var result: Dictionary=await host._await_secret(host.secrets.remove_secret("player_identity"))
	var removal: Variant=result.get("payload")
	# A retry after the secret went already finds it gone.
	var removed: bool = result.get("ok",false) and removal is Dictionary and removal.size()==1 and removal.get("removed") is bool and (removal.removed or await _identity_secret_absent())
	if not removed:
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(_unfinished(PlayerCopy.photo_words(PlayerCopy.MAIN_3820D398892A, PlayerCopy.MAIN_3820D398892A_NO_PHOTOS), unreachable))
		return
	host.identity_data={}
	await host.platform_games_flow.forget_identity()
	# The stores every player of this phone shares forget only this player. One
	# that cannot write now finishes on the next launch (services/deleted_identity_stores.gd).
	# When that cannot even be written down the cleanup stops with a retry, and the marker above stays.
	if not DeletedStores.new().forget(owner, host.api.base_url, host.friend_nicknames) and not DeletedStores.new().recorded(owner, host.api.base_url):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(_unfinished(PlayerCopy.ACCOUNT_CLEANUP_STORES, unreachable))
		return
	# Android's backup list is written again now, so the next backup names none of the removed files.
	if host.has_method("_write_backup_plan"): host._write_backup_plan()
	host.identity_read_state=host.IdentityReadState.MISSING
	host.api.player_id=""
	host.api.device_token=""
	host.identity_restart_required=true
	host.purchases.customer_info={}
	if not host.saves.update_values({},[DeletedPhotos.MARKER_KEY, DeletedAck.KEY, DeletedAsk.KEY]):
		deletion_cleanup_busy=false
		_show_deleted_identity_cleanup(PlayerCopy.photo_words(PlayerCopy.MAIN_32A0D82E6871, PlayerCopy.MAIN_32A0D82E6871_NO_PHOTOS))
		return
	host.deleted_identity_owner=""
	deletion_cleanup_busy=false
	var card: VBoxContainer = host._card()
	card.add_child(host._label(PlayerCopy.ROOMS_API_EB1D2050F3FD if unreachable else PlayerCopy.MAIN_5367370EB8BE,30,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_DB7ADD49F62D))
	card.add_child(host._button("Close After You",func(): host.get_tree().quit()))

## A cleanup the server never confirmed says only that this phone is not done.
func _unfinished(confirmed: String, unreachable: bool) -> String:
	return PlayerCopy.ACCOUNT_CLEANUP_UNREACHABLE if unreachable else confirmed

func _identity_secret_absent() -> bool:
	var read: Dictionary = await host._await_secret(host.secrets.get_secret("player_identity"))
	var payload: Variant = read.get("payload")
	return read.get("ok",false) and payload is Dictionary and Typed.equal(payload.get("found"), false)

func _show_deleted_identity_cleanup(message: String, retry: bool=true) -> void:
	host.mode=MODE_ACCOUNT_CLEANUP
	var card: VBoxContainer = host._card()
	card.add_child(host._label("Finish device cleanup",30,CREAM,true))
	card.add_child(host._paragraph(message))
	if retry:
		card.add_child(host._button("Retry device cleanup",clear_deleted_identity))
		if host.identity_read_state not in [host.IdentityReadState.LOADED,host.IdentityReadState.MISSING] and not host.identity_loading:
			card.add_child(host._button("Check saved identity",retry_deleted_identity_read,false))
		card.add_child(host._back_button("Back",_back_to_account,false,host.BACK_LOOK))

func retry_deleted_identity_read() -> void:
	if deletion_cleanup_busy or host.identity_loading:
		return
	# The durable marker still blocks online use while the ordinary encrypted
	# read retries. It cannot create an identity or authorize server deletion.
	host.identity_restart_required=false
	await retry_saved_identity()

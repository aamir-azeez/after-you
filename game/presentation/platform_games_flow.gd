extends Node
## Play Games / Game Center for Main: the Settings row's detail, the "which progress stays" choice,
## and Main's side of the PlatformGames service (presentation only; the rules live in
## services/platform_games/). No platform branch here: names and states come from the service.
##
## Host contract (read at call time): api, secrets, saves, home_keepsakes, config, mode,
## identity_read_state, IdentityReadState, identity_data, identity_loading, identity_busy,
## identity_restart_required, pending_recovery, deleted_identity_owner, _await_secret,
## _apply_settings, _toast, _report, _follow_identity,
## store_flow (configure_purchases, sync_after_restore), settings_flow, account_flow
## (keep_recovery_details and recovery_kept, the one guarded copy; _finish_identity_change).
##
## A phone with no friend code asks before_new_identity on every online tap (Main._ensure_identity):
## the account's own friend code is offered first, in the same pop-up Home shows.
##
## Restoring an identity uses the recovery code's safety: the next device token and recovery
## code are made here, kept in secure storage before the request, and the server only rotates
## to them. A lost answer is retried with the same proposal and a fresh platform proof.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const Toast = preload("res://presentation/toast.gd")
const SettingsKit = preload("res://presentation/settings_kit.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const PlatformGames = preload("res://services/platform_games/platform_games.gd")
const LinkClient = preload("res://services/platform_games/platform_link_client.gd")
const Sources = preload("res://services/platform_games/cloud_save_sources.gd")
const ReplaySources = preload("res://services/platform_games/cloud_replay_sources.gd")
const BackupLimit = preload("res://services/backup_limit.gd")
const RecoveryDetails = preload("res://services/recovery_details.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Typed = preload("res://services/typed_values.gd")
const OnlineGate = preload("res://services/online_gate.gd")

const PENDING_SECRET := "platform_restore_pending"
const WEB_CLIENT_ID := "^[0-9]{6,20}-[a-z0-9]{8,64}\\.apps\\.googleusercontent\\.com$"

var host: Node
## Tests set this; production finds /root/PlatformGames.
var service: Node
var _account: Account
var _detail: WeakRef = weakref(null)
var _offer_modal: Control
var _offer_retry := false
## "Use it" was tapped and the friend code is on its way here.
var _restoring := false
## That "Use it" was refused and the player has been told why.
var _restore_said := false

## The pop-up closed: true for "Use it".
signal _offer_answered(accepted: bool)
signal _restore_finished

func _init(main: Node = null) -> void:
	host = main

func games() -> Node:
	if service == null and host != null and host.is_inside_tree(): service = PlatformGames.shared(host.get_tree())
	return service

## Main is ready: hand the service what it needs, and count the moment as a progress point
## (Main starts again after every solo chapter).
func attach() -> void:
	var platform := games()
	if platform == null: return
	if _account == null: _account = Account.new(self)
	platform.attach(_account)
	# Online buttons grey by the platform rule and open this flow's card on a tap (OnlineGate).
	OnlineGate.shared().bind(platform, show_card)
	if not platform.changed.is_connected(_on_changed): platform.changed.connect(_on_changed)
	if not platform.notice.is_connected(_on_notice): platform.notice.connect(_on_notice)
	if not platform.refused.is_connected(_on_refused): platform.refused.connect(_on_refused)
	if host.settings_flow.has_signal("closed") and not host.settings_flow.closed.is_connected(note_progress): host.settings_flow.closed.connect(note_progress)
	platform.note_progress()
	BackupLimit.note_phone()
	_maybe_offer()
	_maybe_backup_limit()

## A solo level's (presentation/level_account.gd, the host): it signs in and links as online play does, and never brings a
## friend code back or touches the cloud saves. detach() lets go as the level closes.
func attach_level() -> void:
	var platform := games()
	if platform == null: return
	if _account == null: _account = LevelSide.new(self)
	platform.attach(_account)

func detach() -> void:
	var platform := games()
	if platform == null or _account == null: return
	platform.detach(_account)
	OnlineGate.shared().unbind()
	if platform.changed.is_connected(_on_changed): platform.changed.disconnect(_on_changed)
	if platform.notice.is_connected(_on_notice): platform.notice.disconnect(_on_notice)
	if platform.refused.is_connected(_on_refused): platform.refused.disconnect(_on_refused)

func note_progress() -> void:
	var platform := games()
	if platform != null: platform.note_progress()

## The identity is being erased: its replays and photos leave the Saved Games slots too.
func erase_backups(owner: String) -> bool:
	var platform := games()
	return await platform.erase_backups(owner) if platform != null else true

## The identity was erased: the server dropped its links; drop this phone's record too, and a
## platform restore still waiting in secure storage (an iPhone reinstall keeps it otherwise).
func forget_identity() -> void:
	await host._await_secret(host.secrets.remove_secret(PENDING_SECRET))
	var platform := games()
	if platform != null: platform.forget_identity()

func _on_notice(text: String) -> void:
	if host != null and is_instance_valid(host): host._news(text)

func _on_refused(text: String) -> void:
	if host != null and is_instance_valid(host): host._toast(text)

func _on_changed() -> void:
	if host == null or not is_instance_valid(host): return
	host.settings_flow.refresh()
	_maybe_offer()
	_maybe_backup_limit()
	var detail: Variant = _detail.get_ref()
	if detail is VBoxContainer and is_instance_valid(detail) and detail.visible:
		TouchInput.redraw_when_released(detail, func() -> bool: return is_instance_valid(detail) and detail.visible, func() -> void: _fill(detail))

# ---- Settings ------------------------------------------------------------------------------

func offered() -> bool:
	var platform := games()
	return platform != null and platform.offered()

## This account's friend code waits to come back to this phone (no new one is offered meanwhile).
func offer_waiting() -> bool:
	var platform := games()
	return platform != null and platform.offer_waiting()

# ---- "Use your friend code from your other phone?" ----------------------------------------

## One tap before a friend code comes to a phone that has none. Shown by itself only at Home with no
## other pop-up open (it waits for one), once a session: closing it in any way counts as "Not now".
## An online tap asks again (before_new_identity) in the same pop-up.
func _maybe_offer() -> void:
	var platform := games()
	if platform == null: return
	if not platform.offer_pending():
		# The offer went away (a friend code was made, another account signed in): no stale question.
		if is_instance_valid(_offer_modal) and platform.link_state != PlatformGames.LINK_OFFER: _offer_modal.close(false)
		return
	if is_instance_valid(_offer_modal): return
	if host.mode != "home" or _modal_open() or is_instance_valid(host.get("_chapter_opening")) or Typed.equal(host.get("application_backgrounded"), true):
		if not _offer_retry:
			_offer_retry = true
			await host.get_tree().create_timer(1.0).timeout
			_offer_retry = false
			if is_instance_valid(host): _maybe_offer()
		return
	_open_offer(platform)

## The one restore pop-up, for Home and for an online tap alike.
func _open_offer(platform: Node) -> void:
	if is_instance_valid(_offer_modal) and not _offer_modal.is_queued_for_deletion(): return
	var modal: Control = InGameModal.open(host.ui, "PlatformRestoreModal", PlayerCopy.PLATFORM_GAMES_OFFER_TITLE)
	_offer_modal = modal
	var accepted := [false]
	modal.add_actions(PlayerCopy.PLATFORM_GAMES_USE_IT, func() -> void:
		accepted[0] = true
		# Started before the close, so a tap waiting on the answer finds it under way.
		_accept(platform)
		modal.close(), PlayerCopy.PLATFORM_GAMES_NOT_NOW, false, true)
	modal.closed.connect(func() -> void:
		if not accepted[0]: platform.decline_offer()
		_offer_answered.emit(accepted[0]))

func _accept(platform: Node) -> void:
	if _restoring: return
	_restoring = true
	_restore_said = false
	var heard := func(_text: String) -> void: _restore_said = true
	platform.refused.connect(heard)
	await platform.accept_offer()
	platform.refused.disconnect(heard)
	_restoring = false
	_restore_finished.emit()

## Main._ensure_identity asks this right before it would make a new friend code. "create": go on and
## make one; "restored": the account's own friend code is on this phone now; "stop": make nothing
## (the player said "Not now", or the check could not finish), and `report` has said why.
func before_new_identity(report: Callable = Callable()) -> String:
	var platform := games()
	if platform == null: return "create"
	var declined_before: bool = platform.offer_declined
	var answer: String = await platform.before_new_identity()
	if answer == "offer" and platform.offer_declined and not declined_before:
		# Home's pop-up was answered "Not now" while this tap waited for the check: that answer counts.
		host._report(report, PlayerCopy.PLATFORM_GAMES_BRING_BACK_FIRST % platform.display_name())
		return "stop"
	if answer == "offer":
		_open_offer(platform)
		var accepted: bool = await _offer_answered
		while _restoring: await _restore_finished
		if identity_state() == "ready": return "restored"
		if not accepted:
			host._report(report, PlayerCopy.PLATFORM_GAMES_BRING_BACK_FIRST % platform.display_name())
			return "stop"
		# The restore failed: nothing is made now. A refusal has said why; a second line would replace it.
		if not _restore_said: host._report(report, PlayerCopy.PLATFORM_GAMES_TRY_LATER)
		return "stop"
	if answer == "wait": host._report(report, PlayerCopy.PLATFORM_GAMES_TRY_LATER)
	return answer if answer in ["create", "restored"] else "stop"

## The same check with no pop-up and no line, for a friend code made with no tap (identity_wait.gd).
func quiet_before_new_identity() -> String:
	var platform := games()
	return "create" if platform == null else str(await platform.before_new_identity())

# ---- "Backup is full" ------------------------------------------------------------------------

## Some newer replays no longer fit a backup: say so once at Home, with no card open (it waits for the
## next Home moment). It is the shared toast (presentation/toast.gd) with View, which opens the replays.
## The line counts as seen when it shows, until more stop fitting.
func _maybe_backup_limit() -> void:
	if not BackupLimit.due() or is_instance_valid(_offer_modal) or not is_instance_valid(host.get("toast")): return
	if host.mode != "home" or _modal_open() or is_instance_valid(host.get("_chapter_opening")) or Typed.equal(host.get("application_backgrounded"), true): return
	BackupLimit.acknowledge()
	host.toast.post(PlayerCopy.BACKUP_FULL_BODY, Toast.INFO_ICON, PlayerCopy.BACKUP_FULL_VIEW, host.replays_flow.show_collection, _replays_ready)

## Whether View may open the replays now: Home up, nothing playing, no card over it.
func _replays_ready() -> bool:
	return host.mode == "home" and not host.in_play() and not _modal_open()

func _modal_open() -> bool:
	for child: Node in host.ui.get_children():
		if child.get_script() == InGameModal and not child.is_queued_for_deletion(): return true
	return false

func label() -> String:
	var platform := games()
	return platform.display_name() if platform != null else ""

func status_line() -> String:
	var platform := games()
	return platform.status_line() if platform != null else ""

func enabled() -> bool:
	var platform := games()
	return platform != null and not platform.busy

## The row's inline detail: what can be done now, redrawn as the state changes.
func toggle_detail(detail: VBoxContainer, _row: Control) -> void:
	if detail.visible:
		_set_items(detail, [])
		return
	_detail = weakref(detail)
	_fill(detail)

func _fill(detail: VBoxContainer) -> void:
	var platform := games()
	if platform == null or not is_instance_valid(detail): return
	var items: Array = []
	if platform.busy:
		items.append(SettingsKit.detail_text(PlayerCopy.PLATFORM_GAMES_CHECKING))
	elif not platform.signed_in():
		items.append(SettingsKit.detail_text(PlayerCopy.PLATFORM_GAMES_SIGN_IN_NOTE))
		items.append(SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_SIGN_IN, platform.sign_in_now))
	elif platform.link_state == PlatformGames.LINK_CONFLICT:
		items.append(SettingsKit.detail_text(PlayerCopy.PLATFORM_GAMES_CHOOSE_TITLE, true))
		items.append(SettingsKit.detail_text(PlayerCopy.PLATFORM_GAMES_CHOOSE_BODY))
		items.append(SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_KEEP_THIS, _confirm_keep_this_phone))
		items.append(SettingsKit.detail_text(PlayerCopy.PLATFORM_GAMES_USE_LINKED_NOTE))
		items.append(SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_COPY_RECOVERY, _copy_recovery))
		var use_linked := SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_USE_LINKED, platform.use_linked_progress)
		use_linked.disabled = not recovery_copied()
		items.append(use_linked)
	elif platform.link_state == PlatformGames.LINK_OTHER:
		items.append(SettingsKit.detail_text(PlayerCopy.PLATFORM_GAMES_OTHER_NOTE))
		items.append(SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_USE_HERE, _confirm_use_here))
	elif platform.link_state == PlatformGames.LINK_OFFER:
		items.append(SettingsKit.detail_text(PlayerCopy.PLATFORM_GAMES_OFFER_TITLE, true))
		items.append(SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_USE_IT, platform.accept_offer))
	elif platform.linked():
		items.append(SettingsKit.detail_text(PlayerCopy.PLATFORM_GAMES_UNLINK_NOTE))
		items.append(SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_UNLINK, platform.unlink))
	elif platform.link_state == PlatformGames.LINK_ERROR:
		if not platform.link_refused(): items.append(SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_TRY_AGAIN, platform.retry))
	elif platform.link_state == PlatformGames.LINK_NONE:
		# Unlinked, or nothing found earlier: link this phone's friend code, or look for one again.
		items.append(SettingsKit.detail_button(PlayerCopy.PLATFORM_GAMES_LINK if identity_state() == "ready" else PlayerCopy.PLATFORM_GAMES_TRY_AGAIN, platform.retry))
	_set_items(detail, items)

static func _set_items(detail: VBoxContainer, items: Array) -> void:
	for child: Node in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	for item: Control in items: detail.add_child(item)
	detail.visible = not items.is_empty()

## The server refused a write for want of a platform account: the next tap checks afresh, and the
## same card as a tap on a greyed button opens (any write, any screen).
func server_refused() -> void:
	var platform := games()
	if platform == null: return
	platform.server_refused()
	if OnlineGate.shared().store_only():
		_store_card()
		return
	if _refusing: return
	_refusing = true
	await require_platform()
	_refusing = false

var _refusing := false

## The card for a tap on a greyed online button (OnlineGate.tap): SIGN_IN asks to sign in with
## the real platform sign-in, STORE says online play needs the Google Play version.
func show_card(reason: String) -> void:
	if reason == OnlineGate.STORE: _store_card()
	elif reason == OnlineGate.SIGN_IN: await require_platform()

## "Online play needs the Google Play version": one card, an OK to close it.
func _store_card() -> void:
	if is_instance_valid(_store_modal) and not _store_modal.is_queued_for_deletion(): return
	_store_modal = InGameModal.open(host.ui, "PlatformStoreModal", PlayerCopy.PLATFORM_GAMES_STORE_TITLE)
	# A desktop or test build has no platform at all, so the card names both stores, not just Play.
	_store_modal.label(PlayerCopy.PLATFORM_GAMES_STORE_ONLINE if OnlineGate.shared().github_build() else PlayerCopy.PLATFORM_GAMES_STORE_ONLINE_ANY)
	var modal := _store_modal
	_store_modal.add_actions(PlayerCopy.PLATFORM_GAMES_STORE_OK, func() -> void: modal.close(), "")

var _store_modal: Control

## The server's platform rule in front of an online tap (Main._ensure_identity): true to go on.
## Not signed in, it asks once with Sign in and Not now; a build that cannot sign in (the GitHub
## APK) shows the store card; solo play never comes here. `behind`: the card the asker waits on, if any (ask_sign_in).
func require_platform(report: Callable = Callable(), behind: Variant = null) -> bool:
	var platform := games()
	if platform == null: return true
	# The GitHub APK's signing key is not one Play Games knows: it points to the store version at once.
	if OnlineGate.shared().store_only() and platform.platform_required():
		_store_card()
		return false
	var gate: String = await platform.platform_gate()
	if not _wanted(behind): return false
	match gate:
		"pass": return true
		"unavailable":
			if OnlineGate.shared().store_only(): _store_card()
			else: host._report(report, PlayerCopy.PLATFORM_GAMES_UNAVAILABLE)
			return false
		"choose":
			host._report(report, PlayerCopy.PLATFORM_GAMES_CONFLICT_NOTICE % platform.display_name())
			return false
		"wait":
			host._report(report, PlayerCopy.PLATFORM_GAMES_TRY_LATER)
			return false
	return await ask_sign_in(report, true, behind)

## The sign-in card, then the platform's sheet: true once linked, or, with no friend code to link yet (`to_link` false), once
## signed in. Else false, with a line unless the player closed the card or the sheet. `behind`: a card the asker waits on,
## hidden while this one is up and back as it closes, so it holds the screen and Back while the answers come; once that is
## gone nothing is asked.
func ask_sign_in(report: Callable = Callable(), to_link: bool = true, behind: Variant = null) -> bool:
	var platform := games()
	if platform == null or not _wanted(behind): return false
	if behind is Control: behind.visible = false
	var accepted: bool = await _ask_sign_in(platform)
	if not _wanted(behind): return false
	if behind is Control: behind.visible = true
	if not accepted: return false
	await platform.sign_in_now()
	if not _wanted(behind): return false
	if platform.linked() or (not to_link and platform.signed_in()): return true
	if platform.waiting_for_choice(): host._report(report, PlayerCopy.PLATFORM_GAMES_CONFLICT_NOTICE % platform.display_name())
	elif platform.sign_in_code == "offline": host._report(report, PlayerCopy.PLATFORM_GAMES_OFFLINE)
	elif platform.signed_in(): host._report(report, PlayerCopy.PLATFORM_GAMES_TRY_LATER)
	# A try that timed out, failed or has no platform says so; a sheet the player closed stays quiet.
	elif platform.sign_in_code in ["timeout", "failed", "unavailable", "not_configured"]: host._report(report, platform.status_line())
	return false

static func _wanted(behind: Variant) -> bool:
	return typeof(behind) == TYPE_NIL or (is_instance_valid(behind) and not behind.is_queued_for_deletion())

signal _sign_in_answered(accepted: bool)
var _sign_in_modal: Control

## One ask at a time: taps that arrive meanwhile share its answer.
func _ask_sign_in(platform: Node) -> bool:
	if not is_instance_valid(_sign_in_modal) or _sign_in_modal.is_queued_for_deletion():
		var modal: Control = InGameModal.open(host.ui, "PlatformSignInModal", PlayerCopy.PLATFORM_GAMES_SIGN_IN_TITLE)
		_sign_in_modal = modal
		modal.label(PlayerCopy.PLATFORM_GAMES_SIGN_IN_BODY % platform.display_name())
		var accepted := [false]
		modal.add_actions(PlayerCopy.PLATFORM_GAMES_SIGN_IN, func() -> void:
			accepted[0] = true
			modal.close(), PlayerCopy.PLATFORM_GAMES_NOT_NOW, false, true)
		modal.closed.connect(func() -> void: _sign_in_answered.emit(accepted[0]))
	return await _sign_in_answered

## "Keep this phone's" leaves the other friend code with no way back through this account: said
## plainly, confirmed once.
func _confirm_keep_this_phone() -> void:
	var platform := games()
	if platform == null or platform.busy or platform.link_state != PlatformGames.LINK_CONFLICT: return
	var modal: Control = InGameModal.open(host.ui, "PlatformKeepThisModal", PlayerCopy.PLATFORM_GAMES_KEEP_THIS_TITLE)
	modal.label(PlayerCopy.PLATFORM_GAMES_KEEP_THIS_WARNING % platform.display_name())
	modal.add_actions(PlayerCopy.PLATFORM_GAMES_KEEP_THIS, func() -> void:
		modal.close()
		platform.keep_this_phone(), PlayerCopy.PLATFORM_GAMES_BACK, true)

## "Use this account here" keeps every friend code (this one only changes accounts): one confirm.
func _confirm_use_here() -> void:
	var platform := games()
	if platform == null or platform.busy or platform.link_state != PlatformGames.LINK_OTHER: return
	var modal: Control = InGameModal.open(host.ui, "PlatformUseHereModal", PlayerCopy.PLATFORM_GAMES_USE_HERE)
	modal.label(PlayerCopy.PLATFORM_GAMES_OTHER_NOTE)
	modal.add_actions(PlayerCopy.PLATFORM_GAMES_USE_HERE, func() -> void:
		modal.close()
		platform.keep_this_phone(), PlayerCopy.PLATFORM_GAMES_BACK)

## Whether this phone's recovery details were kept (account_flow holds the one record).
func recovery_copied() -> bool:
	return host != null and host.account_flow.recovery_kept()

## Copies this phone's recovery details through account_flow's one copy (the screen lock
## first, and its checks and notes); only a confirmed copy unlocks "Use the linked one".
func _copy_recovery() -> void:
	if await host.account_flow.keep_recovery_details(): _on_changed()

# ---- Main's side of the service ------------------------------------------------------------

func identity_state() -> String:
	if host == null or not is_instance_valid(host): return "busy"
	if host.identity_loading or host.identity_busy or not host.pending_recovery.is_empty() or not str(host.deleted_identity_owner).is_empty() or host.identity_restart_required:
		return "busy"
	if host.identity_read_state == host.IdentityReadState.MISSING and host.api.player_id.is_empty(): return "missing"
	if host.identity_read_state == host.IdentityReadState.LOADED and not host.api.device_token.is_empty(): return "ready"
	# Loading, or an identity this phone could not read: never create or replace one here.
	return "busy" if host.identity_read_state == host.IdentityReadState.LOADING else "blocked"

## The build's public OAuth web client id, used only before this phone has an identity.
func config_web_client_id() -> String:
	var value := str(host.config.get("play_games_web_client_id", "")) if host != null else ""
	return value if RegEx.create_from_string(WEB_CLIENT_ID).search(value) != null else ""

## Moves the linked identity to this phone. restart: this phone had its own identity, so the app
## restarts into the restored one like a recovery; otherwise (no identity yet) it is adopted now.
func restore_identity(provider: String, player_key: String, get_credential: Callable, restart: bool, same_account: Callable = Callable()) -> Dictionary:
	if player_key.is_empty(): return {"ok": false, "code": "account_changed"}
	if host.identity_busy or host.identity_loading: return {"ok": false, "code": "busy"}
	host.identity_busy = true
	var pending := await _pending(provider, player_key)
	if pending.is_empty():
		host.identity_busy = false
		return {"ok": false, "code": "storage"}
	var credential: Dictionary = await get_credential.call()
	if not credential.get("ok", false):
		host.identity_busy = false
		return credential
	# The account may have changed while the credential was read: nothing is sent or stored for another one.
	if same_account.is_valid() and not same_account.call():
		host.identity_busy = false
		return {"ok": false, "code": "account_changed"}
	var answer: Dictionary = await LinkClient.new(host.api).restore(provider, credential.credential, pending)
	if not answer.get("ok", false):
		host.identity_busy = false
		if int(answer.get("status", 0)) in [401, 404]: await host._await_secret(host.secrets.remove_secret(PENDING_SECRET))
		return answer
	if same_account.is_valid() and not same_account.call():
		# The answer is the first account's: keep the proposal (the server answers it the same again) and adopt nothing.
		host.identity_busy = false
		return {"ok": false, "code": "account_changed"}
	var identity := {"player_id": str(answer.player_id), "device_token": str(pending.next_device_token), "recovery_code": str(pending.next_recovery_code)}
	var persisted: Dictionary = await host._await_secret(host.secrets.put_secret("player_identity", JSON.stringify(identity)))
	if not persisted.get("ok", false) or not Typed.equal(persisted.get("payload", {}).get("stored"), true):
		# The pending proposal stays: the next try sends it again and the server answers the same.
		host.identity_busy = false
		return {"ok": false, "code": "storage"}
	await host._await_secret(host.secrets.remove_secret(PENDING_SECRET))
	host.identity_data = identity
	host.identity_busy = false
	# Its purchases are read again once the store is set up for it, here or after the restart.
	host.store_flow.sync_after_restore(identity.player_id)
	if restart:
		host.account_flow._finish_identity_change()
	else:
		host.identity_read_state = host.IdentityReadState.LOADED
		host.api.player_id = identity.player_id
		host.api.device_token = identity.device_token
		host.store_flow.configure_purchases()
		host.settings_flow.refresh()
		# The wallet, Fruits and wardrobe of the friend code that came back are read now.
		host._follow_identity()
	return {"ok": true, "player_id": identity.player_id}

## The saved proposal for this provider, or a new one saved before use. {} when storage fails.
func _pending(provider: String, player_key: String) -> Dictionary:
	var read: Dictionary = await host._await_secret(host.secrets.get_secret(PENDING_SECRET))
	var payload: Variant = read.get("payload")
	if read.get("ok", false) and payload is Dictionary and Typed.equal(payload.get("found"), true) and payload.get("value") is String:
		var saved: Variant = JSON.parse_string(payload.value)
		if _valid_pending(saved, provider, player_key): return saved
	# One proposal at a time, for one platform account; another account's (or an older one that names
	# none) is replaced by a fresh one, so consent never carries over to a different account.
	var pending := {"schema_version": 1, "provider": provider, "player_key": player_key, "idempotency_key": RoomsApi.new_key(),
		"next_device_token": RecoveryDetails.new_secret(), "next_recovery_code": RecoveryDetails.new_secret()}
	var stored: Dictionary = await host._await_secret(host.secrets.put_secret(PENDING_SECRET, JSON.stringify(pending)))
	return pending if stored.get("ok", false) and Typed.equal(stored.get("payload", {}).get("stored"), true) else {}

static func _valid_pending(value: Variant, provider: String, player_key: String) -> bool:
	return not player_key.is_empty() and value is Dictionary and value.size() == 6 and Typed.equal(value.get("player_key"), player_key) and Typed.equal(value.get("schema_version"), 1) and Typed.equal(value.get("provider"), provider) \
		and value.get("idempotency_key") is String and value.get("next_device_token") is String and value.get("next_recovery_code") is String \
		and RecoveryDetails.field_matches(value.next_device_token, RecoveryDetails.SECRET_PATTERN) and RecoveryDetails.field_matches(value.next_recovery_code, RecoveryDetails.SECRET_PATTERN) \
		and value.next_device_token != value.next_recovery_code

## The player said yes earlier and the answer was lost: a saved proposal for this provider and
## this platform account exists.
func has_pending_restore(provider: String, player_key: String) -> bool:
	var read: Dictionary = await host._await_secret(host.secrets.get_secret(PENDING_SECRET))
	var payload: Variant = read.get("payload")
	if not read.get("ok", false) or not payload is Dictionary or payload.get("found") != true or not payload.get("value") is String: return false
	return _valid_pending(JSON.parse_string(payload.value), provider, player_key)

func cloud_sources() -> RefCounted:
	var platform := games()
	if platform == null or platform.state == null: return null
	return Sources.new(host, platform.state)

func replay_sources(index: int) -> RefCounted:
	var platform := games()
	return ReplaySources.new(host, index, platform.state if platform != null else null)

## What the service holds of a level: the same, with nothing restored and nothing synced.
class LevelSide extends Account:
	func identity_state() -> String:
		var flow := _flow_node()
		return flow.host.identity_state() if flow != null else "busy"
	func restore_identity(_provider: String, _key: String, _credential: Callable, _restart: bool, _same: Callable = Callable()) -> Dictionary:
		return {"ok": false, "code": "busy"}
	func has_pending_restore(_provider: String, _key: String) -> bool: return false
	func cloud_sources() -> RefCounted: return null
	func replay_sources(_index: int) -> RefCounted: return null

## What the service holds of Main: this flow, reached weakly so a freed Main is never kept alive.
class Account extends RefCounted:
	var _flow: WeakRef
	func _init(flow: Node) -> void: _flow = weakref(flow)
	func _flow_node() -> Node:
		var flow: Variant = _flow.get_ref()
		return flow if flow is Node and is_instance_valid(flow) and flow.host != null and is_instance_valid(flow.host) else null
	func api() -> Node:
		var flow := _flow_node()
		return flow.host.api if flow != null else null
	func identity_state() -> String:
		var flow := _flow_node()
		return flow.identity_state() if flow != null else "busy"
	func player_id() -> String:
		var flow := _flow_node()
		return str(flow.host.api.player_id) if flow != null else ""
	func recovery_code() -> String:
		var flow := _flow_node()
		return str(flow.host.identity_data.get("recovery_code", "")) if flow != null else ""
	func config_web_client_id() -> String:
		var flow := _flow_node()
		return flow.config_web_client_id() if flow != null else ""
	func restore_identity(provider: String, player_key: String, get_credential: Callable, restart: bool, same_account: Callable = Callable()) -> Dictionary:
		var flow := _flow_node()
		if flow == null: return {"ok": false, "code": "busy"}
		return await flow.restore_identity(provider, player_key, get_credential, restart, same_account)
	func cloud_sources() -> RefCounted:
		var flow := _flow_node()
		return flow.cloud_sources() if flow != null else null
	func replay_sources(index: int) -> RefCounted:
		var flow := _flow_node()
		return flow.replay_sources(index) if flow != null else null
	func has_pending_restore(provider: String, player_key: String) -> bool:
		var flow := _flow_node()
		if flow == null: return false
		return await flow.has_pending_restore(provider, player_key)

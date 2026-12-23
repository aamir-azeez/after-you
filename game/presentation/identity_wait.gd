extends RefCounted
## Too many new players at one address: the server answered POST /v1/identity with
## identity_rate_limited and a wait. The wait is saved, so it outlives the screen and the app;
## until it ends an online tap says so without asking again, and then Main makes the friend code
## by itself (service(), every frame), with no tap. Solo play never comes here.
##
## Host contract: saves, api, secrets, mode, identity_read_state, IdentityReadState,
## identity_loading, identity_busy, identity_restart_required, pending_recovery,
## deleted_identity_owner, application_backgrounded, in_play, platform_games_flow, store_flow,
## _create_identity.
const DeletedPhotos = preload("res://services/deleted_identity_photo_cleanup.gd")
const StoreFlow = preload("res://presentation/store_flow.gd")
const CODE := "identity_rate_limited"
## In the save: the Unix time in seconds the next try may go.
const KEY := "identity_wait_until"
const DEFAULT_SEC := 60
## A saved time further ahead than this means the phone's clock moved back: it holds nothing.
const MAX_SEC := 600

## Unix time in seconds; a test sets its own.
var now: Callable = Time.get_unix_time_from_system
var _host: WeakRef
var _trying := false

func _init(host: Node) -> void:
	_host = weakref(host)

func _until() -> float:
	var value: Variant = _host.get_ref().saves.data.get(KEY)
	return float(value) if value is float or value is int else 0.0

## Whether the wait is still running: nothing is asked of the server until it ends.
func holding() -> bool:
	var left: float = _until() - float(now.call())
	return left > 0.0 and left <= MAX_SEC

func start(wait_ms: int) -> void:
	var seconds := DEFAULT_SEC if wait_ms <= 0 else clampi(ceili(wait_ms / 1000.0), 1, MAX_SEC)
	_host.get_ref().saves.update_values({KEY: ceilf(float(now.call())) + seconds})

func clear() -> void:
	var host: Node = _host.get_ref()
	if host.saves.data.has(KEY): host.saves.update_values({}, [KEY])

## Main's frame: once the wait is over, make the friend code if nothing is in the way. It waits
## while something is being played or the app is away.
func service() -> void:
	var host: Node = _host.get_ref()
	if _trying or not host.saves.data.has(KEY): return
	# A friend code arrived another way (restored or recovered): nothing is left to wait for.
	if host.identity_read_state == host.IdentityReadState.LOADED: clear()
	elif not holding() and _free(host): _try(host)

func _free(host: Node) -> bool:
	return not host.application_backgrounded and not host.in_play() and host.identity_read_state == host.IdentityReadState.MISSING \
		and not host.identity_loading and not host.identity_busy and not host.identity_restart_required \
		and host.pending_recovery.is_empty() and host.deleted_identity_owner.is_empty() and not host.saves.data.has(DeletedPhotos.MARKER_KEY) \
		and host.api != null and host.api.configured() and host.secrets != null and host.secrets.is_available()

func _try(host: Node) -> void:
	_trying = true
	# The same check a tap makes first: an account that has a friend code by now gets no second one.
	var before: String = await host.platform_games_flow.quiet_before_new_identity()
	if before == "offer" or before == "restored":
		# Home's own pop-up or the restore takes it from here.
		clear()
	elif before == "create" and _free(host):
		var response: Dictionary = await host._create_identity()
		if response.get("ok", false):
			if host.mode == StoreFlow.MODE_PAYWALL: host.store_flow._load_store()
		elif str(response.get("code", "")) != CODE:
			if response.get("retry_helps", true): start(0)
			else: clear()
	else:
		start(0)
	_trying = false

extends RefCounted
## Why an online button cannot be used right now, in one place. The buttons never leave and are
## never dead: while this says anything but OPEN they take the greyed look and a tap says why
## (presentation/offline_hold.gd draws the look, presentation/platform_games_flow.gd the cards).
##
## Reasons, first match wins:
## - OFFLINE: the phone does not reach the server (services/connectivity.gd).
## - STORE: the server wants a Play Games or Game Center account (REQUIRE_PLATFORM, backend
##   platform-gate.ts), this player is not exempt, and this build cannot sign in (the GitHub APK,
##   or a desktop or test build with no platform provider).
## - SIGN_IN: the same rule, and a sign-in on this phone can fix it. Signing in and linking
##   (platform_games.gd changed) opens the gate again by itself, with no restart.
## Testers and the reviewer are exempt (platform_exempt), so the rule never shows for them.
##
## `changed` fires when the platform part flips; connectivity has its own signal. Main binds the
## platform service and the card (platform_games_flow.gd attach).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ClientIdentity = preload("res://services/client_identity.gd")
const Connectivity = preload("res://services/connectivity.gd")

signal changed

const OPEN := ""
const OFFLINE := "offline"
const SIGN_IN := "sign_in"
const STORE := "store"

static var _shared: RefCounted = null

## () -> String: the build's channel. Tests set it.
var channel: Callable = func() -> String: return ClientIdentity.channel()
## (reason: String) -> void: shows the card for a tap on a greyed button.
var present: Callable
var _platform: Node
var _was_open := true

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch("res://services/online_gate.gd").new()
	return _shared

## Installs one as the shared one (tests), or clears it with null.
static func use_shared(value: RefCounted) -> void:
	_shared = value

## The platform service and the card to show; again with a new one replaces the old.
func bind(platform: Node, show: Callable) -> void:
	unbind()
	_platform = platform
	present = show
	if platform != null and not platform.changed.is_connected(_on_platform): platform.changed.connect(_on_platform)
	_was_open = platform_reason() == OPEN

func unbind() -> void:
	if _platform != null and is_instance_valid(_platform) and _platform.changed.is_connected(_on_platform): _platform.changed.disconnect(_on_platform)
	_platform = null
	present = Callable()
	_was_open = true

## This build cannot sign in to a platform account: the GitHub APK (its key is not one Play Games
## knows), or a build with no platform provider (desktop, test builds).
func store_only() -> bool:
	if github_build(): return true
	return _platform != null and is_instance_valid(_platform) and not _platform.has_provider()

## This build is the GitHub APK.
func github_build() -> bool:
	return str(channel.call()) == ClientIdentity.GITHUB

## The reason a button for online play is greyed now, OPEN when it is not. `offline`: whether
## being offline counts (a button that also works offline asks only the platform).
func reason(offline: bool = true) -> String:
	if offline and not Connectivity.shared().online(): return OFFLINE
	return platform_reason()

## The platform rule alone: the server would refuse an online write for want of an account.
func platform_reason() -> String:
	if _platform == null or not is_instance_valid(_platform) or not _platform.platform_required() or _platform.linked(): return OPEN
	if store_only(): return STORE
	var provider: Variant = _platform.get("provider")
	return SIGN_IN if provider != null and provider.available() else OPEN

## A tap on a greyed button whose reason is a platform one: its card.
func tap(why: String) -> void:
	if why != OPEN and present.is_valid(): present.call(why)

func _on_platform() -> void:
	var now := platform_reason() == OPEN
	if now == _was_open: return
	_was_open = now
	changed.emit()

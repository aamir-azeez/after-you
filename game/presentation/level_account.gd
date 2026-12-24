extends Node
## The signed-in player inside a level that Main is not there for (a solo level replaces Main): its own way to the server for
## what a level's talk asks of it, the names page and the school's gift. Main hands the player over as it opens a level
## (hand_over), kept in memory only; with nobody handed over there is no account, and the talk goes on without either.
## It is also the host the names page reads (display_name_flow.gd): api, _names_scope(), saves, soundscape, ui and _toast().
const LazyScripts = preload("res://services/lazy_scripts.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Items = preload("res://services/items.gd")
const Registry = preload("res://services/chapter_registry.gd")
const DISPLAY_NAME_FLOW := "res://presentation/display_name_flow.gd"
const WARDROBE_CLIENT := "res://services/wardrobe_client.gd"
## Pip School's one-time whistles (content/items.json "gifts"), and the save key that says this phone's player has them.
const SCHOOL_GIFT := "pip_school"
const SCHOOL_GIFT_KEY := "school_gift_owner"
## How long a talk waits for a gift before it goes on without saying so.
const GIFT_WAIT_MS := 5000

static var _handed: Dictionary = {}
## One claim from Home a run.
static var _claimed := false

var api: Node
## The level (relay_preview.gd) and what the names page reads of it.
var level: Node
var player_id := ""
var saves: Variant
var names: Node
var soundscape: Node:
	get: return level.soundscape if is_instance_valid(level) else null
var ui: Control:
	get: return level.ui if is_instance_valid(level) else null

## Main, as it opens a level: the signed-in player, or nothing while there is none.
static func hand_over(base_url: String, owner: String, token: String) -> void:
	_handed = {} if owner.is_empty() or token.is_empty() else {"server": base_url, "owner": owner, "token": token}

## The handed over player's account for `of`, added under it, or null.
static func open(of: Node) -> Node:
	if _handed.is_empty(): return null
	var account: Node = (LazyScripts.fetch("res://presentation/level_account.gd") as GDScript).new()
	account.level = of
	account.player_id = str(_handed.owner)
	account.saves = {"data": {"settings": of.settings}}
	account.api = RoomsApi.new()
	account.api.base_url = str(_handed.server)
	account.api.player_id = str(_handed.owner)
	account.api.device_token = str(_handed.token)
	account.api.connectivity = Connectivity.shared()
	account.add_child(account.api)
	of.add_child(account)
	return account

func _names_scope() -> Dictionary:
	return {"server": str(api.base_url), "owner": player_id}

func _toast(line: String) -> void:
	if is_instance_valid(level): level._toast(line)

## The names page once, over the level, for a player still missing a name, only online. Returns when it has closed.
func ask_names() -> void:
	if names == null:
		names = LazyScripts.fetch(DISPLAY_NAME_FLOW).new(self)
		add_child(names)
	await names.ask_in_level(ui)

## The school's gift. True when the server says this player has it, within GIFT_WAIT_MS.
func school_gift() -> bool:
	var scope := _names_scope()
	if not Items.shared().enabled(scope.server, scope.owner): return false
	var client: RefCounted = LazyScripts.fetch(WARDROBE_CLIENT).new(api, _names_scope)
	var given := [null]
	var claim := func() -> void: given[0] = bool((await client.gift_items(SCHOOL_GIFT)).get("ok", false))
	claim.call()
	var until := Time.get_ticks_msec() + GIFT_WAIT_MS
	while given[0] == null and Time.get_ticks_msec() < until and is_inside_tree(): await get_tree().process_frame
	return given[0] == true

## Home's way to the same gift, for a school finished offline, with the talk skipped or before items were on: asked once a
## run until the server has answered for this player. `main` is Main.
static func claim_school_gift(main: Node) -> void:
	if _claimed: return
	var scope: Dictionary = main._names_scope()
	if scope.is_empty() or not Items.shared().enabled(str(scope.server), str(scope.owner)): return
	if main.saves.read_only or main.saves.data.get(SCHOOL_GIFT_KEY) == scope.owner: return
	if not bool((main._chapter_marks().get(Registry.opening_key(), {}) as Dictionary).get("solo", false)): return
	_claimed = true
	var answer: Dictionary = await main.wardrobe_client().gift_items(SCHOOL_GIFT)
	if is_instance_valid(main) and answer.get("ok", false): main.saves.update_values({SCHOOL_GIFT_KEY: scope.owner})

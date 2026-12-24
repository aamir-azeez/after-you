extends RefCounted
## "Ask Elder Cane" in a level (item board 3): one whistle shows this stage's hint line, which stays hidden until
## then. The button is the item button beside Pause (chapter_controls.gd show_elder). With no whistle the clock
## stops, the buy card opens, and closing it plays on; after a purchase one more tap asks.
##
## OFF (`enabled`) until every level's links are checked and the new hints are in: while off nothing here runs and
## the free hint line is as it always was. Only online rooms have a server to spend from, and what was asked is
## remembered only while the app runs.
const Items = preload("res://services/items.gd")
const ItemBuy = preload("res://presentation/item_buy.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Soundscape = preload("res://services/soundscape.gd")

static var enabled := false
## Stages already asked about, by "room|chapter|stage".
static var _heard := {}

## The level (relay_preview.gd).
var level: Node

func _init(owner_level: Node) -> void:
	level = owner_level

## The stage being played.
func _key() -> String:
	var room: Dictionary = level.journey.snapshot()
	return "%s|%s|%d" % [str(room.get("room_id", "")), str(level.chapter_key), int(room.get("stage_index", 0))]

## {server, owner} of the player while this level can ask, or {}.
func _scope() -> Dictionary:
	var host: Node = level.get("elder_host")
	if not enabled or not is_instance_valid(host) or level.online_session == null or level.journey == null: return {}
	var scope: Dictionary = host.wardrobe_client().scope()
	return scope if not scope.is_empty() and Items.shared().enabled(str(scope.server), str(scope.owner)) else {}

## After each redraw of the HUD.
func update() -> void:
	if not enabled: return
	var scope := _scope()
	var shown: bool = not scope.is_empty() and level.mode == "play" and not _heard.has(_key())
	level.controls.show_elder(shown, Items.shared().count(str(scope.server), str(scope.owner), Items.WHISTLE) if shown else 0, ask)

## The button's tap.
func ask() -> void:
	var scope := _scope()
	if scope.is_empty() or level.mode != "play": return
	var host: Node = level.elder_host
	if Items.shared().count(str(scope.server), str(scope.owner), Items.WHISTLE) < 1:
		_buy(host)
		return
	var client: RefCounted = host.wardrobe_client()
	if client.busy():
		level._toast(ItemBuy.error_line("busy"))
		return
	var key := _key()
	var answer: Dictionary = await client.use_item(Items.WHISTLE)
	if not is_instance_valid(level): return
	if answer.get("ok", false):
		_heard[key] = true
		Soundscape.play_on(host, "ui_bought")
		update()
	else: level._toast(ItemBuy.error_line(str(answer.get("code", ""))))

## The clock stops under the buy card; closing it plays on.
func _buy(host: Node) -> void:
	level._pause()
	if level.mode != "paused": return
	level.overlay.visible = false
	var card: Control = ItemBuy.open(level.hud, host, Items.WHISTLE, Callable(), null, 1, false)
	if card == null:
		level._start_play()
		return
	card.closed.connect(func() -> void:
		if is_instance_valid(level) and level.mode == "paused": level._start_play())

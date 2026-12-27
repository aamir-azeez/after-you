extends RefCounted
## What both queue screens (Duels' Start a duel, Play with a friend's Public side) hand the world
## picker's QUEUE mode: the levels as entries (locked ones grey), the party strip, and the shared
## config. The picker is built by each screen from presentation/world_picker.gd.
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")
const Kit = preload("res://presentation/duels/duel_kit.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

## The entries for `offered` level keys, each locked unless it is in `open`. Titles are the players' own.
static func entries(offered: Array, open: Array, title_of: Callable, story_order: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key: Variant in offered:
		var item := ChapterArt.entry(str(key))
		item.title = title_of.call(str(key))
		item.locked = not open.has(key)
		item.story_order = story_order
		result.append(item)
	return result

## The keys that start picked: `chosen` when given (a queue being changed), else every open level.
static func start_picked(offered: Array, open: Array, chosen: Array = []) -> Array[String]:
	var result: Array[String] = []
	for key: Variant in offered:
		if open.has(key) and (chosen.is_empty() or chosen.has(key)): result.append(str(key))
	return result

## The base config. `volumes` stays one (Earth) while only Earth exists, which the pick draws with no line.
static func config(items: Array[Dictionary], picked: Array[String], go: Callable, back: Callable) -> WorldPickerConfig:
	var setup := WorldPickerConfig.new()
	setup.mode = WorldPickerConfig.QUEUE
	setup.entries = items
	setup.picked = picked
	setup.queue = go
	setup.back = back
	setup.direct = true
	var keys: Array = []
	for item: Dictionary in items: keys.append(str(item.key))
	setup.volumes = [{"title": "Earth", "keys": keys}]
	return setup

## "Your party [pips] You and Maya queue together", the strip over the grid; null without a partner.
## `view_partner` (optional) opens the partner's overview from their pip.
static func party_strip(me: String, partner: Variant, name_of: Callable, partner_look: Dictionary, view_partner: Callable = Callable()) -> Control:
	if partner == null: return null
	var box := Kit.panel("QueueParty", Kit.LANE_FILL, Kit.PANEL_EDGE, 12, 10.0)
	var line := HBoxContainer.new()
	line.name = "StripLine"
	line.add_theme_constant_override("separation", 12)
	box.add_child(line)
	line.add_child(Kit.text(PlayerCopy.DUELS_YOUR_PARTY, 20, UiTokens.CREAM, true))
	var pair := Kit.pips(Vector2(26, 32), [me, partner], me, [{}, partner_look])
	if view_partner.is_valid():
		var pip := pair.get_child(1)
		pair.remove_child(pip)
		pair.add_child(ProfileTap.over(pip, "QueuePartner", view_partner))
	line.add_child(pair)
	var words := Kit.text(PlayerCopy.QUEUE_PARTY_LINE % [PlayerCopy.DUEL_YOU, str(name_of.call(partner))], 16, UiTokens.SOFT)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(words)
	return box

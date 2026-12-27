extends RefCounted
## The Pollen line after a turn (POLLEN-RULES.md "On screen"): what the turn
## earned, its skill bonus, the room's Full Journey boost (worded by
## pollen_breakdown.gd boost_label, as every surface words it), and a small
## flower beside a lucky bloom. Kept small and quiet: no reel, no
## countdown, nothing to buy, and pace only as words after the turn. An item
## bloom shows the new item on the player's own still pip ("A lucky bloom: a new
## Daisy!"), with the same small words as any other line: no reveal, no fanfare.
##
## It is drawn only from a receipt the server confirmed (services/pollen_wallet.gd),
## only while the server says Pollen earning is on and the build shows earning
## (services/pollen_surfaces.gd). A build that names no Full Journey leaves out
## the boost lines; the amount still counts the boost.
##
## A receipt with the base and each bonus's percent (a server that sends them)
## shows as the results card's rows (pollen board 7b: presentation/
## pollen_breakdown.gd and pollen_breakdown_view.gd); an older one as the plain
## lines below. While Fruits show (services/pollen_surfaces.gd fruits_visible),
## each achievement the credit paid follows as a plum line (Fruits board 6b), on
## either shape; its first showing counts as that achievement's unlock, so no
## toast says it again (services/fruit_wallet.gd mark_unlock_shown).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const Stage = preload("res://presentation/kit/pip_stage.gd")
const Outfit = preload("res://services/outfit.gd")
const OwnLook = preload("res://services/own_look.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const Breakdown = preload("res://presentation/pollen_breakdown.gd")
const BreakdownView = preload("res://presentation/pollen_breakdown_view.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const XpLine = preload("res://presentation/xp_line.gd")

const FONT_SIZE := 18
## The still pip beside an item bloom.
const PIP_SIZE := Vector2(42, 56)

## The lines for one receipt, top to bottom. Bloom lines start with "*", where
## the flower goes; an item bloom's line starts with "@<item id>|", where the
## player's own pip wearing that item goes. Without `full_journey` the boost
## lines, which name Full Journey, are left out.
static func lines(receipt: Dictionary, full_journey: bool = true) -> PackedStringArray:
	var out := PackedStringArray()
	if receipt.is_empty(): return out
	var turn: Dictionary = receipt.get("turn", {})
	if int(receipt.get("earned", 0)) > 0: out.append(PlayerCopy.POLLEN_EARNED % PollenMoney.grouped(int(receipt.earned)))
	if not turn.is_empty():
		var names := PackedStringArray()
		for bonus: String in turn.get("bonuses", []):
			names.append({"first_try": PlayerCopy.POLLEN_FIRST_TRY, "gold_pace": PlayerCopy.POLLEN_GOLD_PACE, "silver_pace": PlayerCopy.POLLEN_SILVER_PACE, "hard": PlayerCopy.POLLEN_HARD}[bonus])
		if not names.is_empty():
			var joined := PlayerCopy.POLLEN_AND.join(names)
			out.append(PlayerCopy.POLLEN_BONUS % [joined.left(1).to_upper() + joined.substr(1), int(turn.bonus_percent)])
		if int(turn.get("bloom", 1)) > 1: out.append("*" + PlayerCopy.POLLEN_BLOOM % int(turn.bloom))
		var percent := int(turn.get("boost_percent", 0))
		if percent > 0 and full_journey: out.append(Breakdown.boost_label(percent, (turn.get("boost_from", []) as Array).size()))
		match str(turn.get("reason", "")):
			"repeat": out.append(PlayerCopy.POLLEN_REPEAT)
			"bank_empty": out.append(PlayerCopy.POLLEN_BANK_EMPTY)
			"late": out.append(PlayerCopy.POLLEN_LATE)
	var item: Dictionary = receipt.get("item_bloom", {})
	if item.has("item_id"):
		var named := Catalog.display_name(str(item.item_id))
		out.append("@%s|%s" % [item.item_id, PlayerCopy.POLLEN_ITEM_BLOOM % (named if not named.is_empty() else PlayerCopy.POLLEN_ITEM_BLOOM_UNKNOWN)])
	elif item.has("pollen"):
		out.append("*" + PlayerCopy.POLLEN_ITEM_BLOOM_POLLEN % PollenMoney.grouped(int(item.pollen)))
	for clear: Dictionary in receipt.get("clears", []):
		out.append((PlayerCopy.POLLEN_FIRST_HARD_CLEAR if clear.get("kind") == "hardclear" else PlayerCopy.POLLEN_FIRST_CLEAR) % PollenMoney.grouped(int(clear.get("total", 0))))
	return out

## The item an item bloom brought on one of the viewer's turns (its room
## receipt), or "": what the results card's Wear it wears.
static func dropped_item(scope: Dictionary, receipt: Dictionary, store: RefCounted = null) -> String:
	if scope.is_empty(): return ""
	var wallet: RefCounted = store if store != null else PollenWallet.shared()
	var kept: Dictionary = wallet.result_for(str(scope.server), str(scope.owner), str(receipt.get("room_id", "")), str(receipt.get("recording_hash", "")))
	return str(kept.get("item_bloom", {}).get("item_id", ""))

## The player's own pip at rest, wearing the item an item bloom brought: a still
## texture from the shared renderer, never a live view of its own.
static func dropped_pip(item_id: String) -> Control:
	var pip := PipAvatar.new(true, OwnLook.color(), PIP_SIZE, true)
	pip.name = "PollenItemBloomPip"
	pip.item_card = true
	# A result page's pip: a worn foot ring shows here.
	pip.place = PipOutfit.STAGE
	pip.face = Stage.CELEBRATE
	pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pip.wear(Outfit.of(item_id, true))
	return pip

## The line for one of the viewer's turns in a room, or null when there is
## nothing to show. `scope` is {server, owner} of the signed-in player.
## Plain lines fill the width they are given and wrap only by words when it is
## narrow; a line with a flower or a pip keeps its few words on one row beside it.
## A receipt that carries XP (the player level, services/player_level.gd) adds its XP row under the Pollen lines
## (presentation/xp_line.gd; `motion` {reduced, on_level} plays its beat, {} shows it still); one without it is as before.
## `whole_game`: the end card's, whose Fishing row is every stage's catches (pollen_breakdown.gd whole_game).
static func build(scope: Dictionary, room_id: String, recording_hash: String, color: Color, store: RefCounted = null, motion: Dictionary = {}, whole_game: bool = false) -> Control:
	var pollen := _pollen_block(scope, room_id, recording_hash, color, store, whole_game)
	if scope.is_empty() or not PollenSurfaces.shared().earning_visible(): return pollen
	var wallet: RefCounted = store if store != null else PollenWallet.shared()
	var receipt: Dictionary = wallet.result_for(str(scope.server), str(scope.owner), room_id, recording_hash)
	var xp := XpLine.for_scope(scope, receipt, color, motion)
	if xp == null: return pollen
	if pollen == null: return xp
	var both := VBoxContainer.new()
	both.name = "PollenXpResult"
	both.mouse_filter = Control.MOUSE_FILTER_IGNORE
	both.add_theme_constant_override("separation", 8)
	both.add_child(pollen)
	both.add_child(xp)
	if xp.has_meta(XpLine.LEVELED): both.set_meta(XpLine.LEVELED, xp.get_meta(XpLine.LEVELED))
	return both

static func _pollen_block(scope: Dictionary, room_id: String, recording_hash: String, color: Color, store: RefCounted = null, whole_game: bool = false) -> Control:
	var surfaces: RefCounted = PollenSurfaces.shared()
	if not surfaces.earning_visible() or scope.is_empty(): return null
	var wallet: RefCounted = store if store != null else PollenWallet.shared()
	if not wallet.enabled(str(scope.server), str(scope.owner)): return null
	var receipt: Dictionary = wallet.result_for(str(scope.server), str(scope.owner), room_id, recording_hash)
	if whole_game: receipt = Breakdown.whole_game(receipt, wallet.fish_paid(str(scope.server), str(scope.owner), room_id))
	var fruits: bool = surfaces.fruits_visible(FruitWallet.shared(), scope)
	var rows := Breakdown.rows(receipt, surfaces.full_journey_visible(), fruits)
	if not rows.is_empty():
		var card := BreakdownView.build(rows, color, dropped_pip, func() -> Control: return Flower.new())
		card.name = "PollenResultLine"
		return card
	var text := lines(receipt, surfaces.full_journey_visible())
	var fruit_rows := Breakdown.fruit_rows(receipt) if fruits else ([] as Array[Dictionary])
	if text.is_empty() and fruit_rows.is_empty(): return null
	# The earned amount, when there is one, is the first line: a full-width "Pollen" row with its amount on the right, the same row as the room card's "This turn" (pollen_breakdown_view.gd).
	var marked := int(receipt.get("earned", 0)) > 0
	var box := VBoxContainer.new()
	box.name = "PollenResultLine"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	for line: String in text:
		if marked:
			marked = false
			var earned: Array[Dictionary] = [{"kind": "earned", "label": PlayerCopy.POLLEN_PLAY_TITLE, "value": PollenMoney.grouped(int(receipt.earned)), "grain": true, "plus": false}]
			box.add_child(BreakdownView.build(earned, color, dropped_pip, func() -> Control: return Flower.new()))
			continue
		var icon: Control = null
		if line.begins_with("*"):
			icon = Flower.new()
			line = line.substr(1)
		elif line.begins_with("@") and line.contains("|"):
			icon = dropped_pip(line.substr(1, line.find("|") - 1))
			line = line.substr(line.find("|") + 1)
		var label := _label(line, color)
		if icon == null:
			# A wrapping label asks for almost no width, so it sits straight in the
			# column, which gives it the whole width.
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(label)
			continue
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		row.add_child(label)
		box.add_child(row)
	for fruit: Dictionary in fruit_rows: box.add_child(BreakdownView.fruit_line(fruit))
	return box

static func _label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

## The meta a line carries on its first showing (once).
const FIRST_SHOWN := "pollen_first_shown"

## The line for a room screen, shown once per credit: on the first screen drawn
## for the turn, and again only when that same screen draws again (a poll, a
## resize). Another screen (the chapter's end card after the waiting one), the
## room opened again or the app restarted never show it again. A credit that
## lands later (a claim) shows on the next draw of a screen for its turn.
## `seen` is the screen owner's memory of what it showed ({} to start, kept per
## room view); `screen` names the screen; `receipt` is the turn's room receipt,
## or room_clear(room) for the first clear a room's finish paid this player.
## Its first showing carries the FIRST_SHOWN meta, so its screen sounds it once.
## `motion` ({reduced, on_level}) is the XP beat's, played on the first showing only.
static func once(seen: Dictionary, screen: String, scope: Dictionary, receipt: Dictionary, color: Color, store: RefCounted = null, motion: Dictionary = {}, whole_game: bool = false) -> Control:
	if scope.is_empty(): return null
	var wallet: RefCounted = store if store != null else PollenWallet.shared()
	var room_id := str(receipt.get("room_id", ""))
	var recording_hash := str(receipt.get("recording_hash", ""))
	var key := room_id + "|" + recording_hash
	var again: bool = seen.get(key) == screen
	if not again and wallet.result_shown(str(scope.server), str(scope.owner), room_id, recording_hash): return null
	var line := build(scope, room_id, recording_hash, color, wallet, {} if again else motion, whole_game)
	if line != null and not again:
		wallet.mark_shown(str(scope.server), str(scope.owner), room_id, recording_hash)
		seen[key] = screen
		line.set_meta(FIRST_SHOWN, true)
		# Its plum lines were each achievement's news: no toast says them again.
		# Found by the id each keeps: a second line beside the first gets a name of its own.
		for fruit: Node in line.find_children("*", "PanelContainer", true, false):
			if fruit.has_meta(BreakdownView.FRUIT_ID): FruitWallet.shared().mark_unlock_shown(str(scope.server), str(scope.owner), str(fruit.get_meta(BreakdownView.FRUIT_ID)))
	return line

## The receipt `once` takes for the first clear a room's finish paid this player
## (the friend of the player whose turn finished it), kept from its clear claim.
static func room_clear(room_id: String) -> Dictionary:
	return {"room_id": room_id, "recording_hash": PollenWallet.ROOM_CLEAR}

## The receipt `once` takes for a solo finish (`finish`: its run id, else the chapter's first clear found at launch): its XP row (the clear's Pollen is not shown on the solo card).
static func solo_clear(level_id: String, finish: String = "") -> Dictionary:
	return {"room_id": PollenWallet.SOLO_ROOM, "recording_hash": PollenWallet.SOLO_CLEAR + (finish if not finish.is_empty() else level_id)}

## Calls `noted` (server, owner, room_id, recording_hash) whenever a credit is
## kept, so a screen still up for it can show its line; `unwatch` stops it.
static func watch(noted: Callable) -> void:
	var wallet: RefCounted = PollenWallet.shared()
	if not wallet.result_noted.is_connected(noted): wallet.result_noted.connect(noted)

static func unwatch(noted: Callable) -> void:
	var wallet: RefCounted = PollenWallet.shared()
	if wallet.result_noted.is_connected(noted): wallet.result_noted.disconnect(noted)

## A small flower drawn beside a lucky bloom: five petals round a heart.
class Flower extends Control:
	const SIDE := 18.0
	const PETAL := Color("f3d27a")
	const HEART := Color("e58a5b")
	func _init() -> void:
		name = "PollenBloomFlower"
		custom_minimum_size = Vector2(SIDE, SIDE)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var middle := size * 0.5
		var radius := minf(size.x, size.y) * 0.22
		for index in range(5):
			draw_circle(middle + Vector2.UP.rotated(TAU * index / 5.0) * radius * 1.15, radius, PETAL)
		draw_circle(middle, radius * 0.8, HEART)

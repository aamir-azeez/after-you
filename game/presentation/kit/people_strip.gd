extends RefCounted
## The people strip under an end card (board "Home, end card and leaderboard" v3, B and C): one small row
## per person met in the game, as the Pollen card sits beside or above it: their saved picture, their name
## with a quiet caption ("Your partner", "Other pair"), Add friend (Friends once they are, Sent once asked)
## and View, which opens their profile. Both the duel result and Turn saved build it here, and only while the
## server has profiles on (the caller checks), so a build or server without them shows nothing new.
##
## A person is {name, caption, look, friend, sent, known (optional)}; `add`(person) and `view`(person) are the caller's.
## One not `known` yet can carry `arrived` (a signal) and `again`() -> those fields, and gets Add friend when it fires.
## A tap is taken once: Add friend holds until its answer (`add` returns true when asked, and a false
## answer lets it be tried again), and View holds for a moment, so a double tap opens one page.
const Kit = preload("res://presentation/duels/duel_kit.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OutfitPicture = preload("res://presentation/kit/outfit_picture.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const CHECK_ICON = preload("res://assets/ui/check.svg")
const PLUS_ICON = preload("res://assets/ui/social/plus.svg")
const USER_ICON = preload("res://assets/ui/social/user.svg")

const ROW_HEIGHT := 40.0
const VIEW_HOLD_S := 0.6

## Holds Add friend's place until the friends list arrives.
class Late extends HBoxContainer:
	var make: Callable

	func fill() -> void:
		var made: Control = make.call()
		if made == null: return
		add_child(made)
		show()

## The strip for `people` (none gives null). `width` is its fixed width.
static func build(people: Array, add: Callable, view: Callable, width: float = 400.0) -> Control:
	if people.is_empty(): return null
	var column := VBoxContainer.new()
	column.name = "PeopleStrip"
	column.custom_minimum_size.x = width
	column.add_theme_constant_override("separation", 4)
	for person: Dictionary in people:
		column.add_child(_row(person, add, view))
	return column

static func _row(person: Dictionary, add: Callable, view: Callable) -> Control:
	var card := Kit.panel("PeopleRow", Kit.CARD_FILL, Kit.PANEL_EDGE, 12, 6.0)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	card.add_child(line)
	var avatar := TextureRect.new()
	avatar.name = "PeopleAvatar"
	avatar.custom_minimum_size = Vector2(ROW_HEIGHT, ROW_HEIGHT)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture := OutfitPicture.request_look(person.get("look", {}), func(_hash: String, drawn: Texture2D) -> void: if is_instance_valid(avatar): avatar.texture = drawn)
	if picture != null: avatar.texture = picture
	line.add_child(avatar)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_theme_constant_override("separation", -2)
	var name := Kit.text(str(person.name), 18, UiTokens.CREAM, true)
	name.name = "PeopleName"
	Kit.fitted(name)
	who.add_child(name)
	var caption := Kit.text(str(person.caption), 13, UiTokens.SOFT)
	caption.name = "PeopleCaption"
	Kit.fitted(caption)
	who.add_child(caption)
	line.add_child(who)
	# No Add friend until it is known whether they are one already.
	if bool(person.get("known", true)): line.add_child(_friend_button(person, add))
	elif person.has("arrived"):
		var late := Late.new()
		late.visible = false
		late.make = _late_button.bind(person, add)
		line.add_child(late)
		(person.arrived as Signal).connect(late.fill, CONNECT_ONE_SHOT)
	var open := Kit.button(PlayerCopy.PEOPLE_VIEW, Callable(), false, ROW_HEIGHT)
	open.name = "PeopleView"
	open.add_theme_font_size_override("font_size", 15)
	Kit.icon_on(open, USER_ICON, true, 16)
	open.pressed.connect(func() -> void:
		if open.disabled: return
		open.disabled = true
		view.call(person)
		await open.get_tree().create_timer(VIEW_HOLD_S).timeout
		if is_instance_valid(open): open.disabled = false)
	line.add_child(open)
	return card

## The button for a person whose list just arrived, or null while it still says nothing.
static func _late_button(person: Dictionary, add: Callable) -> Button:
	person.merge(person.again.call(), true)
	return _friend_button(person, add) if bool(person.known) else null

## Add friend, or Friends / Sent as a quiet disabled mark.
static func _friend_button(person: Dictionary, add: Callable) -> Button:
	var friends: bool = bool(person.get("friend", false))
	var sent: bool = bool(person.get("sent", false))
	var made := Kit.button(PlayerCopy.PEOPLE_FRIENDS if friends else PlayerCopy.PEOPLE_SENT if sent else PlayerCopy.PEOPLE_ADD, Callable(), true, ROW_HEIGHT)
	made.name = "PeopleAdd"
	made.add_theme_font_size_override("font_size", 15)
	if friends or sent:
		made.disabled = true
		Kit.icon_on(made, CHECK_ICON, true, 16)
		return made
	Kit.icon_on(made, PLUS_ICON, true, 16)
	OfflineHold.hold_online(made)
	made.pressed.connect(func() -> void:
		if made.disabled: return
		made.disabled = true
		var asked: bool = bool(await add.call(person))
		if not is_instance_valid(made): return
		if asked:
			made.text = PlayerCopy.PEOPLE_SENT
			Kit.icon_on(made, CHECK_ICON, true, 16)
		else:
			OfflineHold.set_enabled(made, true))
	return made

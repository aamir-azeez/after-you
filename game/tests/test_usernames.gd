extends SceneTree
## Usernames (services/usernames.gd):
## - the shared vectors (also run by backend/test/usernames.test.ts) answer the
##   same here, and the player's own short name is theirs to take;
## - the friends page turns usernames on, keeps the own one across a reload,
##   names every row by its username (a request too) and makes the friend code
##   friend-<lowercase>; a page without the key turns them off;
## - the friends client takes the new keys only in their shape;
## - the phone number rule (7 or more digits, or mostly digits) and the characters a username may hold (the name
##   card keeps what is typed, turns its border red and refuses to save until it is fixed);
## - the name prompt's username mode: no anonymous row, the rules' words, the
##   friend code line, a suggestion only into an empty field, and the server's
##   refusal on the card;
## - the flow: opens once a run for a player with none, sends the shown price,
##   keeps the name the server confirmed, and closes a card it opened by itself
##   when the player turns out to have one;
## - the names page (a server that takes a display name too): the username fills from the name until the player
##   writes in it, both are saved in one request and two taps send one, each refusal goes under its own field,
##   a lost answer is safe to send again, a card left mid-save still keeps the names, and the one Home offer;
## - the gate before a first online play (require_username): through at once with a username or with usernames
##   off, else the card, a toast when it closes without a name, true once a name is saved.
const Usernames = preload("res://services/usernames.gd")
const DisplayNames = preload("res://services/display_names.gd")
const FriendsClient = preload("res://services/friends_client.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const Prompt = preload("res://presentation/display_name_prompt.gd")
const Flow = preload("res://presentation/display_name_flow.gd")
const LevelAccount = preload("res://presentation/level_account.gd")
const OwnProfile = preload("res://services/own_profile.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

const VECTORS := "res://tests/fixtures/display_names/username_vectors.json"
# Synthetic ids only.
const BASE := "https://example.test"
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const MAYA := "bbbbbbbbbbbbbbbbbbbbbb"
const SAM := "cccccccccccccccccccccc"

var checks := 0
var failures := 0
var viewport: SubViewport
var page: Control
var _paths: Array[String] = []

class Api extends Node:
	var base_url := "https://example.test"
	var player_id := "aaaaaaaaaaaaaaaaaaaaaa"
	var busy := false

class Saves extends RefCounted:
	var data := {"settings": {"reduced_motion": true}}

class Level extends Node:
	var settings := {"reduced_motion": true}
	var soundscape: Node = null
	var ui: Control
	func _toast(_line: String) -> void: pass

## Main as it opens a level.
class Opener extends Node:
	var api := {"base_url": BASE, "player_id": ME, "device_token": "synthetic-token"}
	var scope := {}
	func _names_scope() -> Dictionary: return scope

class Host extends Node:
	var api: Node
	var saves := Saves.new()
	var toasts: Array = []
	var soundscape: Node = null
	var mode := "home"
	var application_backgrounded := false
	var ui: Control
	var free := true
	func _home_free_for_card() -> bool: return free
	func _names_scope() -> Dictionary: return {"server": str(api.base_url), "owner": str(api.player_id)}
	func _toast(text: String) -> void: toasts.append(text)
	func _news(text: String) -> void: toasts.append(text)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(1600, 720)
	root.add_child(viewport)
	page = Control.new()
	page.size = Vector2(1600, 720)
	viewport.add_child(page)
	_vectors()
	_friends_page()
	_client_shapes()
	await _prompt()
	await _edit_old_name()
	await _typing()
	await _flow()
	_from_name()
	await _names_page()
	for path: String in _paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	DisplayNames.use_shared(null)
	print("AFTER YOU USERNAMES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _vectors() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VECTORS))
	_check(parsed is Dictionary and parsed.get("cases") is Array and parsed.cases.size() > 20, "The shared vectors load")
	for case: Variant in parsed.get("cases", []):
		var answer := Usernames.problem(str(case[0]))
		_check((answer if not answer.is_empty() else "ok") == str(case[1]), "Vector %s answers %s, not %s" % [case[0], case[1], answer])
	_check(Usernames.problem("aamir", "aamir").is_empty() and Usernames.problem("Aamir", "aamir").is_empty(), "The player's own short name is theirs to take")
	_check(Usernames.problem("aamir", "maple") == "username_reserved", "Someone else's is not")
	for digits: String in ["123", "0123456789", "555-123-4567", "99.99"]:
		_check(Usernames.numbers_only(digits) and Usernames.problem(digits) == "username_numbers", "%s is only numbers" % digits)
	for fine: String in ["abc123", "ab1234567", "Pip2024", "Maple.Leaf", "blue.bean_99", "a1b2c3", "Z99"]:
		_check(not Usernames.numbers_only(fine) and Usernames.problem(fine).is_empty(), "%s has a letter, so it is fine" % fine)
	_check(PlayerCopy.USERNAME_ERRORS.has("username_numbers"), "The refusal has its line")
	_check(Usernames.characters_ok("Bluebean_9.x-") and not Usernames.characters_ok("Blue bean!") and not Usernames.characters_ok("é"), "Only letters, digits . _ - are allowed characters")
	_check(PlayerCopy.USERNAME_ERRORS.username_numbers == "Usernames can't be just numbers.", "The numbers refusal reads as the owner wrote it")
	_check(PlayerCopy.USERNAME_ERRORS.characters == "Usernames can only use letters, numbers, . _ and -", "The characters line reads as the owner wrote it")
	_check(Usernames.valid_remote("TheBlueBeanie") and not Usernames.valid_remote("ab") and not Usernames.valid_remote(null), "A name from the server is checked for shape")

func _friends_page() -> void:
	var path := _path("page")
	var store: RefCounted = DisplayNames.new(path)
	DisplayNames.use_shared(store)
	var friends := [
		{"player_id": MAYA, "request_id": MAYA, "status": "incoming", "online": false, "expires_after_seconds": 0, "join_available": false, "display_name": null, "username": "Maple.Leaf"},
		{"player_id": SAM, "request_id": SAM, "status": "accepted", "online": false, "expires_after_seconds": 0, "join_available": false, "display_name": "Sam", "username": "sam_99"},
	]
	store.take_friends_page(BASE, ME, {"display_name": "TheBlueBeanie", "username": "TheBlueBeanie", "friends": friends})
	_check(store.usernames_on(BASE, ME) and store.username(BASE, ME) == "TheBlueBeanie", "A page with the key turns usernames on and keeps the own one")
	var nicknames := FriendNicknames.new(_path("nicknames"))
	_check(nicknames.display_name(BASE, ME, MAYA) == "Maple.Leaf", "A request is named by its username through the one name path")
	_check(nicknames.display_name(BASE, ME, SAM) == "Sam", "A friend's display name still wins where it is served")
	var again: RefCounted = DisplayNames.new(path)
	_check(again.usernames_on(BASE, ME) and again.username(BASE, ME) == "TheBlueBeanie", "Both survive a reload")
	store.take_friends_page(BASE, ME, {"display_name": "TheBlueBeanie", "friends": []})
	_check(not store.usernames_on(BASE, ME), "A page without the key turns usernames off")
	DisplayNames.use_shared(null)

func _client_shapes() -> void:
	var good := {"schema_version": 1, "friend_code": ME, "refresh_after_seconds": 30, "shared_room": null, "display_name": null, "username": "TheBlueBeanie",
		"friends": [{"player_id": MAYA, "request_id": MAYA, "status": "incoming", "online": false, "expires_after_seconds": 0, "join_available": false, "display_name": null, "username": "Maple.Leaf"}]}
	_check(FriendsClient.valid_page(good, ME), "A page with usernames is taken")
	var long := good.duplicate(true)
	long.username = "x".repeat(65)
	_check(not FriendsClient.valid_page(long, ME), "A username past the wire shape is refused")
	var extra := good.duplicate(true)
	extra.friends[0]["surprise"] = 1
	_check(not FriendsClient.valid_page(extra, ME), "Rows still have exactly their keys")
	_check(ShareCodes.format(ShareCodes.FRIEND, Usernames.key("TheBlueBeanie")) == "friend-thebluebeanie", "The friend code is the lowercase name")

func _prompt() -> void:
	var saved: Array = []
	var answer := {"closed": false, "code": "username_taken"}
	var modal: Control = Prompt.open(page, {"username": true, "own": {"choice": "typed", "name": "", "fold": true},
		"save": func(choice: String, name: String) -> Dictionary:
			saved.append([choice, name])
			await process_frame
			return answer})
	await _frames(3)
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
	_check(modal.title_label.text == PlayerCopy.USERNAME_ASK, "The card asks for a username")
	_check(modal.find_child("DisplayNameAnonymous", true, false) == null and modal.find_child("DisplayNamePlatform", true, false) == null, "No anonymous or platform row")
	_check(prompt.tag.text in [".", "..", "..."] and prompt.tag_bubble.modulate.a == 1.0 and not prompt._dots_timer.is_stopped(), "An empty username card shows typing dots in the bubble")
	# The real timer may have ticked while frames passed: stop it and step by hand from a known place.
	prompt._dots_timer.stop()
	prompt._dots = 3
	var steps: Array[String] = []
	for _step in 4:
		prompt._dots_timer.timeout.emit()
		steps.append(prompt.tag.text)
	_check(steps == [".", "..", "...", "."] and is_equal_approx(prompt._dots_timer.wait_time, 0.4), "The dots cycle . .. ... in calm steps: %s" % [steps])
	prompt.set_suggestion("Maple.Leaf")
	_check(prompt._dots_timer.is_stopped() and prompt.tag.custom_minimum_size.x == 0.0, "Typed text stops the dots")
	_check(prompt.field.text == "Maple.Leaf", "A suggestion fills the empty field")
	_check(prompt.tag_bubble.modulate.a == 1.0 and prompt.tag.text == "Maple.Leaf", "The bubble shows as soon as there is text")
	prompt.field.text = ""
	prompt._typed("")
	_check(prompt._dotting and prompt.tag.text.begins_with(".") and not prompt._dots_timer.is_stopped(), "An emptied box brings the dots back")
	prompt.field.text = "Maple.Leaf"
	prompt._typed("Maple.Leaf")
	_check((modal.find_child("UsernameCode", true, false) as Label).text == PlayerCopy.USERNAME_CODE % "maple.leaf", "The friend code line shows the lowercase name")
	prompt.set_suggestion("Other")
	_check(prompt.field.text == "Maple.Leaf", "A later suggestion never replaces what is there")
	prompt.field.text = "blue..bean"
	prompt._typed("")
	prompt._save()
	await _frames(2)
	_check(saved.is_empty() and prompt._error.text == PlayerCopy.USERNAME_ERRORS.symbols, "A name the rules refuse is said on the card and never sent")
	prompt.field.text = "TheBlueBeanie"
	prompt._typed("")
	prompt._save()
	await _frames(4)
	_check(saved == [["typed", "TheBlueBeanie"]], "Save sends the typed name")
	_check(is_instance_valid(modal) and prompt._error.text == PlayerCopy.USERNAME_ERRORS.username_taken, "A taken name is said on the card, which stays open")
	_check(Prompt.choice_cost({"price": 1000}, {"choice": "typed", "name": "TheBlueBeanie", "fold": true}, "typed", "theblueBEANIE") == 0, "Capitals alone cost nothing")
	_check(Prompt.choice_cost({"price": 1000}, {"choice": "typed", "name": "TheBlueBeanie", "fold": true}, "typed", "Other.Name") == 1000, "A new name costs the price")
	modal.close()
	await _frames(2)
	# Reduced motion: the bubble holds still on "..." with no timer running.
	var calm: Control = Prompt.open(page, {"username": true, "reduced_motion": true, "own": {"choice": "typed", "name": "", "fold": true}, "save": func(_c: String, _n: String) -> Dictionary: return {"closed": true}})
	await _frames(3)
	var calm_prompt: Node = calm.find_child("DisplayNamePrompt", true, false)
	_check(calm_prompt.tag.text == "..." and calm_prompt._dots_timer.is_stopped(), "Reduced motion shows still dots")
	calm.close()
	await _frames(2)

## 0.9.1: a prefilled old name edits one letter at a time, and a late suggestion never
## puts text back (an emptied field is the player's, a focused field has a live keyboard).
func _edit_old_name() -> void:
	for username_mode: bool in [false, true]:
		var own := {"choice": "typed", "name": "OldPip", "fold": username_mode}
		var modal: Control = Prompt.open(page, {"username": username_mode, "edit": true, "own": own, "save": func(_c: String, _n: String) -> Dictionary: return {"closed": true}})
		await _frames(3)
		var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
		var field: LineEdit = prompt.field
		var mode := "username" if username_mode else "display name"
		_check(field.text == "OldPip" and field.caret_column == 6, "%s: the old name is plain text with the caret at its end" % mode)
		for step: int in 3:
			var at := field.caret_column
			field.delete_text(at - 1, at)
			field.caret_column = at - 1
			field.text_changed.emit(field.text)
		_check(field.text == "Old" and field.caret_column == 3, "%s: three backspaces take three letters" % mode)
		prompt.set_suggestion("Maple.Leaf")
		_check(field.text == "Old", "%s: a suggestion never replaces the name being edited" % mode)
		field.insert_text_at_caret("Pi")
		field.text_changed.emit(field.text)
		_check(field.text == "OldPi" and field.caret_column == 5, "%s: typing goes in at the caret" % mode)
		field.delete_text(0, field.text.length())
		field.text_changed.emit(field.text)
		prompt.set_suggestion("Maple.Leaf")
		_check(field.text.is_empty(), "%s: an emptied field is not refilled by a late suggestion" % mode)
		modal.close()
		await _frames(2)
	# The whole saved name cleared in one go (select all, delete) is an edit too.
	var cleared: Control = Prompt.open(page, {"username": true, "edit": true, "own": {"choice": "typed", "name": "OldPip", "fold": true}, "save": func(_c: String, _n: String) -> Dictionary: return {"closed": true}})
	await _frames(3)
	var emptied: Node = cleared.find_child("DisplayNamePrompt", true, false)
	emptied.field.text = ""
	emptied.field.text_changed.emit("")
	emptied.field.release_focus()
	emptied.set_suggestion("Maple.Leaf")
	_check(emptied.field.text.is_empty(), "A saved name cleared in one go stays cleared")
	cleared.close()
	await _frames(2)
	var fresh: Control = Prompt.open(page, {"username": true, "own": {"choice": "typed", "name": "", "fold": true}, "save": func(_c: String, _n: String) -> Dictionary: return {"closed": true}})
	await _frames(3)
	var late: Node = fresh.find_child("DisplayNamePrompt", true, false)
	_check(not late.field.has_focus(), "The keyboard waits for the suggestion")
	late.set_suggestion("Maple.Leaf")
	await _frames(2)
	_check(late.field.text == "Maple.Leaf" and late.field.caret_column == 10, "The suggestion lands before focus, caret at the end")
	_check(late.field.has_focus(), "Then the field takes focus on the final text")
	fresh.close()
	await _frames(2)

func _flow() -> void:
	var store: RefCounted = DisplayNames.new(_path("flow"))
	DisplayNames.use_shared(store)
	var api := Api.new()
	var host := Host.new()
	host.api = api
	host.add_child(api)
	root.add_child(host)
	var flow := Flow.new(host)
	host.add_child(flow)
	var sent: Array = []
	var server := {"username": null}
	flow.username_transport = func(method: int, _path: String, body: Dictionary) -> Dictionary:
		sent.append([method, body])
		await process_frame
		if method == HTTPClient.METHOD_GET:
			var data := {"schema_version": 1, "username": server.username, "suggestion": "Maple.Leaf"}
			data.merge(server.get("tags", {}))
			return {"ok": true, "data": data}
		return {"ok": true, "data": {"schema_version": 1, "username": body.username}}
	_check(not flow.maybe_ask(page), "Usernames off: no prompt")
	store.set_enabled(BASE, ME, true)
	store.set_usernames(BASE, ME, true)
	_check(not flow.maybe_ask(page, true), "Usernames on and none yet: Friends and Rooms never open the card by themselves")
	# The online gate opens the card (Settings picks it the same way through edit()).
	flow.require_username(page)
	await _frames(4)
	var modal: Control = page.find_child("DisplayNameModal", true, false)
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
	_check(prompt.field.text == "Maple.Leaf", "The server's suggestion fills the field")
	prompt.field.text = "TheBlueBeanie"
	prompt._typed("")
	prompt._save()
	await _frames(4)
	_check(sent.back() == [HTTPClient.METHOD_PUT, {"schema_version": 1, "username": "TheBlueBeanie"}], "Save sends the name (no price while the shop is off)")
	_check(store.username(BASE, ME) == "TheBlueBeanie" and (not is_instance_valid(modal) or modal.is_queued_for_deletion()), "The confirmed name is kept and the card closes")
	_check(host.toasts.is_empty(), "A saved card says nothing more")
	_check(not flow.maybe_ask(page), "A player with a username is not asked again")
	# A new install that never heard its name: the gate's card closes once the server says.
	store.set_username(BASE, ME, "")
	server.username = "TheBlueBeanie"
	flow.require_username(page)
	await _frames(6)
	var again: Control = page.find_child("DisplayNameModal", true, false)
	_check(again == null or again.is_queued_for_deletion(), "The card closes when the server says the player has one")
	_check(store.username(BASE, ME) == "TheBlueBeanie" and host.toasts.is_empty(), "The name is kept and nothing is said")
	await _gate(host, flow, store, server)
	await _tags_before_the_wallet(flow, store, server)
	host.queue_free()
	DisplayNames.use_shared(null)
	await _frames(2)

## The name card opened before the first wallet read: the username read's tag cost still counts, so it never
## shows the old price and a rename still asks for a tag.
func _tags_before_the_wallet(flow: Node, store: RefCounted, server: Dictionary) -> void:
	store.set_username(BASE, ME, "TheBlueBeanie")
	server.username = "TheBlueBeanie"
	server.tags = {"name_tags": 0, "name_tag_cost": 1}
	flow.edit(page)
	await _frames(6)
	var modal: Control = page.find_child("DisplayNameModal", true, false)
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
	prompt.field.text = "Reed.Bank"
	prompt._typed("Reed.Bank")
	var save: Button = modal.find_child("DisplayNameSave", true, false)
	_check(save.get_meta(&"item_button_state", "") == "none", "A rename asks for a name tag though no wallet was read")
	# Off to get a tag (the card closes, and that way can lead to the Store): the next card still has the name.
	flow._get_tag(null, ["Reed.Bank", ""], func() -> void: pass)
	prompt.close_quietly()
	await _frames(3)
	flow.edit(page)
	await _frames(6)
	modal = page.find_child("DisplayNameModal", true, false)
	_check(modal.find_child("DisplayNamePrompt", true, false).field.text == "Reed.Bank", "The typed name is still there")
	modal.close()
	await _frames(3)

## The gate before a first online play: a player with a username (or usernames off) goes straight through; one
## without gets the card, and the answer is true only once a name is saved, else a toast says why.
func _gate(host: Host, flow: Node, store: RefCounted, server: Dictionary) -> void:
	host.toasts.clear()
	_check(await flow.require_username(page) and page.find_child("DisplayNameModal", true, false) == null, "A player with a username goes straight through")
	store.set_usernames(BASE, ME, false)
	store.set_username(BASE, ME, "")
	_check(await flow.require_username(page) and host.toasts.is_empty(), "Usernames off: through, nothing said")
	store.set_usernames(BASE, ME, true)
	server.username = null
	var result := {"answer": null}
	(func() -> void: result.answer = await flow.require_username(page)).call()
	await _frames(4)
	var modal: Control = page.find_child("DisplayNameModal", true, false)
	_check(modal != null and result.answer == null and flow.prompt_open(), "Without a username the card opens and the play waits")
	modal.close()
	await _frames(3)
	_check(result.answer == false and host.toasts == [PlayerCopy.USERNAME_NEEDED], "Closed with no name: refused, and the toast says why")
	host.toasts.clear()
	result.answer = null
	(func() -> void: result.answer = await flow.require_username(page)).call()
	await _frames(4)
	modal = page.find_child("DisplayNameModal", true, false)
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
	prompt.field.text = "TheBlueBeanie"
	prompt._typed("")
	prompt._save()
	await _frames(6)
	_check(result.answer == true and store.username(BASE, ME) == "TheBlueBeanie" and host.toasts.is_empty(), "A saved name lets the play go on")

## The name card keeps what is typed or pasted, turns its border red and says why while a character is not allowed,
## refuses Save with the same line, and goes back to normal as soon as the text is valid again.
func _typing() -> void:
	var saved := [false]
	var on_save := func(_c: String, _n: String) -> Dictionary:
		saved[0] = true
		return {"closed": true}
	var modal: Control = Prompt.open(page, {"username": true, "own": {"choice": "typed", "name": "", "fold": true}, "save": on_save})
	await _frames(3)
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
	var field: LineEdit = prompt.field
	var red := Color("f2b8ae")
	var plain := Color("4f776d")
	field.text = ""
	field.insert_text_at_caret("Maple")
	field.text_changed.emit(field.text)
	_check(field.text == "Maple" and prompt._error.text.is_empty() and not prompt._field_bad, "Allowed characters go in untouched and say nothing")
	field.insert_text_at_caret(" Leaf!")
	field.text_changed.emit(field.text)
	_check(field.text == "Maple Leaf!" and field.caret_column == 11, "A space and a mark stay in the text as typed: %s" % field.text)
	_check(prompt._error.text == PlayerCopy.USERNAME_ERRORS.characters and PlayerCopy.USERNAME_ERRORS.characters == "Usernames can only use letters, numbers, . _ and -", "The line under the box says why")
	_check(prompt._field_bad and (field.get_theme_stylebox("normal") as StyleBoxFlat).border_color == red, "The box turns red")
	prompt._save()
	await _frames(2)
	_check(not saved[0] and prompt._error.text == PlayerCopy.USERNAME_ERRORS.characters, "Save is refused while a character is not allowed, and the same line shows")
	_check(field.text == "Maple Leaf!", "A refused Save keeps the typed text")
	field.text = "MapleLeaf"
	field.text_changed.emit(field.text)
	_check(prompt._error.text.is_empty() and not prompt._field_bad and (field.get_theme_stylebox("normal") as StyleBoxFlat).border_color == plain, "Valid again: the red and the line clear")
	field.caret_column = 5
	field.insert_text_at_caret("!.")
	field.text_changed.emit(field.text)
	_check(field.text == "Maple!.Leaf" and prompt._field_bad, "Another character turns it red again: %s" % field.text)
	field.delete_text(5, 7)
	field.text_changed.emit(field.text)
	_check(field.text == "MapleLeaf" and not prompt._field_bad, "Removing it clears the red")
	field.clear()
	field.insert_text_at_caret("555")
	field.text_changed.emit(field.text)
	prompt._save()
	await _frames(2)
	_check(prompt._error.text == PlayerCopy.USERNAME_ERRORS.username_numbers and not saved[0], "A name of only numbers says so on Save: %s" % prompt._error.text)
	modal.close()
	await _frames(2)

func _from_name() -> void:
	for pair: Array in [["Blue Bean", "BlueBean"], ["Mr. Bean!", "Mr.Bean"], ["José", "Jose"], ["  _Ana_ ", "Ana"], ["a . - b", "a.b"],
			["Саша", ""], ["李 Wei", "Wei"], ["A very long name indeed", "Averylongnameindee"], ["abcdefghijklmnopq.rs", "abcdefghijklmnopq"]]:
		_check(Usernames.from_name(pair[0]) == pair[1], "from_name(%s) is %s, got %s" % [pair[0], pair[1], Usernames.from_name(pair[0])])

func _names_page() -> void:
	var store: RefCounted = DisplayNames.new(_path("names"))
	DisplayNames.use_shared(store)
	var api := Api.new()
	var host := Host.new()
	host.api = api
	host.ui = page
	host.add_child(api)
	root.add_child(host)
	var flow := Flow.new(host)
	host.add_child(flow)
	var sent: Array = []
	var server := {"username": null, "display_name": null, "answer": ""}
	flow.username_transport = func(method: int, _path: String, body: Dictionary) -> Dictionary:
		if method == HTTPClient.METHOD_PUT: sent.append(body)
		await process_frame
		if method == HTTPClient.METHOD_GET:
			var data := {"schema_version": 1, "username": server.username, "display_name": server.display_name}
			data.merge(server.get("tags", {}))
			return {"ok": true, "data": data}
		if server.answer == "lost":
			server.answer = ""
			server.username = body.username
			server.display_name = body.display_name
			return {"ok": false, "code": "network"}
		if server.answer != "": return {"ok": false, "code": server.answer, "status": 409}
		return {"ok": true, "data": {"schema_version": 1, "username": body.username, "display_name": body.display_name}}
	store.set_enabled(BASE, ME, true)
	store.set_usernames(BASE, ME, true)
	store.set_two_names(BASE, ME, true)
	var result := {"answer": null}
	(func() -> void: result.answer = await flow.require_username(page)).call()
	await _frames(5)
	var modal: Control = page.find_child("DisplayNameModal", true, false)
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
	_check(prompt.name_field.get_global_rect().position.y < prompt.field.get_global_rect().position.y, "The name sits over the username")
	_check(prompt.anonymous_row == null and prompt.name_field.has_focus(), "No rows; the empty name field takes the keyboard")
	_check((modal.find_child("DisplayNameShownLabel", true, false) as Label).text == PlayerCopy.DISPLAY_NAME_FIELD and (modal.find_child("DisplayNameUsernameLabel", true, false) as Label).text == PlayerCopy.USERNAME_FIELD, "Each field has its word over it")
	prompt.name_field.insert_text_at_caret("Ana May")
	prompt.name_field.text_changed.emit(prompt.name_field.text)
	_check(prompt.field.text == "AnaMay" and prompt.tag.text == "Ana May", "The username fills from the name and the tag shows the name")
	prompt.field.text = "ana.may"
	prompt.field.text_changed.emit("ana.may")
	prompt.name_field.text = "Ana June"
	prompt.name_field.text_changed.emit("Ana June")
	_check(prompt.field.text == "ana.may", "A username the player wrote stays theirs")
	server.answer = "username_taken"
	prompt._save()
	prompt._save()
	await _frames(4)
	_check(sent.size() == 1 and sent[0] == {"schema_version": 1, "username": "ana.may", "display_name": "Ana June"}, "Two taps send one request with both names: %s" % str(sent))
	_check(prompt._error.text == PlayerCopy.USERNAME_ERRORS.username_taken and prompt._name_error.text.is_empty(), "Taken goes under the username")
	_check(store.username(BASE, ME).is_empty() and store.own_name(BASE, ME).is_empty(), "A refused save keeps neither")
	server.answer = "display_name_refused"
	prompt._save()
	await _frames(4)
	_check(prompt._name_error.text == PlayerCopy.DISPLAY_NAME_ERRORS.display_name_refused and prompt._error.text.is_empty(), "A filtered name goes under the name")
	server.answer = "lost"
	prompt._save()
	await _frames(4)
	_check(prompt._error.text == PlayerCopy.USERNAME_ERRORS.network and result.answer == null, "A lost answer keeps the card and says so")
	prompt._save()
	await _frames(5)
	_check(sent.back() == sent[sent.size() - 2] and result.answer == true, "The same save again goes through")
	_check(store.username(BASE, ME) == "ana.may" and store.own_name(BASE, ME) == "Ana June", "Both names are kept apart")
	_check(OwnProfile.build(BASE, ME).name == "Ana June", "Your own page offline shows the display name")
	store.set_username(BASE, ME, "ana.new")
	_check(store.own_name(BASE, ME) == "Ana June", "A new username never writes over a name of its own")
	sent.clear()
	store._scope(BASE, ME).names_asked = false
	host.mode = "home"
	flow.home_offer()
	_check(store.names_asked(BASE, ME) and page.find_child("DisplayNameModal", true, false) == null, "With both names there is nothing to ask, and Home stops looking")

	# Changing one who has both: the username never follows the name.
	server.username = "ana.new"
	server.display_name = "Ana June"
	flow.edit(page)
	await _frames(5)
	modal = page.find_child("DisplayNameModal", true, false)
	prompt = modal.find_child("DisplayNamePrompt", true, false)
	_check(prompt.name_field.text == "Ana June" and prompt.field.text == "ana.new", "Change opens with both held names")
	prompt.name_field.text = "Bo"
	prompt.name_field.text_changed.emit("Bo")
	_check(prompt.field.text == "ana.new", "A username already held is not refilled")
	prompt._save()
	modal.close()
	await _frames(5)
	_check(store.own_name(BASE, ME) == "Bo", "Left while saving: the answer is still kept")
	server.display_name = "Bo"
	await _names_page_tags(flow, server, sent)

	# Home offers it once to a player still missing a name.
	store.set_username(BASE, ME, "")
	server.username = null
	server.display_name = null
	host.mode = "game"
	flow.home_offer()
	_check(not flow.prompt_open(), "Only over Home")
	host.mode = "home"
	host.free = false
	store._scope(BASE, ME).names_asked = false
	flow.home_offer()
	_check(not flow.prompt_open() and not store.names_asked(BASE, ME), "A busy Home puts the offer off without spending it")
	host.free = true
	flow.home_offer()
	await _frames(5)
	modal = page.find_child("DisplayNameModal", true, false)
	_check(modal != null and flow.prompt_open(), "Home offers the names page")
	modal.close()
	await _frames(3)
	flow.home_offer()
	_check(not flow.prompt_open(), "Once only")
	store._scope(BASE, ME).names_asked = false
	result.answer = null
	(func() -> void: result.answer = await flow.require_username(page)).call()
	await _frames(5)
	page.find_child("DisplayNameModal", true, false).close()
	await _frames(3)
	flow.home_offer()
	_check(result.answer == false and store.names_asked(BASE, ME) and not flow.prompt_open(), "Closed at the online gate: false, and Home does not offer it again")
	store.set_two_names(BASE, ME, false)
	store._scope(BASE, ME).names_asked = false
	flow.home_offer()
	_check(not flow.prompt_open(), "A server that takes one name is not offered the names page")
	await _level_way_in(store)
	host.queue_free()
	DisplayNames.use_shared(null)
	await _frames(2)

## A level Main is not there for (presentation/level_account.gd): nobody handed over is no account; else its own names
## page opens over the level's ui and the wait ends when it closes.
func _level_way_in(store: RefCounted) -> void:
	var level := Level.new()
	level.ui = Control.new()
	level.ui.size = page.size
	level.add_child(level.ui)
	viewport.add_child(level)
	var main := Opener.new()
	LevelAccount.hand_over(main)
	_check(LevelAccount.take(level) == null, "Nobody signed in: no account")
	main.scope = {"server": BASE, "owner": ME}
	LevelAccount.hand_over(main)
	main.free()
	var account: Node = LevelAccount.take(level)
	_check(account != null and account._names_scope() == {"server": BASE, "owner": ME}, "The handed over player")
	store.set_two_names(BASE, ME, true)
	store._scope(BASE, ME).username = ""
	account.names = Flow.new(account)
	account.add_child(account.names)
	account.names.username_transport = func(_method: int, _path: String, _body: Dictionary) -> Dictionary: return {"ok": false, "code": "network"}
	var done := [false]
	(func() -> void:
		await account.ask_names()
		done[0] = true).call()
	await _frames(5)
	var modal: Control = level.ui.find_child("DisplayNameModal", true, false)
	_check(modal != null and not done[0], "The names page opens over the level and is waited for")
	modal.close()
	await _frames(3)
	_check(done[0], "Closing it lets the talk go on")
	level.queue_free()
	await _frames(2)

## Name tags on the names page: the display name alone takes one as a new username does, one Save never more
## than one, and both typed names come back from the buy card.
func _names_page_tags(flow: Node, server: Dictionary, sent: Array) -> void:
	server.tags = {"name_tags": 2, "name_tag_cost": 1, "display_name_tag_cost": 1}
	flow.edit(page)
	await _frames(5)
	var modal: Control = page.find_child("DisplayNameModal", true, false)
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
	_check(prompt.tag_cost() == 0, "The names already set take no tag")
	prompt.name_field.text = "Cy"
	prompt.name_field.text_changed.emit("Cy")
	_check(prompt.tag_cost() == 1 and prompt.save_button.get_meta(&"item_button_state", "") == "some", "A display name changed alone shows its tag on Save")
	server.answer = "names_hidden"
	prompt._save()
	await _frames(4)
	_check(sent.back() == {"schema_version": 1, "username": "ana.new", "display_name": "Cy", "name_tags": 2}, "Its Save sends the tags shown: %s" % str(sent.back()))
	_check(prompt._error.text == PlayerCopy.USERNAME_ERRORS.names_hidden, "Still hidden: the card stays and says why")
	server.answer = ""
	prompt.field.text = "cy.new"
	prompt.field.text_changed.emit("cy.new")
	_check(prompt.tag_cost() == 1, "Both names in one Save take one tag")
	# None left: both typed names wait for the way back from the buy card.
	prompt.set_tag({"have": 0, "cost": 1, "name_cost": 1})
	# No page to open the buy card over, as in _tags_before_the_wallet.
	prompt._context.get_tag = func(names: Array) -> void: flow._get_tag(null, names, func() -> void: pass)
	var count := sent.size()
	server.tags.name_tags = 0
	prompt._save()
	await _frames(3)
	_check(sent.size() == count, "With no tag Save sends nothing")
	flow.edit(page)
	await _frames(5)
	modal = page.find_child("DisplayNameModal", true, false)
	prompt = modal.find_child("DisplayNamePrompt", true, false)
	_check(prompt.name_field.text == "Cy" and prompt.field.text == "cy.new", "Both typed names are still there")
	# The server's own word for a display name that is free now (a first one).
	prompt.set_tag({"have": 0, "cost": 1, "name_cost": 0})
	prompt.field.text = "ana.new"
	prompt.field.text_changed.emit("ana.new")
	_check(prompt.tag_cost() == 0, "A free display name takes no tag")
	modal.close()
	await _frames(3)
	server.erase("tags")

func _frames(count: int) -> void:
	for i in range(count): await process_frame

func _path(label: String) -> String:
	var path := "user://test-usernames-%s-%s.json" % [label, Crypto.new().generate_random_bytes(6).hex_encode()]
	_paths.append(path)
	return path

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

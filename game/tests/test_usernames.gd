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
## - the gate before a first online play (require_username): through at once with a username or with usernames
##   off, else the card, a toast when it closes without a name, true once a name is saved.
const Usernames = preload("res://services/usernames.gd")
const DisplayNames = preload("res://services/display_names.gd")
const FriendsClient = preload("res://services/friends_client.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const Prompt = preload("res://presentation/display_name_prompt.gd")
const Flow = preload("res://presentation/display_name_flow.gd")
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

class Host extends Node:
	var api: Node
	var saves := Saves.new()
	var toasts: Array = []
	var soundscape: Node = null
	func _names_scope() -> Dictionary: return {"server": str(api.base_url), "owner": str(api.player_id)}
	func _toast(text: String) -> void: toasts.append(text)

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
	flow._get_tag(null, "Reed.Bank", func() -> void: pass)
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

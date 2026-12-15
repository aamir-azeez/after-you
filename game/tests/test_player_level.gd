extends SceneTree
## The player level on the phone (services/player_level.gd, presentation/xp_line.gd, the Abilities tab's locked cards), with
## synthetic ids and no timers: the curve and gates come from the server's rules (the board's totals), the store only grows and
## turns off without the part, the receipt's XP is kept, a locked card shows its chip and a greyed button, and the end card's
## XP row plays its level-up beat from the beat's own age.
const PlayerLevel = preload("res://services/player_level.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const WalletReply = preload("res://services/wallet_reply.gd")
const XpLine = preload("res://presentation/xp_line.gd")
const HomeAvatar = preload("res://presentation/home_avatar.gd")
const LevelBadge = preload("res://presentation/kit/level_badge.gd")
const WardrobeAbilities = preload("res://presentation/wardrobe_abilities.gd")

const SERVER := "https://levels.example.test"
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const OTHER := "bbbbbbbbbbbbbbbbbbbbbb"

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

## The server's rules as JSON gives them (whole numbers come as floats).
static func rules_json() -> Dictionary:
	return {"max_level": 30.0, "cost": {"base": 60.0, "step": 15.0}, "xp": {"new_stage": 40.0, "replay": 10.0, "first_of_day": 30.0, "duel": 25.0},
		"gates": {"sleep": 1.0, "swap": 3.0, "ability_tier_2": 4.0, "lifesaver": 6.0, "throw": 9.0, "ability_tier_3": 10.0, "world_space": 12.0}}

## A wallet answer carrying the player level part.
static func answer(xp: float) -> Dictionary:
	return {"abilities": {"rules": {}, "levels": {}, "player_level": {"rules": rules_json(), "xp": xp, "level": 1.0}}}

func _run() -> void:
	_curve()
	_store()
	_gates()
	_receipts()
	await _locked_cards()
	await _xp_line()
	_home_avatar()
	_first_open_badge()
	print("PLAYER LEVEL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

## Home's avatar ring: no level, a level known when Home opens, a level change while it is open, offline and flag off.
func _home_avatar() -> void:
	var store := PlayerLevel.new()
	var avatar: HomeAvatar = HomeAvatar.new()
	root.add_child(avatar)
	avatar.show_from(store, SERVER, ME)
	_check(avatar.ring_visible() and avatar.level == 1 and avatar.progress == 0.0, "Home's avatar: level 1 while nothing is known")
	store.note_view(SERVER, ME, answer(140.0))
	_check(avatar.ring_visible() and avatar.level == 2, "Home's avatar follows a read that lands while it is open: level 2")
	_check(is_equal_approx(avatar.progress, 65.0 / 90.0), "and its ring fills to the next level: %f" % avatar.progress)
	var opened: HomeAvatar = HomeAvatar.new()
	root.add_child(opened)
	opened.show_from(store, SERVER, ME)
	_check(opened.ring_visible() and opened.level == 2, "A level known when Home opens shows at once")
	_check(opened.badge_text() == "2", "and its badge reads the level")
	store.note_receipt(SERVER, ME, {"xp": {"gain": 40, "total": 180, "level": 3}})
	_check(avatar.level == 3 and opened.level == 3 and is_equal_approx(opened.progress, 15.0 / 105.0), "A level change while Home is open updates the ring: level 3")
	store.note_receipt(SERVER, OTHER, {"xp": {"gain": 40, "total": 900, "level": 7}})
	_check(avatar.level == 3, "Another player's change leaves this ring alone")
	var layers := avatar.get_children()
	_check(layers[-1].name == "HomeAvatarBadge" and layers[-1].get_index() > avatar.get_node("HomeAvatarClip").get_index(), "Home's avatar draws the level badge above the pip")
	avatar.show_from(store, SERVER, ME)
	_check(avatar.ring_visible() and avatar.level == 3 and avatar.badge_text() == "3", "Offline or not, the kept level shows")
	store.note_view(SERVER, ME, {"abilities": {}})
	_check(not avatar.ring_visible() and not opened.ring_visible(), "The server counting no levels (flag off) hides the ring")
	avatar.queue_free()
	opened.queue_free()

## The last level shown is kept in a file, so Home's badge draws on the first frame after a launch, before any read lands.
func _first_open_badge() -> void:
	var path := "user://test_player_level_last.json"
	var first := PlayerLevel.new()
	first.use_memory(path)
	first.note_view(SERVER, ME, answer(140.0))
	var shown: HomeAvatar = HomeAvatar.new()
	root.add_child(shown)
	shown.show_from(first, SERVER, ME)
	_check(shown.level == 2 and FileAccess.file_exists(path), "A level the client learns is kept in the save, shown or not")
	var launched := PlayerLevel.new()
	launched.use_memory(path)
	var avatar: HomeAvatar = HomeAvatar.new()
	root.add_child(avatar)
	avatar.show_from(launched, SERVER, ME)
	_check(avatar.ring_visible() and avatar.level == 2 and avatar.badge_text() == "2", "After a launch Home's badge shows the last known level at once, offline and before any read")
	_check(absf(avatar.progress - 65.0 / 90.0) < 0.001, "with its ring filled as it was: %f" % avatar.progress)
	var other: HomeAvatar = HomeAvatar.new()
	root.add_child(other)
	other.show_from(launched, SERVER, OTHER)
	_check(other.level == 1, "Another player's badge starts at level 1")
	launched.note_receipt(SERVER, OTHER, {"xp": {"gain": 40, "total": 900, "level": 7}})
	_check(other.level == 7 and launched.last_known(SERVER, OTHER).level == 7, "A receipt before any read updates the badge in place and the save")
	var again := PlayerLevel.new()
	again.use_memory(path)
	_check(again.last_known(SERVER, OTHER).get("level", 0) == 7, "and the save holds it after another launch")
	launched.note_view(SERVER, ME, {"abilities": {}})
	avatar.show_from(launched, SERVER, ME)
	_check(not avatar.ring_visible(), "A read saying the server counts no levels hides the remembered one")
	for node: Node in [shown, avatar, other]: node.queue_free()
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)

func _rules() -> Dictionary:
	return PlayerLevel.checked_rules(rules_json())

## The levels v3 board's totals.
func _curve() -> void:
	var rules := _rules()
	_check(not rules.is_empty() and rules.max_level == 30, "The server's rules are kept")
	var totals := {3: 165, 4: 270, 6: 525, 9: 1020, 10: 1215, 12: 1650, 30: 8265}
	for level: int in totals:
		_check(PlayerLevel.xp_for_level(rules, level) == totals[level], "Level %d starts at %d XP" % [level, totals[level]])
		_check(PlayerLevel.level_of(rules, totals[level]) == level and PlayerLevel.level_of(rules, totals[level] - 1) == level - 1, "and %d XP is its first moment" % totals[level])
	_check(PlayerLevel.level_of(rules, 0) == 1 and PlayerLevel.level_of(rules, 999999) == 30, "Level 1 to 30, whatever the XP")
	var middle := PlayerLevel.progress_of(rules, 200)
	_check(middle.level == 3 and middle.have == 35 and middle.need == 105 and not middle.max, "200 XP is 35 into level 3 of 105: %s" % [middle])
	var top := PlayerLevel.progress_of(rules, 9000)
	_check(top.max and top.have == 0 and top.need == 0, "The top level has no next step")
	_check(PlayerLevel.checked_rules({}).is_empty() and PlayerLevel.checked_rules({"max_level": 30.0}).is_empty(), "Rules with parts missing are dropped")
	var broken := rules_json()
	broken.cost.base = -1.0
	_check(PlayerLevel.checked_rules(broken).is_empty(), "and a cost off the contract")
	var gates := rules_json()
	gates.gates.bogus = 99.0
	gates.gates.sleep = "1"
	var kept := PlayerLevel.checked_rules(gates)
	_check(not kept.gates.has("bogus") and not kept.gates.has("sleep") and kept.gates.throw == 9, "A gate off the contract is dropped, the others stay")

func _store() -> void:
	var store := PlayerLevel.new()
	_check(not store.on(SERVER, ME) and store.level(SERVER, ME) == 0 and store.progress(SERVER, ME).is_empty(), "Nothing is known before a read: no level")
	_check(not store.note_view(SERVER, ME, {"abilities": {"rules": {}, "levels": {}}}) and not store.on(SERVER, ME), "An answer without the part leaves a player off: no level, no gates")
	_check(store.ability_lock(SERVER, ME, "throw", 1) == 0 and store.gate_lock(SERVER, ME, "world_space") == 0, "Off, nothing is locked")
	var told := []
	store.changed.connect(func(server: String, owner: String) -> void: told.append([server, owner]))
	_check(store.note_view(SERVER, ME, answer(300.0)) and store.on(SERVER, ME), "A read with the part turns it on")
	_check(store.level(SERVER, ME) == 4 and store.xp(SERVER, ME) == 300 and told.size() == 1, "300 XP is level 4, announced once")
	store.note_view(SERVER, ME, answer(100.0))
	_check(store.xp(SERVER, ME) == 300, "A late read never takes XP back")
	store.note_view(SERVER, ME, answer(100.0))
	_check(told.size() == 1, "and says nothing when nothing moved")
	_check(not store.on(SERVER, OTHER) and store.level(SERVER, OTHER) == 0, "Another player has their own scope")
	store.note_view(SERVER, ME, {"abilities": {"rules": {}, "levels": {}}})
	_check(not store.on(SERVER, ME) and store.level(SERVER, ME) == 0, "A read without the part turns it off again")
	store.note_view(SERVER, ME, answer(-5.0))
	_check(not store.on(SERVER, ME), "A negative XP is off the contract")

func _gates() -> void:
	var store := PlayerLevel.new()
	store.note_view(SERVER, ME, answer(0.0))
	_check(store.level(SERVER, ME) == 1, "A new player is level 1")
	var cases := [["sleep", 1, 0], ["swap", 1, 3], ["lifesaver", 1, 6], ["throw", 1, 9], ["sleep", 2, 4], ["swap", 2, 4], ["throw", 2, 9], ["sleep", 3, 10], ["throw", 3, 10]]
	for entry: Array in cases:
		_check(store.ability_lock(SERVER, ME, entry[0], entry[1]) == entry[2], "%s step %d at level 1 needs level %d (got %d)" % [entry[0], entry[1], entry[2], store.ability_lock(SERVER, ME, entry[0], entry[1])])
	_check(store.gate_lock(SERVER, ME, "world_space") == 12, "The Space world needs level 12")
	_check(store.gate_lock(SERVER, ME, "no_such_gate") == 0, "A gate the rules do not list is always open")
	var tester := answer(0.0)
	tester.abilities.player_level.gates_waived = true
	store.note_view(SERVER, ME, tester)
	_check(store.waived(SERVER, ME) and store.level(SERVER, ME) == 1 and store.ability_lock(SERVER, ME, "throw", 1) == 0 and store.ability_lock(SERVER, ME, "sleep", 3) == 0 and store.gate_lock(SERVER, ME, "world_space") == 0, "A tester's gates are waived: the level shows, nothing locks")
	store.note_view(SERVER, ME, answer(0.0))
	_check(not store.waived(SERVER, ME) and store.ability_lock(SERVER, ME, "throw", 1) == 9, "and a later read without the field locks again")
	store.note_view(SERVER, ME, answer(float(PlayerLevel.xp_for_level(_rules(), 9))))
	_check(store.ability_lock(SERVER, ME, "throw", 1) == 0 and store.ability_lock(SERVER, ME, "throw", 2) == 0 and store.ability_lock(SERVER, ME, "throw", 3) == 10, "At level 9 Throw and its second step open, its third waits for 10")
	_check(store.ability_lock(SERVER, ME, "sleep", 3) == 10 and store.gate_lock(SERVER, ME, "world_space") == 12, "while tier 3 and Space stay locked")

func _receipts() -> void:
	var store := PlayerLevel.new()
	store.note_view(SERVER, ME, answer(100.0))
	var receipt := {"schema_version": 1.0, "earned": 10.0, "balance": 20.0, "clears": [], "xp": {"gain": 40.0, "total": 140.0, "level": 2.0}}
	_check(store.note_receipt(SERVER, ME, receipt) and store.xp(SERVER, ME) == 140, "A receipt's total is kept")
	_check(not store.note_receipt(SERVER, ME, {"xp": {"gain": 10.0, "total": 120.0, "level": 2.0}}) and store.xp(SERVER, ME) == 140, "an older total never lowers it")
	_check(not store.note_receipt(SERVER, ME, {"xp": {"gain": "x", "total": 500.0, "level": 3.0}}) and store.xp(SERVER, ME) == 140, "and a receipt off the contract is dropped")
	var kept := PollenWallet.checked_receipt(receipt)
	_check(kept.get("xp", {}) == {"gain": 40, "total": 140, "level": 2}, "The Pollen wallet keeps the receipt's XP: %s" % [kept])
	var plain := PollenWallet.checked_receipt({"schema_version": 1.0, "earned": 10.0, "balance": 20.0, "clears": []})
	_check(not plain.is_empty() and not plain.has("xp"), "A receipt without XP is as before")
	var fed := PlayerLevel.new()
	var kept_here: Dictionary = WalletReply.note(SERVER, ME, answer(500.0), null, null, null, null, null, null, fed)
	_check(kept_here.wallet == false and fed.on(SERVER, ME) and fed.xp(SERVER, ME) == 500, "A wallet read feeds the store through the shared path")

func _locked_cards() -> void:
	var view: VBoxContainer = WardrobeAbilities.new()
	root.add_child(view)
	var step := func(level: int) -> Dictionary: return {"level": level, "currency": "pollen", "price": 5000, "xp_needed": 20, "xp": 0, "ready": true}
	var entry := func(id: String, owned: int, lock: int) -> Dictionary:
		return {"id": id, "name": id.capitalize(), "rarity": "common", "level": owned, "max_level": 3, "worn": false, "picked": false, "step": step.call(owned + 1), "lock": lock}
	view.render({"status": "", "entries": [entry.call("sleep", 0, 0), entry.call("throw", 0, 9), entry.call("swap", 1, 4)]})
	await process_frame
	var open: Control = view.find_child("AbilityCard_sleep", true, false)
	var locked: Control = view.find_child("AbilityCard_throw", true, false)
	_check(open.find_child("LockChip", true, false) == null and open.find_child("AbilityNeed", true, false) == null and open.modulate.a == 1.0, "An open card has no chip and no dimming")
	var chip: Control = locked.find_child("LockChip", true, false)
	_check(chip != null and (chip.get_child(0) as Label).text == "Reach level 9", "A locked card says the level it needs on a chip")
	var buy: Button = locked.find_child("AbilityBuy", true, false)
	_check(buy != null and buy.disabled and locked.modulate.a < 1.0, "its button is greyed and the card dimmed, still in its place")
	_check(buy.get_child_count() > 0 and buy.accessibility_name.contains("5,000"), "with its price showing: %s" % buy.accessibility_name)
	_check(locked.find_child("AbilityNeed", true, false) == null, "and no line sits under it")
	var up: Button = view.find_child("AbilityCard_swap", true, false).find_child("AbilityUpgrade", true, false)
	var up_chip: Control = view.find_child("AbilityCard_swap", true, false).find_child("LockChip", true, false)
	_check(up != null and up.disabled and up_chip != null, "A level up that needs a level is locked the same way")
	_check((up_chip.get_child(0) as Label).text == "Upgrade: Reach level 4" and not (chip.get_child(0) as Label).text.begins_with("Upgrade:"), "an upgrade gate says Upgrade: Reach level 4, an unlock gate just Reach level 9")
	view.queue_free()
	await process_frame

func _xp_line() -> void:
	var rules := _rules()
	var receipt := func(gain: int, total: int) -> Dictionary: return {"xp": {"gain": gain, "total": total, "level": PlayerLevel.level_of(rules, total)}}
	_check(XpLine.build({}, rules, Color.WHITE) == null and XpLine.build(receipt.call(40, 140), {}, Color.WHITE) == null and XpLine.build(receipt.call(0, 140), rules, Color.WHITE) == null, "No XP, no rules or no gain: no row")
	var still: Control = XpLine.build(receipt.call(40, 140), rules, Color.WHITE)
	root.add_child(still)
	_check((still.find_child("XpGain", true, false) as Label).text == "+40 XP" and (still.find_child("XpCount", true, false) as Label).text == "65 / 90 XP" and not still.has_meta(XpLine.LEVELED), "A static row shows what the credit gave and where the bar stands: %s" % (still.find_child("XpCount", true, false) as Label).text)
	_check(is_equal_approx((still.find_child("XpBar", true, false) as Control).get("fill"), 65.0 / 90.0) and (still.find_child("LevelBadge", true, false) as Control).get("level") == 2, "its bar and badge sit after the credit")
	# The first-of-the-day bonus rides inside the gain and gets one small note; no bonus, no note; a repeat's note wins; a bad value is dropped.
	_check(still.find_child("XpNote", true, false) == null, "No bonus in the receipt: no note")
	var day_receipt := {"xp": {"gain": 70, "total": 170, "level": 2, "day_bonus": 30}}
	var day_row: Control = XpLine.build(day_receipt, rules, Color.WHITE)
	root.add_child(day_row)
	var day_note := day_row.find_child("XpNote", true, false) as Label
	_check(day_note != null and day_note.text == "+30 first game today" and (day_row.find_child("XpGain", true, false) as Label).text == "+70 XP", "A receipt with the day bonus shows the note under the total: %s" % (day_note.text if day_note else "none"))
	var both: Control = XpLine.build({"xp": {"gain": 10, "total": 170, "level": 2, "note": "repeat", "day_bonus": 5}}, rules, Color.WHITE)
	root.add_child(both)
	_check((both.find_child("XpNote", true, false) as Label).text == "Repeat clear" and both.find_children("XpNote", "", true, false).size() == 1, "A repeat note takes the place of the day note")
	_check(not PlayerLevel.checked_xp({"gain": 40, "total": 140, "level": 2, "day_bonus": 99}).has("day_bonus") and not PlayerLevel.checked_xp({"gain": 40, "total": 140, "level": 2, "day_bonus": "x"}).has("day_bonus"), "A day bonus bigger than the gain or not a number is dropped")
	# A duel result's win XP gets "+N XP win" in the same note slot; no win (or a win of 0) leaves it empty; a repeat's smaller share shows as paid.
	for won: int in [50, 25, 13]:
		var win_row: Control = XpLine.build({"xp": {"gain": 25 + won, "total": 170, "level": 2, "win": won}}, rules, Color.WHITE)
		root.add_child(win_row)
		_check((win_row.find_child("XpNote", true, false) as Label).text == "+%d XP win" % won, "A duel receipt with %d win XP says so in the note" % won)
		win_row.queue_free()
	var lost_row: Control = XpLine.build({"xp": {"gain": 25, "total": 170, "level": 2}}, rules, Color.WHITE)
	root.add_child(lost_row)
	_check(lost_row.find_child("XpNote", true, false) == null, "A duel with no win XP has no note")
	lost_row.queue_free()
	_check(not PlayerLevel.checked_xp({"gain": 25, "total": 170, "level": 2, "win": 0}).has("win") and not PlayerLevel.checked_xp({"gain": 25, "total": 170, "level": 2, "win": 50}).has("win") and PlayerLevel.checked_xp({"gain": 75, "total": 170, "level": 2, "win": 50}).win == 50, "A win of 0, bigger than the gain or not a number is dropped")
	day_row.queue_free()
	both.queue_free()
	_check(not still.is_processing(), "and nothing moves")
	still.queue_free()
	# A Hard room stage's credit carries `hard`, and the row adds the small note.
	var hard_receipt: Dictionary = receipt.call(60, 140)
	hard_receipt.xp["hard"] = true
	var hard_row: Control = XpLine.build(hard_receipt, rules, Color.WHITE)
	root.add_child(hard_row)
	_check((hard_row.find_child("XpGain", true, false) as Label).text == "+60 XP (Hard)" and PlayerLevel.checked_xp({"gain": 60, "total": 140, "level": 2, "hard": true}).get("hard", false) == true and not PlayerLevel.checked_xp({"gain": 60, "total": 140, "level": 2}).has("hard"), "A Hard credit's row says (Hard) after the gain")
	hard_row.queue_free()
	# A credit that reaches level 2 (75 XP): 60 before, 100 after.
	var chimes := [0]
	var motion := {"reduced": false, "on_level": func() -> void: chimes[0] += 1}
	var beat: Control = XpLine.build(receipt.call(40, 100), rules, Color.WHITE, motion)
	root.add_child(beat)
	_check(beat.has_meta(XpLine.LEVELED) and beat.get_meta(XpLine.LEVELED) == 2, "A credit that crosses a level says so")
	var badge: Control = beat.find_child("LevelBadge", true, false)
	_check(badge.get("level") == 1 and beat.is_processing() and chimes[0] == 0, "The beat starts on the old level, quiet")
	beat._process(XpLine.FILL * 0.5)
	_check(chimes[0] == 0 and (beat.find_child("XpBar", true, false) as Control).get("fill") > 60.0 / 75.0, "the bar fills toward the top first")
	beat._process(XpLine.FILL)
	_check(chimes[0] == 1 and badge.get("level") == 2 and beat.find_child("XpLevelCard", true, false) != null and beat.find_children("XpSparkle*", "", true, false).size() == 2, "at the top: the chime once, the new level, two sparkles and the card: %s %s %s %s" % [chimes[0], badge.get("level"), beat.find_child("XpLevelCard", true, false), beat.find_children("XpSparkle*", "", true, false).size()])
	beat._process(0.1)
	_check(chimes[0] == 1, "the chime is not repeated")
	beat._process(5.0)
	await process_frame
	_check(not beat.is_processing() and beat.find_child("XpLevelCard", true, false) == null and beat.find_children("XpSparkle*", "", true, false).is_empty() and (beat.get("_badge") as Control).scale == Vector2.ONE, "The card tucks away and everything is let go: %s %s %s %s" % [beat.is_processing(), beat.find_child("XpLevelCard", true, false), beat.find_children("XpSparkle*", "", true, false).size(), (beat.get("_badge") as Control).scale])
	_check((beat.find_child("XpCount", true, false) as Label).text == "25 / 90 XP" and is_equal_approx((beat.find_child("XpBar", true, false) as Control).get("fill"), 25.0 / 90.0), "leaving the bar on the new level")
	beat.queue_free()
	var reduced_chimes := [0]
	var quiet := {"reduced": true, "on_level": func() -> void: reduced_chimes[0] += 1}
	var settled: Control = XpLine.build(receipt.call(40, 100), rules, Color.WHITE, quiet)
	root.add_child(settled)
	_check(not settled.is_processing() and reduced_chimes[0] == 1 and (settled.find_child("LevelBadge", true, false) as Control).get("level") == 2 and settled.find_child("XpLevelCard", true, false) != null, "Reduced motion shows the new level and its card at once, chime included")
	settled.queue_free()
	var plain: Control = XpLine.build(receipt.call(10, 70), rules, Color.WHITE, {"reduced": false, "on_level": func() -> void: chimes[0] += 1})
	root.add_child(plain)
	plain._process(XpLine.FILL + 0.1)
	_check(chimes[0] == 1 and not plain.is_processing() and not plain.has_meta(XpLine.LEVELED), "A credit that stays on its level fills the bar and plays no chime")
	plain.queue_free()
	var full: Control = XpLine.build({"xp": {"gain": 10, "total": 9000, "level": 30}}, rules, Color.WHITE)
	_check((full.find_child("XpCount", true, false) as Label).text == "Full bloom" and (full.find_child("LevelBadge", true, false) as Control).get("top") == true, "The top level shows Full bloom on a gold badge")
	full.free()
	await process_frame

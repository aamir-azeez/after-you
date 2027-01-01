extends Node
## A new player's first two pages, in the real Wardrobe page (presentation/wardrobe_page.gd) with Elder where the
## featured shelf is (services/first_wardrobe.gd says when, and holds the words): what Elder asks, which sets how the
## pip talks, then the one thing for its back, Sleep's first level. All of it is this phone's own, so it works with no
## internet. Next, Wear and Done are the main button; Back goes to the first page, and from there on to the game.
## Host members it uses: mode, overlay, saves, settings_flow, soundscape, _clear_overlay, _toast, _names_scope,
## _mark_screen_back.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const FirstWardrobe = preload("res://services/first_wardrobe.gd")
const Personality = preload("res://services/personality.gd")
const AbilityState = preload("res://services/ability_state.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const Outfit = preload("res://services/outfit.gd")
const Feelings = preload("res://presentation/feelings.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const AudioMix = preload("res://services/audio_mix.gd")
const PAGE_PATH := "res://presentation/wardrobe_page.gd"
const MODE := "first_wardrobe"
## The player level each card asks on a first day, as the server sets them (backend/src/pollen/player-level.ts gates;
## test_first_wardrobe holds them to it): no server has been asked yet. Sleep's is its second level's.
const GATES := {"sleep": 4, "swap": 3, "lifesaver": 6, "throw": 9}

## Left, by Done or by Back.
signal finished

var host: Node
var _page: Control
var _words := {}
## Which of Elder's hello lines is up; past the last, he asks.
var _line := 0
var _view := "you"
## The first thing put on brings down everything else in there, once; Elder says his line when it is quiet
## again, or at once with the sound off.
const CRASH := "wardrobe_crash"
const CRASH_SECONDS := 1.4
var _crashed := false
var _hush := 0.0
## When the main button last acted: it is Next, Wear and Done in turn, so a double tap must not reach the next one.
var _acted_at := -TouchInput.SAME_TAP_MSEC

func _init(main: Node = null) -> void:
	host = main
	name = "FirstWardrobe"

func open() -> void:
	_words = FirstWardrobe.words()
	_crashed = _crashed or _worn()
	host.mode = MODE
	host._clear_overlay()
	var settings: Dictionary = host.saves.data.settings
	_page = LazyScripts.fetch(PAGE_PATH).new(bool(settings.get("reduced_motion", false)), host.soundscape)
	_page.back_pressed.connect(_back)
	_page.main_pressed.connect(_main)
	_page.talk_picked.connect(_pick)
	# The bubble beside the pip asks Elder's question again.
	_page.bubble_pressed.connect(func() -> void: if _answered(): _back())
	_page.guide_tapped.connect(_tapped)
	_page.tab_chosen.connect(_tab)
	_page.kind_chosen.connect(func(_kind: String) -> void: host._toast(PlayerCopy.WARDROBE_NOTHING_OWNED))
	_page.view_chosen.connect(_look_from)
	_page.pollen_pressed.connect(func() -> void: host._toast(PlayerCopy.WARDROBE_SHORT_EARN))
	_page.action_pressed.connect(func(_id: String) -> void: _wear(not _worn()))
	_page.item_chosen.connect(func(id: String) -> void: host._toast(PlayerCopy.LEVEL_NEEDS % int(GATES[id])))
	host.overlay.add_child(_page)
	if "overlay_shade" in host: host.overlay_shade = _page.shade
	host._mark_screen_back(_page.back_button)
	# The knock is heard once, before the question is first answered.
	if not _answered() and host.soundscape != null: host.soundscape.play_fixed_cue("knock")
	_redraw()

func page() -> Control:
	return _page

func _answered() -> bool:
	return str(host.saves.data.get(FirstWardrobe.SAVE_KEY, "")) == FirstWardrobe.BACK

func _asking() -> bool:
	return _line >= _words.hello.size()

func _worn() -> bool:
	return str(AbilityState.shared().equipped().get("id", "")) == AbilityCatalog.SLEEP

func _keep(step: String) -> void:
	host.saves.update_values({FirstWardrobe.SAVE_KEY: step})

func _tapped() -> void:
	if _answered() or _asking(): return
	_line += 1
	_redraw()

func _main() -> void:
	var now := Time.get_ticks_msec()
	if now - _acted_at < TouchInput.SAME_TAP_MSEC: return
	_acted_at = now
	if not _answered():
		# Abilities tapped while he is still saying hello shows the question first.
		if not _asking():
			_line = _words.hello.size()
		else: _keep(FirstWardrobe.BACK)
		_redraw()
	elif _worn(): _leave()
	else: _wear(true)

func _back() -> void:
	if not _answered():
		_leave()
		return
	_keep("")
	_line = _words.hello.size()
	_redraw()

func _leave() -> void:
	_keep(FirstWardrobe.DONE)
	finished.emit()

func _pick(mood: String) -> void:
	if Personality.save(host.settings_flow, mood): _redraw()

func _wear(on: bool) -> void:
	var scope: Dictionary = host._names_scope()
	if not AbilityState.shared().wear(str(scope.get("server", "")), str(scope.get("owner", "")), AbilityCatalog.SLEEP if on else ""): return
	var crash := on and not _crashed
	_crashed = _crashed or crash
	_hush = CRASH_SECONDS if crash and AudioMix.volume(AudioMix.SFX_LEVEL) > 0.0 else 0.0
	if host.soundscape != null: host.soundscape.play_fixed_cue(CRASH if crash else "ui_ability_equip" if on else "ui_taken_off")
	_redraw()

func _tab(tab: String) -> void:
	match tab:
		"abilities":
			if not _answered(): _main()
		"owned": host._toast(PlayerCopy.WARDROBE_NOTHING_OWNED)

func _look_from(view: String) -> void:
	_view = view
	_redraw()

func _redraw() -> void:
	if is_instance_valid(_page): _page.render(model())

## The page's model, the Wardrobe's own shape (presentation/wardrobe_flow.gd model()).
func model() -> Dictionary:
	var settings: Dictionary = host.saves.data.settings
	var back := _answered()
	var worn := back and _worn()
	var made := {"balance": 0, "balance_known": true, "shop": true, "all_items": true, "tab": "abilities" if back else "all", "talking": not back, "ownership": "all", "kind": "",
		"kinds": ["hat", "leaf"], "abilities_on": true, "view": _view, "selected": "", "preview_face": SpiritLook.NORMAL,
		"preview": Outfit.from({Outfit.BACK: Outfit.back_of(AbilityCatalog.SLEEP, 1)} if worn else {})}
	if back:
		if _view == "you": made.bubble = Personality.own(settings)
		made.merge({"guide": (_words.worn if worn else _words.back).merged({"sounds": _words.sounds, "after": _hush}), "pip_name": "",
			"abilities_view": {"status": "", "entries": _cards(worn)},
			"action": {"label": PlayerCopy.WARDROBE_DONE if worn else PlayerCopy.WARDROBE_WEAR, "lit": worn}})
		return made
	# No pip is picked, and the big one has no name or mood, until the player taps one.
	var mine := Personality.own(settings) if settings.has(Personality.SETTING) else ""
	var said: Dictionary = _words.ask if _asking() else _words.hello[_line]
	made.merge({"guide": said.merged({"sounds": _words.sounds, "waits": not _asking()}), "pip_name": "",
		"action": {"label": PlayerCopy.WARDROBE_NEXT, "lit": true, "hidden": not _asking()}})
	if _asking() and not mine.is_empty(): made.merge({"pip_name": str(Feelings.TEMPERS[mine].name), "pip_pose": Feelings.temper(mine)}, true)
	if _asking(): made.talk = {"answers": _words.answers, "picked": mine}
	return made

## The Abilities cards as a new player has them: Sleep's first level theirs, the rest behind their player level.
func _cards(worn: bool) -> Array:
	var entries: Array = []
	for id: String in GATES:
		var mine := AbilityState.free_level(id)
		entries.append({"id": id, "name": str(PlayerCopy.ABILITY_NAMES[id]), "rarity": AbilityCatalog.rarity(id), "level": mine, "max_level": AbilityCatalog.MAX_LEVEL,
			"worn": mine > 0 and worn, "picked": mine > 0, "step": {}, "lock": GATES[id]})
	return entries

extends Node
## Play Solo's page: the world picker (presentation/world_picker.gd, with its
## Hard chip) in solo mode, and which chapter a picked chapter opens.
## It also answers which chapters the player can open next, for Home's idle
## warm ups (GL programs, worlds and the page's pictures).
##
## Main hosts it as a child. The flow keeps only the page it has open (the
## picker, the Hard chip's state and the Full Journey access the page was drawn
## with). Opening a chapter stays with Main, which the Replays flow, the room
## hub share. The flow reads Main only through this host
## contract (read at call time, so Main or a test can swap a service or
## override an entry point):
## - services: title_font, hard_states, _chapter_marks,
##   _chapter_unlocks, _full_journey_access, _paid_content_hidden
## - screen: mode, ui, overlay, saves, _clear_overlay, _toast, _show_home
## - chapter opens: _open_premium_chapter, _open_chapter_preview, and
##   fruit_spend_flow.unlock_level for a chapter its Fruit price locks
## Main opens it through show_journey() (Home's Play Solo, StoreFlow's and
## RoomHubFlow's journey requests and the update screen's Play Solo) and
## refreshes it through refresh_marks() and access_changed().
const UnreadMarks = preload("res://services/unread_marks.gd")
const UnreadSources = preload("res://services/unread_sources.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const ChapterThumbnailCatalog = preload("res://services/chapter_thumbnail_catalog.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const WorldPicker = preload("res://presentation/world_picker.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const HardMode = preload("res://services/hard_mode.gd")
const FirstOpening = preload("res://services/first_opening.gd")
const SoloRunWaiting = preload("res://services/solo_run_waiting.gd")
const FinishTimeLine = preload("res://presentation/finish_time_line.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
## Main's mode on this page.
const MODE_JOURNEY := "journey"

var host: Node
## The Chapters page's picker while it is drawn.
var picker: WorldPicker
## Play Solo's Hard chip (services/hard_mode.gd), kept in the main save's
## settings as "hard_chip" (off for new players), so it survives Main being
## built again on every return Home and an app restart. A Hard run left
## mid-way reopens on its own journal, never the chapter's.
var hard: bool:
	get: return bool(host.saves.data.settings.get("hard_chip", false))
	set(on):
		var next: Dictionary = host.saves.data.settings.duplicate(true)
		next.hard_chip = on
		host.saves.update_values({"settings": next})
## Full Journey access the open chapter grid was drawn with.
var _grid_access_drawn := false
## The marks and the locked cards the open chapter grid was drawn with: new
## marks that open a chapter draw the page again (refresh_marks).
var _marks_drawn := 0
var _locks_drawn: Array[String] = []
var _current_drawn := ""

func _init(main: Node = null) -> void:
	host = main

func show_journey() -> void:
	host.mode = MODE_JOURNEY
	# A redraw (Hard chip, new marks, new access) comes back to the page and
	# the place the player had scrolled to.
	var resume: WorldPicker = picker if is_instance_valid(picker) and picker.is_inside_tree() else null
	var page := resume.state if resume != null else "worlds"
	var scroll := resume.scrolled() if resume != null else -1
	host._clear_overlay()
	var owned: bool = host._full_journey_access()
	_grid_access_drawn = owned
	var shown := entries(owned,hard)
	var marks: Dictionary = host._chapter_marks()
	_marks_drawn = hash(marks)
	_locks_drawn = _locked(shown)
	var config := WorldPickerConfig.new()
	config.mode = WorldPickerConfig.SOLO
	config.entries = shown
	config.marks = marks
	config.news = unseen_chapters()
	config.play = open_solo_chapter
	config.back = host._show_home
	config.hard = HardMode.SOLO
	config.hard_states = host.hard_states()
	config.hard_chip = true
	config.hard_on = hard
	config.on_hard = _hard_toggled
	config.playing = playing_run
	config.waiting = waiting_run
	config.on_continue = continue_run
	config.bests = FinishTimeLine.page_bests(shown.map(func(item: Dictionary) -> String: return str(item.key)), hard)
	_current_drawn = current_level(shown)
	config.current = _current_drawn
	config.start = page
	config.scroll = scroll
	config.reduced_motion = bool(host.saves.data.settings.get("reduced_motion",false))
	# Main presses the marked Back button for Android Back.
	config.android_back = false
	picker = WorldPicker.new(config)
	host.overlay.add_child(picker)
	# The page's ground is the shade Main freezes the world behind.
	host.overlay_shade = picker.ground
	var back_button := picker.find_child("WorldBack",true,false)
	if back_button != null: back_button.set_meta(host.SCREEN_BACK,true)

## The level the player is at: the run left unfinished last in the chip's mode,
## else the first chapter not finished in it that can be opened. "" when there is none.
func current_level(shown: Array[Dictionary]) -> String:
	var marks: Dictionary = host._chapter_marks()
	var states: Dictionary = host.hard_states() if hard else {}
	var lines := WorldPicker._arranged(shown)
	var left := lines.filter(func(item: Dictionary) -> bool:
		if _passed_over(item): return false
		if hard: return str(states.get(str(item.key), {}).get(HardMode.SOLO, "")) != HardMode.DONE
		return not bool(marks.get(str(item.mark), {}).get("solo", false)))
	if left.is_empty(): return ""
	var open := lines.filter(func(item: Dictionary) -> bool: return not bool(item.locked))
	var openable := left.filter(func(item: Dictionary) -> bool: return not bool(item.locked))
	var run := SoloRunWaiting.newest(open.map(func(item: Dictionary) -> String: return str(item.key)), SoloRunWaiting.HARD if hard else SoloRunWaiting.NORMAL)
	if not run.is_empty(): return str(run.key)
	return "" if openable.is_empty() else str(openable[0].key)

## The Hard chip changed: the page is drawn again with only hard chapters, or all.
func _hard_toggled(on: bool) -> void:
	hard = on
	show_journey()

## The chapter's solo run waiting in the mode the chip is not on (a Hard run while
## the chip is Normal, a Normal run while it is Hard), for its tile's strip.
func waiting_run(key: String) -> Dictionary:
	return _run_in(key, SoloRunWaiting.NORMAL if hard else SoloRunWaiting.HARD)

## The chapter's run in the chip's own mode, whose stage its tile says.
func playing_run(key: String) -> Dictionary:
	return _run_in(key, SoloRunWaiting.HARD if hard else SoloRunWaiting.NORMAL)

func _run_in(key: String, mode: String) -> Dictionary:
	return SoloRunWaiting.waiting(SoloRunWaiting.version_of_run(key, mode), mode)

## The strip's Continue: the chip switches to that run's mode and the run opens
## where it was left. The page is drawn again first, so a refusal's toast
## (a chapter not reached yet) shows over a page that already wears the mode.
func continue_run(key: String) -> void:
	hard = not hard
	show_journey()
	open_solo_chapter(key)

## Runs a Play Solo card's play button: the chapter's solo scene, through the
## premium gate when the chapter is premium. A locked chapter's tap says why,
## offers its Fruit price or shows the Full Journey (ChapterUnlocks.tap).
func open_solo_chapter(key: String) -> void:
	var unlocks: Dictionary = host._chapter_unlocks()
	match ChapterUnlocks.tap(key, unlocks):
		ChapterUnlocks.Tap.SAY:
			host._toast(ChapterUnlocks.reason(key, unlocks))
			return
		ChapterUnlocks.Tap.FRUITS:
			host.fruit_spend_flow.unlock_level(key, host.overlay, _opener(key))
			return
		ChapterUnlocks.Tap.JOURNEY:
			host._open_premium_chapter(ChapterRegistry.solo_scene(key))
			return
	if hard and host.mode == MODE_JOURNEY:
		_open_hard_chapter(key)
		return
	if not own_solo_card(key): return
	var scene := ChapterRegistry.solo_scene(SoloRunWaiting.version_of_run(key, SoloRunWaiting.NORMAL))
	if ChapterRegistry.descriptor(key).premium: host._open_premium_chapter(scene)
	else: host._open_chapter_preview(scene)

## The picker's button for `key`, the confirm card's opener (focus returns to it).
func _opener(key: String) -> Control:
	return picker.opener_for(key) if is_instance_valid(picker) else null

## A chapter was opened with Fruits (Main, from fruit_spend_flow's `spent`):
## the page is drawn again when a card's lock changed, after any tap in progress.
func levels_changed() -> void:
	if host.mode != MODE_JOURNEY or not is_instance_valid(picker): return
	if _locked(entries(_grid_access_drawn,hard)) == _locks_drawn: return
	var drawn := picker
	await TouchInput.redraw_when_released(host.overlay,func() -> bool: return host.mode == MODE_JOURNEY and picker == drawn,show_journey)

## Every chapter with a solo screen has its own Solo card.
static func own_solo_card(key: String) -> bool:
	return not ChapterRegistry.solo_scene(key).is_empty()

## A solo hard run of the chapter, once it is finished (services/hard_mode.gd).
func _open_hard_chapter(key: String) -> void:
	if not HardMode.unlocked(host._chapter_marks(), key):
		host._toast(PlayerCopy.HARD_LOCKED_TOAST)
		return
	key = SoloRunWaiting.version_of_run(key, SoloRunWaiting.HARD)
	var request := {"chapter_key": key, "kind": "play"}
	if ChapterRegistry.descriptor(key).premium: host._open_premium_chapter(ChapterRegistry.solo_scene(key), {}, request)
	else: host._open_chapter_preview(ChapterRegistry.solo_scene(key), {}, request)

## The chain chapters the player has reached and not seen yet (services/unread_marks.gd), for the picker's dots and Home's rows.
func unseen_chapters() -> Array:
	var chapters := UnreadSources.chapter_ids(host._chapter_unlocks())
	return UnreadMarks.shared().unseen(UnreadSources.CHAPTERS, chapters.ids, chapters.ready)

## The Chapters page's cards, as given to its picker (which shows free ones
## first): every chapter with its own Solo card, in offered order. A chapter
## the chain has not reached is locked with its reason as the card's note; a
## Full Journey one the player does not own keeps the Full Journey lock.
## With hard on: only chapters with hard runs, each locked until finished.
## A build that sells nothing lists the free chapters alone (Main._paid_content_hidden).
func entries(owned: bool, hard_on: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key: String in ChapterRegistry.offered_keys():
		if own_solo_card(key): result.append(ChapterArt.entry(key))
	if host._paid_content_hidden(): result = result.filter(func(item: Dictionary) -> bool: return not item.premium)
	var unlocks: Dictionary = host._chapter_unlocks()
	var opening := ChapterRegistry.opening_key() if not FirstOpening.finished_any(host._chapter_marks()) and not _under_way(result) else ""
	for item: Dictionary in result:
		item.start_here = str(item.key) == opening
		item.locked = item.premium and not owned
		ChapterUnlocks.lock_entry(item, unlocks)
	return HardMode.picker_entries(result, host._chapter_marks()) if hard_on else result

## Whether a run of any of `shown`'s levels past the opening one is under way: its player has started on the levels.
static func _under_way(shown: Array[Dictionary]) -> bool:
	var keys := shown.map(func(item: Dictionary) -> String: return str(item.key)).filter(func(key: String) -> bool: return key != ChapterRegistry.opening_key())
	return [SoloRunWaiting.NORMAL, SoloRunWaiting.HARD].any(func(mode: String) -> bool: return not SoloRunWaiting.newest(keys, mode).is_empty())

## The Chapters page's pictures in its card order, which the thumbnail shelf
## loads ahead while Home is idle.
func thumbnail_paths() -> Array[String]:
	var paths: Array[String] = []
	for item: Dictionary in entries(host._full_journey_access()):
		paths.append(ChapterThumbnailCatalog.tile_path(str(item.key)))
		# A replay's row draws the small one.
		paths.append(ChapterThumbnailCatalog.small_path(str(item.key)))
	return paths

## The chapter the player most likely opens next: the first card the Chapters
## page shows, in its order, that is open to them and not yet finished solo;
## "" once every one is.
## `shown` is the page's cards in order, when the caller has them already.
func next_solo_chapter(shown: Array[Dictionary] = []) -> String:
	var marks: Dictionary = host._chapter_marks()
	for item: Dictionary in shown if not shown.is_empty() else entries(host._full_journey_access()):
		if _passed_over(item): continue
		if not bool(item.locked) and not bool(marks.get(str(item.mark), {}).get("solo", false)): return str(item.key)
	return ""

## The tutorial is what comes next for a new player alone ("start_here"), never for one with a level behind them.
static func _passed_over(item: Dictionary) -> bool:
	return ChapterRegistry.solo_only(str(item.key)) and not bool(item.get("start_here", false))

## Every chapter the player can open from the Chapters page now, the one they
## most likely open next first (services/world_prewarm.gd). Locked chapters,
## Full Journey or not yet reached, are never warmed.
func openable_chapters() -> Array[String]:
	var result: Array[String] = []
	var shown := entries(host._full_journey_access())
	var next := next_solo_chapter(shown)
	if not next.is_empty(): result.append(next)
	for item: Dictionary in shown:
		if not bool(item.locked) and not str(item.key) in result: result.append(str(item.key))
	return result

## The open page's ticks follow the marks at once. Marks that open a chapter
## (a keepsake check or a friend's room finishing while the page is up) draw
## the page again, after any tap in progress.
func refresh_marks() -> void:
	if host.mode != MODE_JOURNEY or not is_instance_valid(picker): return
	var marks: Dictionary = host._chapter_marks()
	picker.refresh_marks(marks)
	var signature := hash(marks)
	if signature == _marks_drawn: return
	_marks_drawn = signature
	var shown := entries(_grid_access_drawn,hard)
	var drawn := picker
	if _locked(shown) == _locks_drawn:
		var current := current_level(shown)
		if current != _current_drawn:
			_current_drawn = current
			await TouchInput.redraw_when_released(host.overlay,func() -> bool: return host.mode == MODE_JOURNEY and picker == drawn,func() -> void: drawn.refresh_current(current))
		return
	await TouchInput.redraw_when_released(host.overlay,func() -> bool: return host.mode == MODE_JOURNEY and picker == drawn,show_journey)

static func _locked(shown: Array[Dictionary]) -> Array[String]:
	var keys: Array[String] = []
	for item: Dictionary in shown:
		if bool(item.get("locked",false)): keys.append(str(item.key))
	return keys

## The store's customer information changed while the page is open
## (Main._customer_info_changed): the page is drawn again only when Full
## Journey access differs from what it was drawn with, after any tap in progress.
func access_changed() -> void:
	if host._full_journey_access() == _grid_access_drawn: return
	await TouchInput.redraw_when_released(host.overlay,func() -> bool: return host.mode == MODE_JOURNEY and host._full_journey_access() != _grid_access_drawn,show_journey)

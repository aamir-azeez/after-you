extends RefCounted
## What a screen tells the world picker (presentation/world_picker.gd), the one
## chapter picker of every flow. The picker draws and gates nothing of its own:
## it shows `entries`, marks them from `marks`, and calls `play` with the key
## when Play (or Host, or Pick) is pressed. Access and purchase gates stay with
## the screen behind `play`, as locked chapters are chosen like any other.

## Play Solo, Play with a friend (hosting a room) and starting a duel.
const SOLO := "solo"
const FRIEND := "friend"
const DUEL := "duel"
## The queue's level pick (presentation/world_picker_multi.gd): many levels picked at once.
const QUEUE := "queue"
## Per mode: the completion mark its ticks read (ChapterCompletion keys), the
## word on the opened chapter's button and the word read after the name.
const MODES := {
	SOLO: {"variant": "solo", "button": "Play", "action": "Solo"},
	FRIEND: {"variant": "friend", "button": "Host", "action": "Host a room"},
	DUEL: {"variant": "solo", "button": "Pick", "action": "Pick"},
	QUEUE: {"variant": "solo", "button": "Queue", "action": "Queue"},
}

var mode := SOLO
## The chapters this flow may offer: registry entries (chapter_art.gd entry())
## with the screen's "locked", "note" and "tag". The picker orders them and shows
## one line per chapter.
var entries: Array[Dictionary] = []
## The progress the ticks read: ChapterCompletion.chapters(). Replaced later by
## the picker's refresh_marks().
var marks: Dictionary = {}
## Chain keys (ChapterUnlocks.chain_key) of chapters the player has not seen since they opened: their line shows an unread dot.
var news: Array = []
## (key: String) -> void: the opened chapter's button.
var play: Callable
## The player left the picker from its first page.
var back: Callable
## The hard mark each line shows after its tick: HardMode.SOLO or TOGETHER, or ""
## for none, with HardMode.states(). Duels have no Hard.
var hard := ""
var hard_states: Dictionary = {}
## Whether the picker carries the Hard chip (Play Solo), its state, and the call
## (on: bool) -> void that hands the screen's entries back for the new state.
var hard_chip := false
var hard_on := false
var on_hard: Callable
## A solo run waiting in the mode the Hard chip is not on: (key: String) -> Dictionary
## ({"mode": "normal" or "hard", "stage", "stages"}, or {} for none) read when a chapter's
## card opens, and (key: String) -> void for its Continue button, which switches the chip
## to that mode and opens the run (presentation/journey_flow.gd).
var waiting: Callable
var on_continue: Callable
## The page the picker opens on: "worlds" or "flora" (the contents). `open_key`
## opens that chapter's line there and scrolls it into view.
var start := "worlds"
var open_key := ""
## Back from the contents leaves the picker, as a picker opened from another
## screen's chapter choice does, instead of going to the worlds page.
var direct := false
## The picker takes Android Back while it shows (presentation/back_layers.gd). A screen whose host presses its marked
## Back button for Android Back (Main, Play Solo) turns this off.
var android_back := true
var reduced_motion := false
## A picker laid inside another screen's margin draws none of its own.
var embedded := false

## Parts a screen turns on. A small picture on each line (every flow but the queue).
var row_pictures := false
## Play Solo only, as best times never leave the phone: this phone's best beside
## each finished line, `bests` = {key: "1:37.6"}, in place of the stage dots, and
## the Continue card over the list, `resume` = {"key", "stage", "stages"} (stage 0
## for a chapter not started) or {} for none.
var show_bests := false
var bests: Dictionary = {}
var resume: Dictionary = {}

## QUEUE mode. `entries` are the levels (a "locked" one is grey and cannot be picked); `picked` the
## keys that start picked; `queue` is called with the picked keys when the big button is pressed.
var picked: Array[String] = []
var queue: Callable
var title := ""
## A line above the grid with the party's pips (a Control the screen made), or null.
var strip: Control = null
## The line left of the big button (In 2 of 5 queues) and what it counts: queues held and allowed.
var queues_held := -1
var queues_limit := 5
var footer_note := ""
## The big button's words: "" counts the picked levels ("Queue for 5 levels"), else this one.
var button_text_override := ""
## Whether the big button wears the energy cost chip (kit/energy_chip.gd).
var energy_cost := false
## The grid sits inside a screen's panel (Play with a friend's Public side) instead of over it as a sheet.
var inline := false
## QUEUE mode: called with the key when a locked level is tapped (a toast saying why). Without it a locked tile is inert.
var locked_tap: Callable
## Volumes: [{title, keys}]. With one (Earth) the grid has no line and no name; with more, a thin
## line and the volume's name sit between the groups and each picks together.
var volumes: Array = []

func variant() -> String:
	return str(MODES[mode].variant)

func button_text() -> String:
	return str(MODES[mode].button)

func action_text() -> String:
	return str(MODES[mode].action)

## Hard is offered only where the flow has it.
func has_hard() -> bool:
	return mode != DUEL and not hard.is_empty()

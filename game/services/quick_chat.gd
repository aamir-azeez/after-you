extends RefCounted
## Quick chat on this phone: the Show quick chat setting, the end-of-turn line a
## player picked and not yet sent, and the line rules both the live button and
## the picker read. The phrase table and what a recorded line is live in
## core/physical/chat_lines.gd; the picker, the button and the bubble are
## presentation/quick_chat_*.gd and chat_bubble.gd. Presentation only: a line
## is never part of the world, its state hash or a checkpoint.
const ChatLines = preload("res://core/physical/chat_lines.gd")
const MAX_PICKS := 32
## Picks not yet sent, by run (a recording hash): the end-of-turn line, as the end face's pick (end_reaction_store.gd).
static var _picks: Dictionary = {}

## Whether lines show and send (Settings, Show quick chat; on unless the player turned it off).
static func enabled(settings: Dictionary) -> bool:
	return bool(settings.get("quick_chat", true))

## A run's end-of-turn line as [id(, step)], or [] for none.
static func picked_line(run: String) -> Array:
	var value: Variant = _picks.get(run, [])
	return value if value is Array and ChatLines.valid_use(value) else []

## Picks `args` for the run (the same pick again takes it back); [] or an unknown line clears it.
static func pick_line(run: String, args: Array) -> void:
	if run.is_empty(): return
	if args.is_empty() or not ChatLines.valid_use(args) or picked_line(run) == args:
		_picks.erase(run)
		return
	_picks.erase(run)
	_picks[run] = args.duplicate()
	while _picks.size() > MAX_PICKS: _picks.erase(_picks.keys()[0])

static func clear_picks() -> void:
	_picks.clear()

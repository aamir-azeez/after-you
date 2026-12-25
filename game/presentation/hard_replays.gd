extends RefCounted
## Hard runs in Replays (services/hard_mode.gd): a "Hard runs" section of
## their own at the end of a tab's list, solo runs on Solo and runs with a
## friend on Together. Rows come from HardMode.summaries(), so drawing them
## reads no recording; a run with nothing to watch is never kept. The rows are
## Replays' own run cards and launch (`flow` is presentation/replays_flow.gd).
const UiTokens = preload("res://presentation/ui_tokens.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardModeView = preload("res://presentation/hard_mode_view.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const WhenLabel = preload("res://presentation/when_label.gd")
const CREAM := UiTokens.CREAM
const MUTED := Color("9dbeb4")

## The kept runs of `mode` (HardMode.SOLO or TOGETHER), newest first.
static func runs(mode: String) -> Array:
	return HardMode.summaries().filter(func(run: Dictionary) -> bool: return run.mode == mode and int(run.get("parts", 0)) > 0)

static func title(run: Dictionary) -> String:
	var chapter_title := str(ChapterRegistry.descriptor(str(run.chapter_key)).get("title", run.chapter_key))
	return (PlayerCopy.HARD_RUN_FAILED if run.kind == HardMode.FAILED else PlayerCopy.HARD_RUN_DONE) % chapter_title

## Who and when, then whose slip and where: "Solo · Today, 7:21 AM · You
## slipped on stage 1." A friend's own slip names them once.
static func caption(run: Dictionary) -> String:
	var parts: Array[String] = []
	var friend := HardModeView.friend_of(run)
	var by_friend: bool = run.kind == HardMode.FAILED and str(run.get("by", "")) == "friend"
	if run.mode == HardMode.SOLO: parts.append(PlayerCopy.HARD_RUN_SOLO)
	elif not by_friend: parts.append(PlayerCopy.HARD_RUN_TOGETHER % friend)
	var when := WhenLabel.text(int(run.at))
	if not when.is_empty(): parts.append(when)
	if run.kind == HardMode.FAILED: parts.append(HardModeView.failure_line(run))
	return " · ".join(parts)

## The section: its heading, then one row per run. Nothing when there is none.
static func add_section(flow: Object, list: VBoxContainer, kept: Array) -> void:
	if kept.is_empty(): return
	var heading: Label = flow.host._label(PlayerCopy.HARD_REPLAYS_HEADING, 24, CREAM, true)
	heading.name = "HardRunsHeading"
	list.add_child(heading)
	list.add_child(flow.host._label(PlayerCopy.HARD_REPLAYS_SUBTITLE, 17, MUTED))
	for run: Dictionary in kept: list.add_child(_row(flow, run))

static func _row(flow: Object, run: Dictionary) -> Control:
	# Watch opens at the slip (a finished run's last stage); the replay's stage bar has the ones before it.
	var watch: Button = flow._replay_launch_button("Watch", func() -> void: await flow.launch_hard_run(run, int(run.parts) - 1), false, true)
	watch.name = "HardRunWatch"
	return flow._run_card(title(run), caption(run), run, false, func() -> void: watch.pressed.emit(), watch)

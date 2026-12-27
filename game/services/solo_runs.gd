extends RefCounted
## The runs (services/replay_run.gd) in a scan of this phone's solo recordings
## (services/solo_replay_collection.gd): its rows, one a stage, put together by attempt.
## The Replays page and a replay's Older runs both list these, so an attempt removed
## from one is gone from the other.
const ReplayRun = preload("res://services/replay_run.gd")

## Newest first. `hidden` says whether the player removed a row, `gone` whether they deleted
## a whole run (its rows): those stages stay gone when that attempt is played further. A run also carries
## "key" (stable across scans), "attempt" (its number in its level, oldest first), "rows"
## (its listed stages), "playback_rows" (every stage it holds: a later one still starts
## from what a removed one left), "current" (the journal still being played) and
## "checking" (rows from the last visit, not playable yet).
static func of(scanned: Array, hidden: Callable, gone: Callable = Callable()) -> Array:
	var groups := {}
	for row: Dictionary in scanned:
		var key := str(row.get("chapter_key", "")) + ":" + str(row.get("attempt_id", row.get("source_id", "")))
		if not groups.has(key): groups[key] = []
		groups[key].append(row)
	var attempts: Array = []
	for key: String in groups:
		var rows: Array = groups[key]
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.stage_index) < int(b.stage_index))
		attempts.append({"key": key, "rows": rows, "at": int(rows[0].get("updated_at", 0)), "current": not rows[0].get("archived", false)})
	# Oldest first while they are numbered, the one still being played last of all.
	attempts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.at != b.at: return a.at < b.at
		return b.current if a.current != b.current else a.key < b.key)
	var by_chapter := {}
	for attempt: Dictionary in attempts:
		var chapter_key := str(attempt.rows[0].chapter_key)
		if not by_chapter.has(chapter_key): by_chapter[chapter_key] = []
		by_chapter[chapter_key].append(attempt)
	var runs: Array = []
	for chapter_key: String in by_chapter:
		var played: Array = by_chapter[chapter_key]
		var contents: Array = played.map(func(attempt: Dictionary) -> Array: return attempt.rows.map(func(row: Dictionary) -> String: return str(row.content_id)))
		var number := 0
		for index in range(played.size()):
			if ReplayRun.inside_another(contents[index], contents, index): continue
			number += 1
			var attempt: Dictionary = played[index]
			var deleted: int = attempt.rows.size() if gone.is_valid() else 0
			while deleted > 0 and not gone.call(attempt.rows.slice(0, deleted)): deleted -= 1
			var listed: Array = attempt.rows.slice(deleted).filter(func(row: Dictionary) -> bool: return not hidden.call(row))
			if listed.is_empty(): continue
			runs.append(ReplayRun.of_stages(chapter_key, listed, {"key": attempt.key, "attempt": number, "rows": listed, "playback_rows": attempt.rows, "at": attempt.at, "current": attempt.current,
				"checking": listed.any(func(row: Dictionary) -> bool: return row.get("checking", false))}))
	runs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.at != b.at: return a.at > b.at
		return a.attempt > b.attempt if a.chapter_key == b.chapter_key else a.chapter_key < b.chapter_key)
	ReplayRun.mark(runs)
	return runs

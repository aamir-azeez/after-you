extends RefCounted
## The duel retry penalty as the phone shows it. The server works out the time
## (backend duels/rules.ts RETRY_PENALTY_TICKS, duels/ticks.ts stageProgress): a
## second for every retry and every extra turn of a stage, added to the pair's
## duel time. The phone only names what the server already added, as the coral
## "+N s" chip, and tells the server nothing new: each turn's try count already
## travels with the turn (services/turn_tries.gd).

## What one retry adds, in seconds. Lifesaver saves are not retries.
const RETRY_SECONDS := 1
const TICK_RATE := 30

## The chip's words for `seconds`, "+3 s".
static func chip_text(seconds: int) -> String:
	return "+%d s" % seconds

## The whole seconds a penalty of `ticks` is, rounded to the nearest.
static func seconds_of(ticks: int) -> int:
	return roundi(float(ticks) / TICK_RATE)

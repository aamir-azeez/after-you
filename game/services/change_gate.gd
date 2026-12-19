extends RefCounted
## Runs a rebuild only when its inputs changed: a per-frame caller hands over
## the cheap values the rebuild reads, and gets true only when they differ from
## the last ones it was told about. `runs` counts the true answers, so tests
## can prove a settled screen stops redoing the work.
var _last: Array = []
var runs := 0

func changed(inputs: Array) -> bool:
	if inputs == _last: return false
	_last = inputs
	runs += 1
	return true

## Forgets the last inputs, so the next ask runs (state changed behind the gate).
func reset() -> void:
	_last = []

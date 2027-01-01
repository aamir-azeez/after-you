class_name RefreshSchedule
extends RefCounted
## Pure foreground polling clock. Controllers own all requests and UI changes.
## Supply a monotonic clock and an identity/epoch/resource context key. A token
## never authorizes a POST or application of data to an unsafe screen.
## Once a room has been quiet for a minute, a read that found nothing new waits
## longer before the next one (services/poll_backoff.gd); a change, a manual or
## resume read and own actions reset it.

const ROOM_INTERVAL_MS := 3000
const LOBBY_INTERVAL_MS := 10000
## The Duels lobby (presentation/duels/duels_flow.gd) while a challenge or a
## running duel can change without this player. One read costs 3 Durable Object
## requests plus one per chapter holding a duel (4 to 15), so it reads once a
## minute, and every two minutes once 5 or more duels are running
## (DUELS_BUSY_RUNNING), whose reads cost the most.
const DUELS_LOBBY_INTERVAL_MS := 60000
const DUELS_LOBBY_BUSY_INTERVAL_MS := 120000
const DUELS_BUSY_RUNNING := 5
## The match queue's own entries (services/queue_client.gd) while Duels or Your rooms is open and a queue waits:
## one read a minute, a matched queue brings its card by the next read or the push.
const QUEUE_INTERVAL_MS := DUELS_LOBBY_INTERVAL_MS
## A lobby read for a hint that changed the list (a new challenge, a party
## change, a duel that ended) comes at least this long after the last one
## began, so a burst of them reads once. Own actions and opening read at once.
const DUELS_LIST_HINT_GAP_MS := 10000
## An open duel's page while the live socket is down (about 2 Durable Object requests a read); once a
## minute, as its other pages are. With the socket up, changes come as hints (DUEL_BACKUP_MS).
const DUEL_INTERVAL_MS := 60000
## An open ghost race whose run waits for its replay check (the job runs every 15 minutes).
const DUEL_CHECK_INTERVAL_MS := 60000
## The backup paces while duel changes come as live hints (duels_flow.gd): only
## for a hint the server could not deliver, so the lobby costs 4 reads an hour
## (16 Durable Object requests with one duel, 52 with ten on ten chapters) and an
## open duel about 12 (6 of 2).
const DUELS_LOBBY_BACKUP_MS := 900000
const DUEL_BACKUP_MS := 600000
const FAILURE_DELAYS_MS := [5000, 15000, 30000]
## Every manual refresh button waits this long after the last finished read of its
## own (automatic or manual) before it sends another; the tap inside the gap sends
## nothing and shows PlayerCopy.REFUSED_REFRESH_WAIT. Retry-After and failure backoff stay as they are.
const MANUAL_MIN_GAP_MS := 5000
const PollBackoff = preload("res://services/poll_backoff.gd")

var _context := ""
var _generation := 0
var _serial := 0
var _interval := ROOM_INTERVAL_MS
var _due := 0
var _cooldown_until := 0
var _last_now := 0
var _failure_count := 0
var _terminal := false
var _active: Dictionary = {}
var _backoff := PollBackoff.new(ROOM_INTERVAL_MS)
var _idle_extra := 0
var _rerun := false
## The least gap from the start of the read out now to the rerun a hint asked for (hint min_gap_ms).
var _rerun_gap := 0
## When the last read in this context began (-1: none), for hint min_gap_ms.
var _gap_from := -1
## When the read out now began, and when the last successful read in this context began (-1: none).
var _read_began := -1
var _covered_from := -1
## Measured from the last finished read here, for this scheduler's manual button.
var manual_gap := ManualGap.new()


## The one manual refresh gap. A screen without a scheduler keeps its own and calls
## done() when its read finishes; wait_ms() is what is left of MANUAL_MIN_GAP_MS.
class ManualGap extends RefCounted:
	var _done_at := -1

	func done(now_ms: int) -> void:
		_done_at = now_ms

	func wait_ms(now_ms: int) -> int:
		if _done_at < 0: return 0
		return clampi(_done_at + MANUAL_MIN_GAP_MS - now_ms, 0, MANUAL_MIN_GAP_MS)


func bind(context_key: String, now_ms: int, interval_ms: int = ROOM_INTERVAL_MS) -> void:
	var now := _now(now_ms)
	var interval := maxi(1, interval_ms)
	if context_key == _context:
		# Only the pace changed (the live socket came or went): the next read
		# comes no later than one new interval from now. Failure, terminal and
		# retry state stay as they were.
		if interval != _interval:
			_interval = interval
			_due = mini(_due, now + _interval)
			# The idle backoff works from the new pace: none while the socket
			# keeps the safety pace, today's from the base again while it is down.
			_backoff = PollBackoff.new(_interval, maxi(_interval, PollBackoff.CAP_MS))
			_idle_extra = 0
		return
	_context = context_key
	_interval = interval
	_generation += 1
	_failure_count = 0
	_terminal = false
	_due = now + _interval
	_backoff = PollBackoff.new(_interval, maxi(_interval, PollBackoff.CAP_MS))
	_idle_extra = 0
	_rerun = false
	_rerun_gap = 0
	_gap_from = -1
	_covered_from = -1
	# An old request still occupies the transport. Its exact completion releases
	# the slot, but cannot schedule or validate data for this new context.
	# Provider Retry-After also survives switching rooms on the same scheduler.


func request_now(now_ms: int) -> bool:
	var now := _now(now_ms)
	if _context.is_empty() or _terminal:
		return false
	_backoff.reset()
	# Multiple manual/resume signals for the currently running read are served
	# by that one read. A changed context may queue a read behind the old one.
	if not _active.is_empty() and _active.generation == _generation:
		return false
	_due = mini(_due, now)
	return true


## The player's own action (a turn sent, a wait begun): the next read comes
## within the base interval and the idle backoff starts over. The action's own
## reply is the fresh read, so nothing is sent now.
func note_activity(now_ms: int) -> void:
	var now := _now(now_ms)
	if _context.is_empty() or _terminal:
		return
	_backoff.reset()
	_due = mini(_due, now + _interval)
	_idle_extra = 0


## True when a poller's reply differs from the last one it passed here. For a
## poller whose reply has no change signal of its own.
func changed(value: Variant) -> bool:
	return _backoff.observe(value)


## The server said something changed at or after now (a live hint). A read
## that is already out may have been answered before the change, so one more
## read follows it; otherwise the next read is due now.
##
## `covered_since` (a catch-up after missed hints): changes since then may be
## missing, and a read that began at or after it, out now or done (a resume
## read), already shows them: no other read is asked for and it returns false.
##
## `min_gap_ms`: the read asked for begins no sooner than this after the last
## read in this context began, so a burst of hints reads once. A hint without
## it (an own action) still reads at once.
func hint(now_ms: int, covered_since: int = -1, min_gap_ms: int = 0) -> bool:
	var now := _now(now_ms)
	if _context.is_empty() or _terminal:
		return false
	if covered_since >= 0:
		var running: bool = not _active.is_empty() and _active.generation == _generation
		if (running and _read_began >= covered_since) or _covered_from >= covered_since: return false
	# The room moved: the idle backoff starts over.
	_backoff.reset()
	_idle_extra = 0
	var gap := maxi(0, min_gap_ms)
	if not _active.is_empty() and _active.generation == _generation:
		_rerun_gap = mini(_rerun_gap, gap) if _rerun else gap
		_rerun = true
	else:
		_due = mini(_due, now if _gap_from < 0 else maxi(now, _gap_from + gap))
	return true


## A send that failed outside this clock (a turn's own POST): it counts as the first failed read, so the room is
## looked at again soon, then less often while it keeps failing (FAILURE_DELAYS_MS), whatever the calm pace is, and no
## sooner than the server's Retry-After.
func note_failed_send(now_ms: int, retry_after_ms: int = 0) -> void:
	var now := _now(now_ms)
	if _context.is_empty() or _terminal:
		return
	_failure_count = maxi(_failure_count, 1)
	_due = mini(_due, now + int(FAILURE_DELAYS_MS[0]))
	_cooldown_until = maxi(_cooldown_until, now + maxi(0, retry_after_ms))
	_idle_extra = 0


func begin_if_due(now_ms: int, eligible: bool, transport_busy: bool) -> Dictionary:
	var now := _now(now_ms)
	if not eligible or transport_busy or busy() or stopped() or now < next_due_ms():
		return {}
	_serial += 1
	_rerun = false
	_rerun_gap = 0
	_active = {"serial": _serial, "generation": _generation}
	_read_began = now
	_gap_from = now
	return _active.duplicate()


## `changed` false: the read found nothing new, so the next one waits longer.
## Callers without a change signal leave it true and keep the base cadence.
func complete(token: Dictionary, now_ms: int, success: bool, retry_after_ms: int = 0, terminal: bool = false, changed: bool = true) -> bool:
	var now := _now(now_ms)
	if _active.is_empty() or token != _active:
		return false
	var current: bool = int(_active.generation) == _generation and not _context.is_empty()
	_active = {}
	manual_gap.done(now)
	_cooldown_until = maxi(_cooldown_until, now + maxi(0, retry_after_ms))
	if not current:
		return false
	_terminal = terminal
	if success:
		_failure_count = 0
		_covered_from = _read_began
		var delay := _backoff.next_ms(changed)
		_due = maxi(now, _read_began + _rerun_gap) if _rerun else now + delay
		_idle_extra = 0 if _rerun else delay - _interval
	else:
		_failure_count = mini(_failure_count + 1, FAILURE_DELAYS_MS.size())
		_due = now + int(FAILURE_DELAYS_MS[_failure_count - 1])
		_idle_extra = 0
	return true


func busy() -> bool:
	return not _active.is_empty()


func stopped() -> bool:
	return _context.is_empty() or _terminal


func next_due_ms() -> int:
	return maxi(_due, _cooldown_until)


## How much later than the base interval the idle backoff set the next read.
func idle_extra_ms() -> int:
	return _idle_extra


func _now(value: int) -> int:
	# A caller clock regression cannot pull a scheduled request into the past.
	_last_now = maxi(_last_now, maxi(0, value))
	return _last_now

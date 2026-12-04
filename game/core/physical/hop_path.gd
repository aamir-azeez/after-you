extends RefCounted
## The hop path: one shared rule for every row of hop-across pieces (stepping
## stones now; logs, posts and lily pads are the same row with another look).
## A level only marks a crossing "hop" (a kind such as "stone") in its data; the
## stones' places come from here, whole centimetres, worked out once per
## definition, and the simulation (core/physical/runtime.gd), the worlds that
## draw them (presentation/kit/hop_row.gd) and the checks all read these same
## numbers.
##
## The rule (owner, 2026-12-01): a pip on a hop crossing hops from one stone to
## the next and never rests between them or in the water. Holding a direction
## chains hops; once a pip has left a stone it finishes the hop, whatever the
## input does, and lands on the next stone (or the bank beyond the crossing).
## It stands only on a stone top, a landing or the shore. A pip that walks off
## a stone steps back to its rim and the whole hop is laid out there, kept in
## its state as "hop": [dx, dz, tick, from, to] (and a sixth 1 while it springs
## back) only while it hops, so every other state, hash and recording stays as
## it was: a squat on the rim, then a flight whose ticks grow with the gap
## (the feel constants below). All integer ticks and centimetres.
##
## A hop row is a both-hands crossing (owner, 2026-12-01): a pip carrying an item that steps onto a stone drops it
## and the turn ends, as on a ladder (CarriedItems.hands_routes, core/journey/simulation.gd _drop_on_hands).
##
## A crossing's run is its long side. Each stone fills the crossing's width, so
## the lane a pip walks is all stone; the water between stones is MIN_GAP to
## MAX_GAP of a stone wide, the end gaps half of that so the first and last
## stones sit by the banks and a row of crossings laid end to end hops evenly.
const KIND := "hop"
## The hop's feel, all in one place (the owner picks it from clips). The simulation's part is
## its timing, whole ticks (runtime.gd TICK_RATE a second): a pip crouches SQUAT_TICKS on the
## rim, then flies AIR_BASE_TICKS plus AIR_TICKS_PER_M for each metre from take-off to landing,
## so a longer gap is a longer leap, and lands LAND_IN_CM onto the next stone. The look's part
## (how high the arc, how long it hangs at the top, how deep the squat and the landing squash)
## is presentation/kit/stone_hops.gd FEEL, drawn from these same ticks.
const SQUAT_TICKS := 5
const AIR_BASE_TICKS := 15
const AIR_TICKS_PER_M := 12
const LAND_IN_CM := 8
## A stone's usual width (cm), and the gaps' limits as a percent of it.
const BASE_CM := 100
const MIN_GAP_PCT := 40
const MAX_GAP_PCT := 70
## How far (percent) a stone's width varies either way.
const SPREAD_PCT := 18
## The looks a stone can take (a model variant, a tone): kit/hop_row.gd names them.
const VARIANTS := 4
const TONES := 3

static var _rows: Dictionary = {}
static var _lock := Mutex.new()
const MAX_KEPT := 16

## A level's hop rows: [{"id", "rect", "axis" (0 = x, 1 = z), "stones": [[low, high] cm along the axis, absolute], "kind"}], one per
## bridge marked "hop", worked out once per `key` (the definition's digest) and shared.
static func rows_for(level: Dictionary, key: String) -> Array:
	_lock.lock()
	var found: Variant = _rows.get(key)
	if found == null:
		found = _build(level)
		if _rows.size() >= MAX_KEPT: _rows.clear()
		_rows[key] = found
	_lock.unlock()
	return found

static func _build(level: Dictionary) -> Array:
	var found: Array = []
	for bridge: Dictionary in level.get("bridges", []):
		if not bridge.has(KIND): continue
		var rect: Array = bridge.rect_cm
		var axis := 0 if int(rect[2]) - int(rect[0]) >= int(rect[3]) - int(rect[1]) else 1
		found.append({"id": str(bridge.id), "rect": rect, "axis": axis, "kind": str(bridge[KIND]),
			"stones": layout(int(rect[axis]), int(rect[axis + 2]), seed_of(rect))})
	return found

## The stones of a crossing from `low` to `high` cm: [[low, high], ...] whole cm,
## the same for the same arguments on every device. `seed` is the crossing's own
## number (its rect's corner), so the same place lays the same stones.
static func layout(low: int, high: int, seed: int, base: int = BASE_CM) -> Array:
	var length := high - low
	var count := maxi(1, ceili(float(length * 100) / float(base * (100 + MAX_GAP_PCT))))
	var widths: Array[int] = []
	var total := 0
	for index in range(count):
		var width := base * (100 + (look(seed, index) % (SPREAD_PCT * 2 + 1)) - SPREAD_PCT) / 100
		widths.append(width)
		total += width
	var gap := clampi((length - total) / count, base * MIN_GAP_PCT / 100, base * MAX_GAP_PCT / 100)
	var room := length - gap * count
	var found: Array = []
	var cursor := low + gap / 2
	var used := 0
	for index in range(count):
		var width := room * widths[index] / total
		# The last stone takes what rounding left, so the row ends where it should.
		if index == count - 1: width = room - used
		found.append([cursor, cursor + width])
		used += width
		cursor += width + gap
	return found

## A crossing's own number, from its rect's corner (rect_cm).
static func seed_of(rect: Array) -> int:
	return int(rect[0]) * 7919 + int(rect[1])

## A stone's own number: a hash of the crossing's seed and its place in the row,
## for its width, its model variant and its tone (the same everywhere).
static func look(seed: int, index: int) -> int:
	var h := (seed * 73856093) ^ ((index + 1) * 19349663) ^ 0x9e3779b1
	h = (h ^ (h >> 15)) * 2246822519 & 0x7fffffff
	return (h ^ (h >> 13)) & 0x7fffffff

## The row whose crossing holds the point (x, z) cm, or {}.
static func row_at(rows: Array, x: int, z: int) -> Dictionary:
	for row: Dictionary in rows:
		var rect: Array = row.rect
		if x >= int(rect[0]) and z >= int(rect[1]) and x <= int(rect[2]) and z <= int(rect[3]): return row
	return {}

## Whether `along` (cm on the row's axis) is on a stone top.
static func on_stone(row: Dictionary, along: int) -> bool:
	for stone: Array in row.stones:
		if along >= int(stone[0]) and along <= int(stone[1]): return true
	return false

## The water a pip at `along` (not on a stone) is over: [low, high] cm along the row, from the stone (or bank)
## behind it to the next.
static func gap_at(row: Dictionary, along: int) -> Array:
	var low := int(row.rect[int(row.axis)])
	var high := int(row.rect[int(row.axis) + 2])
	for stone: Array in row.stones:
		if int(stone[1]) < along: low = maxi(low, int(stone[1]))
		if int(stone[0]) > along: high = mini(high, int(stone[0]))
	return [low, high]

## Where a hop from `along` heading `heading` (+1 or -1 along the row) lands, cm along the row: LAND_IN_CM onto
## the next stone (at most its middle), on into the next row laid end to end with this one, or onto the bank.
static func landing(rows: Array, row: Dictionary, along: int, heading: int) -> int:
	var axis := int(row.axis)
	var across := (int(row.rect[1 - axis]) + int(row.rect[3 - axis])) / 2
	var here := row
	for guard in range(rows.size() + 1):
		var best: Array = []
		for stone: Array in here.stones:
			if heading > 0 and int(stone[0]) > along and (best.is_empty() or int(stone[0]) < int(best[0])): best = stone
			if heading < 0 and int(stone[1]) < along and (best.is_empty() or int(stone[1]) > int(best[1])): best = stone
		if not best.is_empty():
			var inset := mini(LAND_IN_CM, (int(best[1]) - int(best[0])) / 2)
			return int(best[0]) + inset if heading > 0 else int(best[1]) - inset
		var edge := int(here.rect[axis + 2]) if heading > 0 else int(here.rect[axis])
		var beyond := edge + heading
		var next := row_at(rows, beyond if axis == 0 else across, across if axis == 0 else beyond)
		if next.is_empty() or next == here or int(next.axis) != axis: return edge + heading * LAND_IN_CM
		here = next
		along = edge
	return along

## How many ticks a hop from `from` to `to` (cm along its row) takes: the squat, then the flight. A spring back
## (`back`, the stone ahead gone) has no squat.
static func total_ticks(from: int, to: int, back: bool = false) -> int:
	return (0 if back else SQUAT_TICKS) + air_ticks(from, to)

## The flight's ticks for a hop from `from` to `to` (cm).
static func air_ticks(from: int, to: int) -> int:
	return AIR_BASE_TICKS + absi(to - from) * AIR_TICKS_PER_M / 100

## Where (cm along the row) a pip is `tick` ticks into a hop from `from` to `to`: on the rim through the squat,
## then at an even pace (its height is the arc the world draws over it).
static func flight(from: int, to: int, tick: int, back: bool = false) -> int:
	var air := tick - (0 if back else SQUAT_TICKS)
	if air <= 0: return from
	var ticks := air_ticks(from, to)
	return to if air >= ticks else from + (to - from) * air / ticks

## The way a pip at `along` that left a stone heads when nothing says: toward the nearer stone
## (+1 or -1), or 0 when it is on one.
static func toward(row: Dictionary, along: int) -> int:
	var best := 0
	var best_distance := 1 << 30
	for stone: Array in row.stones:
		var distance := int(stone[0]) - along if along < int(stone[0]) else along - int(stone[1])
		if distance <= 0: return 0
		if distance < best_distance:
			best_distance = distance
			best = 1 if along < int(stone[0]) else -1
	return best

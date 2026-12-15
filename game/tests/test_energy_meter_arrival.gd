extends SceneTree
## The shared Energy meter (presentation/duels/energy_meter.gd) opened with Energy unknown shows the
## moment the value arrives, never only on a later open; a value already kept shows at once.
const DuelEnergy = preload("res://services/duel_energy.gd")
const WalletReply = preload("res://services/wallet_reply.gd")
const EnergyMeter = preload("res://presentation/duels/energy_meter.gd")

const SERVER := "https://energy.example.test"
const ME := "eeeeeeeeeeeeeeeeeeeeee"
const T0 := 1800014400000

var checks := 0
var failures := 0
var _now := T0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _part(energy: int) -> Dictionary:
	return {"schema_version": 1.0, "energy": float(energy), "max": 5.0, "full_at": float(T0 + 600000 * (5 - energy)), "step_ms": 600000.0, "now": float(T0), "refill_fruits": 20.0}

func _store() -> RefCounted:
	var store: RefCounted = DuelEnergy.new()
	store.clock = func() -> int: return _now
	return store

func _frames(count: int) -> void:
	for index in range(count): await process_frame

func _run() -> void:
	var scope := {"server": SERVER, "owner": ME}
	# Opened with nothing known: hidden, then the capability and the value arrive in either order.
	var store := _store()
	var meter: Control = EnergyMeter.pill(store, scope)
	root.add_child(meter)
	await _frames(2)
	_check(not meter.visible, "Unknown Energy: the meter is hidden")
	WalletReply.note(SERVER, ME, {"energy": _part(3)}, null, null, null, null, store)
	await _frames(1)
	_check(meter.visible, "The value arriving before the capability answer already shows the meter")
	_check(int(meter.reading().get("energy", -1)) == 3, "and it reads 3")
	store.set_enabled(SERVER, ME, true)
	await _frames(1)
	_check(meter.visible and int(meter.reading().get("energy", -1)) == 3, "The capability answer arriving later keeps it")
	meter.queue_free()
	var other := _store()
	var second: Control = EnergyMeter.pill(other, scope)
	root.add_child(second)
	await _frames(2)
	other.set_enabled(SERVER, ME, true)
	await _frames(1)
	_check(not second.visible, "Enabled but no value yet: still hidden")
	WalletReply.note(SERVER, ME, {"energy": _part(4)}, null, null, null, null, other)
	await _frames(1)
	_check(second.visible and int(second.reading().get("energy", -1)) == 4, "The value arriving shows the meter at once")
	# A value kept already shows at once on open, and a newer one refreshes it in place.
	var third: Control = EnergyMeter.pill(other, scope)
	root.add_child(third)
	await _frames(1)
	_check(third.visible and int(third.reading().get("energy", -1)) == 4, "A kept value shows on open")
	_now += 1000
	var fresher := _part(2)
	fresher["now"] = float(_now)
	WalletReply.note(SERVER, ME, {"energy": fresher}, null, null, null, null, other)
	await _frames(1)
	_check(third.visible and second.visible and int(third.reading().get("energy", -1)) == 2, "A newer value refreshes the shown meters in place")
	# Energy switched off hides it again.
	other.set_enabled(SERVER, ME, false)
	await _frames(1)
	_check(not third.visible, "Energy off hides the meter")
	print("energy_meter_arrival: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

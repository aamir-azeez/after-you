extends SceneTree
## The Look suggested on a new install (services/graphics_suggest.gd). Strict:
## Battery only when memory, cores, the graphics chip and Home's first seconds
## all fail together; any signal that passes or cannot be read gives Balanced,
## and Pretty is never suggested. Phones below are profiles, not live reads, so
## the result is the same on every machine.
const Suggest = preload("res://services/graphics_suggest.gd")
const Policy = preload("res://services/graphics_policy.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _phone(ram_mb: int, cores: int, gpu: String, slow: Variant) -> Dictionary:
	return {"ram_mb": ram_mb, "cores": cores, "gpu": gpu, "home_slow": slow}

func _run() -> void:
	_phones()
	_each_signal_alone()
	_home_measure()
	_settling()
	await _probe()
	print("GRAPHICS SUGGEST: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _phones() -> void:
	# Ordinary and mid-range phones, and a desktop, each even with a slow Home: never Battery.
	var ordinary := {
		"Pixel 6": [8192, 8, "Mali-G78"],
		"Galaxy A14": [4096, 8, "Mali-G52"],
		"Galaxy S10": [8192, 8, "Mali-G76"],
		"Redmi 9A (2 GB, 8 cores)": [2048, 8, "PowerVR GE8320"],
		"Moto E7 Power (2 GB)": [2048, 8, "PowerVR GE8320"],
		"Older Galaxy A series (3 GB, 8 cores)": [3072, 8, "Adreno (TM) 506"],
		"Budget Mali-G31 with 3 GB": [3072, 4, "Mali-G31"],
		"iPhone 8": [2048, 6, "Apple A11 GPU"],
		"iPad": [4096, 6, "Apple A12 GPU"],
		"Four cores, 4 GB, Adreno 610": [4096, 4, "Adreno (TM) 610"],
		"Desktop": [16384, 16, "NVIDIA GeForce RTX 3060"],
	}
	for name: String in ordinary:
		var row: Array = ordinary[name]
		for slow: Variant in [false, null, true]:
			var profile := _phone(row[0], row[1], row[2], slow)
			_check(Suggest.decide(profile) == Suggest.BALANCED, "%s (Home slow: %s) gets Balanced" % [name, str(slow)])
	# Clearly weak phones: every signal fails.
	var weak := {
		"1 GB, 4 cores, Mali-400": [1024, 4, "Mali-400 MP"],
		"1.5 GB, 4 cores, Adreno 305": [1536, 4, "Adreno (TM) 305"],
		"2 GB, 2 cores, PowerVR SGX": [2048, 2, "PowerVR SGX544MP"],
	}
	for name: String in weak:
		var row: Array = weak[name]
		_check(Suggest.decide(_phone(row[0], row[1], row[2], true)) == Suggest.BATTERY, "%s with a slow Home gets Battery" % name)
		_check(Suggest.decide(_phone(row[0], row[1], row[2], false)) == Suggest.BALANCED, "%s whose Home holds the rate gets Balanced" % name)
		_check(Suggest.decide(_phone(row[0], row[1], row[2], null)) == Suggest.BALANCED, "%s with Home not measured gets Balanced" % name)

## Flip each signal of a clearly weak phone to a passing or unreadable value: Balanced.
func _each_signal_alone() -> void:
	var weak := _phone(1024, 4, "Mali-400 MP", true)
	_check(Suggest.decide(weak) == Suggest.BATTERY, "The reference weak phone gets Battery")
	for change: Array in [["ram_mb", 4096, "enough memory"], ["ram_mb", -1, "unreadable memory"], ["ram_mb", 0, "zero memory"],
			["cores", 8, "many cores"], ["cores", 0, "unreadable cores"],
			["gpu", "Mali-G78", "a capable chip"], ["gpu", "", "an unreadable chip"], ["gpu", "Adreno (TM) 740", "a modern chip"],
			["home_slow", false, "a Home that holds the rate"], ["home_slow", null, "an unmeasured Home"]]:
		var profile := weak.duplicate()
		profile[change[0]] = change[1]
		_check(Suggest.decide(profile) == Suggest.BALANCED, "%s alone gives Balanced" % change[2])
	_check(Suggest.decide({}) == Suggest.BALANCED, "An empty profile gives Balanced")
	_check(Suggest.weak_gpu("Mali-400 MP2") and Suggest.weak_gpu("Adreno (TM) 306") and not Suggest.weak_gpu("Mali-G710") and not Suggest.weak_gpu("Adreno (TM) 619") and not Suggest.weak_gpu(""), "The chip list names old and entry chips only")
	_check(Suggest.hardware_weak(weak) and not Suggest.hardware_weak(_phone(1024, 4, "Mali-G78", null)), "Hardware is weak only when memory, cores and chip all are")

func _home_measure() -> void:
	# Slow means an average over 40 ms and over 1.25 times the frame time Home asked for.
	_check(Suggest.home_slow(16.7, 200, 60) == false, "16.7 ms at a 60 cap holds the rate")
	_check(Suggest.home_slow(33.4, 200, 30) == false, "33.4 ms at a 30 cap holds the rate")
	_check(Suggest.home_slow(39.0, 200, 30) == false, "39 ms at a 30 cap is under 40 ms")
	_check(Suggest.home_slow(41.0, 200, 30) == false, "41 ms at a 30 cap is under 1.25 times the asked 33 ms")
	_check(Suggest.home_slow(45.0, 200, 30) == true, "45 ms at a 30 cap is slow")
	_check(Suggest.home_slow(45.0, 200, 60) == true, "45 ms with a 60 ask is slow")
	_check(Suggest.home_slow(60.0, 200, 0) == true, "60 ms with no cap is slow")
	_check(Suggest.home_slow(60.0, 5, 0) == null, "Too few frames say nothing")
	_check(Suggest.home_slow(0.0, 200, 60) == null, "No frame time says nothing")

func _settling() -> void:
	_check(Suggest.saved({}) == Suggest.BALANCED and Suggest.saved({Suggest.KEY: "pretty"}) == Suggest.BALANCED and Suggest.saved({Suggest.KEY: 3}) == Suggest.BALANCED, "Nothing saved, or anything but Battery, reads as Balanced")
	_check(Suggest.saved({Suggest.KEY: "battery"}) == Suggest.BATTERY, "A saved Battery reads as Battery")
	var fresh := {"graphics_quality": "balanced", "frame_rate": "60", "unlimited_frame_rate": false}
	var battery := Suggest.settle(fresh, Suggest.BATTERY)
	_check(battery.graphics_quality == "low" and battery.frame_rate == "30" and battery[Suggest.KEY] == "battery", "Battery on an untouched install picks Battery's quality and 30 fps")
	var balanced := Suggest.settle(fresh, Suggest.BALANCED)
	_check(balanced.graphics_quality == "balanced" and balanced.frame_rate == "60" and balanced[Suggest.KEY] == "balanced", "Balanced changes nothing")
	for touched: Dictionary in [{"graphics_quality": "high"}, {"graphics_quality": "low"}, {"frame_rate": "unlimited"}, {"frame_rate": "30"}, {"graphics_quality": "custom"}, {"graphics_custom": {}}]:
		var settings := fresh.duplicate()
		settings.merge(touched, true)
		var next := Suggest.settle(settings, Suggest.BATTERY)
		_check(next.graphics_quality == settings.graphics_quality and next.frame_rate == settings.frame_rate, "A choice made already (%s) is never switched" % str(touched))
		_check(next[Suggest.KEY] == "battery", "but the suggestion is still remembered (%s)" % str(touched))
	_check(not fresh.has(Suggest.KEY), "Settling leaves the settings it was given alone")
	_check(Policy.preset(Suggest.BATTERY).quality == "low" and Policy.preset(Suggest.BALANCED).quality == "balanced", "Both suggestions are Look cards")

## The probe node: an ordinary phone settles at once; a weak one measures Home.
func _probe() -> void:
	var results: Array[String] = []
	var ordinary := Suggest.new()
	root.add_child(ordinary)
	ordinary.settled.connect(func(id: String) -> void: results.append(id))
	ordinary.start(_phone(4096, 8, "Mali-G78", null))
	await process_frame
	_check(results == ["balanced"], "An ordinary phone settles on Balanced without measuring")
	ordinary.free()
	results.clear()
	var asked := Engine.max_fps
	Engine.max_fps = 0
	var slow := Suggest.new()
	root.add_child(slow)
	slow.settled.connect(func(id: String) -> void: results.append(id))
	slow.start(_phone(1024, 4, "Mali-400 MP", null))
	await process_frame
	_check(results.is_empty(), "A weak phone waits for Home's first seconds")
	for step: int in range(100): slow._process(0.07)
	_check(results == ["battery"], "A weak phone whose Home ran slow settles on Battery")
	slow.free()
	results.clear()
	var steady := Suggest.new()
	root.add_child(steady)
	steady.settled.connect(func(id: String) -> void: results.append(id))
	steady.start(_phone(1024, 4, "Mali-400 MP", null))
	await process_frame
	for step: int in range(400): steady._process(0.0167)
	_check(results == ["balanced"], "A weak phone whose Home holds the rate settles on Balanced")
	steady.free()
	Engine.max_fps = asked

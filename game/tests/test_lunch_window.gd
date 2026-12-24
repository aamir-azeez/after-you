extends SceneTree
## The talk's lunch window (presentation/talk/lunch_window.gd): every look has its drawings, one per hold, for every food
## that needs its own, and it never sits over the bell that opened it.
const LunchWindow = preload("res://presentation/talk/lunch_window.gd")
var failures := 0

func _initialize() -> void:
	for look: String in LunchWindow.LOOKS:
		for food: String in LunchWindow.FOODS:
			var path: String = LunchWindow.sheet_path(look, food)
			var sheet: Texture2D = load(path) if ResourceLoader.exists(path) else null
			_check(sheet != null, "%s is there" % path)
			if sheet != null:
				_check(sheet.get_width() == LunchWindow.FRAME * (LunchWindow.LOOKS[look].holds as Array).size() and sheet.get_height() == LunchWindow.FRAME, "%s has one drawing per hold" % path)
	for safe: Rect2 in [Rect2(0, 0, 1600, 720), Rect2(60, 0, 1480, 720), Rect2(0, 0, 960, 720)]:
		for x: float in [0.05, 0.25, 0.5, 0.75, 0.95]:
			for y: float in [0.08, 0.5, 0.92]:
				var bell := Rect2(safe.position + safe.size * Vector2(x, y) - Vector2(30, 40), Vector2(60, 80))
				var spot: Rect2 = LunchWindow.spot(bell, safe)
				_check(safe.encloses(spot) and not spot.intersects(bell), "beside the bell at %s in %s" % [bell, safe])
	print("test_lunch_window: %s" % ("PASS" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures > 0 else 0)

func _check(ok: bool, what: String) -> void:
	if ok: return
	failures += 1
	print("FAIL ", what)

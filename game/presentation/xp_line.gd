extends RefCounted
## The end card's XP row (the player level, services/player_level.gd): the level badge, "+40 XP" and the XP bar, under the
## Pollen lines. A turn receipt's `xp` ({gain, total, level}) says what the credit gave; the rules the store kept say where
## that sits in the curve. A static row shows the state after the credit. On its first showing (`motion` given) the bar fills,
## and a credit that reaches a new level plays the level-up beat: the bar fills to the top, the badge bounces to the new level
## with two sparkles and one low chime (`motion.on_level`, the screen's cue), then a cream "Level N!" card tucks away.
## Reduced motion shows the state after the beat at once, with the card and the chime, nothing moving.
## Every value is a closed-form function of the beat's age, so it looks the same at any frame rate. Nothing is built when the
## receipt carries no XP (an older server, the flag off), so a card without levels looks as before.
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const LevelBadge = preload("res://presentation/kit/level_badge.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const Abilities = preload("res://presentation/wardrobe_abilities.gd")

const BADGE_SIDE := 44.0
const BAR_HEIGHT := 12.0
## The beat, in seconds: the bar's fill, the badge's bounce, the card's stay and its tuck.
const FILL := 0.55
const REFILL := 0.3
const BOUNCE := 0.45
const CARD_STAY := 1.3
const TUCK := 0.3
const SPARKLE_LIFE := 0.7
const GOLD := Color("f1c48a")
const CARD_FILL := Color("f4f1e2")
## The meta the row carries when its credit reached a new level, and the level.
const LEVELED := "xp_leveled"

## The row for a receipt, or null when it carries no XP or the rules are not known. `motion` is {} for the static row, or
## {reduced: bool, on_level: Callable} for the first showing.
static func build(receipt: Dictionary, rules: Dictionary, ink: Color, motion: Dictionary = {}) -> Control:
	var told := PlayerLevel.checked_xp(receipt.get("xp"))
	# A repeat clear the day's cap paid nothing for still shows its row, to say why (SOLO_REPEAT_XP).
	if told.is_empty() or rules.is_empty() or (int(told.gain) <= 0 and told.get("note") != "cap"): return null
	var after := PlayerLevel.progress_of(rules, int(told.total))
	var before := PlayerLevel.progress_of(rules, int(told.total) - int(told.gain))
	var beat := Beat.new()
	beat.hard = bool(told.get("hard", false))
	beat.setup(rules, int(told.gain), before, after, ink, motion, str(told.get("note", "")), int(told.get("day_bonus", 0)), int(told.get("win", 0)))
	if int(after.level) > int(before.level): beat.set_meta(LEVELED, int(after.level))
	return beat

## The row for a receipt as `scope` ({server, owner}) reads its rules, or null: the one call every end screen makes.
static func for_scope(scope: Dictionary, receipt: Dictionary, ink: Color, motion: Dictionary = {}) -> Control:
	if scope.is_empty(): return null
	return build(receipt, PlayerLevel.shared().rules(str(scope.server), str(scope.owner)), ink, motion)

## The bar's fill for a progress, 0 to 1.
static func fraction(progress: Dictionary) -> float:
	return Beat.fraction(progress)

class Beat extends VBoxContainer:
	var _rules: Dictionary
	var _before: Dictionary
	var _after: Dictionary
	var _motion: Dictionary
	var _ink: Color
	var _badge: Control
	var _bar: Abilities.Bar
	var _count: Label
	var _age := 0.0
	var _leveled := false
	## The credit paid a Hard room stage: the gain carries a small "(Hard)" note.
	var hard := false
	var _moving := false
	var _chimed := false
	var _card: Control
	var _sparks: Array[Control] = []

	static func fraction(progress: Dictionary) -> float:
		return 1.0 if bool(progress.max) else Abilities.fraction(int(progress.have), int(progress.need))

	## "120 / 180 XP", or "Full bloom" at the top level.
	static func words_of(progress: Dictionary) -> String:
		return PlayerCopy.LEVEL_FULL_BLOOM if bool(progress.max) else PlayerCopy.LEVEL_XP_BAR % [PollenMoney.grouped(int(progress.have)), PollenMoney.grouped(int(progress.need))]

	func setup(rules: Dictionary, gain: int, before: Dictionary, after: Dictionary, ink: Color, motion: Dictionary, note: String = "", day_bonus: int = 0, win: int = 0) -> void:
		name = "PlayerXpLine"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", 6)
		_rules = rules
		_before = before
		_after = after
		_motion = motion
		_ink = ink
		_leveled = int(after.level) > int(before.level)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		add_child(row)
		var animating := not motion.is_empty() and not bool(motion.get("reduced", false))
		var shown: Dictionary = before if animating else after
		_badge = LevelBadge.make(int(shown.level), BADGE_SIDE, bool(shown.max))
		row.add_child(_badge)
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		column.add_theme_constant_override("separation", 4)
		row.add_child(column)
		var words := HBoxContainer.new()
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# The cap note replaces "+0 XP"; the repeat note sits under the row's words. A Hard stage's gain says "(Hard)".
		var gain_words := PlayerCopy.LEVEL_XP_CAP if note == "cap" and gain <= 0 else (PlayerCopy.LEVEL_XP_GAIN_HARD if hard else PlayerCopy.LEVEL_XP_GAIN) % PollenMoney.grouped(gain)
		var gained := ShopKit.text(gain_words, 20 if gain > 0 else 16, UiTokens.CREAM, ShopKit.bold_font())
		gained.name = "XpGain"
		gained.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_child(gained)
		_count = ShopKit.text(words_of(shown), 16, ink)
		_count.name = "XpCount"
		words.add_child(_count)
		column.add_child(words)
		# One note at most: a repeat never has the day bonus, so the repeat and cap notes come first; a duel result names its win XP.
		if note == "repeat" or (note == "cap" and gain > 0) or (note.is_empty() and (win > 0 or day_bonus > 0)):
			var why := ShopKit.text(PlayerCopy.LEVEL_XP_REPEAT if note == "repeat" else PlayerCopy.LEVEL_XP_CAP if note == "cap" else PlayerCopy.LEVEL_XP_WIN % PollenMoney.grouped(win) if win > 0 else PlayerCopy.LEVEL_XP_DAY % PollenMoney.grouped(day_bonus), 14, ink)
			why.name = "XpNote"
			column.add_child(why)
		_bar = Abilities.Bar.new()
		_bar.name = "XpBar"
		_bar.custom_minimum_size = Vector2(0, BAR_HEIGHT)
		_bar.fill = fraction(shown)
		column.add_child(_bar)
		if _leveled and not animating and not motion.is_empty(): _show_card(1.0)
		if not motion.is_empty() and bool(motion.get("reduced", false)) and _leveled: _chime()
		_moving = animating
		set_process(animating)

	# A node with _process is switched on when it enters the tree; the row decides here.
	func _ready() -> void:
		set_process(_moving)

	func _process(delta: float) -> void:
		_age += delta
		var fill_end := FILL
		if not _leveled:
			_bar.fill = lerpf(fraction(_before), fraction(_after), Motion.ease("out", _age / FILL))
			_bar.queue_redraw()
			if _age >= FILL: set_process(false)
			return
		# Level up: the bar fills to the top, the badge bounces to the new level, the bar refills from empty.
		if _age < fill_end:
			_bar.fill = lerpf(fraction(_before), 1.0, Motion.ease("out", _age / FILL))
		else:
			var since := _age - fill_end
			if not _chimed: _burst()
			_bar.fill = lerpf(0.0, fraction(_after), Motion.ease("out", since / REFILL))
			_badge.scale = Vector2.ONE * (1.0 + 0.28 * sin(PI * clampf(since / BOUNCE, 0.0, 1.0)))
			_sparkle(since)
			_card_at(since)
			if since >= maxf(BOUNCE, SPARKLE_LIFE) + CARD_STAY + TUCK: _finish()
		_bar.queue_redraw()

	## The peak: the badge shows the new level, the sparkles and the card start, the chime plays.
	func _burst() -> void:
		_chimed = true
		_badge.level = int(_after.level)
		_badge.top = bool(_after.max)
		_count.text = words_of(_after)
		for index in 2:
			var star := Star.new()
			star.name = "XpSparkle_%d" % index
			star.size = Vector2(16, 16)
			star.pivot_offset = star.size / 2.0
			star.visible = false
			add_child(star)
			star.top_level = true
			_sparks.append(star)
		_show_card(0.0)
		_chime()

	func _chime() -> void:
		var cue: Variant = _motion.get("on_level")
		if cue is Callable and (cue as Callable).is_valid(): (cue as Callable).call()

	func _show_card(alpha: float) -> void:
		var panel := PanelContainer.new()
		panel.name = "XpLevelCard"
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", ControlTheme.padded(ControlTheme.rounded(CARD_FILL, 14), 16, 8))
		var words := PlayerCopy.LEVEL_UP % int(_after.level)
		var label := ShopKit.text(words + ("  " + PlayerCopy.LEVEL_FULL_BLOOM if bool(_after.max) else ""), 20, ShopKit.INK, ShopKit.bold_font())
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		panel.add_child(label)
		panel.modulate.a = alpha
		panel.pivot_offset = Vector2(0, 0)
		add_child(panel)
		_card = panel

	## The two sparkles fly up and out of the badge, shrinking and fading.
	func _sparkle(since: float) -> void:
		var u := since / SPARKLE_LIFE
		for index in _sparks.size():
			var star := _sparks[index]
			if not is_instance_valid(star): continue
			if u < 0.0 or u >= 1.0:
				star.visible = false
				continue
			var side := -1.0 if index == 0 else 1.0
			var from := _badge.global_position + _badge.size / 2.0 - star.size / 2.0
			star.global_position = from + Vector2(side * 30.0 * Motion.ease("out", u), -34.0 * Motion.ease("out", u))
			star.scale = Vector2.ONE * (1.0 - u)
			star.modulate.a = 1.0 - u * u
			star.visible = true

	## The card fades in over a moment, stays, then tucks away (shrinks to nothing from the top).
	func _card_at(since: float) -> void:
		if not is_instance_valid(_card): return
		var tuck_at := CARD_STAY + 0.2
		if since < 0.2:
			_card.modulate.a = Motion.ease("out", since / 0.2)
		elif since < tuck_at:
			_card.modulate.a = 1.0
		else:
			var u := clampf((since - tuck_at) / TUCK, 0.0, 1.0)
			_card.modulate.a = 1.0 - u
			_card.scale.y = 1.0 - Motion.ease("inout", u)

	## The beat's end: sparkles and the card let go, the badge at rest.
	func _finish() -> void:
		set_process(false)
		for star in _sparks:
			if is_instance_valid(star): star.queue_free()
		_sparks.clear()
		if is_instance_valid(_card):
			_card.queue_free()
			_card = null
		_badge.scale = Vector2.ONE
		_bar.fill = fraction(_after)
		_bar.queue_redraw()

	func _exit_tree() -> void:
		for star in _sparks:
			if is_instance_valid(star): star.queue_free()

## The four-pointed sparkle, drawn flat in gold.
class Star extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var m := size / 2.0
		var pinch := 0.28
		var points := PackedVector2Array()
		for index in 8:
			var angle := TAU * index / 8.0 - PI / 2.0
			points.append(m + Vector2.from_angle(angle) * (m.x if index % 2 == 0 else m.x * pinch))
		draw_colored_polygon(points, GOLD)

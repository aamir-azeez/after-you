extends RefCounted
## What an ability's level gives, in a few plain words, for the Abilities page's cards. One formatter for
## every ability: it reads the catalog's rest (services/ability_catalog.gd cooldown_unit and cooldown, the
## same numbers the rules use), so the words cannot drift from the numbers. A rest in seconds says how long;
## a rest in turns says how often it is ready (every turn, every 2nd, every 3rd).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Catalog = preload("res://services/ability_catalog.gd")

## The line for `id` at `level`, or "" for an unknown ability or level.
static func level_line(id: String, level: int) -> String:
	var rest := Catalog.cooldown(id, level)
	if rest <= 0: return ""
	if Catalog.cooldown_unit(id) == Catalog.UNIT_SECONDS: return PlayerCopy.ABILITY_REST_SECONDS % rest
	if rest == 1: return PlayerCopy.ABILITY_EVERY_TURN
	return PlayerCopy.ABILITY_EVERY_NTH_TURN % str(PlayerCopy.ABILITY_ORDINALS.get(rest, PlayerCopy.ABILITY_ORDINAL_OTHER % rest))

## "Level 2: Rests 20 s ..." for a card.
static func level_text(id: String, level: int) -> String:
	var line := level_line(id, level)
	return "" if line.is_empty() else PlayerCopy.ABILITY_LEVEL_GIVES % [level, line]

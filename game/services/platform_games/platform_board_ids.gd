extends RefCounted
## The one place that says which platform leaderboard each of our boards posts to: our board key
## ("<level_id>@<version>", services/leaderboard_runs.gd board_key) to its Game Center id and its
## Play Games id. Game Center ids are ours to choose (letters, digits, dots and underscores); Play
## Console makes its own ("CgkI..."), filled in here once the boards exist. An empty id means that
## platform has no board for the chapter yet: nothing is posted there and no button shows.
##
## A new chapter version gets a new row with new ids, as our own board starts fresh per version, and
## the old version's row stays while that version is in the game (tests/test_platform_boards.gd checks the rows against
## the offered chapters). A chapter whose definition changed since its board opened ranks on a fresh
## board of ours (leaderboard_runs.gd board_key) but keeps its version's platform ids: those boards
## are the platforms' own and keep their earlier times until they are reset in the consoles.

const BOARDS := {
	"the-falls@1": {"game_center": "afteryou.the_falls.v1", "play_games": "CgkIyOW9iLATEAIQJA"},
	"the-falls@2": {"game_center": "afteryou.the_falls.v2", "play_games": ""},
	"first-steps@2": {"game_center": "afteryou.first_steps.v2", "play_games": "CgkIyOW9iLATEAIQIQ"},
	"first-steps@3": {"game_center": "afteryou.first_steps.v3", "play_games": ""},
	"relay-isles@3": {"game_center": "afteryou.relay_isles.v3", "play_games": "CgkIyOW9iLATEAIQIg"},
	"relay-isles@4": {"game_center": "afteryou.relay_isles.v4", "play_games": ""},
	"high-and-low@2": {"game_center": "afteryou.high_and_low.v2", "play_games": "CgkIyOW9iLATEAIQIw"},
	"high-and-low@3": {"game_center": "afteryou.high_and_low.v3", "play_games": ""},
	"rolling-home@2": {"game_center": "afteryou.rolling_home.v2", "play_games": "CgkIyOW9iLATEAIQKQ"},
	"rolling-home@3": {"game_center": "afteryou.rolling_home.v3", "play_games": ""},
	"a-house-for-two@2": {"game_center": "afteryou.a_house_for_two.v2", "play_games": "CgkIyOW9iLATEAIQKg"},
	"a-house-for-two@3": {"game_center": "afteryou.a_house_for_two.v3", "play_games": ""},
	"conservatory@2": {"game_center": "afteryou.conservatory.v2", "play_games": "CgkIyOW9iLATEAIQKw"},
	"conservatory@3": {"game_center": "afteryou.conservatory.v3", "play_games": ""},
	"the-wishing-well@2": {"game_center": "afteryou.the_wishing_well.v2", "play_games": "CgkIyOW9iLATEAIQJQ"},
	"the-wishing-well@3": {"game_center": "afteryou.the_wishing_well.v3", "play_games": ""},
	"fog-marsh@1": {"game_center": "afteryou.fog_marsh.v1", "play_games": "CgkIyOW9iLATEAIQJg"},
	"fog-marsh@2": {"game_center": "afteryou.fog_marsh.v2", "play_games": ""},
	"long-way-home@3": {"game_center": "afteryou.long_way_home.v3", "play_games": "CgkIyOW9iLATEAIQLA"},
	"long-way-home@4": {"game_center": "afteryou.long_way_home.v4", "play_games": ""},
	"sleeping-lighthouse@3": {"game_center": "afteryou.sleeping_lighthouse.v3", "play_games": "CgkIyOW9iLATEAIQKA"},
	"sleeping-lighthouse@4": {"game_center": "afteryou.sleeping_lighthouse.v4", "play_games": ""},
	"turn-of-the-tide@3": {"game_center": "afteryou.turn_of_the_tide.v3", "play_games": "CgkIyOW9iLATEAIQJw"},
	"turn-of-the-tide@4": {"game_center": "afteryou.turn_of_the_tide.v4", "play_games": ""},
}

## The platform's id for our board `board` on `kind` (games_provider.gd PLAY_GAMES or GAME_CENTER), or "".
static func id(board: String, kind: String) -> String:
	return str((BOARDS.get(board, {}) as Dictionary).get(kind, ""))

## Our boards that have a board on `kind`.
static func boards(kind: String) -> Array[String]:
	var found: Array[String] = []
	for board: String in BOARDS:
		if not id(board, kind).is_empty(): found.append(board)
	return found

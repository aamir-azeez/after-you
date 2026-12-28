extends RefCounted
## A brand new player's first opening: the app opens one level by itself before Home (presentation/first_opening_flow.gd).
## Pure: what the main save keeps under SAVE_KEY, and whether a player is still new.
##   no value   never offered: a save from before this existed, whose player never gets it
##   LEVEL      the level comes next, so an app closed before it was left carries on there
##   OVER       done, skipped, or progress came back from an older phone
const LEVEL := "school"
const SAVE_KEY := "first_opening"
const OVER := "over"

## The value to keep at launch. `save_existed`: the main save was there before this launch; `finished`: any level is
## finished; `came_back`: this run of the app already opened the level, so the player is Home on their own wish.
static func at_launch(saved: Variant, save_existed: bool, finished: bool, came_back: bool) -> String:
	if not saved is String or str(saved).is_empty(): return "" if save_existed or finished else LEVEL
	return OVER if str(saved) == OVER or finished or came_back else LEVEL

## Whether any level is finished, by solo or friend marks ({key: {"solo", "friend"}}). The opening level is what comes
## next only for a player with none: the first opening, the level picker's "next" and Home's outline all ask this.
static func finished_any(marks: Dictionary) -> bool:
	return marks.values().any(func(mark: Dictionary) -> bool: return bool(mark.get("solo", false)) or bool(mark.get("friend", false)))

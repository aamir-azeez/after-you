extends RefCounted
## A brand new player's first opening: what the app opens by itself before Home, as a plain ordered list of steps
## (presentation/first_opening_flow.gd runs them). Pure: what the main save keeps under SAVE_KEY and what comes next.
##   no value   never offered: a save from before this existed, whose player never gets it
##   a step     that step comes next, so an app closed halfway carries on there
##   OVER       done, skipped, or progress came back from an older phone
## Leave a step out by taking it off STEPS: a save that stands at a step no longer listed goes on with the last one.
const STEPS: Array[String] = ["wardrobe", "name", "school"]
const SAVE_KEY := "first_opening"
const OVER := "over"

## The value to keep at launch. `save_existed`: the main save was there before this launch; `finished`: any level is
## finished; `came_back`: this run of the app already opened the last step, so the player is Home on their own wish.
static func at_launch(saved: Variant, save_existed: bool, finished: bool, came_back: bool) -> String:
	if not saved is String or str(saved).is_empty(): return "" if save_existed or finished else STEPS[0]
	if str(saved) == OVER or finished or came_back: return OVER
	return str(saved) if saved in STEPS else STEPS[-1]

## The step after `step`, OVER after the last.
static func after(step: String) -> String:
	var place := STEPS.find(step)
	return STEPS[place + 1] if place >= 0 and place + 1 < STEPS.size() else OVER

static func active(value: String) -> bool:
	return value in STEPS

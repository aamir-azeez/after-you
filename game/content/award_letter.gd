extends RefCounted
## The one-time thank-you letter for the Shipaton award, shown once on Home
## (Main._service_award_letter). To change the words, edit LETTER. To turn it
## off for good, set `enabled` to false (or delete this file and its one use in
## main.gd); the saved flag is then simply ignored.
## A static var, not a const, only so tests can flip it; nothing else writes it.
static var enabled := true
## The player save's flag, set once the letter has been opened and closed.
const SAVE_KEY := "award_letter_seen"
## The envelope card's heading above the letter.
const TITLE := "Psst, the pips have news."
## The same keys as Registry.letter: greeting (left empty here, so none is
## written), body, signoff, postmark, stamp (presentation/letter/stamp_art.gd),
## an optional badge (presentation/letter/badge_art.gd) under the words,
## and an optional cue (sound_cues.gd) the letter view plays when the paper is out.
const LETTER := {
	"greeting": "",
	"body": "The game in your hands won 3rd place at the Shipaton, the world's largest mobile hackathon. It was made by one college student who really hoped you'd have a cosy time here. Thanks for keeping the pips company.",
	"signoff": "",
	"postmark": "Shipaton",
	"stamp": "laurel",
	"badge": "award",
	"cue": "ui_award",
}

## Whether this save still owes the player the letter.
static func due(save_data: Dictionary) -> bool:
	return enabled and save_data.get(SAVE_KEY) != true

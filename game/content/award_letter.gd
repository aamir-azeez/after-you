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
const TITLE := "After You won an award!"
## The same keys as Registry.letter: greeting (left empty here, so none is
## written), body, signoff, postmark, stamp (presentation/letter/stamp_art.gd).
const LETTER := {
	"greeting": "",
	"body": "Hi, I'm Aamir. I made After You as a college student, between classes and late nights, hoping two friends would find each other's footsteps in it. It won 3rd place in the NextGen category at RevenueCat's Shipaton, the world's largest mobile hackathon. That happened because people like you played, waited for a friend's turn, and came back. Thank you for playing.",
	"signoff": "Love, Aamir",
	"postmark": "Shipaton",
	"stamp": "laurel",
}

## Whether this save still owes the player the letter.
static func due(save_data: Dictionary) -> bool:
	return enabled and save_data.get(SAVE_KEY) != true

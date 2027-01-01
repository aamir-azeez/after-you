extends RefCounted
## Editable presentation copy. Stable keys are independent of puzzle versions.
## Never replace strings inside canonical catalogs or recording/checkpoint data.
const PlatformSupport = preload("res://services/platform_support.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const CastNames = preload("res://services/cast_names.gd")

## "Friend request sent to Maya." for a room partner's name, or the line with
## no name when this phone has none to give (the "a friend" fallback).
static func add_friend_sent(name: String) -> String:
	return ROOM_ADD_FRIEND_SENT_PLAIN if name.strip_edges().is_empty() or name == FriendNicknames.FALLBACK else ROOM_ADD_FRIEND_SENT % name

# The player characters' name in running text, lowercase. Every line that
# names them is built from these two, so a rename is one edit here.
const CREATURE := "pip"
# The other characters are called what content/cast_names.json says: a line writes {elder}, never a name (services/cast_names.gd).

# Pip cosmetics (content/cosmetics/): each item's name.
const COSMETIC_DAISY := "Daisy"
const COSMETIC_SEASHELL := "Seashell"
const COSMETIC_STRAW_HAT := "Straw hat"
const COSMETIC_LANTERN := "Lantern"
const COSMETIC_LIGHTHOUSE_LAMP := "Lighthouse lamp"
const COSMETIC_TIDE := "Tide"
const COSMETIC_GOLD_LEAF := "Gold leaf"
const COSMETIC_EVERY_HARD := "Every Hard"
const COSMETIC_TOP_TEN_RIBBON := "Top 10 ribbon"
## How each earned item is earned (content/cosmetics/ "earn"), under a picked one in the Wardrobe.
const COSMETIC_GOLD_LEAF_EARN := "Hold first place on any chapter board, together."
const COSMETIC_EVERY_HARD_EARN := "Clear every chapter on Hard, together."
const COSMETIC_TOP_TEN_RIBBON_EARN := "Finish in a chapter board's top 10, together."

# Orchard items (content/cosmetics/, bought with Fruits): each item's name.
const COSMETIC_APPLE_HOOD := "Apple hood"
const COSMETIC_BLUEBERRY_HOOD := "Blueberry hood"
const COSMETIC_BLOSSOM_CROWN := "Blossom crown"
const COSMETIC_ORCHARD_SKIN := "Orchard skin"
const COSMETIC_APPLE_LEAF := "Apple leaf"
const COSMETIC_SPRIG_CORAL := "Coral sprig"
const COSMETIC_SPRIG_PLUM := "Plum sprig"
const COSMETIC_SPRIG_SUN := "Sun sprig"
const COSMETIC_SPRIG_SKY := "Sky sprig"
# End of Orchard items.

# Pollen hats and leaves (content/cosmetics/): each item's name.
const COSMETIC_PAPER_BOAT := "Paper boat"
const COSMETIC_RAIN_CAP := "Rain cap"
const COSMETIC_FLOWER_POT := "Flower pot"
const COSMETIC_WOOL_CAP := "Wool cap"
const COSMETIC_MUSHROOM := "Mushroom"
const COSMETIC_TEA_CUP := "Tea cup"
const COSMETIC_WAVE_CAP := "Wave cap"
const COSMETIC_GLASS_HOUSE := "Glass house"
const COSMETIC_BUD := "Bud"
const COSMETIC_FEATHER := "Feather"
const COSMETIC_MAPLE := "Maple"
const COSMETIC_TWIN_SPROUT := "Twin sprout"
const COSMETIC_WARM_TIP := "Warm tip"
# End of Pollen hats and leaves.
# Pollen skins and trails (content/cosmetics/): each item's name.
const COSMETIC_KNIT := "Knit"
const COSMETIC_NIGHT_SKY := "Night sky"
const COSMETIC_PATCHWORK := "Patchwork"
const COSMETIC_BLUE_POTTERY := "Blue pottery"
const COSMETIC_AUTUMN := "Autumn"
const COSMETIC_SEA_GLASS := "Sea glass"
const COSMETIC_LEAVES := "Leaves"
const COSMETIC_SEED_FLUFF := "Seed fluff"
const COSMETIC_RAIN_DROPS := "Raindrops"
const COSMETIC_SOFT_STARS := "Soft stars"
const COSMETIC_SNOW_STEPS := "Snow steps"
const COSMETIC_LITTLE_TUNE := "Little tune"
# Records (content/cosmetics/records.gd): music bought with Fruits, played on Home and in menus.
const COSMETIC_RECORD_RAIN_ON_THE_ROOF := "Rain on the Roof"
const COSMETIC_RECORD_LANTERN_WALK := "Lantern Walk"
const COSMETIC_RECORD_LOW_TIDE := "Low Tide"
const COSMETIC_RECORD_NIGHT_PORCH := "Night Porch"
const COSMETIC_RECORD_MORNING_KETTLE := "Morning Kettle"
const COSMETIC_RECORD_PICNIC_HILL := "Picnic Hill"
const COSMETIC_RECORD_SNOW_DAY := "Snow Day"
const COSMETIC_RECORD_FIREFLY_GARDEN := "Firefly Garden"
const COSMETIC_RECORD_SLEEPY_TRAIN := "Sleepy Train"
const COSMETIC_RECORD_AUTUMN_LEAVES := "Autumn Leaves"
const COSMETIC_RECORD_LITTLE_BOAT := "Little Boat"
const COSMETIC_RECORD_STARGAZING := "Stargazing"
# End of skins, trails and extras.

# Display names (services/display_names.gd, presentation/display_name_prompt.gd).
const DISPLAY_NAME_ASK := "What's the name of your " + CREATURE + "?"
const DISPLAY_NAME_ASK_NOTE := "Friends and people you share a room with see it on rooms and replays."
## The prompt's title when it is opened from Friends to change the name.
const DISPLAY_NAME_EDIT_TITLE := "Your name"
const DISPLAY_NAME_FIELD := "Name"
const DISPLAY_NAME_COUNTER := "%d / %d"
const DISPLAY_NAME_ANONYMOUS := "Keep my " + CREATURE + " name"
## %s is the anonymous name, such as "Kite 41".
const DISPLAY_NAME_ANONYMOUS_NOTE := "Others see you as %s."
const DISPLAY_NAME_PLAY_GAMES := "Use my Play Games name"
const DISPLAY_NAME_GAME_CENTER := "Use my Game Center name"
## Under the platform choice before it is picked: the name is read only then.
const DISPLAY_NAME_PLATFORM_NOTE := "Read only if you pick this."
const DISPLAY_NAME_PLATFORM_READING := "Getting your name…"
const DISPLAY_NAME_PLATFORM_FAILED := "That name didn't come through. Type one instead."
const DISPLAY_NAME_NOT_NOW := "Not now"
const DISPLAY_NAME_CANCEL := "Cancel"
## After the first-run prompt is closed without a name: where to find it later.
const DISPLAY_NAME_LATER_HINT := "You can change your name in Friends."
const DISPLAY_NAME_SAVE := "Save"
const DISPLAY_NAME_SAVING := "Saving…"
## The Friends header: the small label over the name, and its button.
const DISPLAY_NAME_SECTION := "Your name"
const DISPLAY_NAME_CHANGE := "Change"
const DISPLAY_NAME_CHANGE_FOR := "Change your name, now %s"
## Under the name in the Friends header while it waits to be sent, or after the
## server said no (the reason is said once, as a pop-up).
const DISPLAY_NAME_PENDING := "Not sent yet"
## The same words on a room card whose turn has not reached the server (room_hub_screen.gd).
const ROOM_TURN_NOT_SENT := DISPLAY_NAME_PENDING
const DISPLAY_NAME_NOT_SAVED := "Not saved. Tap Change."
## The card closed before the server answered.
const DISPLAY_NAME_SAVED_OFFLINE := "Saved on this phone. Your friends will see it when you are back online."
## Full Journey lapsed or was refunded while the app was open.
const FULL_JOURNEY_ENDED := "Your Full Journey has ended. Your progress is safe. Renew it in the store to open these chapters again."
## Why a name can't be used: the phone's own checks, then the server's codes.
const DISPLAY_NAME_ERRORS := {
	"length": "Use 1 to 18 characters.",
	"characters": "Use letters, numbers and spaces.",
	"invalid_display_name": "Use letters, numbers and spaces.",
	"display_name_refused": "That name isn't allowed. Try another.",
	"name_needs_server": "Names are checked online. Connect and try again.",
	"display_name_limited": "You've changed your name a few times lately. Try again in a little while.",
	"display_name_locked": "You can't set a name right now. You can still keep your " + CREATURE + " name.",
	"pollen_short": "You need more Pollen for this change. Keeping your " + CREATURE + " name is always free.",
	"name_change_price": "The price of a name change just changed. Check it and save again.",
	# A price refusal on a build that shows no price (display_name_flow.gd refusal_code).
	"name_price_hidden": DISPLAY_NAME_PRICE_HIDDEN,
}

# Usernames (services/usernames.gd): the same name prompt in its username mode,
# the Friends header and a friend request row. Drafts waiting for the owner's OK.
const USERNAME_ASK := "What do you want to call your pip?"
const USERNAME_ASK_NOTE := "Friends add you with it, so they always know it's you."
const USERNAME_EDIT_TITLE := "Your username"
const USERNAME_FIELD := "Username"
## The page that asks both names: its line under the question.
const NAMES_ASK_NOTE := "Friends see your name and add you with your username."
## Under the field: the friend code the name makes. %s is the name in lowercase.
const USERNAME_CODE := "Your friend code: friend-%s"
## After the prompt is closed without a name: where to find it later.
const USERNAME_LATER_HINT := "You can pick your username in Friends."
## The toast when an online play waits for a username the player did not pick.
const USERNAME_NEEDED := "Pick a username to play online."
## The Friends header's label and the Change button's screen reader name.
const USERNAME_SECTION := "Your username"
const USERNAME_CHANGE_FOR := "Change your username, now %s"
## A friend request row's line. %s is the username.
const USERNAME_WANTS_FRIENDS := "%s wants to be friends"
## Why a username can't be used: the phone's own checks, then the server's codes.
const USERNAME_ERRORS := {
	"length": "Use 3 to 18 letters or numbers.",
	"characters": "Usernames can only use letters, numbers, . _ and -",
	"symbols": "Start and end with a letter or number, with one dot, underscore or hyphen at a time.",
	"invalid_username": "Use 3 to 18 letters or numbers. Dots, underscores and hyphens can go between them.",
	"username_numbers": "Usernames can't be just numbers.",
	"username_refused": "That name isn't allowed. Try another.",
	"username_reserved": "That name is kept for the game. Try another.",
	"username_taken": "Someone already has that name. Try another.",
	"username_locked": "You can't pick a new name right now. Try again in a few days.",
	"names_hidden": "Your names are hidden. Change both to show them again.",
	"pollen_short": "You need more Pollen for this change.",
	"name_change_price": "The price of a name change just changed. Check it and save again.",
	"name_price_hidden": DISPLAY_NAME_PRICE_HIDDEN,
	"network": "Couldn't reach the server. Try again.",
}
## The name change price (POLLEN-RULES.md "Prices", pollen board 6): Save says what the change costs
## ("Save · [grain] 1,000"), or that this one is free, or what is still needed.
## SAVE_PRICED is what a screen reader hears for the priced Save.
const DISPLAY_NAME_SAVE_PRICED := "Save for %s Pollen"
const DISPLAY_NAME_SAVE_DOT := "Save ·"
const DISPLAY_NAME_SAVE_FREE := "Save · free this time"
const DISPLAY_NAME_SAVE_NEEDED := " · %s more needed"
const DISPLAY_NAME_SAVE_SHORT := "Save for %s Pollen, %s more needed"
## Under the field: the amount is bold ([b]), as drawn.
const DISPLAY_NAME_PRICE_NOTE := "Your free change is used. Each change now costs [b]%s Pollen[/b]."
## Under the choices, after the grain.
const DISPLAY_NAME_PRICE_HAVE := "You have %s. Keeping your " + CREATURE + " name is always free."
## The short of Pollen card (board 5b) for a name change: what costs.
const DISPLAY_NAME_SHORT_ITEM := "A name change"
## The same place on a build that shows no price (services/pollen_surfaces.gd): a change that costs waits.
const DISPLAY_NAME_PRICE_HIDDEN := "Your free change is used. Keeping your " + CREATURE + " name is always free."
## Under a friend's nickname on their Friends row: the name they chose.
const DISPLAY_NAME_GOES_BY := "Goes by %s"

# A room partner who is not a friend yet (presentation/room_actions.gd and the
# finished room's menu on the room list).
const ROOM_ADD_FRIEND := "Add friend"
## %s is the partner's name.
const ROOM_ADD_FRIEND_DETAIL := "Send %s a friend request"
const ROOM_FRIEND_REQUESTED_DETAIL := "Waiting for %s to say yes"
const ROOM_FRIEND_REQUESTED := "Request sent"
const ROOM_ADD_FRIEND_SENT := "Friend request sent to %s."
const ROOM_ADD_FRIEND_SENT_PLAIN := "Friend request sent."
const ROOM_ADD_FRIEND_FAILED := "Couldn't send the request. Try again in a moment."

const HOME_KEEPSAKES_LOAD_ERROR := "Your keepsakes may not have been loaded. The saved file is unchanged."
const HOME_KEEPSAKES_RETRY := "Your progress is saved. Home keepsakes will be rechecked next time."
const SHARED_REPLAY_DELETE_CONFIRM := "Delete this replay from Shared Replays on this phone? Your friend's copy will not be removed. Your room progress and saved photos will remain."
const SHARED_REPLAY_DELETE_CONFIRM_NO_PHOTOS := "Delete this replay from Shared Replays on this phone? Your friend's copy will not be removed. Your room progress will remain."

# Try counts (services/turn_tries.gd, presentation/try_pill.gd): the pill in
# play from the second try on, and one turn's count on a Replays row.
const TRY_PILL := "Try %d"
## Open turns (core/physical/open_turns.gd): the turn line chip (kit/turn_line.gd). Coral on the turn that must finish the stage.
const OPEN_TURNS_LAST_TURN := "Last turn"
const OPEN_TURNS_YOUR_TURN := "Your turn"
## After the number: "2 turns left", "1 turn left".
const OPEN_TURNS_LEFT := "turns left"
const OPEN_TURNS_LEFT_ONE := "turn left"
## The card when the stage's last turn ends with the stage not finished (presentation/turn_endings.gd).
## Draft line, waiting for the owner's words.
const OPEN_TURNS_OUT_OF_TURNS := "That was the last turn! Try again?"
## The friend's turn on the turn line chip, the room page's heading and the room list: "Maya's turn".
const OPEN_TURNS_PARTNER_TURN := "%s's turn"
const TRY_COUNT := "%s · %d tries"
## A Replays turn played on its first try (the retry count concept's chip).
const TRY_FIRST := "%s · First try"
const TRY_YOU := "You"
const TRY_FIRST_TURN := "First turn"
const TRY_SECOND_TURN := "Second turn"
## An open turns part's turns, numbered.
const TRY_TURN := "Turn %d"
## A saved run's card (presentation/run_card.gd): the one just played, the stages it holds, the fastest.
const RUN_THIS := "This run"
const RUN_ALL_STAGES := "All %d stages"
const RUN_BOTH_STAGES := "Both stages"
const RUN_GOT_TO_STAGE := "Got to stage %d of %d"
const RUN_BEST := "Best"
## A run with no date is told apart by its number.
const RUN_ATTEMPT := "Attempt %d"
## The replay's button for the player's other runs of the level.
const REPLAY_OLDER_RUNS := "Older runs"
## Replays preview: the button that lists every turn of a part when its chips do not all fit.
const TURNS_ALL := "All turns"

# Pollen after a turn (presentation/pollen_result_line.gd). Plain words; the
# numbers come from the server's receipt.
const POLLEN_EARNED := "+%s Pollen"
## A skill bonus line: the bonuses by name, then their total percent ("First try and gold pace: +40%").
const POLLEN_BONUS := "%s: +%d%%"
const POLLEN_FIRST_TRY := "First try"
const POLLEN_GOLD_PACE := "gold pace"
const POLLEN_SILVER_PACE := "silver pace"
const POLLEN_HARD := "Hard"
const POLLEN_AND := " and "
const POLLEN_BLOOM := "A lucky bloom: ×%d"
const POLLEN_REPEAT := "You played this part already this week, so it pays a little."
const POLLEN_BANK_EMPTY := "Your full pay turns this week are used up, so it pays a little."
const POLLEN_LATE := "This turn was from an earlier week, so it pays a little."
const POLLEN_FIRST_CLEAR := "First clear: +%s"
const POLLEN_FIRST_HARD_CLEAR := "First Hard clear: +%s"
## An item bloom, beside the player's own pip wearing the new item ("A lucky bloom: a new Daisy!").
const POLLEN_ITEM_BLOOM := "A lucky bloom: a new %s!"
## An item bloom when the player has every item it could bring: that item's Pollen price instead.
const POLLEN_ITEM_BLOOM_POLLEN := "A lucky bloom: +%s Pollen"
## The item name when this build does not know the item yet.
const POLLEN_ITEM_BLOOM_UNKNOWN := "item for your pip"
# The results card's rows (presentation/pollen_breakdown.gd, pollen board 7b).
const POLLEN_ROW_BASE := "Base"
const POLLEN_ROW_FIRST_TRY := "First try"
const POLLEN_ROW_GOLD_PACE := "Gold pace"
const POLLEN_ROW_SILVER_PACE := "Silver pace"
const POLLEN_ROW_HARD := "Hard"
## A bonus row's words, its name and percent ("First try (25%)"); the Pollen it added is the row's amount.
const POLLEN_ROW_PERCENT := "%s (%d%%)"
## The room boost row's words (pollen_breakdown.gd boost_label): one Full Journey
## player ("Full Journey (10%)"), or how many and what each adds ("Full Journey (2 × 10%)").
const POLLEN_ROW_BOOST := "Full Journey (%d%%)"
const POLLEN_ROW_BOOST_EACH := "Full Journey (%d × %d%%)"
const POLLEN_ROW_THIS_TURN := "This turn"
## Stage pay (backend STAGE_POLLEN): a completed stage's receipt names the stage where a turn's names the turn. Waiting for the owner's approval.
const POLLEN_ROW_THIS_STAGE := "This stage"
const POLLEN_BANK_EMPTY_STAGES := "Your full pay stages this week are used up, so it pays a little."
const POLLEN_LATE_STAGE := "This stage was from an earlier week, so it pays a little."
## A public duel turn's held duel extra, outside "This turn": it pays when the duel ends.
const POLLEN_ROW_DUEL_HELD := "Duel bonus +%s, paid when the duel ends"
const POLLEN_ROW_FIRST_CLEAR := "First clear"
const POLLEN_ROW_FIRST_HARD_CLEAR := "First Hard clear"
const POLLEN_ROW_CATCHES := "Fishing"
const POLLEN_CATCHES_FULL := "You've sold all the catches you can today."
const POLLEN_ROW_EARNED := "Pollen earned"
## Under an item bloom's tag: where the item went and its tier ("Added to your Wardrobe. Common.").
const POLLEN_ITEM_ADDED := "Added to your Wardrobe. %s."
const POLLEN_ITEM_ADDED_PLAIN := "Added to your Wardrobe."
## The card after a turn that earned Pollen (relay_preview.gd turn saved).
const POLLEN_TURN_SAVED := "Turn saved"
## "The Wishing Well · stage 1 · your turn for Sam" (a first turn, which leaves a path for the friend).
const POLLEN_TURN_SAVED_FOR := "%s · stage %d · your turn for %s"
## "Conservatory · stage 2 · your turn with Maya" (a turn that follows the friend's).
const POLLEN_TURN_SAVED_WITH := "%s · stage %d · your turn with %s"
const POLLEN_WEAR_IT := "Wear it"
const POLLEN_DONE := "Done"
const POLLEN_WEAR_FAILED := "That did not go on just now. It's in your Wardrobe to wear any time."
## A bloomed turn's small tag on Pollen from play ("×2").
const POLLEN_BLOOM_SHORT := "×%d"
# Pollen from play (presentation/pollen_play_page.gd, pollen board 7b). Every
# number in these lines comes from the server.
const POLLEN_PLAY_TITLE := "Pollen"
const POLLEN_PLAY_LOADING := "Loading your Pollen…"
const POLLEN_PLAY_OFFLINE := "Your Pollen did not load. Try again in a moment."
const POLLEN_PLAY_RETRY := "Try again"
const POLLEN_PLAY_BACK := "Back"
const POLLEN_TURNS_TITLE := "Turns with friends"
const POLLEN_BANK_COUNT := "full rate turns in your bank"
const POLLEN_BANK_COUNT_ONE := "full rate turn in your bank"
const POLLEN_BANK_REFILL := "+%d every Monday"
const POLLEN_BANK_CAP := "holds up to %d"
const POLLEN_BANK_EMPTY_LINE := "Bank empty · turns still earn a little"
## After the bank: the tail's steps joined by POLLEN_TAIL_THEN, then the Monday refill.
const POLLEN_TAIL := "After the bank runs out, each turn earns %s, then nothing until Monday, when the bank gains %d more turns."
const POLLEN_TAIL_FIRST := "%s for the next %d turns"
const POLLEN_TAIL_STEP := "%s for the next %d"
const POLLEN_TAIL_THEN := ", then "
const POLLEN_TURN_PLACE := "%s, stage %d"
const POLLEN_TURN_REPEAT := "You've already earned full Pollen for this part this week."
const POLLEN_TURN_BANK_EMPTY := "Your bank was empty, so it paid a little."
const POLLEN_TURN_LATE := "From an earlier week, so it paid a little."
const POLLEN_TURN_SOLO := "Played solo"
const POLLEN_TURN_BONUS_JOIN := " · "
const POLLEN_TURNS_NONE := "No turns yet. A turn with a friend earns Pollen."
const POLLEN_CLEARS_TITLE := "First chapter clears"
const POLLEN_CLEAR_EARNED := "+%s earned"
const POLLEN_CLEARS_FULL_JOURNEY := "Full Journey chapters pay more."
const POLLEN_CLEARS_HARD := "Your first Hard clear together pays the same amount again"
## The box atop First chapter clears: the Pollen the free chapters not yet cleared still pay.
const POLLEN_CLEARS_WAITING := "still to earn from %d first clears"
const POLLEN_CLEARS_WAITING_ONE := "still to earn from 1 first clear"
## The same box once every free chapter is cleared, beside what they paid.
const POLLEN_CLEARS_ALL_PAID := "earned from first clears"
const POLLEN_CLEARS_COUNT := "%d of %d cleared"
const SETTINGS_POLLEN := "Pollen"
const SETTINGS_POLLEN_NOTE := "Your balance, the turn bank and first clears."
# Previous purchases, opened from the Pollen store (presentation/pollen_purchases_view.gd).
const POLLEN_PURCHASES_TITLE := "Previous purchases"
const POLLEN_PURCHASES_NOTE := "Pollen bundles you bought, each with its Google Play receipt."
const POLLEN_PURCHASES_NOTE_IOS := "Pollen bundles you bought, each with its store receipt."
const POLLEN_PURCHASES_NONE := "No purchases yet."
const POLLEN_PURCHASES_OFFLINE := "Your purchases did not load. Try again in a moment."
const POLLEN_PURCHASE_REFUNDED := "%s refunded"

# The monthly Full Journey Pollen (presentation/pollen_grant_card.gd). Amounts come in grouped.
const POLLEN_GRANT_TITLE := "Your monthly Pollen arrived"
## Under the title: which month of the ladder arrived, and what next month pays.
const POLLEN_GRANT_MONTH := "From Full Journey, month %s of your ladder.\nNext month: %s."
## The one time thank you for the old Lifetime unlock: no month and no next.
const POLLEN_GRANT_LIFETIME := "From Full Journey, a thank you for your Lifetime unlock."
## When the server's month count is below this instalment (after a refund): no month named.
const POLLEN_GRANT_NEXT := "From Full Journey.\nNext month: %s."
## Several months paid at one read (the app not opened for a while): how many, and what next month pays.
const POLLEN_GRANT_MONTHS := "From Full Journey, %s months of your ladder.\nNext month: %s."
const POLLEN_GRANT_WARDROBE := "Open the Wardrobe"
const POLLEN_GRANT_DONE := "Done"

# Help: the published bloom odds (presentation/pollen_odds.gd, a Settings About row).
const POLLEN_ODDS_TITLE := "Lucky blooms"
const POLLEN_ODDS := "A full pay turn with a friend in a free chapter can bloom. In every 100 of those turns, 8 pay double and 2 pay triple."
const POLLEN_ODDS_ITEMS := "The same turns can also bring a new item. In every 1,000,000 turns: Special 2, Epic 160, Rare 1,600, Uncommon 2,500 and Common 5,000. If you have every item it could bring, you get that item's Pollen price instead."
const POLLEN_ODDS_PAID := "Paid chapters never bloom, and Full Journey never changes these odds."

# The wardrobe (presentation/wardrobe_flow.gd, wardrobe_page.gd, wardrobe_sheets.gd).
# Amounts come in grouped ("24,000") (services/pollen_money.gd).
const WARDROBE_OPEN := "Wardrobe"
const WARDROBE_TITLE := "Wardrobe"
const WARDROBE_BACK := "Back"
## The Home square beside Back on the menu screens (presentation/kit/home_square.gd).
const MENU_HOME := "Home"
## The Back square on a chapter's pause card (relay_preview.gd _show_paused): to the level's lobby, or a replay's to Replays.
const CARD_BACK_LOBBY := "Back to lobby"
const CARD_BACK_REPLAYS := "Back to Replays"
const WARDROBE_NOTE := "Customize your little pip!"
const WARDROBE_FEATURED := "Featured this week"
const WARDROBE_ALL := "All items"
const WARDROBE_OWNED := "Owned"
## The Owned tab's last card while the shop has more for that slot: it opens All items there.
const WARDROBE_GET_MORE := "Get more"
const WARDROBE_TIERS := {"common": "Common", "uncommon": "Uncommon", "rare": "Rare", "epic": "Epic", "special": "Special", "earned": "Earned", "free": "Free"}
## The Wardrobe's chips: a slot, or a group of slots (content/cosmetics/index.gd SLOT_CHIPS).
const WARDROBE_SLOTS := {"hat": "Hat", "body": "Body", "leaf": "Leaf", "trail": "Trails", "rest_face": "Face", "reactions": "Reactions", "records": "Records"}
## The Reactions chip (presentation/wardrobe_reactions.gd): the slot row, a
## face's tag, and the main button while a face goes in a slot.
const WARDROBE_YOUR_REACTIONS := "Your reactions"
const WARDROBE_IN_SLOT := "In a slot"
const WARDROBE_PUT_IN_SLOT := "Put in a slot"
const WARDROBE_CANCEL_SLOT := "Cancel"
## Screen reader names: an empty place and a locked one.
const WARDROBE_EMPTY_SLOT := "Empty reaction slot"
const WARDROBE_LOCKED_SLOT := "Locked reaction slot"
const WARDROBE_BUY := "Buy for %s"
const WARDROBE_WEAR := "Wear"
const WARDROBE_TAKE_OFF := "Take off"
const WARDROBE_PREVIEW := "Preview"
const WARDROBE_WEARING := "Wearing"
const WARDROBE_OWNED_TAG := "Yours"
const WARDROBE_LOCKED := "Opens in the shop after you clear %s."
## The Fruit set by what it gives this player (with how many pieces): on its own confirm card, its offer on a piece's
## card (capitalised, before the price) and the toast once bought.
const WARDROBE_SET_ALL := "all %d Fruit items"
const WARDROBE_SET_REST := "the other %d Fruit items"
const WARDROBE_SET_OFFER := "%s for"
const WARDROBE_SET_BOUGHT := "%s are yours."
const WARDROBE_NOTHING_OWNED := "Things you buy or earn show here."
## The same on a build without the shop (services/pollen_surfaces.gd).
const WARDROBE_NOTHING_EARNED := "Things you earn show here."
## All items with nothing for sale and nothing owned.
const WARDROBE_NOTHING_IN_SHOP := "Nothing in the shop right now."
const WARDROBE_LOADING := "Opening your wardrobe…"
const WARDROBE_OFFLINE := "The wardrobe isn't reachable right now. Try again in a moment."
const WARDROBE_TRY_AGAIN := "Try again"
## The Wardrobe offline, over a wardrobe saved from an earlier read (presentation/wardrobe_flow.gd).
const WARDROBE_OFFLINE_NOTE := "You're offline. Changes show on your pip now and reach friends when you're back online."
## Under a greyed Buy while offline.
const WARDROBE_CONNECT_TO_BUY := "Connect to the internet to buy this."
## A tap on anything greyed out while the phone is offline (presentation/offline_hold.gd).
const OFFLINE_NEEDS_CONNECTION := "You're offline. This needs an internet connection."
const WARDROBE_CONFIRM_TITLE := "Buy %s?"
const WARDROBE_CONFIRM_NOTE := "Looks only, and it stays on your pip."
const REACTION_SLOT_CONFIRM_NOTE := "There's room for one you left out."
const WARDROBE_YOU_HAVE := "You have"
const WARDROBE_LEFT := "You'll have left"
## The cost on the confirm card, with a minus sign (U+2212), never a dash.
const WARDROBE_MINUS := "−%s"
const WARDROBE_SHORT_TITLE := "Not enough Pollen yet"
const WARDROBE_SHORT_NOTE := "%s costs %s Pollen. You have %s."
const WARDROBE_SHORT_EARN := "Keep playing with friends to earn more."
const WARDROBE_BOUGHT := "%s is yours."
const WARDROBE_ERRORS := {
	"offline": OFFLINE_NEEDS_CONNECTION,
	"pollen_short": "You need more Pollen for this.",
	"pollen_price_changed": "The price changed. Take another look before you buy.",
	"already_owned": "You have this already.",
	"not_owned": "Buy this first, then wear it.",
	"pollen_locked": "This opens after you clear its chapter.",
	"pollen_blocked": "Spending is paused while your Pollen is below zero.",
	"not_for_sale": "This isn't for sale.",
	"busy": "One moment, the last change is still saving.",
}
const WARDROBE_ERROR := "That didn't go through. Try again."
## The Wardrobe's Abilities tab (presentation/wardrobe_abilities.gd): worn on the pip's back, levels 1 to 3.
const ABILITIES_TAB := "Abilities"
const ABILITIES_NOTE := "Takes effect on a new game."
## The Wardrobe's Talk tab, and the two buttons of a new player's first pages in it (presentation/first_wardrobe.gd).
## The Wardrobe's speech bubble says a personality's answer to Elder; these say it shorter (presentation/wardrobe_talk.gd).
const TALK_BUBBLE_SHORT := {"curious": "What if..."}
const WARDROBE_NEXT := "Next"
const WARDROBE_DONE := "Done"
const ABILITY_NAMES := {"sleep": "Sleep", "swap": "Swap", "throw": "Throw", "lifesaver": "Lifesaver", "squirter": "Squirter", "fishingrod": "Fishing rod", "yoyo": "Yo-yo"}
const ABILITY_LEVEL := "Level %d"
const ABILITY_XP := "%s / %s XP"
const ABILITY_NEW_GAME_NOTE := "Your new ability will be equipped when you start a new game."
## Throw tapped with empty hands (ability_turn.gd refuse_without_item).
const JUMP_NO_TIME := "There's no time left for a jump."
const JUMP_HANDS_FULL := "Your hands are full. Put it down or throw it first."
## The ability button tapped when it can't be used, by why (core/physical/abilities.gd RESTING and the rest; ability_turn.gd refused).
const ABILITY_NEEDS_ITEM := "You have nothing to throw. Pick something up first."
const ABILITY_HANDS_FULL := "Put down what you're holding first."
const ABILITY_NO_EDGE := "Stand near an edge to fish."
const ABILITY_RESTING := "%s is resting. Give it a moment."
const ABILITY_RESTING_TURNS := "%s is resting. It will be ready on a later turn."
const ABILITY_ARMED := "Swap is set. You two trade places on the next turn."
const ABILITY_AUTOMATIC := {"lifesaver": "Lifesaver works by itself. It saves you when you fall.", "yoyo": "Yo-yo works by itself. It brings back an item you lose."}
const ABILITY_WAITING := "You can't use this while you wait for your friend."
## The level's ability is one this room can't play yet (ability_turn.gd held_out): no friend is in it, or the friend's app is older.
const ABILITY_NO_FRIEND_YET := "%s works here once your friend joins with the newest After You."
const ABILITY_ROOM_TOO_OLD := "%s works here once you both have the newest After You."
## The Fishing rod: what the toast says of a catch (%s is its words in content/fishing_catches.json); once for each reason when a catch sells for nothing (services/fish_pay.gd sale).
const ABILITY_CAUGHT := "You caught %s!"
const ABILITY_CAUGHT_UNSOLD := {
	"stage": "You caught %s! You've sold all you can in this stage.",
	"game": "You caught %s! You've sold all you can in this game.",
	"day": "You caught %s! You've sold all you can today.",
	"paid": "You caught %s! This stage's catches are already sold.",
}
const ABILITY_XP_MORE := "%s more XP to level up"
## What a level gives, built from the catalog's rest numbers (presentation/ability_lines.gd): a rest in seconds, or
## how often in turns (every turn, every 2nd, every 3rd).
const ABILITY_REST_SECONDS := "Rests %d s before you can use it again"
const ABILITY_EVERY_TURN := "Ready every turn"
const ABILITY_EVERY_NTH_TURN := "Ready every %s turn"
const ABILITY_ORDINALS := {2: "2nd", 3: "3rd"}
const ABILITY_ORDINAL_OTHER := "%dth"
## The level a card shows beside what it gives: "Level 2: Rests 20 s ...".
const ABILITY_LEVEL_GIVES := "Level %d: %s"
const ABILITY_LEVEL_UP_FOR := "Level up for"
const ABILITY_MAX_LEVEL := "Max level"
const ABILITY_BOUGHT := "%s is yours."
const ABILITY_LEVELLED := "%s is now level %d."
const ABILITY_ERRORS := {
	"ability_xp_short": "Finish a few more stages with it on first.",
	"ability_step_locked": "Get the level before that first.",
	"abilities_disabled": "Abilities aren't on right now.",
	"fruits_short": "You need more Fruits for this.",
	"fruits_blocked": "Spending Fruits is paused while they are below zero.",
	"level_required": "Reach a higher level first.",
}
## The player level (services/player_level.gd): the lock chip on a card that needs a level, the line under its
## button, and the end card's XP row.
const LEVEL_REACH := "Reach level %d"
const LEVEL_UPGRADE_REACH := "Upgrade: Reach level %d"
const LEVEL_NEEDS := "Needs level %d. Keep playing to get there."
const LEVEL_XP_GAIN := "+%s XP"
## A Hard room stage's XP (PROPOSED words, owner-pending): the same row with a small note.
const LEVEL_XP_GAIN_HARD := "+%s XP (Hard)"
## The XP row's small note on a solo repeat clear, and when the day's repeat limit is reached (no XP given).
const LEVEL_XP_REPEAT := "Repeat clear"
## A solo finish card whose claim still waits for the internet.
const SOLO_FIRST_CLEAR_WAITING := "XP and Pollen saved. It counts when you are online."
const SOLO_REPEAT_WAITING := "Saved. It counts when you are online."
## Under a solo finish still waiting to be claimed: what its catches will add.
const SOLO_FISH_WAITING := "+%s Pollen from fishing saved too."
const LEVEL_XP_CAP := "Daily repeat limit reached"
## The XP row's small note when the gain holds the first-of-the-day bonus.
const LEVEL_XP_DAY := "+%s first game today"
## The XP row's small note on a duel result, with the win XP the duel paid (50, or a repeat win's smaller share).
const LEVEL_XP_WIN := "+%s XP win"
const LEVEL_XP_BAR := "%s / %s XP"
const LEVEL_UP := "Level %d!"
const LEVEL_FULL_BLOOM := "Full bloom"
## Board 5b: the pip switch, the drag hint, the shop line, the Buy button's
## words before its grain, and the Earned items' chip.
const WARDROBE_YOUR_PIP := "Your pip"
const WARDROBE_FRIEND_VIEW := "As your friend sees you"
const WARDROBE_DRAG := "Drag to turn your pip."
## Records (presentation/wardrobe_page.gd, kit/record_pill.gd): the names the play and stop square carries for a
## screen reader, the card's tag while it plays, the pick button for an owned one, its tag while it is the one chosen,
## the two switches that say where it plays, and the player's own words for the pill's reader.
const RECORD_STOP := "Stop"
const RECORD_PLAY := "Play"
const RECORD_PLAYING := "Playing"
const RECORD_CHOOSE := "Choose"
const RECORD_PUT_AWAY := "Put away"
const RECORD_ON := "On"
const RECORD_SWITCH_HOME := "Home"
const RECORD_SWITCH_MENUS := "Menus"
const RECORD_PILL := "Playing: %s"
## A tap on a record whose music is not on the phone yet (services/file_downloads.gd).
const RECORD_DOWNLOADING := "Downloading this record"
const RECORDS_DOWNLOADING := "Downloading your records"
const RECORD_DOWNLOAD_BACKGROUND := "Download in the background"
const RECORD_DOWNLOAD_FAILED := "This record didn't download. Tap it to try again."
## Music that is not on the phone (presentation/kit/download_music_button.gd).
const DOWNLOAD_MUSIC := "Download music"
## The Full Journey levels' music (presentation/level_music_notice.gd).
const LEVEL_MUSIC_ALL_DOWNLOADING := "Downloading level music"
const LEVEL_MUSIC_DOWNLOADING := "Downloading this level's music"
const LEVEL_MUSIC_FAILED := "Music didn't download"
const LEVEL_MUSIC_RETRY := "Try again"
const WARDROBE_STAYS := "Every item stays in the shop"
const WARDROBE_BUY_FOR := "Buy for"
const WARDROBE_NOT_FOR_SALE := "Not for sale"
## The short card's Needed box ("Needed: [grain] 5,500 more"); Get Pollen is the name card's link and the chip's +.
const WARDROBE_SHORT_NEEDED := "Needed:"
const WARDROBE_SHORT_MORE := " more"
const WARDROBE_GET_POLLEN := "Get Pollen"
## The short card's nudge to the smallest bundle that covers the gap, or the largest when none does.
const WARDROBE_SHORT_BUNDLE := "Get the %s to buy this."
const WARDROBE_SHORT_BUNDLE_NAME := "Get the %s to change your name."
const WARDROBE_SHORT_BUNDLE_CLOSEST := "The %s gets you closest."
## Under it, after the grain and what the bundle gives ("[grain] 115,000 Pollen");
## with the first bundle gift counted, the longer one while it fits on the line.
const WARDROBE_SHORT_BUNDLE_GETS := " Pollen"
const WARDROBE_SHORT_BUNDLE_GETS_GIFT := " Pollen with your first bundle gift"
## The balance chip's left half, for screen readers.
const POLLEN_CHIP_BALANCE := "Pollen: %s"
## A chip's amount before the first balance arrives (presentation/kit/pollen_chip.gd), and what a screen reader says for it.
const CHIP_WAITING := "···"
const CHIP_WAITING_SPOKEN := "loading"

# The Pollen store (board 2: presentation/pollen_store_page.gd, pollen_store_flow.gd).
const POLLEN_STORE_TITLE := "Store"
const POLLEN_STORE_YOU_HAVE := "You have"
## The first bundle card's title, only while the gift is on and unused, with its percent.
const POLLEN_STORE_FIRST := "Your first bundle adds %d%%"
const POLLEN_STORE_BUNDLES := {"pinch": "Pinch", "pouch": "Pouch", "jar": "Basket", "basket": "Wheelbarrow"}
const POLLEN_STORE_NO_BONUS := "No bonus"
const POLLEN_STORE_EARN := "Earn Pollen free by playing"
const POLLEN_STORE_FOOT := "Google Play shows the price before you pay."
const POLLEN_STORE_FOOT_IOS := "The App Store shows the price before you pay."
const POLLEN_STORE_LOADING := "Opening the store…"
const POLLEN_STORE_OFFLINE := "The store isn't reachable right now. Try again in a moment."
const POLLEN_STORE_BUSY := "Hang on, your last purchase is still finishing."
const POLLEN_STORE_PRICES := "The prices haven't loaded yet. Try again in a moment."
## A paid Pollen or Fruits purchase the server could not add yet (presentation/pollen_store_flow.gd).
const POLLEN_CLAIM_FAILED := "We couldn't add your Pollen yet. You were charged, so it isn't lost. Try again, or contact us and we'll add it."
const FRUIT_CLAIM_FAILED := "We couldn't add your Fruits yet. You were charged, so they aren't lost. Try again, or contact us and we'll add them."
## Contact us (services/contact_us.gd, presentation/kit/contact_button.gd).
const CONTACT_BUTTON := "Contact us"
const CONTACT_SUBJECT := "After You help"
const CONTACT_BODY_NOTE := "Write your message above this line. Please keep what is below."
const CONTACT_BODY_REFERENCE := "App version: %s\nPlatform: %s\nReference: %s"
const CONTACT_NO_MAIL := "No mail app opened. Our address is copied. You can write to us from any mail app."
## Why a store request failed (services/purchase_errors.gd).
const PURCHASE_FAILED_PENDING := "Your payment is waiting for the store to confirm it. You'll get it as soon as it goes through, so there is no need to buy again."
const PURCHASE_FAILED_OWNED := "You already have this. Tap Restore purchases to get it back."
const PURCHASE_FAILED_NETWORK := "We couldn't reach the store. Check your connection and try again. If you were charged, tap Restore purchases."
const PURCHASE_READ_NETWORK := "We couldn't reach the store. Check your connection and try again."
const PURCHASE_FAILED_STORE := "The store can't take this purchase right now. You weren't charged. Try again later."
const PURCHASE_FAILED_OTHER := "That didn't go through. If you were charged, tap Restore purchases, or contact us and we'll sort it out."
const PURCHASE_READ_FAILED := "The store didn't answer. Try again in a moment."
const PURCHASE_PAID_NOT_UNLOCKED := "Your payment went through, but Full Journey isn't unlocked yet. Tap Restore purchases in a minute, or contact us."
const PURCHASE_STORE_OFF := "Purchases aren't turned on in this version of the game."
## The confirm card ("Buy a Pouch?") with its plain sums.
const POLLEN_STORE_CONFIRM_TITLE := "Buy a %s?"
const POLLEN_STORE_CONFIRM_NOTE := "Charged by Google Play. Pollen arrives right after."
const POLLEN_STORE_CONFIRM_NOTE_IOS := "Charged to your Apple Account. Pollen arrives right after."
const POLLEN_STORE_LINE_BONUS := "%s, with its %s bonus"
const POLLEN_STORE_GIFT := "First bundle gift (%d%%)"
const POLLEN_STORE_YOU_GET := "You get"
const POLLEN_STORE_YOULL_HAVE := "You'll have"
const POLLEN_STORE_YOU_PAY := "You pay"
const POLLEN_STORE_BUY := "Buy for %s"
## The receipt.
const POLLEN_STORE_ADDED := "%s Pollen added"
const POLLEN_STORE_THANKS := "Thanks for supporting After You."
const POLLEN_STORE_BALANCE := "Balance"
const POLLEN_STORE_PAID := "Paid"
const POLLEN_STORE_ORDER := "%s · Google Play order %s"
const POLLEN_STORE_ORDER_ONLY := "Google Play order %s"
## The same for an App Store purchase, by its transaction id (the line names its own store on any phone).
const POLLEN_STORE_APP_STORE_ORDER := "%s · App Store transaction %s"
const POLLEN_STORE_APP_STORE_ORDER_ONLY := "App Store transaction %s"
const POLLEN_STORE_OPEN_WARDROBE := "Open the Wardrobe"
const POLLEN_STORE_DONE := "Done"
## After the store took the payment but the server has not answered yet.
const POLLEN_STORE_ON_ITS_WAY := "Your purchase went through. Your Pollen arrives as soon as the game reaches the server."

# Fruits services (services/pollen_bundles.gd display_name): the Fruit packs by id.
# The Pollen bundles' names stay in POLLEN_STORE_BUNDLES above (ids never change).
const FRUIT_PACKS := {"handful": "Handful", "bowl": "Bowl", "crate": "Crate", "barrel": "Barrel"}
# End of Fruits services.

# Fruits store and cards (presentation/kit/pollen_chip.gd, pollen_store_page.gd,
# pollen_store_sheets.gd, pollen_purchases_view.gd, full_journey_benefits.gd,
# pollen_grant_card.gd). Amounts come in grouped.
## The chip's Fruit half, for screen readers.
const FRUIT_CHIP_BALANCE := "Fruits: %s"
## The store's two tabs.
const STORE_TAB_POLLEN := "Pollen"
const STORE_TAB_FRUITS := "Fruits"
# Items (name tags, whistles, sprout refills): the one item button, the buy card and the Store's Items tab. The item
# names come from content/items.json.
const STORE_TAB_ITEMS := "Items"
const ITEM_HAVE := "you have %s"
const ITEM_YOU_HAVE := "You have %s"
const ITEM_GET := "Get a %s"
const ITEM_NONE_LEFT := "No %s left"
const ITEM_COSTS_ONE := "A %s costs %s %s. You have %s."
const ITEM_COSTS_MANY := "%d %s cost %s %s. You have %s."
const ITEM_BUY_FOR := "Buy %d for"
const ITEM_SEE_BUNDLES := "See bundles ›"
const ITEM_TIMES := "×%d"
const ITEM_NAMES_OFFLINE := "You're offline. Names need a connection."
const ITEM_REFILL := "Refill"
const ITEM_REFILLING := "Refilling…"
const ITEM_ASK_ELDER := "Ask {elder}"
# A solo level that cannot make the player's friend code by itself (presentation/level_account.gd).
const ITEM_PLAY_ONCE_WHISTLES := "Play online once to buy whistles."
# The hint card (presentation/hint_card.gd): its title and the row of the step not asked for yet. Both wait for the owner's yes.
const HINTS_TITLE := "Hints"
const HINT_NEXT := "Next hint"
# Which hint of how many, on Elder's name plate (presentation/talk/talk_panel.gd). Waits for the owner's yes.
const HINT_COUNT := "%d of %d"
## The first pack card: its title (the Fruit gift at 100% pays double), the
## pack it pictures, and that pack's amount with the gift ("21,000 + 4,200").
const FRUIT_STORE_FIRST_DOUBLE := "Your first Fruit pack pays double"
const FRUIT_STORE_FIRST := "Your first Fruit pack adds %d%%"
const POLLEN_STORE_FIRST_AS := "The %s as your first bundle"
const FRUIT_STORE_FIRST_AS := "The %s as your first pack"
const STORE_FIRST_SUM := "%s + %s"
## A pack card's lines: "1,000 bonus · 5% more", the best pack adds " · 5,753 per $1",
## then "First bundle 25,200"; a pack with no bonus says both on one line.
const STORE_CARD_BONUS := "%s bonus · %d%% more"
const STORE_CARD_PER_DOLLAR := " · %s per $1"
const STORE_CARD_PER_UNIT := " · %s per 1 %s"
const POLLEN_STORE_CARD_FIRST := "First bundle %s"
const FRUIT_STORE_CARD_FIRST := "First pack %s"
const POLLEN_STORE_CARD_NO_BONUS_FIRST := "No bonus · first bundle %s"
const FRUIT_STORE_CARD_NO_BONUS_FIRST := "No bonus · first pack %s"
## The ribbon on the pack with the most for the money.
const POLLEN_STORE_MOST := "Most Pollen per $1"
const POLLEN_STORE_MOST_UNIT := "Most Pollen per 1 %s"
const FRUIT_STORE_MOST := "Most Fruits per $1"
const FRUIT_STORE_MOST_UNIT := "Most Fruits per 1 %s"
## The Fruits tab's buttons.
const FRUIT_STORE_TOGETHER := "Fruits for playing together"
const FRUIT_STORE_CONVERT := "Turn Fruits into Pollen"
## A Fruit pack's confirm card and receipt.
const FRUIT_STORE_CONFIRM_NOTE := "Charged by Google Play. Fruits arrive right after."
const FRUIT_STORE_CONFIRM_NOTE_IOS := "Charged to your Apple Account. Fruits arrive right after."
const FRUIT_STORE_GIFT := "First pack gift (%d%%)"
const FRUIT_STORE_ADDED := "%s Fruits added"
const FRUIT_STORE_ON_ITS_WAY := "Your purchase went through. Your Fruits arrive as soon as the game reaches the server."
## Previous purchases while Fruits show.
const FRUIT_PURCHASES_NOTE := "Pollen bundles and Fruit packs you bought, each with its Google Play receipt."
const FRUIT_PURCHASES_NOTE_IOS := "Pollen bundles and Fruit packs you bought, each with its store receipt."
## The Full Journey card's two monthly tiles (board 5a), while Fruits show.
const FULL_JOURNEY_POLLEN_TILE := "%s Pollen a month"
const FULL_JOURNEY_POLLEN_TILE_NOTE := "Grows by %s every month you stay, up to %s."
const FULL_JOURNEY_FRUIT_TILE := "%s Fruits a month"
const FULL_JOURNEY_FRUIT_TILE_TOP := "%s Fruits a month, the top step"
const FULL_JOURNEY_FRUIT_TILE_NOTE := "Grows to %s as you stay."
const FULL_JOURNEY_FRUIT_TILE_WELCOME := "Grows to %s as you stay, plus a [b]%s Fruit welcome basket[/b] in month 1."
const FULL_JOURNEY_FRUIT_TILE_WELCOME_NEXT := "Grows to %s as you stay, plus a [b]%s Fruit welcome basket[/b] with your next month."
## The monthly card with both gifts (board 5b).
const FRUIT_GRANT_TITLE := "Your monthly gifts arrived"
const FRUIT_GRANT_MONTH := "From Full Journey, month %s of your ladder.\nNext month: %s Pollen and %s Fruits."
const FRUIT_GRANT_MONTHS := "From Full Journey, %s months of your ladder.\nNext month: %s Pollen and %s Fruits."
const FRUIT_GRANT_NEXT := "From Full Journey.\nNext month: %s Pollen and %s Fruits."
# End of Fruits store and cards.

# Fruit items (Fruits board 4b: presentation/wardrobe_page.gd,
# wardrobe_flow.gd, wardrobe_sheets.gd). Amounts come in grouped.
## The short card for Fruits ("You need [Fruit] 20 more."), and its button to the Fruit packs.
const ORCHARD_SHORT_TITLE := "Not enough Fruits yet"
const ORCHARD_SHORT_NEED := "You need"
const ORCHARD_SHORT_MORE := " more."
const ORCHARD_GET_FRUITS := "Get Fruits"
## A Fruit spend the server refused.
const ORCHARD_ERRORS := {
	"fruits_short": "You need more Fruits for this.",
	"fruits_blocked": "Spending is paused while your Fruits are below zero.",
	"fruits_disabled": "The Orchard isn't open right now.",
}
# End of Fruit items.

# Fruits page and play (presentation/fruits_page.gd and its views,
# fruits_page_flow.gd, fruit_spend_flow.gd, fruit_convert_sheet.gd,
# sunshine_card.gd, fruit_unlock_toasts.gd, pollen_breakdown.gd,
# pollen_turns_view.gd, chapter_controls.gd). Amounts come in grouped.
## The Fruits page (board 6a): its header, and its states before the history is in.
const FRUITS_PAGE_TITLE := "Fruits"
const FRUITS_PAGE_BACK := "Back"
const FRUITS_PAGE_LOADING := "Loading your Fruits…"
const FRUITS_PAGE_OFFLINE := "Your Fruits did not load. Try again in a moment."
const FRUITS_PAGE_RETRY := "Try again"
## The goals card: its title, and the link that opens every goal ("All 22 goals, 660 Fruits in all") or closes them again.
const FRUIT_GOALS_TITLE := "Fruits for playing together"
const FRUIT_GOALS_ALL := "All %d goals, %s Fruits in all"
const FRUIT_GOALS_FEWER := "Fewer goals"
## A paid goal's Fruits ("+10").
const FRUIT_GOAL_PAID := "+%s"
## Each goal by its server id (backend fruits.json), in plain game words.
const FRUIT_GOALS := {
	"together_first": "First chapter cleared together",
	"together_five": "Five chapters cleared together",
	"together_all": "Every chapter cleared together",
	"hard_first": "First Hard clear together",
	"hard_five": "Five Hard clears together",
	"hard_all": "Every Hard",
	"duel_win_first": "First friend duel win",
	"duel_win_ten": "Ten friend duel wins",
	"ghost_first": "First time beating Our run",
	"ghost_five": "Beat Our run on five boards",
	"public_duel_first": "First public duel finished",
	"public_win_first": "First public duel win",
	"public_win_five": "Five public duel wins",
	"public_win_ten": "Ten public duel wins",
	"public_win_twenty_five": "25 public duel wins",
	"public_win_fifty": "50 public duel wins",
	"public_win_hundred": "100 public duel wins",
	"public_win_two_hundred": "200 public duel wins",
	"top_ten": "First Top 10 ribbon",
	"gold_leaf": "Gold leaf",
	"keepsake_first": "First keepsake upgraded",
	"keepsake_all": "Every keepsake at its best",
}
## The Your Fruits card: its title, each Fruit line's name, and its place and date ("The Relay Isles · Jan 12").
const FRUIT_WALLET_TITLE := "Your Fruits"
const FRUIT_LINE_GRANT := "Full Journey, month %d"
const FRUIT_LINE_GRANT_PLAIN := "Full Journey"
const FRUIT_LINE_WELCOME := "Welcome basket"
const FRUIT_LINE_CONVERT := "Turned into Pollen"
const FRUIT_LINE_LEVEL := "Chapter opened"
const FRUIT_LINE_REFUNDED := "%s, refunded"
const FRUIT_LINE_DETAIL := "%s · %s"
## The Your Fruits card's buttons.
const FRUITS_PAGE_SUNSHINE := "Sunshine"
const FRUITS_PAGE_CONVERT := "Turn into Pollen"
## An amount of Fruits on a line ("10 Fruits").
const FRUIT_AMOUNT := "%s Fruits"
## The Sunshine row on a turn's results and its tag on Pollen from play (board 7).
const FRUIT_SUNSHINE_ROW := "Sunshine ×2"
## The Sunshine card on the Pollen page (board 7), its confirm card and what buying says.
const SUNSHINE_TITLE := "Sunshine"
const SUNSHINE_NOTE := "Double base and skill pay on your bank turns."
const SUNSHINE_LEFT := "%d of %d turns left"
const SUNSHINE_BUY := "Buy Sunshine for %s Fruits"
const SUNSHINE_BOUGHT := "Sunshine is on for your next %d bank turns."
## Turn Fruits into Pollen (board 8).
const FRUIT_CONVERT_TITLE := "Turn Fruits into Pollen"
const FRUIT_CONVERT_NOTE := "Pollen bundles give more Pollen for your money."
const FRUIT_CONVERT_FRUITS := "Fruits"
const FRUIT_CONVERT_POLLEN := "Pollen"
const FRUIT_CONVERT_LESS := "Fewer Fruits"
const FRUIT_CONVERT_MORE := "More Fruits"
const FRUIT_CONVERT_YOUR_FRUITS := "Your Fruits"
const FRUIT_CONVERT_YOUR_POLLEN := "Your Pollen"
const FRUIT_CONVERT_TO := "to"
const FRUIT_CONVERT_ONE_WAY := "Pollen never turns back into Fruits."
const FRUIT_CONVERT_BUTTON := "Turn %s Fruits into Pollen"
const FRUIT_CONVERT_DONE := "%s Fruits became %s Pollen."
## Why a Fruit spend did not go through (with ORCHARD_ERRORS and WARDROBE_ERRORS).
const FRUIT_SPEND_ERRORS := {
	"items_short": "None left. Try again to get one.",
	"items_disabled": "Items aren't available right now.",
	"sunshine_active": "Your Sunshine still has turns left.",
	"fruits_disabled": "Fruits aren't open right now.",
	"level_unlocks_disabled": "Opening chapters with Fruits isn't on right now.",
	"level_free": "Your Full Journey already opens this chapter.",
}
## Pollen that Fruits moved, among the turns on the Pollen page: Fruits turned
## into Pollen, and Pollen taken back when refunded Fruits had been turned already.
const POLLEN_EXCHANGE_CONVERT := "Turned from Fruits"
const POLLEN_EXCHANGE_RECLAIM := "Taken back with a Fruit refund"
## A goal paid away from its result card: its toast, and the button that opens the Fruits page.
const FRUIT_UNLOCK_TOAST := "%s: +%s Fruits"
const FRUIT_UNLOCK_VIEW := "View"
# End of Fruits page and play.

# Duel energy (presentation/duels/energy_meter.gd, energy_out_card.gd,
# duel_energy_flow.gd, fruit_spend_flow.gd refill_energy, full_journey_benefits.gd).
# Show, don't tell (owner, 2026-11-09): the meter, the cost chip and the
# minutes line carry it, so no line explains energy. No seconds, no hurry words.
## The lobby's meter (board 10): how many are left of the most, and while below it, the minutes to the next one.
const ENERGY_METER := "Energy %d of %d"
const ENERGY_NEXT := "Next in %d min"
## The out-of-energy card: its title, when the next one comes ("6 min" in bold) and its free choice.
const ENERGY_OUT_TITLE := "Out of energy"
const ENERGY_OUT_NEXT := "Your next energy comes in %s."
const ENERGY_MINUTES := "%d min"
const ENERGY_WAIT := "Wait"
## The refill: its button words before the Fruit price, and its confirm card's title and rows.
const ENERGY_REFILL_FOR := "Refill for"
const ENERGY_REFILL_TITLE := "Refill energy?"
const ENERGY_LINE := "Energy"
const ENERGY_REFILL_ROW := "Refill"
const ENERGY_TO := "to"
## Where the button is, when a start or join waits for the partner's energy.
const ENERGY_PARTNER_WAITING := "%s is waiting for energy"
## The Full Journey card's perk line.
const ENERGY_FULL_JOURNEY := "Duel energy: %d"
# End of Duel energy.

# End-of-run reactions (presentation/end_reactions.gd).
## The split pill's open half, and the faces card's title.
const END_REACTIONS_REACT := "React"
const END_REACTIONS_TITLE := "Reactions"
## Screen reader names: the open half, the quick half (with a face name) and the card's close.
const END_REACTIONS_CHOOSE := "Choose a reaction"
const END_REACTIONS_QUICK := "React with %s"
const END_REACTIONS_CLOSE := "Close reactions"
## The single reaction faces (content/cosmetics/faces.gd), waiting for the text pass.
const FACE_AWW := "Aww"
const FACE_SHY := "Shy"
const FACE_HUH := "Huh"
const FACE_PLEASE := "Please"
const FACE_TOUCHED := "Touched"
const FACE_LUCKY := "Lucky"
const FACE_GIGGLE := "Giggle"
const FACE_CURIOUS := "Curious"
const FACE_NERVOUS := "Nervous"
const FACE_DROWSY := "Drowsy"
const FACE_GASP := "Gasp"
const FACE_PEEKABOO := "Peekaboo"
const FACE_YAY := "Yay"
const FACE_STARRY := "Starry"
const FACE_FLOWER := "Flower"
## The six pack faces sold one at a time (content/cosmetics/faces.gd).
const FACE_PROUD := "Proud"
const FACE_WINK := "Wink"
const FACE_WOW := "Wow"
const FACE_CRYING := "Crying"
const FACE_DIZZY := "Dizzy"
## The resting faces (content/cosmetics/faces.gd), a pip's everyday face. Classic is wearing none.
const REST_FACE_CLASSIC := "Classic"
const REST_FACE_BUTTON := "Button"
const REST_FACE_BEAN := "Bean"
const REST_FACE_ROUND := "Round"
const REST_FACE_WIDE := "Wide"
const REST_FACE_SPROUT := "Sprout"
## The two extra reaction slots, each bought on its own.
const REACTION_SLOT_FIFTH := "Fifth reaction slot"
const REACTION_SLOT_SIXTH := "Sixth reaction slot"
## The faces, by id (services/reaction_catalog.gd). The heart is icon only; its name is for screen readers.
const END_REACTION_NAMES := {"happy": "Happy", "squeeze": "Squeeze", "surprised": "Surprised", "sad": "Sad",
	"annoyed": "Annoyed", "angry": "Angry", "sleepy": "Sleepy", "knocked_out": "Knocked out", "heart": "Love",
	"proud": FACE_PROUD, "wink": FACE_WINK, "wow": FACE_WOW, "crying": FACE_CRYING, "dizzy": FACE_DIZZY,
	"aww": FACE_AWW, "shy": FACE_SHY, "huh": FACE_HUH, "please": FACE_PLEASE, "touched": FACE_TOUCHED, "lucky": FACE_LUCKY,
	"giggle": FACE_GIGGLE, "curious": FACE_CURIOUS, "nervous": FACE_NERVOUS, "drowsy": FACE_DROWSY, "gasp": FACE_GASP,
	"peekaboo": FACE_PEEKABOO, "yay": FACE_YAY, "starry": FACE_STARRY, "flower": FACE_FLOWER}
## The reaction packs (services/reaction_catalog.gd PACKS), and the faces card's
## tab for the everyday faces beside a tab per owned pack.
const FACE_PACK_NAMES := {"garden_faces": "Garden faces", "big_feelings": "Big feelings"}
const FACE_PACK_FREE_TAB := "Free"
## Beside a bubble: your sent face, and the friend's (a name or "A friend").
const END_REACTIONS_YOU := "You reacted"
const END_REACTIONS_FRIEND := "%s reacted"
## Screen reader names for a bubble or a Replays chip: "You reacted: Happy", "Sam reacted: Love".
const END_REACTIONS_YOU_NAMED := "You reacted: %s"
const END_REACTIONS_FRIEND_NAMED := "%s reacted: %s"
## The line under the faces: a room turn, a solo turn, and a turn that is not kept (a drowning).
const END_REACTIONS_ROOM_NOTE := "Your friend sees it with your turn."
const END_REACTIONS_SOLO_NOTE := "Kept with your replay."
const END_REACTIONS_MOMENT_NOTE := "This one isn't saved."
## Over a reaction the friend made during their turn, as their memory makes it (presentation/run_reaction_player.gd).
const RUN_REACTIONS_MEMORY := "From their turn"
## Under the faces card in play: the reactions go with the turn when it is saved or sent.
const RUN_REACTIONS_NOTE := "Saved with your turn."

# Hard mode (services/hard_mode.gd, presentation/hard_mode_view.gd,
# presentation/hard_run_flow.gd).
# The chip that picks hard mode, and its tooltip either way.
const HARD_CHIP := "Hard"
const HARD_CHIP_OFF := "Play the whole chapter in one go, with no retries"
const HARD_CHIP_ON := "Hard is on. One slip and the run starts again"
# The host panel's line beside the chip, off and on.
const HARD_HOST_NOTE_OFF := "Play the whole chapter in one go, with no retries."
const HARD_HOST_NOTE_ON := "One slip from either of you and you both start again."
# The marks beside a chapter's solo and together marks.
const HARD_MARK_SOLO := "Hard solo"
const HARD_MARK_TOGETHER := "Hard with a friend"
# A chapter card while Hard is on.
const HARD_LOCKED_NOTE := "Finish this chapter to unlock Hard"
const HARD_OPEN_NOTE := "Hard · No retries"
# The Chapters page while Hard is on: the pill by its title.
const HARD_PAGE_PILL := "Hard · no retries"
# A level tile's strip for a solo run waiting in the other mode: its button, and what a screen reader hears.
const HARD_RUN_WAITING := "Hard run · stage %d of %d"
const NORMAL_RUN_WAITING := "Normal run · stage %d of %d"
const HARD_CONTINUE := "Continue Hard"
const NORMAL_CONTINUE := "Continue Normal"
const HARD_LOCKED_TOAST := "Finish this chapter once, solo or with a friend, to unlock Hard."
const HARD_HOST_UNAVAILABLE := "Hard rooms aren't open yet."
# A room made under an earlier definition of its level (ChapterRegistry.retired):
# opening one this phone had, and joining a friend's from an older app.
const ROOM_BEFORE_UPDATE := "This room is from before this level was updated. Host a new room to play it again."
const JOIN_BEFORE_UPDATE := "This room is from an older version of the game. Once your friend updates, host a new room together."
# Saves and replays made before a level changed (two_pair_proof.gd "outdated"):
# a solo save put aside, an unfinished turn dropped, a replay that no longer plays.
const SAVE_BEFORE_UPDATE := "Your saved game is from before this level was updated and can't continue. The old save stays on this phone."
const DRAFT_BEFORE_UPDATE := "Your unfinished turn is from before this level was updated and can't continue."
const REPLAY_BEFORE_UPDATE := "This replay is from before this level was updated and can't play any more."
# Chapter unlocks (services/chapter_unlocks.gd): a locked chapter's card, and
# the line a tap on it shows. %s is the chapter before it.
const CHAPTER_LOCKED_NOTE := "Finish %s to open this chapter"
## Under the last chapter of the world picker (presentation/world_picker.gd).
const CHAPTERS_COMING_SOON := "More chapters coming soon."
## A level's tile on the picker (presentation/world_picker_tile.gd): a run's stage, and
## the word a screen reader hears for a tap that carries it on.
const CONTINUE_TITLE := "Continue"
const CONTINUE_STAGE := "Stage %d of %d"

static func stage_count(stages: int) -> String:
	return "%d stage%s" % [stages, "" if stages == 1 else "s"]
const CHAPTER_LOCKED := "Finish %s to open this chapter."
const CHAPTER_LOCKED_FULL_JOURNEY := "This chapter is part of the Full Journey."
# A chapter a free player opens once with Fruits (descriptor "unlock",
# presentation/fruit_spend_flow.gd unlock_level): the card's note (%s the
# Fruits), the confirm card's title and button (%s the chapter), and the line
# once it is open.
const LEVEL_UNLOCK_NOTE := "%s Fruits, or free with Full Journey"
const LEVEL_UNLOCK_TITLE := "Open %s?"
const LEVEL_UNLOCK_CONFIRM_NOTE := "Pay once and it's yours. Full Journey players get it free."
const LEVEL_UNLOCK_FOR := "Open for"
const LEVEL_UNLOCK_DONE := "%s is open."
# Full Journey unlocked before the player reaches it: the chapter before the
# Lighthouse, then the Lighthouse's own name; and the button to their chapters.
const FULL_JOURNEY_NOT_REACHED := "Finish %s to reach %s. Your Full Journey chapters open from there, one after another."
const FULL_JOURNEY_TO_CHAPTERS := "Go to your chapters"
# A join refused because the room's chapter is past this player's. %s is the
# chapter they can play next, which the friend can host for them.
const CHAPTER_JOIN_NOT_REACHED := "This room is for a chapter you haven't reached yet. Ask your friend to host %s so you can play it together."
# The ready card of a hard run, and the pill under the stage line in play.
const HARD_READY_NOTE := "Hard run. No retries, so take your time."
const HARD_IN_PLAY := "Hard · Stage %d of %d"
# The review card of a hard run, above Save turn.
const HARD_REVIEW_BODY := "Watch your turn before you save it. There are no retries in Hard, so this one stays."
# A failed run's card, and who slipped where (the stage number).
const HARD_FAILED_TITLE := "Back to the start"
const HARD_YOU_SLIPPED := "You slipped on stage %d."
const HARD_YOU_WENT_UNDER := "You went under on stage %d."
const HARD_YOU_STARTED_OVER := "You started stage %d over."
const HARD_FRIEND_SLIPPED := "%s slipped on stage %d."
const HARD_FRIEND_WENT_UNDER := "%s went under on stage %d."
const HARD_YOU_DROPPED := "You dropped it on stage %d."
const HARD_FRIEND_DROPPED := "%s dropped it on stage %d."
const HARD_FRIEND_STARTED_OVER := "%s started stage %d over."
const HARD_FRIEND_FALLBACK := "Your friend"
const HARD_FAILED_SOLO := "No retries in Hard, so it's back to stage 1."
const HARD_FAILED_KEPT_SOLO := "Your slip is kept in Replays."
const HARD_FAILED_TOGETHER := "No retries in Hard, so you both go back to stage 1."
const HARD_FAILED_KEPT_TOGETHER := "This one's kept in Replays."
const HARD_WATCH_SLIP := "Watch the slip"
const HARD_START_AGAIN := "Start again"
const HARD_RESTART_STUCK := "Couldn't clear this run yet. Tap Start again to try once more."
const HARD_RESET_SENDING := "Letting your friend know…"
const HARD_RESET_REFUSED := "The room has moved on, so this restart was not sent. Tap Start again to see where it is."
const HARD_RESET_WAITING := "Couldn't reach your friend just now. Tap Start again once you're back online."
const HARD_READ_FAILED := "Couldn't fetch your friend's slip, so it won't be in Replays this time."
## Export this run in Replays (the owner only: services/run_export.gd), and its note when no file could be offered.
const EXPORT_RUN := "Export this run"
const EXPORT_RUN_FAILED := "Couldn't export this run."
## Picture mode (presentation/picture_mode.gd).
const PICTURE_TAKE := "Take a picture"
const PICTURE_FAILED := "Couldn't take the picture."
const PICTURE_SHARE_FAILED := "Couldn't open sharing on this device."
const PICTURE_SHARE := "Share"
const PICTURE_AGAIN := "Take another"
## The small name on a shared picture's border.
const PICTURE_NAME := "After You"
# A hard room with no room left for another run: the host, then the friend.
const HARD_ROOM_FULL_TITLE := "This room is full of slips"
const HARD_ROOM_FULL_BODY := "There's no space here for another hard run. Start a new room for your next try. Your last few slips stay in Replays."
const HARD_ROOM_FULL_GUEST := "There's no space here for another hard run. Waiting for %s to open a new room."
const HARD_NEW_ROOM := "New hard room"
# A finished hard run (the chapter's title).
const HARD_COMPLETE_TITLE := "Hard run done"
const HARD_COMPLETE_BODY := "%s, start to finish, in one go."
const HARD_AGAIN := "Play Hard again"
# Ending scenes (services/ending_scene.gd): the finished chapter's row that plays
# its ending again, and the line under Fog Marsh's rocket.
const ENDING_WATCH := "Watch the ending"
const ENDING_NEXT_SPACE := "Next: Space"
# Replays, and the room list's tag for a hard room.
const HARD_REPLAYS_HEADING := "Hard runs"
const HARD_REPLAYS_SUBTITLE := "Slips and finished runs"
const HARD_RUN_FAILED := "%s · Hard run"
const HARD_RUN_DONE := "%s · Hard run done"
const HARD_RUN_SOLO := "Solo"
const HARD_RUN_TOGETHER := "With %s"
const HARD_ROOM_TAG := "Hard"

# Typed share codes and invite links. FRIEND_CODE_INVALID is the existing add-friend error.
const FRIEND_CODE_INVALID := "Invalid friend code"
const FRIEND_CODE_UNKNOWN := "We couldn't find that friend code. Check the spelling and try again."
const FRIEND_JOIN_WAIT := "Give it a moment, then tap Join again."
const FRIEND_CODE_OWN := "This is your own friend code."
# The server's friend_list_full (your list) and friend_list_full_peer (theirs) answers to Add friend.
const FRIEND_LIST_FULL := "Your friend list is full. Remove a friend to add someone new."
const FRIEND_LIST_FULL_PEER := "Their friend list is full right now."
const FRIEND_LIST_FULL_ACCEPT := "Your friend list is full. Remove a friend to accept this request."

## The line for a full friend list answer, "" for any other code.
static func friend_full_line(code: String) -> String:
	return FRIEND_LIST_FULL if code == "friend_list_full" else FRIEND_LIST_FULL_PEER if code == "friend_list_full_peer" else ""
## Under a short friend code such as friend-aamir: the long code it stands for.
const FRIEND_CODE_FULL := "or %s"
const FRIEND_ALREADY_ADDED := "You're already friends."
const INVITE_LINK_SHARE := "Share Invite"
const INVITE_LINK_TITLE := "Add friend?"
const INVITE_LINK_NICKNAME := "Nickname: %s"
const INVITE_LINK_WAITING := "Invite link saved. It opens when you're done here."
const INVITE_LINK_SAVED := "Your friend's invite is saved. Open Friends to add them."
const INVITE_LINK_RAN_OUT := "That invite ran out. Ask your friend to send it again."
const INVITE_LINK_LOCKED := "Friends can't open while saving is off. Open your friend's invite again after a restart."
const INVITE_LINK_FAILED := "That invite didn't open. Ask your friend to send it again."
## The pop-up's button that opens Friends for news that arrived elsewhere.
const FRIENDS_VIEW := "View"
# Short progress lines while a room tap waits for the request already out.
const HUB_OPENING_ROOM := "Opening room…"
const HUB_JOINING := "Joining…"
const ROOM_CHECKING := "Checking room…"
const HUB_OPENING := "Opening…"
# The room list's button for rooms past the first page.
const HUB_OLDER_ROOMS := "Show older rooms"
const HUB_OLDER_LOADING := "Loading older rooms…"
# A hub tap whose wait for the earlier request ran out.
const HUB_FRIENDS_WAIT_EXPIRED := "The last request is still running. Tap Friends again in a moment."
const HUB_JOIN_WAIT_EXPIRED := "The last request is still running. Tap Join again in a moment."
# The finished spirit waits while its friend's memory plays on. %s is the
# friend's nickname, or "a friend".
const MEMORY_WAIT_FOR := "Waiting for %s"
## The wait row over a replay (the Preview of your turn, a saved turn) with its Fast-forward and Skip to end.
const REPLAY_WATCHING := "Watching the replay"
# Empty lists: the title and line under each list's empty-state art.
const EMPTY_ROOMS_TITLE := "No rooms yet"
const EMPTY_ROOMS_TEXT := "Host a room and it waits here for your friend."
## Under the rooms art before the first room list has loaded.
const EMPTY_ROOMS_LOADING := "Loading your rooms…"
const EMPTY_COMPLETED_TITLE := "Nothing finished yet"
const EMPTY_COMPLETED_TEXT := "Rooms you finish together are kept here to watch again."
const EMPTY_FRIENDS_TITLE := "No friends yet"
const EMPTY_FRIENDS_TEXT := "Share your friend code and they show up here."
const EMPTY_REQUESTS_TITLE := "No requests"
const EMPTY_REQUESTS_TEXT := "When someone adds you, they show up here."
const EMPTY_SOLO_TITLE := "No replays yet"
const EMPTY_SOLO_TEXT := "Finish your first island to watch it back here."
const EMPTY_TOGETHER_TITLE := "No shared replays yet"
const EMPTY_TOGETHER_TEXT := "Finish a room with a friend, then tap Refresh."
# A solo turn waits for the player's own earlier memory.
const MEMORY_WAIT_SOLO := "Waiting for {other_name}"
const INVITE_SHARE_MESSAGE := "Play After You with me! My invite link: %s\nFriend code: %s"
const SHARE_CODE_FRIEND_NOT_ROOM := "That's a friend code. Add it in Friends."
const SHARE_CODE_ROOM_NOT_FRIEND := "That's a room code. Use it to join a room."
# Required update (presentation/update_gate_screen.gd). %s is the version needed.
const UPDATE_GATE_TITLE := "Time to update"
const UPDATE_GATE_BODY := "Playing with friends needs After You %s or newer. Solo chapters and your saved progress still work on this version."
const UPDATE_GATE_UPDATE := "Update"
const UPDATE_GATE_SOLO := "Play Solo"
const UPDATE_GATE_NOTICE := "Update After You to %s or newer to get shared replays."
const UPDATE_REQUIRED_ERROR := "Playing with friends needs a newer version of After You."
# Added to a failed turn send's error line (rooms_api.for_route).
const ROOM_TURN_KEPT := "Your rehearsal is still on this device."
# Host or join refused at the server's room limit (room_limit_reached).
const ROOM_LIMIT_REACHED := "You have reached the room limit. Close one of Your rooms that is still in play, then try again."
# A finished room's "..." menu on the hub's Completed tab, the Leave room
# confirm step, why a leave did not happen, and the Hidden rooms section.
# %s in the leave texts is the friend's nickname, or ROOM_FRIEND.
const ROOM_MENU := "More options"
const ROOM_HIDE := "Hide from my list"
const ROOM_HIDE_DETAIL := "Only on this phone. Show it again any time."
const ROOM_LEAVE := "Leave room"
const ROOM_LEAVE_DETAIL := "Deletes your photos and reactions here."
const ROOM_LEAVE_DETAIL_NO_PHOTOS := "Deletes your reactions here."
const ROOM_FRIEND := "Your friend"
const ROOM_LEAVE_TITLE := "Leave this room?"
const ROOM_LEAVE_SUBTITLE := "%s · %s"
const ROOM_LEAVE_BODY := "This deletes your photos and reactions in this room and takes it off your list for good. %s keeps the room and its replay, including your turns."
const ROOM_LEAVE_BODY_NO_PHOTOS := "This deletes your reactions in this room and takes it off your list for good. %s keeps the room and its replay, including your turns."
const ROOM_LEAVE_BODY_LAST := "%s has already left, so this deletes the room for good."
const ROOM_LEAVE_PHONE := "The replay saved on this phone stays."
const ROOM_HIDDEN_FOLD := "Hidden rooms · %d"
const ROOM_HIDDEN_LINE := "%s · hidden on this phone"
const ROOM_HIDDEN_ALONE := "Hidden on this phone"
const ROOM_SHOW_AGAIN := "Show again"
const ROOM_LEAVE_FAILED := "Couldn't leave the room. Check your connection and try again."
const ROOM_LEAVE_UNAVAILABLE := "Couldn't leave the room right now. Try again later."
const ROOM_LEAVE_IN_PLAY := "Your friend is playing this room again, so you can't leave it yet."
# Home: invite action, then the keepsake card: what the selected keepsake on the
# island still needs (presentation/keepsakes/keepsake_card.gd fills each %s with a
# chapter's title, a count or one of the keepsake's own words below) and the counts.
const HOME_INVITE := "Invite your friends"
const KEEPSAKE_NEXT := "Clear %s to earn it."
const KEEPSAKE_STARTED := "%d of %d stages done. Clear %s to earn it."
const KEEPSAKE_MIXED := "Every stage done. Clear them all solo or all with a friend."
const KEEPSAKE_FRIEND_PART := "Cleared. %d of %d stages done with a friend."
const KEEPSAKE_WANTS_TOGETHER := "Cleared. Play it with a friend for the %s."
const KEEPSAKE_WANTS_HARD := "Cleared. Hard next, for the %s."
const KEEPSAKE_WANTS_HARD_TOGETHER := "Cleared together. Hard next, for the %s."
const KEEPSAKE_WANTS_TOP := "Cleared on Hard. Play Hard with a friend for the %s."
const KEEPSAKE_DONE := "Cleared every way. Tap it to %s."
const KEEPSAKE_COUNT := "Keepsakes %d / %d"
const KEEPSAKE_UPGRADE_COUNT := "Upgrades %d / %d"
const KEEPSAKE_HARD_COUNT := "Hard %d / %d"
const KEEPSAKE_MARK_TOGETHER := "Cleared with a friend"
const KEEPSAKE_MARK_HARD := "Cleared on Hard"
const KEEPSAKE_MARK_TOP := "Cleared on Hard with a friend"
# Each keepsake's name, the action button's words for it in Explore, and the
# names of its together, Hard and Together Hard pieces (content/chapters/).
const KEEPSAKE_BELL_ARCH_NAME := "Bell Arch"
const KEEPSAKE_BELL_ARCH_ACTION := "Ring the bell"
const KEEPSAKE_BELL_ARCH_TOGETHER := "mint twin bell"
const KEEPSAKE_BELL_ARCH_HARD := "three small bells"
const KEEPSAKE_BELL_ARCH_TOP := "gold vines"
const KEEPSAKE_RELAY_MASTS_NAME := "Relay Masts"
const KEEPSAKE_RELAY_MASTS_ACTION := "Tug the rope"
const KEEPSAKE_RELAY_MASTS_TOGETHER := "mint mast"
const KEEPSAKE_RELAY_MASTS_HARD := "signal flags"
const KEEPSAKE_RELAY_MASTS_TOP := "gold lamps"
const KEEPSAKE_LIGHTHOUSE_NAME := "Lighthouse"
const KEEPSAKE_LIGHTHOUSE_ACTION := "Wake the lamp"
const KEEPSAKE_LIGHTHOUSE_HELD_ACTION := "Rest the lamp"
const KEEPSAKE_LIGHTHOUSE_TOGETHER := "mint boat"
const KEEPSAKE_LIGHTHOUSE_HARD := "gallery and bell"
const KEEPSAKE_LIGHTHOUSE_TOP := "gold weathervane"
const KEEPSAKE_GIANT_STEPS_NAME := "Giant Steps"
const KEEPSAKE_GIANT_STEPS_ACTION := "Climb the steps"
const KEEPSAKE_GIANT_STEPS_TOGETHER := "mint seesaw"
const KEEPSAKE_GIANT_STEPS_HARD := "slate tower"
const KEEPSAKE_GIANT_STEPS_TOP := "gold flag"
const KEEPSAKE_ROLLING_RAIL_NAME := "Rolling Rail"
const KEEPSAKE_ROLLING_RAIL_ACTION := "Ride the rail"
const KEEPSAKE_ROLLING_RAIL_TOGETHER := "mint cup"
const KEEPSAKE_ROLLING_RAIL_HARD := "loop"
const KEEPSAKE_ROLLING_RAIL_TOP := "gold wheelbarrow"
const KEEPSAKE_HOUSE_NAME := "Little House"
const KEEPSAKE_HOUSE_ACTION := "Open the door"
const KEEPSAKE_HOUSE_TOGETHER := "mint mailbox"
const KEEPSAKE_HOUSE_HARD := "cellar"
const KEEPSAKE_HOUSE_TOP := "gold chimney"
const KEEPSAKE_GLASSHOUSE_NAME := "In Your Eye"
const KEEPSAKE_GLASSHOUSE_ACTION := "Have a look"
const KEEPSAKE_GLASSHOUSE_TOGETHER := "second mirror"
const KEEPSAKE_GLASSHOUSE_HARD := "glass hatch"
const KEEPSAKE_GLASSHOUSE_TOP := "gold rays"
const KEEPSAKE_CROSSROADS_NAME := "Crossroads"
const KEEPSAKE_CROSSROADS_ACTION := "Spin the post"
const KEEPSAKE_CROSSROADS_TOGETHER := "mint lantern"
const KEEPSAKE_CROSSROADS_HARD := "third arm"
const KEEPSAKE_CROSSROADS_TOP := "gold bird"
const KEEPSAKE_WISHING_WELL_NAME := "Wishing Well"
const KEEPSAKE_WISHING_WELL_ACTION := "Toss a coin"
const KEEPSAKE_WISHING_WELL_TOGETHER := "mint bucket"
const KEEPSAKE_WISHING_WELL_HARD := "coil of rope"
const KEEPSAKE_WISHING_WELL_TOP := "gold star"
const KEEPSAKE_SLIPWAY_NAME := "Slipway"
const KEEPSAKE_SLIPWAY_ACTION := "Ride the boat"
const KEEPSAKE_SLIPWAY_TOGETHER := "mint boat"
const KEEPSAKE_SLIPWAY_HARD := "tall ramp"
const KEEPSAKE_SLIPWAY_TOP := "harbour lamps"
# What's new: the Home button and Settings row, the card's version line, its link
# to every release's notes, its close button, and the tip under the Home button
# after an update. Earlier versions opens the list of every version before this
# one; each row shows its version line and its date (day, short month, year), and
# the list's back arrow returns to the card. An early preview build has its own
# row: "Version 0.2.0 preview 9".
const WHATS_NEW := "What's new"
const WHATS_NEW_VERSION := "Version %s"
const WHATS_NEW_VERSION_PREVIEW := "Version %s preview %d"
const WHATS_NEW_SEE_ALL := "See all changes"
const WHATS_NEW_GOT_IT := "Got it"
const WHATS_NEW_TIP := "Version %s is here"
const WHATS_NEW_EARLIER := "Earlier versions"
const WHATS_NEW_EARLIER_TITLE := "Earlier versions"
const WHATS_NEW_DATE := "%d %s %d"
const WHATS_NEW_BACK := "Back to What's new"
# Home explore mode: walk a spirit around the islands, then go back.
const HOME_EXPLORE := "Explore"
const HOME_EXPLORE_BACK := "Back"
# Settings (presentation/settings_rows.gd): the header, each category's name and
# its one-line summary in the rail, and each row's short note under its label.
# The rows' own labels are the older Settings wording, kept as it was.
const SETTINGS_SAVED := "Changes save as you make them."
const SETTINGS_DONE := "Done"
const SETTINGS_WORDMARK := "After You"
const SETTINGS_ON := "On"
const SETTINGS_OFF := "Off"
## A summary that names its setting: "Notifications: Off".
const SETTINGS_SUMMARY_NAMED := "%s: %s"
const SETTINGS_EVERYDAY := "Everyday"
const SETTINGS_EVERYDAY_SUMMARY := "Sound, feel & pacing"
const SETTINGS_PLAY := "Play"
const SETTINGS_PLAY_SUMMARY := "Catches, controls & photos"
const SETTINGS_PLAY_SUMMARY_NO_PHOTOS := "Catches & controls"
const SETTINGS_GRAPHICS := "Graphics"
const SETTINGS_FRIENDS := "Friends & notifications"
const SETTINGS_NOTIFICATIONS := "Notifications"
const SETTINGS_ACCOUNT := "Account & recovery"
const SETTINGS_ACCOUNT_SUMMARY := "Codes, purchases & storage"
## The same summary in an iOS build that sells nothing (Purchases.paid_content_hidden).
const SETTINGS_ACCOUNT_SUMMARY_FREE := "Codes & storage"
const SETTINGS_ABOUT := "About"
const SETTINGS_ABOUT_SUMMARY := "Privacy, updates & licenses"
## Was "Gentle haptics" before 2026-10-18 (owner's rename).
const SETTINGS_HAPTICS := "Haptics"
const SETTINGS_HAPTICS_NOTE := "Little buzzes as you play."
const SETTINGS_SKIP_WAITS_NOTE := "Skip waiting after you finish your turn."
const SETTINGS_REDUCED_MOTION_NOTE := "Keep movement and transitions calm."
const SETTINGS_ASSISTANCE_NOTE := "Near misses still count."
const SETTINGS_PIP_CHATTER_NOTE := "The little things pips say while you play."
const SETTINGS_LEFT_HANDED_NOTE := "The stick moves to the right."
const SETTINGS_PHOTO_PROMPTS_NOTE := "A photo card opens after you send a turn."
const SETTINGS_LOOK := "Look"
const SETTINGS_LOOK_NOTE := "Pick one. Your phone keeps it for every level."
## The Look cards (services/graphics_policy.gd PRESETS), each with the line under its name
## and the label on its close-up picture.
const SETTINGS_LOOK_BATTERY := "Battery"
const SETTINGS_LOOK_BATTERY_NOTE := "30 fps and no soft shadows. Uses the least battery."
const SETTINGS_LOOK_BATTERY_ZOOM := "Shadows: none"
const SETTINGS_LOOK_BALANCED := "Balanced"
const SETTINGS_LOOK_BALANCED_NOTE := "60 fps with soft shadows and smooth edges. Fits most phones."
const SETTINGS_LOOK_BALANCED_ZOOM := "Shadows: soft"
const SETTINGS_LOOK_PRETTY := "Pretty"
const SETTINGS_LOOK_PRETTY_NOTE := "60 fps with soft shadows and smooth edges."
const SETTINGS_LOOK_PRETTY_ZOOM := "Edges: smooth (2x)"
const SETTINGS_LOOK_CUSTOM := "Custom"
const SETTINGS_LOOK_CUSTOM_NOTE := "Pick each one yourself."
const SETTINGS_LOOK_ZOOM_SUFFIX := "3x close-up"
const SETTINGS_LOOK_FOR_PHONE := "For this phone"
## Custom's knobs (services/graphics_policy.gd KNOB_IDS).
const SETTINGS_KNOB_FULL_SIZE := "Sharpest picture"
const SETTINGS_KNOB_EDGES := "Smooth edges"
const SETTINGS_KNOB_SHADOWS := "Soft shadows"
const SETTINGS_KNOB_BOUNCE := "Light in the shade"
const SETTINGS_KNOB_LAMPS := "Lamp glow"
const SETTINGS_KNOB_WATER := "Water sparkle"
const SETTINGS_KNOB_RINGS := "Water rings"
const SETTINGS_KNOB_FOG := "Fog swirls"
const SETTINGS_KNOB_TRAILS := "Speed trails"
const SETTINGS_KNOB_FOOTPRINTS := "Footprints"
const SETTINGS_KNOB_FIREFLIES := "Fireflies"
const SETTINGS_KNOB_ANIMALS := "Small animals"
const SETTINGS_KNOB_TUFTS := "Grass tufts"
const SETTINGS_KNOB_FAR_SKY := "Faraway sky"
const SETTINGS_GROUP_PICTURE := "Picture"
const SETTINGS_GROUP_LIGHT := "Light"
const SETTINGS_GROUP_WATER := "Water"
const SETTINGS_GROUP_MOVING := "Moving bits"
const SETTINGS_GROUP_SCENERY := "Scenery"
const SETTINGS_FRAME_RATE := "Frame rate"
const SETTINGS_FRAME_RATE_NOTE := "30 saves battery and keeps the phone cooler. Unlimited uses your screen's full refresh rate."
const SETTINGS_FPS_30 := "30 fps"
const SETTINGS_FPS_60 := "60 fps"
const SETTINGS_FPS_UNLIMITED := "Unlimited"
const SETTINGS_RESET_GRAPHICS := "Reset graphics"
const SETTINGS_RESET_GRAPHICS_CONFIRM := "Reset graphics to default?"
const SETTINGS_RESET := "Reset"
const SETTINGS_CANCEL := "Cancel"
const SETTINGS_ONLINE_STATUS_NOTE := "Friends and people you share a room with can see when you're here."
const SETTINGS_RECOVERY_DETAILS_NOTE := "Your identity and recovery code."
const SETTINGS_RECOVERY_DETAILS_HIDE := "Hide my recovery details"
const SETTINGS_HOSTING_ACCESS_NOTE := "Ask the server what you can host."
const SETTINGS_RESTORE_NOTE := "Bring back what you bought before."
const SETTINGS_TESTER_NOTE := "Keepsakes and Full Journey, for testing."
const SETTINGS_FULL_JOURNEY_NOTE := "The paid chapters and your subscription."
const SETTINGS_PHOTO_TRANSFER_NOTE := "Move your photos to another phone."
const SETTINGS_REPORTS_NOTE := "People you reported or blocked."
const SETTINGS_RECOVER_NOTE := "Use recovery details from another phone."
const SETTINGS_COMMUNITY_NOTE := "Community rules and privacy."
# The rows' labels: the older Settings, Notifications and Account wording, unchanged.
## The three volume sliders (the Music bus plays Home, level and record songs).
const SETTINGS_MUSIC_VOLUME := "Music volume"
## What a slider reads at 0.
const SETTINGS_LEVEL_OFF := "Off"
const SETTINGS_MUSIC_VOLUME_NOTE := "Home and level songs, and records."
const SETTINGS_SOUND_VOLUME := "Sound volume"
const SETTINGS_SOUND_VOLUME_NOTE := "Steps, puzzles and buttons."
const SETTINGS_AMBIENCE_VOLUME := "Background sounds"
const SETTINGS_AMBIENCE_VOLUME_NOTE := "Water, wind and birds."
const SETTINGS_SKIP_WAITS := "Always skip waits"
const SETTINGS_REDUCED_MOTION := "Reduce motion"
const SETTINGS_ASSISTANCE := "Forgiving catches"
const SETTINGS_PIP_CHATTER := "Pip chatter"
const SETTINGS_ASSISTANCE_CONFIRM_TITLE := "Turn on Forgiving catches?"
const SETTINGS_ASSISTANCE_CONFIRM_BODY := "Leaderboard times won't count while Forgiving catches is on."
const SETTINGS_ASSISTANCE_CONFIRM_ACCEPT := "Turn on"
const SETTINGS_ONLINE_STATUS := "Share online status"
## Leaderboards (presentation/leaderboard_screen.gd and the Friends setting).
const LEADERBOARDS := "Leaderboards"
const LEADERBOARD_FASTEST_PAIR := "Fastest pair"
const LEADERBOARD_ALL_TIME := "All time"
const LEADERBOARD_A_PAIR := "A pair"
const LEADERBOARD_NAMES := "%s and %s"
const LEADERBOARD_GOLD_LEAF := "Gold leaf"
const LEADERBOARD_YOUR_BEST := "Your best"
## Beside the time on a finished friend room's card when it beat the earlier best.
const FINISH_NEW_BEST := "New best"
## The lobby's time for the level so far, between turns.
const STAGE_SO_FAR := "So far %s"
## The kept stage's time on the card that follows it.
const STAGE_LAST := "Last stage %s"
const LEADERBOARD_BACK := "Back"
const LEADERBOARD_CHAPTERS := "Chapters"
## The board's column headings.
const LEADERBOARD_PLACE := "Place"
const LEADERBOARD_PAIR := "Pair"
const LEADERBOARD_TIME := "Time"
## The clock beside the place of a run of this player's that waits for its replay check (its accessible name).
const LEADERBOARD_WAITING_CHECK := "Waiting to be checked"
## The card beside the board while a run of this player's waits there for its replay check, and its time.
const LEADERBOARD_RUN_CHECKING := "Your time is being checked"
const LEADERBOARD_RUN_CHECKING_NOTE := "You and your friend see its place now. Others see it once the check passes."
const LEADERBOARD_SHARED_BOARD := "Normal runs and duel runs share this board."
const LEADERBOARD_EMPTY := "No times here yet. Finish this chapter together to set the first one."
const LEADERBOARD_NO_RUN := "Finish this chapter with a friend and your best time shows here."
const LEADERBOARD_LOADING := "Loading the board"
const LEADERBOARD_FAILED := "The board did not load. Try again in a moment."
const LEADERBOARD_RULES := "Runs played together count. Solo runs and runs with Forgiving catches on don't."
## Under "Your best" on the board: why it shows no place.
const LEADERBOARD_OWN_ASSISTED := "Forgiving catches was on for this time, so it can't rank."
const LEADERBOARD_OWN_NOT_LISTED := "This time didn't make the board."
## The leaderboard line on the end-of-run card (services/board_status.gd states).
const BOARD_LINE_OFF := "Leaderboards weren't open when this phone last checked, so this time may not be on the board."
const BOARD_LINE_ASSISTED := "This time can't go on the leaderboard because Forgiving catches was on. Both of you need it off for a time to count."
const BOARD_LINE_TURN_OFF := "Turn off Forgiving catches"
const BOARD_LINE_TURNED_OFF := "Forgiving catches is off now. Your next run together can count."
## "%s", "%s": the run's time and its place ("3rd").
const BOARD_LINE_RANKED := "Your time %s is %s on the leaderboard."
const BOARD_LINE_NOT_LISTED := "Your time %s didn't make the leaderboard."
## While the server posts only runs whose players both sign in to Play Games or Game Center
## (backend leaderboards/platform-rule.ts). "%s": "Play Games" or "Game Center".
const BOARD_LINE_PLATFORM_YOU := "Sign in to %s to post your time."
const BOARD_LINE_PLATFORM_PARTNER := "Your friend needs to sign in to Play Games or Game Center to post this time."
const BOARD_LINE_SIGN_IN := "Sign in"
## Under "Your best" on the board for the same case ("%s" as above).
const LEADERBOARD_OWN_PLATFORM_YOU := "Sign in to %s to post your times."
## Signed in already, so no sign-in ask: the time posts again once this phone's link to the server is made.
const LEADERBOARD_OWN_PLATFORM_LINKING := "Your %s account is signed in. Your times post once it is linked to this game."
const LEADERBOARD_OWN_PLATFORM_PARTNER := "This time posts once your friend signs in to Play Games or Game Center."
## A note on Home while a run of this player's waits for its check ("%s": its time).
const BOARD_HOME_CHECKING := "Your time %s is being checked for the leaderboard."
const LEADERBOARD_REPORT := "Report"
const LEADERBOARD_REPORT_TITLE := "Report this time"
const LEADERBOARD_REPORT_BODY := "Tell us this time looks unfair. Someone will look at the run."
const LEADERBOARD_REPORT_SEND := "Send report"
const LEADERBOARD_REPORT_CANCEL := "Keep it"
const LEADERBOARD_REPORTED := "Thanks. Someone will look at that run."
const LEADERBOARD_REPORT_FAILED := "The report did not send. Try again in a moment."
## A top 10 run's replay (leaderboard_rows.gd Watch, shared_replay_view.gd in its leaderboard mode).
const LEADERBOARD_WATCH := "Watch"
const LEADERBOARD_PLAYER_VIEW := "See this player"
const LEADERBOARD_WATCH_LOADING := "Loading the run"
const LEADERBOARD_REPLAY_FAILED := "This run did not load. Try again in a moment."
const LEADERBOARD_REPLAY_TITLE := "Leaderboard run"
const LEADERBOARD_REPLAY_MESSAGE := "Both turns, played back as they were recorded."
const LEADERBOARD_REPLAY_PAUSED := "Paused"
const LEADERBOARD_REPLAY_PAUSED_BODY := "Watching a run never changes the board."
const LEADERBOARD_REPLAY_DONE := "That was the whole run"
const LEADERBOARD_REPLAY_DONE_BODY := "Watch it again, or go back to the board."
## A confirmed top 10 place (presentation/leaderboard_celebration.gd).
const LEADERBOARD_TOP_TEN_TITLE := "Made the top 10"
## "3rd place": a place from LEADERBOARD_ORDINALS.
const LEADERBOARD_PLACE_TITLE := "%s place"
const LEADERBOARD_ORDINALS: Array[String] = ["1st", "2nd", "3rd", "4th", "5th", "6th", "7th", "8th", "9th", "10th"]
const LEADERBOARD_GOLD_LEAVES := "Gold leaves for both of you"
const LEADERBOARD_VIEW_BOARD := "View board"
const LEADERBOARD_REPLAY_UNAVAILABLE := "This run can't play"
const LEADERBOARD_REPLAY_UNVERIFIED := "This run could not be checked on this phone, so it won't play."
const LEADERBOARD_REPLAY_ACCOUNT_CHANGED := "Your account changed. Go back to the board to watch again."

## Duels (presentation/duels/). New player text for the owner's text pass.
const HOME_DUELS := "Duels"
const DUELS_TITLE := "Duels"
const DUELS_START := "Start a duel"
const DUELS_YOUR_PARTY := "Your party"
const DUELS_PARTY := "Party"
const DUELS_OPEN := "Open duels"
const DUELS_RACE_RECORDED := "Race a recorded run"
const DUELS_RACE_RECORDED_NOTE := "Pick a time on the leaderboard."
## The empty Open duels column's line, under its letter (empty_state.gd open_a).
const DUELS_NO_OPEN := "Your friends' challenges arrive here."
const DUELS_NO_DUELS := "Your duels show here once one starts."
const DUELS_NO_GOING_TITLE := "No ongoing duels"
const DUELS_NO_FINISHED_TITLE := "Nothing finished yet"
const DUELS_LOADING := "Loading your duels"
const DUELS_FAILED := "Your duels did not load. Try again in a moment."
const DUELS_NO_PARTY := "Pick a friend to duel with. Pairs play every duel together."
const DUELS_PARTY_INVITED := "%s asked you to duel together."
const DUELS_PARTY_WAITING := "Waiting for %s to say yes."
const DUELS_BOOST := "+%d%% Pollen"
const DUELS_BOOST_NOTE := "For both of you in this party."
const DUELS_ACCEPT := "Accept"
const DUELS_NOT_NOW := "Not now"
const DUELS_PLAY := "Play"
const DUELS_OPEN_DUEL := "Open"
const DUELS_SEE_RESULT := "See result"
const DUELS_WAITING_ANSWER := "Waiting for an answer"
## The Your duels tabs, each with how many tiles it holds, and the Finished tab's challenges that never started.
const DUELS_GOING := "Ongoing  %d"
const DUELS_FINISHED := "Finished  %d"
const DUELS_NO_FINISHED := "Finished duels show here for a week."
const DUELS_NOT_PLAYED := "Not played"
const DUELS_NOT_PLAYED_SAID := "Said not now"
const DUELS_NOT_PLAYED_YOU_SAID := "You said not now"
const DUELS_NOT_PLAYED_NO_ANSWER := "No answer in a week"
const DUELS_NOT_PLAYED_YOU_TOOK := "You took it back"
const DUELS_NOT_PLAYED_TAKEN := "Taken back"
const DUELS_NOT_PLAYED_SPLIT := "A pair split up"
## The limit lines take the number the lobby read reports (services/duels_client.gd limit()).
const DUELS_LIMIT := "Your party has %d ongoing duels, or started a lot lately. Finish one or wait a few days."
const DUELS_ACTION_FAILED := "That did not go through. Try again in a moment."
const DUELS_ALREADY_OPEN := "You already have a duel with them on this chapter."
const DUELS_CHAPTER_CLOSED := "You both need this chapter open to duel on it."
## The party page.
const DUELS_PARTY_TITLE := "Party"
const DUELS_PARTY_SUBTITLE := "Duels are played in pairs."
const DUELS_PARTY_COUNT := "%d of 2"
const DUELS_PARTY_EMPTY_SLOT := "A friend"
const DUELS_PARTY_BOOST_EXPLAIN := "Each Full Journey member adds 10% Pollen for both of you."
const DUELS_PARTY_INVITE := "Invite a friend"
const DUELS_PARTY_FRIENDS_ONLY := "Only your friends can join your party."
const DUELS_PARTY_ASK := "Ask"
## Shown for any invite or Say yes while the party already has two (the server's party_full says the same).
const DUELS_PARTY_FULL := "Your party is full. Leave it to invite someone else."
const DUELS_PARTY_ASKED := "Asked"
const DUELS_PARTY_SAY_YES := "Say yes"
## Home's card for a friend's invite (presentation/redo_home_card.gd), whose title is DUELS_PARTY_INVITED without its full stop.
const DUELS_PARTY_SEE_INVITE := "See invite"
const DUELS_PARTY_LEAVE := "Leave party"
const DUELS_PARTY_NO_FRIENDS := "Add a friend first. Friends you add show here."
## Starting a duel.
const DUELS_PICK_PAIR := "Pick a pair"
const DUELS_PICK_CHAPTER := "Pick a chapter"
const DUELS_FRIEND_NO_PARTNER := "That friend isn't in a duel pair yet."
const DUELS_SEND := "Send challenge"
const DUELS_SENT := "Challenge sent."
## Racing a recording.
const DUELS_GHOST_TITLE := "Race a recorded run"
const DUELS_GHOST_SUBTITLE := "Beat the time with your friend."
const DUELS_GHOST_DEVELOPERS := "Our run"
## A chapter's leaderboard button, and the same button greyed while its board has no times.
const RACE_PICK_TOP := "Top 10"
const RACE_PICK_NO_TIMES := "No times yet"
## The race picker: its line with your partner's name, a row's Race, a run
## still waiting for its check, and a run that left the board before the tap.
const RACE_PICK_WITH := "Pick a run to race with %s."
const RACE_PICK_RACE := "Race"
const RACE_PICK_WAITING := "Being checked"
const RACE_PICK_LEFT := "That time left the top 10. Pick another."
## The race ghost: its name when the raced pair hides theirs, and its Settings tile.
const RACE_GHOST_RECORDED := "Recorded run"
const SETTINGS_RACE_GHOST := "Race ghost"
const SETTINGS_RACE_GHOST_NOTE := "Show the run you race as a see-through pip."
## The duel page.
const DUEL_IN_PROGRESS := "Duel in progress."
const DUEL_STEPS := "%d of %d steps"
const DUEL_TIME_SO_FAR := "Time so far"
## Under a lane that shows its time after as many steps as the other pair has played (services/duel_model.gd lane).
const DUEL_TIME_AFTER_ONE := "Time after 1 step"
const DUEL_TIME_AFTER := "Time after %d steps"
const DUEL_PLAY_TURN := "Play your turn"
const DUEL_VIEW_TURNS := "View turns"
const DUEL_YOUR_TURN_TITLE := "Your turn"
const DUEL_PARTNER_LEFT_PATH := "%s has left a path for you."
const DUEL_FIRST_TURN := "Open the room and play the first turn."
const DUEL_WAITING_TITLE := "%s's turn"
const DUEL_WAITING_BODY := "We'll let you know when it's yours."
## The time left tag on every open duel (services/duel_model.gd time_left_text).
const DUEL_TIME_LEFT_WEEK := "1 week"
const DUEL_TIME_LEFT_WEEKS := "%d weeks"
const DUEL_TIME_LEFT_DAY := "1 day"
const DUEL_TIME_LEFT_DAYS := "%d days"
const DUEL_TIME_LEFT_HOUR := "1 hour"
const DUEL_TIME_LEFT_HOURS := "%d hours"
## Give up: one pip's give up ends the duel for the pair at once (backend duels/model.ts giveUp).
const GIVE_UP := "Give up"
const GIVE_UP_TITLE := "Give up this duel?"
const GIVE_UP_TITLE_RACE := "Give up this race?"
const GIVE_UP_BODY := "Your pair gives up for good. Then %s win."
const GIVE_UP_BODY_PAIR := "Your pair gives up for good. Then the other pair wins."
const GIVE_UP_BODY_RACE := "The race ends with no result."
const GIVE_UP_KEEP := "Keep playing"
## The last player in a public duel, who never entered it, withdraws it.
const GIVE_UP_SPOT_BODY := "Your spot is given back."
## Your teammate gave up: the notice (in-app and as a notification) and the finished card's line.
const DUEL_PARTNER_GAVE_UP := "%s gave up this duel."
const DUEL_PARTNER_GAVE_UP_THEM := "Your teammate gave up this duel."
## Too many leaves lately, duels given up and public rooms closed together (backend public-match-rules.ts max_leaves):
## starting a duel or joining either queue waits.
const GIVE_UP_CAPPED := "You've left a few games today. Try again later."
## Names, turns and results.
const DUEL_YOU := "You"
const DUEL_PAIR := "%s + %s"
const DUEL_PARTNER := "your friend"
const DUEL_PARTNER_OF := "%s's friend"
const DUEL_THEIR_PAIR := "Their pair"
const DUEL_GHOST_PAIR := "Recorded run"
const DUEL_RECORDED := "Recorded"
const DUEL_YOUR_TURN := "Your turn"
const DUEL_THEIR_TURN := "%s's turn"
const DUEL_WAITING_FOR := "Waiting for %s"
const DUEL_NOT_STARTED := "Not started"
const DUEL_FINISHED := "Finished"
const DUEL_GAVE_UP := "Gave up"
const DUEL_AHEAD := "Ahead by %s after stage %d"
const DUEL_BEHIND := "Behind by %s after stage %d"
const DUEL_WON := "You and %s won"
const DUEL_THEY_WON := "%s won"
const DUEL_DRAW := "A draw"
const DUEL_BEAT_GHOST := "You beat the recorded run"
const DUEL_GHOST_FASTER := "The recorded run was faster"
const DUEL_NO_RESULT := "No result"
const DUEL_CHECKING_TITLE := "Checking both runs"
const DUEL_CHECKING_LINE := "The result shows once both runs are checked."
## A ghost race run faster than Our run waits for its check.
const DUEL_CHECKING_RUN_TITLE := "Checking your run"
const DUEL_CHECKING_RUN_LINE := "The result shows once your run is checked."
const DUEL_WINNER := "Winner"
const DUEL_FASTER := "Finished %s faster."
const DUEL_SLOWER := "Finished %s behind."
const DUEL_MARGIN_SECONDS := "%d seconds"
const DUEL_MARGIN_ONE := "1 second"
const DUEL_MARGIN_HUNDREDTHS := "%.2f seconds"
const DUEL_SAME_TIME := "Both pairs finished in the same time."
## A pair gave up: the winners name them, else the other pair.
const DUEL_RESULT_THEY_GAVE_UP := "%s gave up."
const DUEL_RESULT_OTHER_GAVE_UP := "The other pair gave up."
## Your own pair gave up: a friend duel, or a race against a recorded run.
const DUEL_RESULT_GAVE_UP := "Your pair gave up."
const DUEL_RESULT_GAVE_UP_RACE := "You gave up the race."
const DUEL_RESULT_CHECK := "One run did not pass its check."
const DUEL_RESULT_STALLED := "Nobody played for a while, so the duel ended."
const DUEL_RESULT_NONE := "This duel ended without a result."
const DUEL_POLLEN_EARNED := "Pollen earned"
const DUEL_PAY_TURNS := "From this duel"
## The duel premium, with its percent as every Pollen row shows one (pollen_breakdown.gd).
const DUEL_PAY_PREMIUM := "Duel bonus (%d%%)"
const DUEL_PAY_WIN := "Win bonus"
const DUEL_PAY_WIN_CAP := "Win bonus (3 a week, used up)"
const DUEL_PAY_WIN_SAME := "Win bonus (once a week per pair)"
## Stage pay's taper (backend duel-pay.ts repeat_pair): a repeat win over the same pair that week pays less. Waiting for the owner's approval.
const DUEL_PAY_WIN_SMALLER := "Smaller win bonus (you beat this pair this week already)"
## The one time bonus for a pair's first win over Our run on a chapter.
const DUEL_PAY_GHOST_FIRST := "First time beating Our run"
const DUEL_PAY_TOTAL := "Total"
const DUEL_WATCH := "Watch replay"
## The other pair's run after a friend duel (services/duel_their_run.gd).
const DUEL_WATCH_THEIRS := "Watch their run"
const DUEL_THEIRS_LOADING := "Loading their run"
const DUEL_THEIRS_GONE := "Their run is no longer kept."
const DUEL_THEIRS_FAILED := "Their run did not load. Try again in a moment."
const DUEL_BACK_TO_DUELS := "Back to duels"
const DUEL_TAG := "Duel"
const PUBLIC_A_PLAYER := "A player"
const PUBLIC_FIRST_TITLE := "Play with players you don't know?"
const PUBLIC_FIRST_LINE := "Public duels pair you with players you don't know."
const PUBLIC_FIRST_FACES := "Quick lines and faces."
## The same line once the server has typed chat on (RoomsApi.typed_chat_supported).
const PUBLIC_FIRST_FACES_TYPED := "Quick lines and faces. Players 13 and over can also type, with no links or contact info."
const PUBLIC_FIRST_REPORT := "Report or block anyone, any time, from their name."
const PUBLIC_TURN_ON := "Turn on"
## The first-time card's go button while the switch is on (public duels are on by default): the rules come next.
const PUBLIC_FIRST_CONTINUE := "Continue"
const PUBLIC_TAG := "PUBLIC"
## The player beside you in a public duel, when no name shows (DUEL_PARTNER is a friend).
const PUBLIC_DUEL_PARTNER := "your partner"
const PUBLIC_WAITING_THEM := "Waiting for them"
const PUBLIC_EITHER_FIRST := "You or %s can go first."
## The duel extra a public duel holds until it ends (backend pollen/duel-pay.ts), beside its turn card.
const PUBLIC_HELD_LINE := "Duel bonus +%s, paid when the duel ends"
const PUBLIC_CARD_PARTNER := "Your partner in this duel. Not a friend."
const PUBLIC_CARD_OTHER := "On the other pair. Not a friend."
const PUBLIC_REPORT := "Report"
const PUBLIC_BLOCK := "Block"
const PUBLIC_ADD_FRIEND := "Add friend"
const PUBLIC_FRIEND_SENT := "Friend request sent. You'll see their name if they say yes."
const PUBLIC_BLOCK_PARTNER := "%s is your partner, so you leave this duel."
const PUBLIC_BLOCK_PAID := "The duel bonus your turns earned is still paid."
const PUBLIC_BLOCKED := "Blocked. You won't be put in a duel together again."
const PUBLIC_REPORTED := "Thanks. We'll look at your report."
const PUBLIC_REPORT_TITLE := "Report %s?"
const REPORT_POPUP_UNNAMED := "Report this player?"
const REPORT_POPUP_SEND := "Send report"
const PUBLIC_PAUSED := "You're paused from public games for now. Games with friends still work."
const REPORT_WARNING_TITLE := "A warning"
const REPORT_WARNING_BODY := "A few players reported you in public games. If it happens again, you'll be paused from public games for 3 days."
const REPORT_WARNING_OK := "OK"
const PUBLIC_PARTNER_OFF := "%s has public duels off."
const PUBLIC_PARTNER_RULES := "%s needs to accept the community rules first."
const PUBLIC_GONE := "That duel is no longer open."
const PUBLIC_RULES_FIRST := "Accept the community rules first."
const PUBLIC_RULES_READ := "Read the rules"
const PUBLIC_ACCEPT_JOIN := "Accept and join"
## The community rules card (presentation/kit/rules_card.gd): the four rules, one per line.
const RULES_KIND := "Be kind. No rude, mean or scary names, and no bullying."
const RULES_PRIVATE := "Keep private things private. Don't put anyone's real name, address or phone number in your name."
const RULES_FACES := "In public duels, use the faces to cheer people on, never to pile on."
const RULES_REPORT := "Only use Report when something is really wrong."
const RULES_CHECKING := "Checking…"
const PUBLIC_TURN_ON_FIRST := "Turn on public duels first."
const PUBLIC_RESULT_NOBODY := "Nobody joined in time, so nobody lost."
const PUBLIC_DUEL_BONUS := "Duel bonus"
const PUBLIC_HELD_LEFT := "No duel bonus: your pair gave up"
const PUBLIC_HELD_STOPPED := "No duel bonus: your side stopped playing"
const PUBLIC_HELD_NOBODY := "No duel bonus: nobody joined"
const PUBLIC_HELD_NOT_PAID := "No duel bonus this time"
## A public duel win past two over the same pair that week, which counts toward no Fruits goal (services/duel_model.gd goal_line).
const PUBLIC_WIN_NOT_COUNTED := "You've beaten this pair twice this week already, so this win doesn't count toward your goals."
const PUBLIC_BLOCKED_PLAYER := "A player from a public duel"
const PUBLIC_UNBLOCK := "Unblock %s"
const SETTINGS_PUBLIC_DUELS := "Public duels"
const SETTINGS_PUBLIC_DUELS_NOTE := "Join duels with players you don't know. They see the reactions you send and nothing else."
const SETTINGS_TURN_OFF := "Turn notifications off"
const SETTINGS_RECOVERY_DETAILS := "Show my recovery details"
const SETTINGS_HOSTING_ACCESS := "Check hosting access"
const SETTINGS_HOSTING_CHECKING := "Checking hosting access…"
const SETTINGS_RESTORE := "Restore purchases"
const SETTINGS_TESTER := "Tester switches"
const SETTINGS_FULL_JOURNEY := "Full Journey"
const SETTINGS_PHOTO_TRANSFER := "Photo transfer"
## Photos switch and the Report tag on a friend's photo. Draft player text: the owner approves it before photos come back on.
const SETTINGS_PHOTOS := "Photos"
const SETTINGS_PHOTOS_NOTE := "Share photos with friends. Off until you turn it on, and you both need it on."
const PHOTO_REPORT_TAG := "Report"
const SETTINGS_REPORTS := "Reports & blocked players"
const SETTINGS_RECOVER := "Recover a previous identity"
const SETTINGS_DELETE_IDENTITY := "Delete online identity…"
const SETTINGS_FINISH_RECOVERY := "Finish identity recovery"
const SETTINGS_CLOSE_APP := "Close After You"
const SETTINGS_CREATE_IDENTITY := "Create online identity"
const SETTINGS_CHECK_IDENTITY := "Check saved identity"
const SETTINGS_RETRY_CLEANUP := "Retry device cleanup"
const SETTINGS_COMMUNITY := "Community & privacy"
const SETTINGS_LICENSES := "Licenses"
# Play Games (Android) and Game Center (iOS): Settings > Account row and its detail
# (presentation/platform_games_flow.gd, services/platform_games/platform_games.gd).
const PLATFORM_GAMES_PLAY_GAMES := "Play Games"
const PLATFORM_GAMES_GAME_CENTER := "Game Center"
## The leaderboard screen's button to the chapter's Play Games board (presentation/platform_board_button.gd): Google's name for it in game text.
const PLATFORM_BOARD_PLAY_GAMES := "Google Play Games"
## The saved games slot's description in the platform's own list.
const PLATFORM_GAMES_SAVE_DESCRIPTION := "After You progress"
const PLATFORM_GAMES_UNAVAILABLE := "Not available on this phone."
const PLATFORM_GAMES_CHECKING := "Checking…"
const PLATFORM_GAMES_SIGNED_OUT := "Not signed in."
const PLATFORM_GAMES_SIGN_IN_TIMEOUT := "Sign in took too long. Tap Sign in to try again."
const PLATFORM_GAMES_SIGN_IN_FAILED := "Sign in didn't work. Tap Sign in to try again."
const PLATFORM_GAMES_SIGNED_IN := "Signed in."
const PLATFORM_GAMES_OFFLINE := "Offline. Trying again later…"
const PLATFORM_GAMES_RESTORE_INCOMPLETE := "Some of your backup could not be saved on this phone. Free up some space and it will try again."
const PLATFORM_GAMES_TRY_LATER := "Couldn't connect. Trying again later…"
## A link the server turned down for good (the sign in or recovery code was not accepted): trying later won't change it.
const PLATFORM_GAMES_LINK_REFUSED := "That sign in wasn't accepted. Sign out of the games account, sign back in, then try again."
const PLATFORM_GAMES_LINKED := "Linked to your friend code."
const PLATFORM_GAMES_CONFLICT := "Linked to another friend code. Choose one to keep."
const PLATFORM_GAMES_OTHER_ACCOUNT := "Your friend code is linked to a different account."
## A toast; %s is "Play Games" or "Game Center".
const PLATFORM_GAMES_CONFLICT_NOTICE := "Your %s account has another friend code. Choose one in Settings."
## A toast; %s is "Play Games" or "Game Center". A deletion waits on another account's saved games.
const PLATFORM_GAMES_ERASE_OTHER_ACCOUNT := "Saved games of a deleted friend code wait on a different %s account. Nothing was removed from this one."
## A toast: the account changed while a restore was on its way.
const PLATFORM_GAMES_RESTORE_OTHER_ACCOUNT := "The games account changed, so nothing was restored. Try again."
const PLATFORM_GAMES_RESTORED := "Your friend code is back."
## The one-tap question on a phone with no friend code, and in Settings later.
const PLATFORM_GAMES_OFFER_TITLE := "Use your friend code from your other phone?"
const PLATFORM_GAMES_USE_IT := "Use it"
const PLATFORM_GAMES_NOT_NOW := "Not now"
const PLATFORM_GAMES_OFFER_NOTE := "This account has a friend code from another phone."
## Once, when newer replays no longer fit a backup (services/backup_limit.gd); again only when more stop fitting.
const BACKUP_FULL_BODY := "Some level progress and replays are not backed up because storage is full."
const BACKUP_FULL_VIEW := "View"
## A Settings button: link this phone's friend code to the signed-in account again.
const PLATFORM_GAMES_LINK := "Link"
## A toast: the friend code was unlinked or deleted on the other phone before Use it.
const PLATFORM_GAMES_NO_LINK := "There's no friend code to bring back now."
const PLATFORM_GAMES_SIGN_IN := "Sign in"
const PLATFORM_GAMES_SIGN_IN_NOTE := "Sign in to bring your friend code and progress to a new phone."
const PLATFORM_GAMES_CHOOSE_TITLE := "Which friend code should stay?"
const PLATFORM_GAMES_CHOOSE_BODY := "This phone has one friend code and your account is linked to another."
const PLATFORM_GAMES_KEEP_THIS := "Keep this phone's"
const PLATFORM_GAMES_USE_LINKED_NOTE := "Before you switch, copy this phone's recovery details. They're the only way back to this friend code."
const PLATFORM_GAMES_COPY_RECOVERY := "Copy recovery details"
const PLATFORM_GAMES_USE_LINKED := "Use the linked one"
const PLATFORM_GAMES_OTHER_NOTE := "Use this account here instead? The other account stops opening this friend code."
const PLATFORM_GAMES_USE_HERE := "Use this account here"
const PLATFORM_GAMES_UNLINK_NOTE := "Your friend code and progress come back when you sign in on a new phone."
const PLATFORM_GAMES_UNLINK := "Unlink"
const PLATFORM_GAMES_TRY_AGAIN := "Try again"
## An online tap after "Not now" on a phone whose account has a friend code (%s: Play Games or Game Center).
const PLATFORM_GAMES_BRING_BACK_FIRST := "Bring back your friend code from %s to play online."
const PLATFORM_GAMES_BACK := "Back"
## An online tap while the server requires a platform account and the player is not signed in (%s: Play Games or Game Center).
const PLATFORM_GAMES_SIGN_IN_TITLE := "Sign in to play online"
const PLATFORM_GAMES_SIGN_IN_BODY := "Online play needs your %s account. Solo play works without it."
## The GitHub APK, which cannot sign in to Play Games, while online play needs it.
## A write the server refused for want of a platform account (backend platform-gate.ts).
const PLATFORM_GAMES_REQUIRED := "Sign in to Play Games to play online."
const PLATFORM_GAMES_REQUIRED_IOS := "Sign in to Game Center to play online."
const PLATFORM_GAMES_STORE_ONLINE := "Get After You from Google Play to play online. Solo play works here."
const PLATFORM_GAMES_STORE_ONLINE_ANY := "Get After You from Google Play or the App Store to play online. Solo play works here."
## The card for a tap on a greyed online button in the GitHub APK (platform_games_flow.gd _store_card).
const PLATFORM_GAMES_STORE_TITLE := "Online play is on Google Play"
const PLATFORM_GAMES_STORE_OK := "OK"
const PLATFORM_GAMES_KEEP_THIS_TITLE := "Keep this phone's friend code?"
## %s: Play Games or Game Center.
const PLATFORM_GAMES_KEEP_THIS_WARNING := "%s then opens this one. The other friend code, with its Pollen, Fruits and friends, comes back only with its own recovery code."
# Optional turn photo card (the polaroid). The camera, the photo and sending it to the turn.
const PHOTO_ASK_TITLE := "Add a photo to this turn?"
const PHOTO_ASK_LINE := "Your friend sees it above your " + CREATURE + " when they watch the replay."
const PHOTO_READY_TITLE := "That one is a keeper"
const PHOTO_READY_LINE := "It goes with your turn when you send it."
const PHOTO_RECOVERED_TITLE := "Your photo is still here"
const PHOTO_RECOVERED_LINE := "After You closed while the camera was open. Your turn is saved, so you can send the photo with it now."
const PHOTO_MISSING_TITLE := "Your photo didn't come back"
const PHOTO_MISSING_LINE := "After You closed while the camera was open. Your turn is saved. Want to take the photo again?"
const PHOTO_SENT_TITLE := "Photo sent"
const PHOTO_SENT_LINE := "Your friend sees it above your " + CREATURE + " when they watch the replay."
const PHOTO_PENDING_TITLE := "Photo not confirmed yet"
const PHOTO_PENDING_LINE := "Your turn is saved. Check whether the photo reached your friend."
const PHOTO_SAVED_TITLE := "Your turn is saved"
const PHOTO_PROBLEM_LINE := "The photo could not be added this time."
const PHOTO_UPLOADS_OFF := "Sending photos is off for now. You can still see or remove photos you sent."
const PHOTO_PREPARING_LINE := "Getting the photo card ready."
const PHOTO_FINDING_TITLE := "Finding your photo"
const PHOTO_STAYS_LINE := "It stays on this phone until you tap Send with turn."
const PHOTO_CAMERA_TITLE := "Opening the camera"
const PHOTO_KEEPING_TITLE := "Getting your photo ready"
const PHOTO_RULES_TITLE := "Checking photo rules…"
const PHOTO_SENDING_TITLE := "Sending your photo…"
const PHOTO_CHECKING_TITLE := "Checking your photo…"
const PHOTO_REMOVING_TITLE := "Removing the photo…"
const PHOTO_TURN_KEPT_LINE := "Your turn is already saved."
const PHOTO_REMOVE_TITLE := "Remove this photo?"
const PHOTO_REMOVE_LINE := "Your turn and replay stay as they are."
const PHOTO_REMOVED := "Photo removed."
const PHOTO_TAKE := "Take photo"
const PHOTO_SKIP := "Skip"
const PHOTO_SEND := "Send with turn"
const PHOTO_RETAKE := "Take another photo"
const PHOTO_NOT_NOW := "Not now"
const PHOTO_DONE := "Done"
const PHOTO_CHECK := "Check photo"
const PHOTO_DISCARD_REQUEST := "Discard photo request"
const PHOTO_REMOVE := "Remove photo"
const PHOTO_KEEP := "Keep photo"
const PHOTO_TRY_AGAIN := "Try again"
const PHOTO_KEEP_PLAYING := "Keep playing"
const PHOTO_ASK_TOGGLE := "Ask after each turn"
# Home, after After You closed while the camera was open.
const PHOTO_RESUME_TITLE := "Your photo is waiting"
const PHOTO_RESUME_BODY := "After You closed while the camera was open. Open the room to send the photo with your turn."
const PHOTO_RESUME_MISSING_BODY := "After You closed while the camera was open. Open the room to take the photo again."
const PHOTO_RESUME_OPEN := "Open room"
## The way to report or block a room partner: the pause cards' flag and a card's Report or block row.
const REPORT_OR_BLOCK := "Report or block player"
## The two icon buttons beside the partner's name on the room panel (their tooltips and names).
const ROOM_REPORT := "Report player"
const ROOM_BLOCK := "Block player"
# A friend's redo request in Together rooms (presentation/redo_flow.gd,
# presentation/redo_home_card.gd). %s is the friend's name.
const REDO_ASK := "Ask for a redo"
const REDO_ASKED := "Asked %s"
const REDO_KEPT := "%s kept their turn"
const REDO_NUDGE_TITLE := "Tricky turn?"
const REDO_NUDGE_TRIES := "%d tries"
const REDO_NUDGE_MINUTES := "5 minutes"
const REDO_NUDGE_LINE := "%s can play their turn again."
const REDO_KEEP_TRYING := "Keep trying"
const REDO_ASKED_FOR := "%s asked for a redo"
const REDO_FIRST_TURN := "Your first turn"
const REDO_NOT_NOW := "Not now"
const REDO_PLAY_AGAIN := "Play last turn again"
const REDO_KEEP := "Keep it as it is"
const REDO_RETRY := "Retry request"
## The saved redo request's way out (redo_screen.gd): it goes, and the room is as the server holds it.
const REDO_CANCEL_SAVED := "Cancel request"
## The asker's pop-ups when the friend answers (redo_flow.gd answered): %s is the friend's name.
const REDO_YES_TITLE := "%s is playing their turn again"
const REDO_YES_LINE := "Your turn comes back after theirs."
const REDO_NO_LINE := "Keep going with yours."
const REDO_ANSWER_OK := "OK"
## The same news as a pop-up toast anywhere else in the app (notification_flow.gd).
const REDO_YES_TOAST := "%s said yes to your redo"
const REDO_NO_TOAST := "%s kept their turn"
## The rooms page's note for a room whose redo request never settled: a note, never a lock (room_hub_screen.gd).
const REDO_HELD_NOTE := "Your redo request in %s is still sending. Open it to retry or cancel."
const REDO_HELD_OPEN := "Open room"
## In-game notices (services/in_game_notices.gd): the shared toast for a friend's turn, a friend request and several at once.
const YOUR_TURN_TOAST := "Your friend played. It's your turn."
const YOUR_TURN_MANY := "Your friends played. It's your turn in %d rooms."
const YOUR_TURN_OPEN := "Open"
const YOUR_TURN_DISMISS := "Dismiss"
const NOTICES_MANY := "%d new things are waiting for you."
const FRIEND_WANTS_TOAST := "%s wants to be friends"
const FRIEND_REQUESTS_MANY := "%d people want to be friends"
const FRIEND_REQUEST_SOME := "Someone wants to be friends"
const REDO_AGAIN_NOTE := "Your turn again"
const REDO_ALERTS_TITLE := "Tell you when a friend asks for a redo?"
const REDO_ALERTS_YES := "Tell me"
# Friend and duel alerts (services/turn_notifications.gd social kinds, presentation/notification_flow.gd). The pop-up lines are the
# words of the phone alerts. The question comes once, after the first friend room turn or the first friend added.
const PUSH_ASK_TITLE := "Want a nudge when a friend plays, asks you something or a duel ends?"
const PUSH_ASK_YES := "Yes, nudge me"
const PUSH_TOASTS := {"friend_request": "New friend request", "friend_accepted": "Your friend request was accepted", "duel_invite": "A friend asked you to team up", "duel_result": "Your duel result is ready"}
# Start over in Together rooms (presentation/redo_flow.gd): one asks, the friend
# agrees and the room goes back to its first stage. %s is the friend's name.
const START_OVER_ASK := "Start over"
const START_OVER_ASKED_FOR := "%s wants to start over"
const START_OVER_LINE := "Back to the first stage, together"
const START_OVER_AGREE := "Start over"
const START_OVER_KEEP := "Keep playing"
const START_OVER_KEPT := "%s wants to keep playing"
const START_OVER_CONFIRM_TITLE := "Start over?"
const START_OVER_CONFIRM_BODY := "The room goes back to the first stage for both of you. Every turn played so far is removed."
const START_OVER_CONFIRM := "Start over"
const START_OVER_CANCEL := "Cancel"
# Solo chapters' Start over card (presentation/redo_flow.gd), in place of the room's line.
## The heading of a chapter finished solo; a room's finish keeps the partner line (RELAY_PREVIEW_8D42D9E99BAF).
const SOLO_CHAPTER_DONE := "You finished it."
const SOLO_START_OVER_BODY := "The chapter goes back to the first stage. A copy of this attempt stays in Replays on this device."

const HOUSE_SUMMARY := "It's our first evening in the new house and we still haven't agreed who gets the top shelf. You've already hung a painting up there. It's upside down. I haven't said anything yet, because you looked so pleased with it. The workshop smells of sawdust, and one of the hanging plants already has a name. You called it {plant}."
const HOUSE_OPEN_HINT_A := "There's more than one way through the workshop."
const HOUSE_OPEN_HINT_B := "Go to the stack of pans in the loft."
const HOUSE_BELOW_HINT_A := "Look for a way down and retrieve the ball."
const HOUSE_BELOW_HINT_B := "Open the sunroom."
const HOUSE_COMPLETION := "The shutters are open."

# Reviewed intact in late-chapter-copy-approved.json before definition pinning.
const CONSERVATORY_TITLE := "Conservatory"
# conservatory@2 (open turns) has its own line.
const CONSERVATORY_V2_SUMMARY := "There's a new deck up among the hanging baskets, and you've made it your nap spot. Every afternoon, same time. I can hear the snoring from the garden. The ferns can probably hear it too. I've left you a cushion up there, so at least you'll be comfy while you keep the whole place awake."
const CONSERVATORY_COMPLETION := "Both lights are able to reach the garden."
const CONSERVATORY_ABOVE_TITLE := "A Light Above"
const CONSERVATORY_ABOVE_HINT_A := "Point the light at the top steps."
const CONSERVATORY_ABOVE_HINT_B := "Reach the garden."
const CONSERVATORY_RETURNS_TITLE := "The Way Light Returns"
const CONSERVATORY_RETURNS_HINT_A := "Leave the lower crossing lit and wait in the garden."
const CONSERVATORY_RETURNS_HINT_B := "Open the return shutter and bring both lights to the garden."
# first-steps@2 (open turns, the shared rules). Its summary, completion and
# stage titles are first-steps@1's; the hints are drafts awaiting the owner.
const FIRST_STEPS_TITLE := "First Steps"
const FIRST_STEPS_COMPLETION := "The loft is open and the garden is growing."
const FIRST_STEPS_LIFT_TITLE := "A Little Lift"
const FIRST_STEPS_LIFT_HINT_A := "The lift goes up while someone stands on a spot. Send your friend up."
const FIRST_STEPS_LIFT_HINT_A_SHOWN := "The lift goes up while someone stands on a spot. Send {other_name} up."
const FIRST_STEPS_LIFT_HINT_B := "Ride up, then stand on the loft's spot to bring your friend up too. Meet at the bell."
const FIRST_STEPS_LIFT_HINT_B_SHOWN := "Ride up, then stand on the loft's spot to bring {other_name} up too. Meet at the bell."
const FIRST_STEPS_GROW_TITLE := "A Place to Grow"
const FIRST_STEPS_GROW_HINT_A := "Take the seed from beside the pedestal. Throw it from the marked edge, or ride the lift down with it."
const FIRST_STEPS_GROW_HINT_B := "Put the seed in the garden and meet beside it."
# relay-isles@3 (open turns, the shared rules). Its title, summary and stage
# titles are relay-isles@2's; the completion and hints are drafts awaiting the owner.
const RELAY_ISLES_TITLE := "The Relay Isles"
const RELAY_ISLES_COMPLETION := "Three islands are awake and the garden is growing."
const RELAY_ISLES_RELAY_TITLE := "The Relay"
const RELAY_ISLES_RELAY_HINT_A := "Take the seed from its pedestal. A plate on each shore holds the bridge."
const RELAY_ISLES_RELAY_HINT_B := "Put the seed in the nest and meet by the horn."
const RELAY_ISLES_GARDEN_TITLE := "The Garden"
const RELAY_ISLES_GARDEN_HINT_A := "The rope bridge needs both hands. Throw the seed over from the mark."
const RELAY_ISLES_GARDEN_HINT_B := "Plant the seed and meet by the horn."
const LONG_WAY_HOME_TITLE := "Long Way Home"
# long-way-home@3 (open turns) has its own line.
const LONG_WAY_HOME_V3_SUMMARY := "It's getting dark on the wooden path, and you say you know a shortcut. You *knew* a shortcut last week too. We ended up in a hedge and you called it the scenic route. I've packed a snack this time, and most of my patience. Lead on, then."
const LONG_WAY_HOME_PATH_TITLE := "The Path You Leave"
const LONG_WAY_HOME_PATH_HINT_A := "Leave a trail for your friend and then go to the garden on your own."
const LONG_WAY_HOME_PATH_HINT_A_SHOWN := "Leave a trail for {other_name} and then go to the garden on your own."
const LONG_WAY_HOME_PATH_HINT_B := "Reach the garden."
const LONG_WAY_HOME_PLACE_TITLE := "A Place Beside You"
const LONG_WAY_HOME_V2_PLACE_HINT_A := "Wait at the porch window or light the hall lamp and wait at the garden window."
const LONG_WAY_HOME_V2_PLACE_HINT_B := "Follow the trail they left behind. Match the gate to the lamp and light the second window."
# The Wishing Well. Session Desk Level 1 output, accepted verbatim before definition pinning.
const WISHING_WELL_TITLE := "The Wishing Well"
const WISHING_WELL_SUMMARY := "We each tossed a coin in the well, and you keep asking what I wished for. I'm not telling. You guessed six times on the way back and got it wrong six times, though one was close. Up the cliff, the windows are coming on one by one. It's getting chilly, so bring a jumper if you come back out."
const WISHING_WELL_COMPLETION := "You're both out of the well."
const WISHING_WELL_AHEAD_TITLE := "Go On Ahead"
const WISHING_WELL_AHEAD_HINT_A := "Hop down and hold the rope."
const WISHING_WELL_AHEAD_HINT_B := "Go on ahead."
const WISHING_WELL_BACK_TITLE := "Back for You"
const WISHING_WELL_BACK_HINT_A := "They're still holding on. Bring the ladder down."
const WISHING_WELL_BACK_HINT_B := "Get out of the well and meet by the pump."

const TURN_OF_THE_TIDE_TITLE := "Turn of the Tide"
# turn-of-the-tide@3 (open turns) has its own line.
const TURN_OF_THE_TIDE_V3_SUMMARY := "There's an old boat lying on its side up the beach, and I've moved in. You have questions about a house with no roof. I say it has a lovely view of the sky. It's a bit sandy and it smells of fish, but it's mine. You can visit if you knock first. There isn't a door, so knock on the side."
const TURN_OF_THE_TIDE_COMPLETION := "The harbour lantern is alight."
const TURN_OF_THE_TIDE_SET_TITLE := "Set the Tide"
const TURN_OF_THE_TIDE_SET_HINT_A := "Turn the tide for your friend, then hold a plate by the crossing."
const TURN_OF_THE_TIDE_SET_HINT_A_SHOWN := "Turn the tide for {other_name}, then hold a plate by the crossing."
const TURN_OF_THE_TIDE_SET_HINT_B := "Cross when the tide is right and ring the harbour bell."
const TURN_OF_THE_TIDE_SLACK_TITLE := "Slack Water"
const TURN_OF_THE_TIDE_SLACK_HINT_A := "Pull what you can reach while the sea is shut. Then open it, pull the rest and turn the sea wheel to your post's level."
# The goal card under "Crossing ready" in Slack Water's first turn: where it ends.
const TURN_OF_THE_TIDE_SLACK_GOAL_A := "Wait on a post by the sea wheel."
const TURN_OF_THE_TIDE_SLACK_HINT_B := "A crossing stays open once you step on it. Fetch the pin, key or line at the mill, then light the lantern."
# turn-of-the-tide@2: the second spirit must not turn the tide while the
# memory still walks home over a crossing. Solo, it goes by the name of the pip
# not being played (services/cast_names.gd OTHER).
const TURN_OF_THE_TIDE_V2_SLACK_HINT_B := "Let your friend cross before you turn the tide. Then fetch the pin, key or line at the mill and light the lantern."
const TURN_OF_THE_TIDE_V2_SLACK_HINT_B_SHOWN := "Let {other_name} cross before you turn the tide. Then fetch the pin, key or line at the mill and light the lantern."
# A turn that ends with a spirit on a crossing as it shuts (journey tide rules):
# the player's own spirit, the friend's memory, or in solo play the player's
# own memory.
const JOURNEY_DROWNED_YOU := "Oh no, you drowned! Try again?"
const JOURNEY_DROWNED_FRIEND := "Oh no, your friend drowned! Try again?"
const JOURNEY_DROWNED_MEMORY := "Oh no, {other_name} drowned! Try again?"
# A turn that ends with a spirit walking off a stepping stone its water left
# standing tall, the same three ways; and Finish held while one is up there.
const JOURNEY_FELL_YOU := "Your pip fell! Try again?"
const JOURNEY_FELL_FRIEND := "Your friend fell! Try again?"
const JOURNEY_FELL_MEMORY := "{other_name} fell! Try again?"
# A turn that ends with a pip stepping onto a ladder, a rope ladder, the wheel
# or a rope bridge while it carries something: it drops it (the item's name
# and the crossing's word below fill the line; owner-approved 2026-11-22), the
# same three ways.
const JOURNEY_DROPPED_YOU := "You dropped the %s. It's hard to hold onto it on a %s."
const JOURNEY_DROPPED_FRIEND := "Your friend dropped the %s. It's hard to hold onto it on a %s."
const JOURNEY_DROPPED_MEMORY := "{other_name} dropped the %s. It's hard to hold onto it on a %s."
# A turn that ends with a current carrying its item off for good (owner-approved
# 2026-12-01); the item's name fills the line, the same for every pip.
const JOURNEY_FLOATED := "The %s floated away in the current."
## Waits for the owner's text pass (Throw ability).
const JOURNEY_THROWN := "The %s flew too far and was lost."
# Carried items by id, as the dropped line names them (an id not listed shows
# as itself, dashes as spaces).
const CARRIED_ITEM_NAMES := {"pipsport": "pipsport", "seed": "seed", "handle": "handle"}
# Crossings that need both hands, by kind, as the dropped line names them.
const HANDS_CROSSING_NAMES := {"ladder": "ladder", "rope_ladder": "rope ladder", "wheel": "wheel", "rope_bridge": "rope bridge", "stones": "stepping stones"}
const JOURNEY_LEFT_HIGH := "A pip is stuck up on the stones."
const JOURNEY_IN_FLIGHT := "Wait until you land."
# Finish is held while a spirit stands on a crossing that is closing.
const JOURNEY_ON_CLOSING := "Step off the crossing before it shuts."
# The winch's two settings as its lever's bubble names them. The catalog keeps
# "stowed" and "slip"; the chapter descriptor's "selector_names" maps them.
const TURN_OF_THE_TIDE_WINCH_STOWED := "Raised"
const TURN_OF_THE_TIDE_WINCH_SLIP := "Lowered"
# A pip pushes toward a lowered ramp the water spoils (presentation/kit/ramp_rules.gd): the water stands over it, or too far under it.
const RAMP_FLOODED := "The bridge is flooded. The water is too high."
const RAMP_TOO_HIGH := "The bridge is too high above the water. Raise the water."
# The action button at Slack Water's chain winches and bar bolts (descriptor "lever_actions").
const TURN_OF_THE_TIDE_PULL_CHAIN := "Pull chain"
const TURN_OF_THE_TIDE_PULL_BAR := "Pull bar"

# Default hints a level built from puzzle blocks shows until its own words are
# written (content/blocks/defaults.gd): the first turn's from its first block
# that has one, the second turn's from its last. Waiting for the owner's text pass.
const BLOCK_HOLD_DOOR_HINT_A := "Stand on the step and hold the way open for your friend."
const BLOCK_HOLD_DOOR_HINT_A_SHOWN := "Stand on the step and hold the way open for {other_name}."
const BLOCK_RELAY_LEVER_HINT_A := "Pull the lever to open the way for your friend."
const BLOCK_RELAY_LEVER_HINT_A_SHOWN := "Pull the lever to open the way for {other_name}."
const BLOCK_SELECTOR_GATE_HINT_A := "Turn the switch to open a way for your friend."
const BLOCK_SELECTOR_GATE_HINT_A_SHOWN := "Turn the switch to open a way for {other_name}."
const BLOCK_MATCH_SELECTORS_HINT_B := "Turn your switch to match the other one."
const BLOCK_ONE_WAY_DROP_HINT_B := "Hop down to the floor below."
const BLOCK_RING_BELL_HINT_B := "Meet on the two boards."

# Lighthouse chapter — begin journal load
const LIGHTHOUSE_PREVIEW_E52C132C24BE := "Your saved paths remain on this device."
# Lighthouse chapter — begin journal load
const LIGHTHOUSE_PREVIEW_DA74C3A728FC := "Checking saved progress…"
# Lighthouse chapter — begin journal load
const LIGHTHOUSE_PREVIEW_E51024E31751 := "The chapter is not available at this time. Your saved progress is unchanged."
# Lighthouse chapter — process
const LIGHTHOUSE_PREVIEW_28D04CCA22A1 := "Going back to the journey screen"
# Lighthouse chapter — check tester access
const LIGHTHOUSE_PREVIEW_95BCA9EBB0C2 := "Opening your Full Journey"
# Lighthouse chapter — check tester access
const LIGHTHOUSE_PREVIEW_F16A117F0B10 := "Checking the access saved on this device. Your saved light stays here."
# Lighthouse chapter — access failed
const LIGHTHOUSE_PREVIEW_2485A17DBAB1 := "Couldn't verify your purchase. Check it again, or go back on the journey. Your progress is still saved."
# Lighthouse chapter — access changed
const LIGHTHOUSE_PREVIEW_1453A93A9BD0 := "Full Journey is no longer on. Your rehearsal is retained. Return to the journey and recheck access again or use Restore purchases."
# Lighthouse chapter — require access
const LIGHTHOUSE_PREVIEW_8215C097B885 := "Check your Full Journey purchase to continue. Your saved progress is kept."
# sleeping-lighthouse@2's chapter line (About this chapter).
const LIGHTHOUSE_SUMMARY := "The striped lighthouse over the water has been dark all year. I'm fairly sure it's haunted. You packed a picnic anyway, with the good jam. If a ghost turns up, I'm telling it the sandwiches were your idea. Save me the one with the most jam."
# Chapter letters (About this chapter, presentation/letter/letter_view.gd): each
# chapter's summary above is its letter; its descriptor's "letter" names the
# envelope's address, postmark and sign-off from these.
const LETTER_GREETING := "To my favourite pip,"
const LETTER_TO := "To my favourite pip"
# A friends room's letter: the player's own name on the greeting and the address.
const LETTER_GREETING_NAMED := "To %s,"
const LETTER_TO_NAMED := "To %s"
## Under a story letter's names, before its own last words.
const LETTER_PS := "PS. %s"
const LETTER_OPEN := "Open the letter"
const LETTER_SEE_YOU_SOON := "See you soon!"
const LETTER_BACK_IN_A_BIT := "Back in a bit!"
const LETTER_WRITE_BACK_SOON := "Write back soon!"
const LETTER_POST_MEADOW := "Meadow Post"
const LETTER_POST_ISLAND := "Island Post"
const LETTER_POST_HOUSE := "House Post"
const LETTER_POST_GARDEN := "Garden Post"
const LETTER_POST_LANE := "Lane Post"
const LETTER_POST_CLIFF := "Cliff Post"
const LETTER_POST_HARBOUR := "Harbour Post"
const LETTER_COTTAGE := "The Cottage Up Top"
const LETTER_COTTAGE_LINE := "Spring Meadow"
const LETTER_BENCH := "The Bench"
const LETTER_BENCH_LINE := "First Island"
const LETTER_DECK := "The Top Deck"
const LETTER_DECK_LINE := "Sunny Meadow"
const LETTER_LONG_WAY_ROUND := "The Long Way Round"
const LETTER_LONG_WAY_ROUND_LINE := "Across the Meadow"
const LETTER_NEW_HOUSE := "The New House"
const LETTER_NEW_HOUSE_LINE := "Top Shelf"
const LETTER_NEW_DECK := "The New Deck"
const LETTER_NEW_DECK_LINE := "Among the Baskets"
const LETTER_WOODEN_PATH := "The Wooden Path"
const LETTER_WOODEN_PATH_LINE := "Getting Dark"
const LETTER_OLD_WELL := "The Old Well"
const LETTER_OLD_WELL_LINE := "Under the Cliff Houses"
const LETTER_OLD_BOAT := "The Old Boat"
const LETTER_OLD_BOAT_LINE := "Up the Beach"
const LETTER_LIGHTHOUSE := "The Striped Lighthouse"
const LETTER_LIGHTHOUSE_LINE := "Across the Water"
# Lighthouse chapter — show collection
const LIGHTHOUSE_PREVIEW_7F3B08F42FED := "The lighthouse is on."
# Lighthouse chapter — show collection
# Lighthouse chapter — confirm checkpoint
const LIGHTHOUSE_PREVIEW_E1352BA6D9BA := "Record another route?"
# Lighthouse chapter — show error
const LIGHTHOUSE_PREVIEW_CE5202BED332 := "Your saved journey is kept."
# Lighthouse chapter — show save problem
const LIGHTHOUSE_PREVIEW_DC7EDE5D9A53 := "This moment is still here."
# Home menu — heading / label
# Home menu — body text
const MAIN_6A7ECC3FD1B9 := "Catch something your friend\nthrew yesterday."
# Home menu — heading / label
const MAIN_73EBEC98C7F5 := "Made for people who live apart but love close together in heart."
# Lighthouse preview — toast / status or error
const MAIN_FCB8424B7F88 := "Getting your account ready. Try again in a moment."
# Chapter preview — toast / status or error
const MAIN_A776CD47C8D9 := "Finishing something in your room first. Try again in a moment."
# Chapter preview — toast / status or error
const MAIN_EB8856600899 := "The chapter could not be opened. Your saved journey is kept."
# Shared replays — body text
const MAIN_1E12325B0B49 := "Open your saved account to find the moments you made with a friend. Solo replays remain distinct."
# Shared replay room list — body text
const MAIN_529CFAE68DF1 := "Moments made with a friend. Replays saved on this device work offline. Refresh to see other shared rooms."
# Refresh shared replay rooms — message
const MAIN_2CEDB8F94036 := "Checking your shared rooms…"
# Refresh shared replay rooms — message
const MAIN_A931AA250D92 := "Shared rooms are up to date."
# Shared replay stage list — heading / label
const MAIN_C8F7A8FDC485 := "Moments you made together"
# Shared replay stage list — body text
# Shared replay stage list — body text
const MAIN_DE8FFD26387B := "No completed stages are saved here yet. Refresh to look for earlier shared memories."
# Shared memory — toast / status or error
# Photo transfer — toast / status or error
const MAIN_2BCA37F28163 := "Finish opening your account before using Photo transfer."
# Photo transfer — toast / status or error
const MAIN_27C2299C47EE := "Wait for the current request before opening Photo transfer."
# Photo transfer — toast / status or error
const MAIN_E595640A21FC := "Photo transfer could not open. Your photos are stored."
# Settings — heading / label
const MAIN_0FEE4C6E23F4 := "Feel free to make yourself at home."
# Settings — setting toggle
const MAIN_A1E007823FF0 := "Put the action button on the left"
# Settings — setting toggle
const MAIN_289D745F1246 := "Ask me about adding a photo after each shared turn"
# Settings — toast / status or error
const SETTINGS_READ_ONLY := "This phone can't save changes right now. Update the app, then try again."
const MAIN_34B82590B663 := "This setting could not be saved. Please try again."
# Licenses — body text
const MAIN_0A022EF54291 := "Open-source tools and typefaces to help make After You come to life."
# Full Journey store — body text
const MAIN_FC1F8BAE026C := "This build does not allow for purchases. First Steps and Relay Isles are still free."
# Full Journey store — body text
const MAIN_DD823B20A782 := "Loading the current offer in the store…"
# Full Journey purchase offer — body text
# Buy full journey — toast / status or error
const MAIN_5FE98B59E6BA := "Finish loading or recovering your account before making a purchase."
# Buy full journey — body text
const MAIN_8A2FF5596F1C := "Complete or cancel your purchase in the store dialog."
# Purchase completed — toast / status or error
const MAIN_A986D201176A := "There is no offer available at the moment from the store."
# Purchase completed — toast / status or error
const MAIN_FF5EB2A130CC := "We couldn't find a Full Journey purchase on this account."
# Purchase failed — toast / status or error
const MAIN_B621C76A2638 := "Purchase cancelled. Nothing changed."
# Retry saved identity — heading / label
const MAIN_199D5695599E := "Checking your saved identity…"
# Secret completed — toast / status or error
const MAIN_B3B03D36065F := "An identity recovery is saved. Complete it in Settings → Account & recovery."
# Online rooms menu — heading / label
const MAIN_3A4A78824AC3 := "Same island. Your own time."
# Online rooms menu — body text
const MAIN_C372E9DBD93A := "This build does not have online rooms connected. Your solo recordings are stored on your local machine."
# Relay available — toast / status or error
const MAIN_8184DEB41266 := "Wait until the current island request has been checked before opening another online chapter."
# Relay rooms — toast / status or error
const MAIN_ED8E80825350 := "A compatible app is required for that chapter."
# Relay rooms — message
const MAIN_07713E9CC81E := "Checking online chapter availability…"
# Online chapter lobby — body text
const MAIN_73FEF220EAF1 := "This service has not enabled new rooms for this chapter. You can still view saved rooms or practice alone."
# Relay lobby action — message
const MAIN_6734074E99D4 := "Request is being kept safe as the room loads…"
# Ensure identity — toast / status or error
const MAIN_A9AD59F7E952 := "Finish cleaning up this phone first. Open Settings, then Account & recovery."
# Ensure identity — toast / status or error
const MAIN_0F8B4A22AEFC := "Finish getting your account back first. Open Settings, then Account & recovery."
# Ensure identity — toast / status or error
const MAIN_5BC549F4B951 := "Close After You and open it again to finish the change."
# Ensure identity — toast / status or error
const MAIN_29B12DE56EEF := "Your account is still loading. Try again in a moment."
# Ensure identity — toast / status or error
const MAIN_21155817127A := "Getting your account ready. Try again in a moment."
# Ensure identity — too many new players at one address (identity_wait.gd)
const IDENTITY_TOO_MANY_NEW := "Lots of new players are joining right now. We'll try again in a minute."
# Ensure identity — toast / status or error
const MAIN_3E8E7DA4CEE6 := "Online identity storage requires the Android app."
# Ensure identity — toast / status or error
const MAIN_F0A53024D858 := "We couldn't check your account. Open Settings, then Account & recovery to try again. Nothing was changed."
# Ensure identity — toast / status or error
const MAIN_71B742112D9F := "This device could not secure the online identity, so online play has not started."
# Account and recovery — message
const MAIN_EC79109D7607 := "This device still has to complete local cleanup."
# Account and recovery — body text
const MAIN_F890477C65DE := "Your identity isn't linked to your name or email. Android keeps device credentials in its encrypted storage. Your recovery code gives access to your online identity; keep it private."
# Account and recovery — body text
const MAIN_93BF3A28C6F9 := "An identity recovery is saved on this device. Complete that request before you use online rooms."
# Account and recovery — body text
const MAIN_3E50EF2B7ECB := "Your saved identity has not been read successfully. It will be preserved. Please check again or use your recovery code below."
## The same note while the saved recovery could not be read, so Recover is hidden.
const UNREAD_CHECK_AGAIN := "Your saved identity has not been read successfully. It will be preserved. Please check again."
# Account and recovery — body text
const MAIN_570EC629872D := "Creating or recovering an online identity requires two things: an Android build and a connection to the service."
# Check hosting access — toast / status or error
const MAIN_3A0D8776E06F := "Wait until your identity has been loaded or recovered. Then check your hosting access."
# Check hosting access — toast / status or error
const MAIN_F64C9883094A := "Before checking hosting access, create or recover your identity in Account & recovery."
# Check hosting access — toast / status or error
# Check hosting access — body text
const MAIN_65352AE6EE21 := "Checking this identity’s Full Journey purchase with the server."
# Hosting access result — body text
const MAIN_632FFB4BA5D4 := "All %d islands can be hosted. Your invited friend can join your hosted islands without purchasing."
# Hosting access result — body text
const MAIN_5DCCD071AE03 := "No Full Journey unlock found for this identity. The %d introductory islands can be hosted. If you have just bought or restored, wait a while and check again."
# Hosting access result — heading / label
const MAIN_618916283742 := "The host access is not checked."
# Hosting access result — body text
const MAIN_AA2B015D5D95 := "Couldn't check hosting access. Your order might still be in effect. Wait a few moments and check again."
# Recovery details — heading / label
const MAIN_4E6353EBBDB9 := "Store this in a secure location."
# Recovery details — body text
const MAIN_B1B6CAA8087E := "These details can be used to recover your online identity by anyone. Recovery resets the code and logs out the previous device."
# Copy recovery details — toast / status or error
const MAIN_6F5191162022 := "Once identity recovery is complete, open the current recovery details."
# Copy recovery details — toast / status or error
const MAIN_B3745871EB1C := "Recovery details copied. Store them in a private place."
# Copy recovery details — toast / status or error
const MAIN_A77FFD68F5E6 := "Unable to copy recovery details. You can still select the fields above."
# Recover identity form — body text
const MAIN_01C351256351 := "Paste your saved recovery information, or enter both of the following fields. If you recover your identity, the old device is signed out and you are provided with a new recovery code."
# Recover identity form — body text
const MAIN_41C32AF5A224 := "If you paste your information, both fields will be filled. The app does not send anything until you tap Recover identity."
# Import recovery details — HUD label
const MAIN_B3DD2F6125BC := "Couldn't read those recovery details. Copy the entire saved block, or fill in the two fields separately."
# Import recovery details — HUD label
const MAIN_06D48BA3672C := "Both fields are prepared. Tap Recover identity if you wish to proceed."
# Recover identity — toast / status or error
const MAIN_45D3B02F91EE := "Wait until the saved identity check is complete before recovering another identity."
# Recover identity — toast / status or error
const MAIN_C1B99419085A := "Verify the complete identity and recovery code. The identity is 22 characters long and the code is 43 characters long, consisting of letters, numbers, - and _ characters. Nothing has been sent."
# Recover identity — message
const MAIN_0E6D79FAEEC9 := "Finish the saved request before starting another recovery."
# Resume pending recovery — body text
const MAIN_B49D9361392F := "If the connection is lost, your recovery request will be securely stored on this device."
# Resume pending recovery — message
const MAIN_189E8206D026 := "The request was not stored securely, so no request was sent. Do not close this window. Click on Retry storage to attempt again."
# Resume pending recovery — message
const MAIN_BDE96F64E602 := "The recovery code is no longer valid. Use a current recovery code, or retry the saved request."
# Resume pending recovery — message
const MAIN_3A8CB7C5D89F := "Recovery was not confirmed yet. Retry the same saved request; its new credentials are kept safely on this device."
# Stop a saved recovery that cannot finish (account_flow.confirm_discard_recovery):
# the button that opens the warning, the warning, its confirm button, a failed
# removal, and the Settings note for a saved request that cannot be read.
const RECOVERY_DISCARD := "Stop this recovery"
const RECOVERY_DISCARD_TITLE := "Stop this recovery?"
const RECOVERY_DISCARD_WARNING := "If the identity you tried to recover still exists, it keeps its rooms and friends, and its current recovery code can still bring it back. This device then checks its own saved identity again, or starts a new one if it has none."
const RECOVERY_DISCARD_CONFIRM := "Stop recovery"
const RECOVERY_DISCARD_FAILED := "This device could not remove the saved recovery request. Try again."
const RECOVERY_DISCARD_UNUSABLE_NOTE := "The recovery request saved on this device can't be finished."
# Toast: the phone's screen lock was cancelled, so the recovery code is not shown or copied.
const RECOVERY_LOCKED := "Your recovery details stay hidden until you use your screen lock."
## Recover identity on a phone that already has a friend code: its recovery details first.
const RECOVERY_KEEP_TITLE := "Keep this phone's recovery code"
const RECOVERY_KEEP_BODY := "Recovering replaces the friend code on this phone. Keep its recovery details first, or you can't come back to it."
const RECOVERY_KEEP_CONFIRM := "I kept it"
# Recovery storage failure — heading / label
const MAIN_4156CE133C4E := "Leave this recovery window open."
# Recovery storage failure — body text
const MAIN_2B7F40AEE179 := "The server has recovered your identity, but this device must store the new credentials and remove the pending request. Click on Retry storage, or copy the new recovery information before closing."
# Finish identity change — heading / label
const MAIN_983DDFD98433 := "Your identity is recovered."
# Finish identity change — body text
const MAIN_C93C27D9AB17 := "Close and reopen After You to use your recovered identity. This device securely stores your new recovery information."
# Confirm delete identity — heading / label
const MAIN_4335B260B3E1 := "Delete your online identity?"
# Confirm delete identity — body text
const MAIN_6FD20F7D08FA := "This permanently deletes your online identity, every shared room you belong to and both players' recordings and replays. Your friend also loses access to those deleted rooms. Progress in single player mode will not be erased from this phone."
# Clear deleted identity — message
const MAIN_58F37D557118 := "The saved cleanup request could not be matched to this identity. No other items have been deleted."
# Clear deleted identity — message
const MAIN_143D1D0DB2C5 := "The encrypted identity needs to be read successfully before device cleanup can proceed."
# Clear deleted identity — message
const MAIN_6D018CBB9D68 := "Couldn't read the saved deletion confirmation. Do not delete the app data and try again."
# Clear deleted identity — message
const ACCOUNT_CLEANUP_CLOUD_MARKER := "The server deletion completed, but the saved games cleanup could not be written down on this device. Retry device cleanup."
const ACCOUNT_CLEANUP_STORES := "The server deletion completed, but part of the cleanup of this device's shared files could not be written down. Retry device cleanup."
const MAIN_9C9B9DFD3CC2 := "The server deletion completed, but its cleanup request could not be saved on this device. Retry device cleanup."
# Clear deleted identity — message
const MAIN_88E7AC6A1F3D := "Removing this identity’s local photos and encrypted credentials…"
const MAIN_88E7AC6A1F3D_NO_PHOTOS := "Removing this identity’s local data and encrypted credentials…"
# Clear deleted identity — message
const MAIN_7EE42FB6B934 := "Deletion on the server is complete. Local photo cleanup is unfinished. Your saved identity is kept so you can try again."
const MAIN_7EE42FB6B934_NO_PHOTOS := "Deletion on the server is complete. Local cleanup is unfinished. Your saved identity is kept so you can try again."
# Clear deleted identity — message
const MAIN_35527882CDA5 := "Local shared replays and safety settings still need to be cleaned up. Do not remove this identity until you have retried."
# Deletion that this phone cannot confirm with the server (account_flow.gd _unfinished).
const ACCOUNT_CLEANUP_UNREACHABLE := "This phone can't reach your account any more. If you use it on another phone, it's still there."
# Clear deleted identity — message
const MAIN_949AD8CB8BF2 := "Photos have been cleared, but this device still has to clear its saved online room state."
const MAIN_949AD8CB8BF2_NO_PHOTOS := "Local data has been cleared, but this device still has to clear its saved online room state."
# Clear deleted identity — message
const MAIN_BCC9D85CF2C1 := "Local cleanup finished. Reconnect and re-try to complete server cleanup before this device forgets your old credentials."
# Clear deleted identity — message
const MAIN_3820D398892A := "The server deletion and photo cleanup completed. This device still has to remove the old encrypted credentials."
const MAIN_3820D398892A_NO_PHOTOS := "The server deletion and local cleanup completed. This device still has to remove the old encrypted credentials."
# Clear deleted identity — message
const MAIN_32A0D82E6871 := "Photos and encrypted credentials were cleared. Attempt to save the cleanup result again."
const MAIN_32A0D82E6871_NO_PHOTOS := "Local data and encrypted credentials were cleared. Attempt to save the cleanup result again."
# Clear deleted identity — heading / label
const MAIN_5367370EB8BE := "Your online identity is deleted."
# Clear deleted identity — body text
const MAIN_DB7ADD49F62D := "Your solo progress remains here. Close and reopen the app before making another online identity."
# Setup turn notifications — toast / status or error
const MAIN_6FE6B224FD24 := "A shared room notification is prepared. Your current rehearsal is kept."
# Turn notification settings — body text
const MAIN_EF43E19393E4 := "Decide if you want to receive Android notifications when your friend leaves a turn. Tap on a notification to go back to your shared room. Your current turn will not be interrupted."
# Add notification offer — button
const MAIN_C4B947AAAE59 := "Notify me when my friend returns"
# Service notification route — message
const MAIN_55E41B8A33F9 := "Your alert is waiting. It opens when you finish what you're doing."
# Notification route — toast / status or error
const MAIN_15214ED7911C := "We couldn't open that room just now. Your saved turn is safe."
# Notification route — toast / status or error
const MAIN_310F42091578 := "That alert is out of date, so we skipped it. Your saved turn is safe."
# Notification route — toast / status or error
const MAIN_F4F6AF4420A6 := "This chapter needs a compatible app. Your saved work is kept."
# Notification route — toast / status or error
const MAIN_571E92F64ED1 := "We couldn't get the game ready. We'll try again in a moment. Your saved turn is safe."
# Notification route — toast / status or error
const MAIN_BE8E691311EE := "We couldn't open that room. Try again in a moment. Your saved turn is safe."
# Safety — toast / status or error
const MAIN_8D6F750820DC := "Wait for the current request before opening community controls."
# A tester's switches (services/tester_switches.gd), seen only by players on the server's tester list.
const TESTER_KEEPSAKES_ALL := "Every keepsake and upgrade now shows on this phone. Press it again to see your own progress."
const TESTER_KEEPSAKES_FRESH := "Home now starts fresh on this phone. Only what you play from now on shows. Press it again to see your own progress."
const TESTER_KEEPSAKES_REAL := "Home shows your own progress again."
const TESTER_JOURNEY_OFF := "Full Journey is off for this account while you test. Your purchase is kept. Press Full Journey on to turn it back on."
const TESTER_JOURNEY_ON := "Full Journey is back on for this account."
const TESTER_SWITCH_NOT_SAVED := "This phone couldn't keep the change. Try again."
const TESTER_SWITCH_FAILED := "Couldn't reach the server. Try again."
const TESTER_JOURNEY_BUY_HELD := "Full Journey is off for testing. Turn it back on in Tester switches."
# Relay chapter — ready
const RELAY_PREVIEW_7D6EECC5B2C3 := "This is a chapter that requires a compatible app. Its recordings have been kept."
# Relay chapter — show ready
const RELAY_PREVIEW_441E8D9C7D61 := "\n\nYour friend returns later. Rehearsals remain on this device until a contribution is saved to the room."
# Relay chapter — show ready
const RELAY_PREVIEW_DC436BB6F967 := "\n\nSolo chapter preview · progress is saved on this device."
# Relay chapter — show online waiting
const RELAY_PREVIEW_06FE980C1040 := "Your friend's turn is next. Come back when you are ready."
# Relay chapter — show online waiting
const RELAY_PREVIEW_53416F9C53E3 := "Your turn is saved on this phone. We're making sure it reached your friend. Tap Check again."
# Relay chapter — show online waiting
const RELAY_PREVIEW_17179ABFBE5C := "The room could not be loaded. Your local rehearsal is retained."
# Relay chapter — show online waiting
const RELAY_PREVIEW_F8EBEB9FEF49 := "\n\nSending turns is paused for now. Your turn is kept. Try again later."
# Relay chapter — show online waiting; Button label
const RELAY_PREVIEW_D4FF2D8D4CDF := "Keep rehearsal"
const SHARED_TURN_HELD_HINT := "The room didn't take this turn. It's still on your phone. Tap Check again."
const SHARED_HOST_CREATE_ACCESS := "Full Journey is needed to host this chapter. It is still possible to join a friend's room."
# Relay chapter — copy invitation
const RELAY_PREVIEW_6D5192F38DBE := "Could not copy. Use the invitation shown above, or refresh the room."
# Relay chapter — copy invitation
const RELAY_PREVIEW_87AB91E6F763 := "Invitation code copied. Send it to your friend."
# Relay chapter — online refresh
const RELAY_PREVIEW_E274B279C9CF := "Checking your shared place…"
# Relay chapter — online refresh
const RELAY_PREVIEW_AE8554BD7C76 := "Your turn is saved safely while we check it reached your friend."
# Relay chapter — add online sync status
const RELAY_PREVIEW_7A4E91C6BB33 := "Automatically checking for your friend's turn…"
# Relay chapter — update online sync status
const RELAY_PREVIEW_9D001B9A783F := "Automatic updates paused. Go back to rooms to reconnect."
# Relay chapter — update online sync status
const RELAY_PREVIEW_8E35E137EA15 := "Looking for your friend's turn…"
# Relay chapter — update online sync status; Automatic room refresh delayed. %d = seconds until next retry.
const RELAY_PREVIEW_EF61644814DA := "Connection delayed · retrying in %d seconds."
# Relay chapter — update online sync status
const RELAY_PREVIEW_F85672E29DEB := "Up to date · checking while you're here."
# Relay chapter — update online sync status
const RELAY_PREVIEW_AE39B1E4A9F7 := "Checking for your friend's turn."
# Relay chapter — identity invalidated
const RELAY_PREVIEW_34409DD3D3AA := "Your identity changed. Before reopening this room, go back to the account screen. Requests that are saved retain their identity."
# Relay chapter — finish
const RELAY_PREVIEW_AFC92040F3DB := "You were here. I was here. We made this."
# Relay chapter — show review
# Relay chapter — show review
const RELAY_PREVIEW_9DDEE52F0B85 := "Repeat the turn to make your contribution."
# Relay chapter — show review
const RELAY_PREVIEW_93772D9A4DA5 := "This is the time to save."
# Relay chapter — show review
const RELAY_PREVIEW_FAF7DFD92132 := "Online submissions are suspended. This device will keep your rehearsal."
# Relay chapter — accept
const RELAY_PREVIEW_D30D1660A268 := "Your turn is saved on this phone first. Your friend can play once the room has it."
# Relay chapter — play collection pair
const RELAY_PREVIEW_3DB2A54BEB93 := "The saved stage is not available. Your recordings are kept."
# Relay chapter — play collection pair
const RELAY_PREVIEW_ED3A094D0041 := "Couldn't replay the previous stage."
# Relay chapter — show completed
const RELAY_PREVIEW_DA6BA2478FE5 := "The chapter could not be replayed."
# Relay chapter — show completed
const RELAY_PREVIEW_8D42D9E99BAF := "You left a path. I carried it on."
# Relay chapter — show completed
const RELAY_PREVIEW_FF18C2378950 := "Your shared chapter is confirmed in the room."
# Relay chapter — show completed
# Relay chapter — pause
# Relay chapter — show save problem
const RELAY_PREVIEW_761D2317CF80 := "\n\nThe latest recording is kept on this screen. Before leaving, try saving again to retain it."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_D1D0A898DA7F := "Missing or unknown optical field keys."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_0A335806E9B1 := "Unsupported optical field version."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_CA3D5F9CF1A7 := "Bounds need four integer coordinates."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_77E1FAF2AC55 := "The bounds are outside the integer coordinates supported."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_D0BFB53373EA := "The width and depth of the bounds must be positive."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_0440EF189328 := "Optical collections are required to be bounded arrays."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_DB64D854E918 := "Excessive emitters/mirrors."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_20EE8A8BC954 := "A typed optical entity that is malformed."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_7EA321242B76 := "Optical identifiers should be distinct, even among different types of entities."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_1DD95DF05F20 := "Two integer coordinates are needed for optical positions."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_CE0804510CBF := "Optical positions are to be located within the field, not on the edge of the field."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_C68BAC8BA7A0 := "Overlapping optical entities are ambiguous, including disabled entities."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_3CB4D3182E03 := "Emitters must have a cardinal direction."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_9517CDD989CB := "A mirror must be oriented in one of the two diagonal directions."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_B901A58744E0 := "Too many optical entities."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_040A3B136A0E := "Active overrides must be a bounded object."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_9D3F80045721 := "Overrides must be based on existing optical IDs."
# Additional source scan; review surrounding UI flow
const BEAM_FIELD_2BA97C2AA40E := "Unsupported active property of this optical entity."
# Shared action buttons — play action; tooltip
const ACTION_BUTTONS_720AD17C8CC7 := "Play your turn."
# Shared action buttons — resume action; tooltip
const ACTION_BUTTONS_B35F6908BD12 := "Pick up where you left off."
# Shared action buttons — retry action; tooltip
const ACTION_BUTTONS_E434AB682F32 := "Restart this turn. Checkpoints you save remain the same."
# Shared action buttons — preview action; tooltip
const ACTION_BUTTONS_7AD5ED12D806 := "Please watch this recording before saving."
# Shared action buttons — save action; tooltip
const ACTION_BUTTONS_6FB275114778 := "Keep this recording and continue."
# Shared action buttons — finish action; tooltip
const ACTION_BUTTONS_7B0D22BC0FEC := "Stop recording and review this turn."
# Shared action buttons — continue action; tooltip
const ACTION_BUTTONS_C3D6912E5E40 := "Resume from a saved checkpoint."
# Shared action buttons — back action; tooltip
const ACTION_BUTTONS_09F37563336D := "Go back to the previous screen."
# Shared action buttons — leave draft action; tooltip
# Shared action buttons — retry save action; tooltip
const ACTION_BUTTONS_DCBA5AB65E41 := "Retry saving the existing recording of this turn."
# Shared action buttons — leave unsaved action; tooltip
const ACTION_BUTTONS_46C4ED81FF3A := "Leave without the part that could not be saved."
# Shared action buttons — check saved action; tooltip
const ACTION_BUTTONS_2C04AA881C37 := "See if your submission was accepted."
# Shared action buttons — replay action; tooltip
const ACTION_BUTTONS_AFC0AFCCC64C := "Watch from start to finish."
# Shared action buttons — replays action; tooltip
const ACTION_BUTTONS_6ABB187E5B3A := "Play back saved stages."
# Shared action buttons — review action; tooltip
const ACTION_BUTTONS_2EA711DFB723 := "Check this turn before saving."
# Shared action buttons — cancel action; tooltip
const ACTION_BUTTONS_D425C3411671 := "Maintain current progress."
# Home island view — touch camera controls
const HOME_STAGE_88876AC2DD42 := "Pinch to zoom. Use two fingers to pan around."
# Home island view — desktop camera controls
const HOME_STAGE_CA9AEFEB7961 := "Scroll to zoom. Hold the right mouse button and drag to look around."
# Photo transfer screen — Status or error (ready)
const PHOTO_TRANSFER_SCREEN_7F9839EF5ADF := "Retaining any photos from previous versions of the app on this phone…"
# Photo transfer screen — Status or error (set migration result)
const PHOTO_TRANSFER_SCREEN_5A0341379E73 := "Older images were not readable. Do not delete this phone's app data. Retry Photo transfer before you change phones."
# Photo transfer screen — Heading or explanatory text (render)
const PHOTO_TRANSFER_SCREEN_7BA87A5C7E5D := "%d photos saved on this phone"
# Photo transfer screen — Heading or explanatory text (render)
const PHOTO_TRANSFER_SCREEN_944DBFB9352B := "Transfer photos to another phone via temporary server copy. First prepare a transfer here, then recover your account on the other phone and choose Receive photos. This phone is signed out by Account recovery."
# Photo transfer screen — Heading or explanatory text (render)
const PHOTO_TRANSFER_SCREEN_88AE6843B43C := "Remove this phone's incomplete transfer plan? Local photographs are retained. Photos already on the server will stay until received or their 14-day expiry. This does not reset the once per day limit."
# Photo transfer screen — Heading or explanatory text (render)
const PHOTO_TRANSFER_SCREEN_241593BBDA11 := "This uploads up to your latest 1,000 photos, including private photos. They can only be received by your recovered account. The temporary copy will be kept for up to 14 days and will be deleted when each photo is safely received. This phone retains older photos. A new transfer can be made every 24 hours."
# Photo transfer screen — Button or control label (render)
const PHOTO_TRANSFER_SCREEN_F4CBA4784DE4 := "Store photos for up to 14 days"
# Photo transfer screen — Heading or explanatory text (render)
const PHOTO_TRANSFER_SCREEN_DF32364EC26C := "Photos received remain in app-private storage. Photos are deleted from the local device when reinstalling the app or when you delete the app data. Create a Photo transfer before switching phones, and get photos on the new phone. Transfers are temporary storage only."
# Optional reaction photo flow — Status or error (offer)
const REACTION_PHOTO_FLOW_F22FD944C522 := "Your identity changed. Reopen this photo by returning to rooms."
# Optional reaction photo flow — Status or error (wait for photo api)
const REACTION_PHOTO_FLOW_F9CD4C279F7B := "Another room update is still running. Wait a moment and tap Try again, or skip for now. Your photo is unchanged."
# Optional reaction photo flow — Status or error (open owned)
const REACTION_PHOTO_FLOW_F33AB1CD15E0 := "This device has no original turn receipt to edit this photo. Shared replay is still available."
# Optional reaction photo flow — Status or error (refresh card)
const REACTION_PHOTO_FLOW_501E887479CC := "The photo you kept can't be read on this phone anymore. Take another or tap Not now. Nothing was sent."
# Optional reaction photo flow — Tooltip (show card)
const REACTION_PHOTO_FLOW_E4147F1F1B98 := "This service does not support photo sharing."
# Optional reaction photo flow — Tooltip (show card)
const REACTION_PHOTO_FLOW_C16AA580197E := "Send needs a readable preview of your photo."
# Optional reaction photo flow — Heading or explanatory text (show card)
const REACTION_PHOTO_FLOW_05242B763D6D := "This build does not include camera photos. This step can be omitted."
# Optional reaction photo flow — Tooltip (add prompt preference)
const REACTION_PHOTO_FLOW_116335ADC805 := "You can still add a photo from a replay, or turn prompts back on in Settings."
# Optional reaction photo flow — Button or control label (add prompt preference)
const REACTION_PHOTO_FLOW_A2E7A1295771 := "This preference could not be saved. Please try again."
# Optional reaction photo flow — Status or error (open camera)
const REACTION_PHOTO_FLOW_BD2F56F100B2 := "Open this contribution before you take a picture."
# Optional reaction photo flow — Heading or explanatory text (kept)
const REACTION_PHOTO_FLOW_6B20ACA59BA8 := "The preview can't be shown right now. Take another photo or tap Not now."
# Optional reaction photo flow — Heading or explanatory text (capture failed)
const REACTION_PHOTO_FLOW_156243CB54D5 := "The photo could not be prepared. Take another picture or play without a picture."
# Optional reaction photo flow — Heading or explanatory text (share)
const REACTION_PHOTO_FLOW_1DB47511F697 := "To send it, the photo needs a readable preview here, and photo sending must be on."
# Optional reaction photo flow — Heading or explanatory text (share)
const REACTION_PHOTO_FLOW_6A7F3CBB1BFE := "This photo changed on the phone. Check the preview before you send it."
# Replay photo controls — Tooltip (add bubble)
const REACTION_PHOTO_STRIP_12957D25E292 := "Your photo. Tap to edit."
# Replay photo controls — Tooltip (add bubble)
const REACTION_PHOTO_STRIP_BEA648A9F221 := "Report photo or block player"
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_BF2F0442C98C := "Checking with the service, please hold on… Your game and kept photos are unchanged."
const SAFETY_SCREEN_BF2F0442C98C_NO_PHOTOS := "Checking with the service, please hold on… Your game is unchanged."
# Community and privacy screen — Heading or explanatory text (render)
# Community and privacy screen — Heading or explanatory text (render)
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_9922536928E7 := "Stop checking this saved report?"
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_EA0ECD988D13 := "This removes only its pending request from this phone. If a report has already been received by the developer, it is not withdrawn."
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_FC4E2885E0D5 := "Be kind. No rude, mean or scary names, and no bullying. Keep private things private. Don't put anyone's real name, address or phone number in your name."
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_CEE9D4103053 := "Open your account before accepting rules or handling reports and blocks."
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_BC57296AFA63 := "You have agreed to the community rules for this account."
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_14484BCCA0FD := "Accept the community rules (16 September 2026) before playing a public duel."
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_D83D834525F5 := "A report request is saved on this phone. Check its receipt or retry the same report before starting another."
# Community and privacy screen — Heading or explanatory text (render)
const SAFETY_SCREEN_7C2E596D74AB := "If the other player has set a block, it will not be removed by removing the block you set."
# Community and privacy screen — Status or error (wait api)
# Community and privacy screen — Status or error (accept)
const SAFETY_SCREEN_98CB7DC115E5 := "Rules accepted."
# Community and privacy screen — Status or error (report)
const SAFETY_SCREEN_258F2B933FD3 := "Report received for review. You can also block this player. No guarantee of response time."
# Community and privacy screen — Status or error (report request)
const SAFETY_SCREEN_EB1718025BA7 := "Report received for review."
# Community and privacy screen — Status or error (clear report)
const SAFETY_SCREEN_084C3C974A7B := "Local request cleared. All reports received stay with the developer."
# Community and privacy screen — Status or error (unblock)
const SAFETY_SCREEN_FEB4A4F8B768 := "Your block has been removed. If there is another player's block, it remains in effect."
# Community and privacy screen — Status or error (open link)
const SAFETY_SCREEN_99C248C9E5D3 := "This link could not open. Check your connection and try again."
# Shared replay — ready
const SHARED_REPLAY_VIEW_1F82C26A6714 := "This shared memory could not be verified. Your saved recordings are still kept."
# Shared replay — update hud
const SHARED_REPLAY_VIEW_C46191B0894B := "Two turns, saved together."
# Shared replay — pause
const SHARED_REPLAY_VIEW_91F0B52CD01E := "A moment to keep"
# Shared replay — pause
const SHARED_REPLAY_VIEW_6EE4245DCD7F := "This is a co-op replay. Watching it never changes either contribution."
# Shared replay — finished
const SHARED_REPLAY_VIEW_DA1E512354C7 := "Your shared replay"
# Shared replay — finished
const SHARED_REPLAY_VIEW_8432676D063D := "Your turns are saved as you recorded them."
# Shared replay — identity invalidated
const SHARED_REPLAY_VIEW_FBCF70672D83 := "Your account changed. Before opening this memory again, go back to shared replays."
# Shared replay — show error
const SHARED_REPLAY_VIEW_B81950FA86BB := "Your saved replay is kept"
# Chapter selection, checkpoint and completion copy — Chapter description or verification message (descriptor)
const CHAPTER_REGISTRY_49A82D1B1B0C := "The little cottage up top has been empty all winter, and today we're moving in. Right after breakfast, you said. We're on our second pot of tea on the doorstep now, and you've just asked if there's any more toast. There isn't. The cottage looks a bit lonely up there on its own. Finish your cup and I'll wash up, then we're going."
# Chapter selection, checkpoint and completion copy — Chapter description or verification message (descriptor)
const CHAPTER_REGISTRY_F78F85CE3DE5 := "Three islands in a row and one bench, and you got to it first again. You said you were saving it for me, and then you lay down on all of it. The cottage at the far end looks lovely from here. I suppose I'll go and check. If I'm not back by supper, come and find me, and bring the biscuits."
# Chapter selection, checkpoint and completion copy — Chapter description or verification message (supported capabilities)
const CHAPTER_REGISTRY_F13B5AC3829B := "This service has an unsupported online chapter protocol. Saved rooms are kept."
# Chapter selection, checkpoint and completion copy — Chapter description or verification message (supported capabilities)
const CHAPTER_REGISTRY_11371699AFFA := "The service listed the same chapter more than once."
# Chapter selection, checkpoint and completion copy — Chapter description or verification message (supported capabilities)
const CHAPTER_REGISTRY_6FD55BE1E08F := "The chapter version or access policy of the service is not supported."
# Lighthouse chapter progress and save errors — Status or error (load data)
const LIGHTHOUSE_JOURNEY_4C9D52BC9431 := "The new chapter will require its own save file. The original trip was not opened."
# Lighthouse chapter progress and save errors — Status or error (load data)
const LIGHTHOUSE_JOURNEY_11E2E859ADF5 := "The chapter save cannot be safely read. It has been preserved."
# Lighthouse chapter progress and save errors — Status or error (load data)
const LIGHTHOUSE_JOURNEY_EE42C27D88E0 := "The chapter save is not supported. It has been preserved."
# Lighthouse chapter progress and save errors — Status or error (load data)
const LIGHTHOUSE_JOURNEY_D2BF9FC4AD99 := "The format of this chapter save is not supported. It has been kept unchanged."
# Lighthouse chapter progress and save errors — Status or error (load data); followed by a dynamic detail
const LIGHTHOUSE_JOURNEY_9E86081E1033 := "A chapter save could not be verified: "
# Lighthouse chapter progress and save errors — Status or error (load data); followed by a dynamic detail
const LIGHTHOUSE_JOURNEY_194A9F56B459 := "The saved chapter could not be verified: "
# Lighthouse chapter progress and save errors — Status or error (load data)
const LIGHTHOUSE_JOURNEY_44A358EB95E9 := "Recovered chapter data is readable, but its damaged generation could not be preserved. No progress has been overwritten."
# Lighthouse chapter progress and save errors — Status or error (load data)
const LIGHTHOUSE_JOURNEY_02EA99BBE9D2 := "Recovered verified chapter progress. The damaged generations were saved in separate files next to the save."
# Lighthouse chapter progress and save errors — Status or error (draft); followed by a dynamic detail
const LIGHTHOUSE_JOURNEY_BA7ED957F6B2 := "The saved rehearsal could not be verified: "
# Lighthouse chapter progress and save errors — Status or error (create live simulation)
const LIGHTHOUSE_JOURNEY_A50E1C712793 := "This chapter can't begin another live rehearsal."
# Lighthouse chapter progress and save errors — Status or error (save live draft)
const LIGHTHOUSE_JOURNEY_39CF13FECD8C := "Live autosave is only available for the active rehearsal in this chapter."
# Lighthouse chapter progress and save errors — Status or error (save live draft)
const LIGHTHOUSE_JOURNEY_A3F995624F41 := "The source, stage or controls of the active rehearsal changed."
# Lighthouse chapter progress and save errors — Status or error (save live draft)
const LIGHTHOUSE_JOURNEY_7D1ED48EEACE := "The live rehearsal is not the same as its previous contribution."
# Lighthouse chapter progress and save errors — Status or error (accept recording)
const LIGHTHOUSE_JOURNEY_E16BEB3ABB12 := "This rehearsal has not completed the required contribution. Repeat this stage."
# Lighthouse chapter progress and save errors — Status or error (verify current)
const LIGHTHOUSE_JOURNEY_1E2666F7F555 := "This recording is for a different role or stage."
# Lighthouse chapter progress and save errors — Status or error (fork from stage)
const LIGHTHOUSE_JOURNEY_66C3BEF32753 := "That checkpoint is not available in this journey."
# Lighthouse chapter progress and save errors — Status or error (archive current attempt)
const LIGHTHOUSE_JOURNEY_35FB35AD71CE := "This is a previous attempt that is too big to be safely preserved. It has not been replaced yet."
# Lighthouse chapter progress and save errors — Status or error (archive current attempt)
const LIGHTHOUSE_JOURNEY_C0B7631108D8 := "An earlier attempt archive is not matching. Your current journey has been kept."
# Lighthouse chapter progress and save errors — Status or error (archive current attempt)
const LIGHTHOUSE_JOURNEY_B8C082157F62 := "This device could not save the previous attempt."
# Lighthouse chapter progress and save errors — Status or error (archive current attempt)
const LIGHTHOUSE_JOURNEY_28364B9E3ABB := "This device has retained 32 previous attempts. Your current journey is unchanged."
# Lighthouse chapter progress and save errors — Status or error (archive current attempt)
const LIGHTHOUSE_JOURNEY_F9F9CF94573D := "Not enough writable storage to save the previous attempt."
# Lighthouse chapter progress and save errors — Status or error (archive current attempt)
const LIGHTHOUSE_JOURNEY_5FB9D060E51B := "The previous attempt was not completely written. Your journey is unchanged."
# Lighthouse chapter progress and save errors — Status or error (archive current attempt)
const LIGHTHOUSE_JOURNEY_550B2AF9D241 := "The last attempt failed to be safely archived. Your journey is unchanged."
# Lighthouse chapter progress and save errors — Status or error (validate state)
const LIGHTHOUSE_JOURNEY_E45D0DDEDD2F := "Unrecognized chapter state fields."
# Lighthouse chapter progress and save errors — Status or error (validate state)
const LIGHTHOUSE_JOURNEY_3277AC1A21BD := "Unsupported chapter or simulation version."
# Lighthouse chapter progress and save errors — Status or error (validate state)
const LIGHTHOUSE_JOURNEY_1393CFB1623B := "The previous contribution is not verifiable."
# Lighthouse chapter progress and save errors — Status or error (validate state)
const LIGHTHOUSE_JOURNEY_2A6C3206C0FC := "The rehearsal has the wrong role."
# Lighthouse chapter progress and save errors — Status or error (validate state); followed by a dynamic detail
const LIGHTHOUSE_JOURNEY_3E836B83D99B := "The rehearsal does not match its saved source: "
# Local progress save status — Status or error (load data)
const LOCAL_SAVE_59005ED74543 := "This save is from a newer version of the app. It has been kept unchanged."
# Local progress save status — Status or error (load data)
const LOCAL_SAVE_27DCFA34F3AD := "Recovered the last saved progress after an interrupted write."
# Local progress save status — Status or error (load data)
const LOCAL_SAVE_34FCC2945DC1 := "The existing save could not be read. It is stored for retrieval."
# Local progress save status — Note after an unreadable save was moved aside (start fresh if unreadable)
const LOCAL_SAVE_STARTED_FRESH := "After You could not read your saved progress, so it started a new save. Your old save file is still on this phone."
## Start over on a chapter save that could not be verified (action_buttons.gd
## "start_over"): its hint, and the line when the old save could not be moved.
const START_OVER_HINT := "Play this chapter from the start. The old save stays on this phone."
const START_OVER_FAILED := "The old save could not be put aside, so nothing was changed."
# Local progress save status — Status or error (flush)
const LOCAL_SAVE_D4B7ABA2BF24 := "The progress was not saved due to an invalid format."
# Local progress save status — Status or error (flush)
const LOCAL_SAVE_2F0F16A1F066 := "Could not write progress on this device."
# Local progress save status — Status or error (flush)
const LOCAL_SAVE_5A7DDFC3534D := "Progress write was interrupted. Your previous save is still available."
# Local progress save status — Status or error (flush)
const LOCAL_SAVE_F6541C60A66B := "Failed to save the previous save."
# Local progress save status — Status or error (flush)
const LOCAL_SAVE_4CB79AD2E17E := "The new save was recoverable, but was not able to be the active save."
# Photo transfer progress and errors — Status or error
const PHOTO_TRANSFER_CLIENT_DF5BE7983DE5 := "Photos remain on this phone until you create a transfer."
# Photo transfer progress and errors — Status or error (abandon local plan)
const PHOTO_TRANSFER_CLIENT_E6F94A342A5A := "The unfinished plan was cleared on this phone. Local photos are retained. Uploaded temporary copies will stay until received or until they expire, but the limit of one per day will still apply."
# Photo transfer progress and errors — Status or error (begin)
const PHOTO_TRANSFER_CLIENT_02697535A42C := "Your account or saved transfer could not be read. No replacement has been made."
# Photo transfer progress and errors — Status or error (error)
const PHOTO_TRANSFER_CLIENT_B1FA7A4A3DFA := "A new transfer can be made every 24 hours. A transfer may still be received or continued even if it is an existing transfer."
# Photo transfer progress and errors — Status or error (error)
const PHOTO_TRANSFER_CLIENT_AD42010C79B5 := "Transfer paused. The saved request and completed photos are retained. Please try again in %d seconds."
# Photo transfer progress and errors — Status or error (error)
const PHOTO_TRANSFER_CLIENT_BB4817187B13 := "The temporary photo storage is full. Your photos remain on this phone. Wait for space and continue the same transfer."
# Photo transfer progress and errors — Status or error (error)
const PHOTO_TRANSFER_CLIENT_F9A4A829D88A := "This temporary transfer is no longer in effect. Photos that have been received are safe on this phone. Prepare a new transfer on the original phone."
# Photo transfer progress and errors — Status or error (error)
const PHOTO_TRANSFER_CLIENT_2BF67E9A3F2E := "Your account changed. Before transferring photos, go back to Account & recovery."
# Photo transfer progress and errors — Status or error (error)
const PHOTO_TRANSFER_CLIENT_852AB0CE2F74 := "Transfer paused. Test your connection and proceed. Your photos and the exact saved request are retained."
# Photo transfer progress and errors — Status or error (refresh)
const PHOTO_TRANSFER_CLIENT_4DEDA82BAEA1 := "Checking your temporary transfer…"
# Photo transfer progress and errors — Status or error (refresh)
const PHOTO_TRANSFER_CLIENT_4CC75B629CEB := "The transfer reply could not be verified. No pictures were altered."
# Photo transfer progress and errors — Status or error (refresh)
const PHOTO_TRANSFER_CLIENT_CE374AA315A9 := "%d photos are ready to receive. Temporary copies are valid for a maximum of 14 days from upload."
# Photo transfer progress and errors — Status or error (refresh)
const PHOTO_TRANSFER_CLIENT_318D68E3863C := "There are no photos waiting on the server. A transfer can be made from this phone."
# Photo transfer progress and errors — Status or error (prepare)
const PHOTO_TRANSFER_CLIENT_15570FF9F693 := "First, continue the transfer of the saved data from this phone. No second upload has started."
# Photo transfer progress and errors — Status or error (prepare)
const PHOTO_TRANSFER_CLIENT_73B2C3320E73 := "There are no readable photos to transfer."
# Photo transfer progress and errors — Status or error (resume upload)
const PHOTO_TRANSFER_CLIENT_78AD3668830A := "This phone has no pending upload."
# Photo transfer progress and errors — Status or error (upload)
const PHOTO_TRANSFER_CLIENT_B2AB55C00617 := "Reserving temporary photo storage…"
# Photo transfer progress and errors — Status or error (upload)
const PHOTO_TRANSFER_CLIENT_6BF6BB0AE3B6 := "The transfer session is not the same as the one saved on this phone."
# Photo transfer progress and errors — Status or error (upload)
const PHOTO_TRANSFER_CLIENT_D2712625E9C0 := "Complete the photo batch transfer on this phone before setting up another transfer."
# Photo transfer progress and errors — Status or error (upload)
const PHOTO_TRANSFER_CLIENT_A2F984735D44 := "The photo could not be read from the saved file. No save confirmation was sent to the server, and its copy has not been removed."
# Photo transfer progress and errors — Status or error (upload)
const PHOTO_TRANSFER_CLIENT_C62607E0EC74 := "%d photos prepared. Recover your account on the other phone, then select Receive photos within 14 days."
# Photo transfer progress and errors — Status or error (receive)
const PHOTO_TRANSFER_CLIENT_226CE43B8321 := "Keep preparing the saved upload before receiving photos on this phone."
# Photo transfer progress and errors — Status or error (receive)
const PHOTO_TRANSFER_CLIENT_21E01817A543 := "Looking at pictures that can be received…"
# Photo transfer progress and errors — Status or error (receive)
const PHOTO_TRANSFER_CLIENT_EC826B26AF45 := "The transfer inventory could not be verified. No server photos were deleted."
# Photo transfer progress and errors — Status or error (receive)
const PHOTO_TRANSFER_CLIENT_40A26CED3E51 := "%d photos are saved on this phone. Their temporary copies on the server have been removed."
# Photo transfer progress and errors — Status or error (receive)
const PHOTO_TRANSFER_CLIENT_3F06A8AD2ED4 := "No photos are waiting to be received."
# Photo transfer progress and errors — Status or error (send pending)
const PHOTO_TRANSFER_CLIENT_EB45998E4C92 := "The confirmation did not match the saved photo batch. The batch is kept for a safe retry."
# Photo transfer progress and errors — Status or error (storage error)
const PHOTO_TRANSFER_CLIENT_A2C045C29B14 := "This phone was unable to save or read the photo safely. It has not informed the server that any unverified photo was safely received. Clear up some space on the device and proceed."
# Photo transfer progress and errors — Status or error (invalid receive)
const PHOTO_TRANSFER_CLIENT_FFDC2731C383 := "The received photo batch differs from its inventory. This phone has not acknowledged any unverified photo to the server as safely saved on this phone."
# Purchase and access status — Status or error (unavailable)
const PURCHASES_49387E2DE82E := "Purchases aren't available in this version of the game."
# Purchase and access status — Status or error (on result)
const PURCHASES_79A34D6B63D8 := "We couldn't read the store's answer. If you were charged, tap Restore purchases, or contact us."
# Purchase and access status — Status or error (on result)
const PURCHASES_1A3E50F05727 := "Couldn't check your purchases. Please try again."
# Additional source scan; review surrounding UI flow
const RECOVERY_DETAILS_CE7907464194 := "\\A[ \\t\\r\\n]*(?:After You recovery details[ \\t\\r\\n]+)?Identity:[ \\t\\r\\n]*([A-Za-z0-9_-]{22})[ \\t\\r\\n]+Recovery code:[ \\t\\r\\n]*([A-Za-z0-9_-]{43})[ \\t\\r\\n]*\\z"
# Relay chapter progress and save errors — Status or error (load data)
const RELAY_JOURNEY_AAD38006E9E9 := "This chapter is not supported. No save file was opened."
# Relay chapter progress and save errors — Status or error (save draft)
const RELAY_JOURNEY_2AF0FCE9863E := "This chapter is already complete. Its recordings have been kept."
# Relay chapter progress and save errors — Status or error (validate state)
const RELAY_JOURNEY_0B5E838FD37D := "No turn may be placed in a completed chapter."
# Online chapter room status and errors — Status or error (load lobby)
const RELAY_ONLINE_SESSION_268ED4C8A12F := "This service does not have online chapters available at this time. Local practice is still available."
# Online chapter room status and errors — Status or error (load lobby)
const RELAY_ONLINE_SESSION_58EDF3D26999 := "The room list could not be verified. Rooms that have been saved are still available."
# Online chapter room status and errors — Status or error (load lobby)
const RELAY_ONLINE_SESSION_EDC8E84089EF := "Unsupported data is present in the room list. Saved rooms are kept."
# Online chapter room status and errors — Status or error (can leave the room)
const RELAY_ONLINE_SESSION_78B4A09B905D := "Finishing something in your room first. Try again in a moment."
# Online chapter room status and errors — Status or error (can leave the room)
const RELAY_ONLINE_SESSION_800EE194F524 := "Finishing your last room tap first. Try again in a moment."
# Online chapter room status and errors — Status or error (can leave the room)
# Online chapter room status and errors — Status or error (create room)
const RELAY_ONLINE_SESSION_7805B3DE8AEB := "This chapter is not enabled by the service. Existing rooms and local practice are kept."
# Online chapter room status and errors — Status or error (create room)
const RELAY_ONLINE_SESSION_8C3AC7311985 := "Finishing your last room tap first. Try again in a moment."
# Online chapter room status and errors — Status or error (join room)
const RELAY_ONLINE_SESSION_DA1FB43C8998 := "Verify the invitation code, or complete the saved create/join request first."
# Online chapter room status and errors — Status or error (retry lobby)
const RELAY_ONLINE_SESSION_C0AD24FCB05A := "A valid room was not confirmed. Retry this same saved request."
# Online chapter room status and errors — Status or error (retry lobby)
const RELAY_ONLINE_SESSION_A992AB428735 := "The service returned another chapter for the saved create request. Its key is kept."
# Online chapter room status and errors — Status or error (retry lobby)
const RELAY_ONLINE_SESSION_22A1E8B58248 := "The returned room does not match your invitation. The saved request is kept."
# Online chapter room status and errors — Status or error (retry lobby)
const RELAY_ONLINE_SESSION_DD6B81F86F45 := "The verified room does not match the chapter in the exact saved request. The key of the request is retained."
# Online chapter room status and errors — Status or error (open room)
const RELAY_ONLINE_SESSION_28632F597E2A := "The current room's save could not be read. Reopen the same room and see if it has saved before switching."
# Online chapter room status and errors — Status or error (open room)
# Online chapter room status and errors — Status or error (photo hint error)
const RELAY_ONLINE_SESSION_E8DD10D9AA25 := "The photo reference could not be saved on this device. Save that reference again now to retain the ability to edit photos later, or proceed without a photo. Your contribution has already been saved."
# Online chapter room status and errors — Status or error (ready)
const RELAY_ONLINE_SESSION_96B0DAE51346 := "Load or recover your identity before opening an online chapter."
# Online chapter room status and errors — Status or error (ready)
const RELAY_ONLINE_SESSION_89150FD11B4C := "The Relay room list was not readable. It has not been replaced yet."
# Online chapter room status and errors — Status or error (ready)
const RELAY_ONLINE_SESSION_A9B9B58DCC87 := "This is a room list that requires a compatible application. Its data is kept unchanged."
# Online chapter room status and errors — Status or error (can lobby mutate)
const RELAY_ONLINE_SESSION_D8B61E4543F4 := "Online chapter creation and submissions are currently unavailable. Existing rooms and solo practice are kept."
# Online chapter room status and errors — Status or error (can lobby mutate)
# Online chapter room status and errors — Status or error (can lobby mutate)
# Online chapter room status and errors — Status or error (write index)
const RELAY_ONLINE_SESSION_E491F4F0F93A := "Couldn't save this room on your phone. Free up some space and try again."
# Online chapter room status and errors — Status or error (failure)
const RELAY_ONLINE_SESSION_9C59ACB8FC3A := "Couldn't reach the server. Your turn is kept. Try again."
# Shared chapter rehearsal, room and save errors — Status or error (invalidate identity)
const RELAY_ROOM_COORDINATOR_D83FB37B5CFC := "Complete loading/recovery of identity prior to opening room."
# Shared chapter rehearsal, room and save errors — Status or error (bind room)
const RELAY_ROOM_COORDINATOR_86B1462AD35E := "The identity should be prepared and the room should be valid."
# Shared chapter rehearsal, room and save errors — Status or error (bind room)
# Shared chapter rehearsal, room and save errors — Status or error (bind room)
const RELAY_ROOM_COORDINATOR_51FA87EA6C7A := "Wait for the current room request."
# Shared chapter rehearsal, room and save errors — Status or error (bind room)
const RELAY_ROOM_COORDINATOR_C4AFE12FC876 := "This room's local save could not be read. It has not been replaced."
# Shared chapter rehearsal, room and save errors — Status or error (bind room)
const RELAY_ROOM_COORDINATOR_604A0BACD534 := "This room save is not supported or cannot be verified. It has been kept unchanged."
# Shared chapter rehearsal, room and save errors — Status or error (save draft)
const RELAY_ROOM_COORDINATOR_09FED8C87561 := "Refresh your turn or reconcile its saved submission first."
# Shared chapter rehearsal, room and save errors — Status or error (save draft)
const RELAY_ROOM_COORDINATOR_56C2B84DDCD8 := "This rehearsal and the verified room context do not match."
# Shared chapter rehearsal, room and save errors — Status or error (create live simulation)
const RELAY_ROOM_COORDINATOR_D879B5A3D87C := "Refresh your own turn before starting a rehearsal."
# Shared chapter rehearsal, room and save errors — Status or error (create live simulation)
const RELAY_ROOM_COORDINATOR_8F47C70FEFCA := "This room's rehearsal could not be replay-verified."
# Shared chapter rehearsal, room and save errors — Status or error (save live draft)
const RELAY_ROOM_COORDINATOR_52D3BB714BCD := "Live autosave is only available for this room's active rehearsal."
# Shared chapter rehearsal, room and save errors — Status or error (save live draft)
const RELAY_ROOM_COORDINATOR_054B1FA46C85 := "This rehearsal is associated with another identity, room or checkpoint."
# Shared chapter rehearsal, room and save errors — Status or error (save live draft)
const RELAY_ROOM_COORDINATOR_53B70FA2233F := "Start a new rehearsal after resetting its engine."
# Shared chapter rehearsal, room and save errors — Status or error (save live draft)
const RELAY_ROOM_COORDINATOR_B17841629D7A := "The controls or source of the active rehearsal changed."
# Shared chapter rehearsal, room and save errors — Status or error (save live draft)
const RELAY_ROOM_COORDINATOR_710CC18E05E5 := "The live recording no longer matches its verified source."
# Shared chapter rehearsal, room and save errors — Status or error (commit)
const RELAY_ROOM_COORDINATOR_BBE0446F0FDD := "This turn is not available or a saved submission still requires review."
# Shared chapter rehearsal, room and save errors — Status or error (commit)
const RELAY_ROOM_COORDINATOR_D74CA6BA0A5A := "This contribution has not completed its verified goal."
# Shared chapter rehearsal, room and save errors — Status or error (commit)
const RELAY_ROOM_COORDINATOR_FF537A6505A8 := "The completed pair could not be verified."
# Shared chapter rehearsal, room and save errors — Status or error (fork)
const RELAY_ROOM_COORDINATOR_827CAA5E0407 := "Refresh the room and review any saved submission before re-starting a stage."
# Shared chapter rehearsal, room and save errors — Status or error (fork)
const RELAY_ROOM_COORDINATOR_CFE2D14056BD := "No saved contribution exists at that checkpoint to restart."
# Shared chapter rehearsal, room and save errors — Status or error (reconcile)
const RELAY_ROOM_COORDINATOR_A65FC7EDAE81 := "Currently, the status of saved submissions cannot be checked."
# Shared chapter rehearsal, room and save errors — Status or error (archive held submission)
const RELAY_ROOM_COORDINATOR_327B5AC5686B := "A submission can only be archived once it is definitely on hold. Look at the uncertain receipts first."
# Shared chapter rehearsal, room and save errors — Status or error (fetch pair)
const RELAY_ROOM_COORDINATOR_C3C090053E04 := "The memory identifier is not valid."
# Shared chapter rehearsal, room and save errors — Status or error (fetch pair)
const RELAY_ROOM_COORDINATOR_E6C7811105B3 := "The memory saved is not supported."
# Shared chapter rehearsal, room and save errors — Status or error (fetch pair)
const RELAY_ROOM_COORDINATOR_806EA219BFEC := "The saved memory lacks its source proof."
# Shared chapter rehearsal, room and save errors — Status or error (fetch pair)
const RELAY_ROOM_COORDINATOR_35B4466C889C := "Native replay verification failed."
# Shared chapter rehearsal, room and save errors — Status or error (prepare pending)
const RELAY_ROOM_COORDINATOR_CF423F666E23 := "The submission could not be safely prepared."
# Shared chapter rehearsal, room and save errors — Status or error (accept receipt)
const RELAY_ROOM_COORDINATOR_F62B6C5636FD := "The reply does not specify the submission saved on this phone. The request is saved."
# Shared chapter rehearsal, room and save errors — Status or error (accept receipt)
const RELAY_ROOM_COORDINATOR_84E284188722 := "Native verification of the returned room failed. The saved submission is still pending."
# Shared chapter rehearsal, room and save errors — Status or error (accept receipt)
const RELAY_ROOM_COORDINATOR_44F9E57FF773 := "The returned room is older than the accepted contribution."
# Shared chapter rehearsal, room and save errors — Status or error (accept receipt)
const RELAY_ROOM_COORDINATOR_666CD1F2C6F9 := "Two different states used the same room revision."
# Shared chapter rehearsal, room and save errors — Status or error (accept snapshot)
const RELAY_ROOM_COORDINATOR_97B931D8DEE0 := "This turn can't be shown on this phone yet. Update After You, then open the room again."
## Open turns: this phone lost earlier turns of the room and gets them back from the friend's phone.
const OPEN_TURNS_MISSING := "Getting your earlier turns back from your friend's phone."
# Shared chapter rehearsal, room and save errors — Status or error (accept snapshot)
const RELAY_ROOM_COORDINATOR_FE7E854E465F := "An older room response was rejected."
# Shared chapter rehearsal, room and save errors — Status or error (network error)
const RELAY_ROOM_COORDINATOR_98C0DD025DA0 := "That turn couldn't be sent. It's still on your phone."
# Shared chapter rehearsal, room and save errors — Status or error (network error)
const RELAY_ROOM_COORDINATOR_F33051125010 := "Your account needs signing in again. Open Account and recovery."
# Shared chapter rehearsal, room and save errors — Status or error (network error)
const RELAY_ROOM_COORDINATOR_6B85BEE93D9C := "Sending turns is paused for now. Your turn is kept. Try again later."
# Shared chapter rehearsal, room and save errors — Status or error (network error)
const RELAY_ROOM_COORDINATOR_073A691CD782 := "Your friend's turn changed before yours was sent. Open the room again. Your turn is kept."
# Shared chapter rehearsal, room and save errors — Status or error (network error)
const RELAY_ROOM_COORDINATOR_DEB2573FA986 := "This room isn't there any more. Your turn is kept as a rehearsal."
# Shared chapter rehearsal, room and save errors — Status or error (persist)
const RELAY_ROOM_COORDINATOR_66CFB3646B2C := "The local room state is not safe for writing."
# Shared chapter rehearsal, room and save errors — Status or error (persist)
const RELAY_ROOM_COORDINATOR_5DADE5ECBD15 := "Local save failed. All work in progress was retained."
# Shared chapter rehearsal, room and save errors — Status or error (verify saved draft)
const RELAY_ROOM_COORDINATOR_2ACABC11D0D5 := "Native replay verification of the saved rehearsal failed. Its data has been kept."
# Online room connection and request errors — Status or error (request json)
const ROOMS_API_12A6D5364AAB := "This build does not have online rooms set up. Solo practice is offered."
# Online room connection and request errors — Status or error (request json)
const ROOMS_API_DA75E6F7A674 := "A room request is already in progress."
# Online room connection and request errors — Status or error (request json)
const ROOMS_API_7795AD99E31E := "Unable to connect."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_D48EF12F6094 := "Your friend moved while you were playing. Open the room again to see it."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_C28981B82853 := "Now it's your friend's turn. Your rehearsal has been kept."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_5835C935B81A := "This room is now on another island. Your rehearsal has been kept."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_EAFCF709F52F := "The previous recording was altered. Start a new rehearsal with the existing ghost."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_5CC5F70801E3 := "There are already two players in this room."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_62C9BE05BAC1 := "This invitation expired. Request a new room code from your friend."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_D49E99BBEA43 := "We couldn't find that room. Check the code, or ask your friend for a new one."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_57B8AA801916 := "That code doesn't look right. Check it and try again."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_A7ACF38988EE := "This room is gone. Your friend may have closed it. Replays saved on your phone stay."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_1E67482A5FA2 := "This room is gone. Your friend may have closed it. Replays saved on your phone stay."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_93CCDC2D04DB := "The room host needs Full Journey to continue to this island."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_5E389F16D75A := "The store was unable to confirm the unlock of the host. Try again later."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_0D1594F23669 := "Before going to the next island, invite your friend."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_EB1D2050F3FD := "This phone lost its sign in. Open Account & recovery and use your recovery code."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_E8B889FD37A2 := "The identity and recovery code were not matched."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_6B7E9BF8BFEB := "This saved request no longer matches the turn it was created for. It is on hold for review."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_1AFC0FA5D7E2 := "This room needs a newer version of After You. Update the game and open it again."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_B22D5D3F4AA1 := "Online rooms are paused for a short while. Your rooms and turns are kept."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_C4C651453BA5 := "This room needs a newer version of After You. Update the game and open it again."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_1E1E03A869B2 := "This room needs a newer version of After You. Update the game and open it again."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_238B348B3278 := "No receipt has been received for that saved request. The exact request can be retried."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_C3BA080A81FF := "This room's retained history has reached its limit. Old memories are still there."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_C35F1BDB3CB6 := "This phone lost its sign in. Open Account & recovery and use your recovery code."
# Online room connection and request errors — Status or error (error message)
const ROOMS_API_B0F756999849 := "We couldn't find that. It may be gone, or this version of the game may be too old. Your progress is kept."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_E8DBB96C75E9 := "Your account changed. Open these controls from the room you are in."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_E5B7BFAD0236 := "Safety settings could not be saved or read. Retain this app's data and try again."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_AA344A075EF9 := "Before sending another report, verify the status of the report that is already saved on this phone."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_A6DED400422A := "No saved report to view."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_C1E9BD8057C5 := "Open this action from the current shared room or photo."
const SAFETY_CLIENT_C1E9BD8057C5_NO_PHOTOS := "Open this action from the current shared room."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_1F309E690A7E := "You are not allowed to interact with this player. Your saved progress is kept."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_8C5AB045FF64 := "Before posting a new photo, read and agree to the community rules."
const SAFETY_CLIENT_8C5AB045FF64_NO_PHOTOS := "Before posting, read and agree to the community rules."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_BF0E05CF44A2 := "Reports are not available at this time. Do not delete the saved report on this phone, and repeat the process later."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_7B9885626C58 := "This safety response could not be verified. Your existing settings are kept."
# Community, report and block errors — Status or error (fail)
const SAFETY_CLIENT_C000D9B0CCAE := "The service was not reached by safety controls. Try again later; nothing has been silently accepted."

# Watching a replay that cannot open: each refusal says why.
const SEND_ROOM_BUSY := "Still checking the room. Your turn is kept. Try Save turn again in a moment."
const REPLAY_CANT_PLAY_NOW := "This replay can't be played right now. Try again in a moment."
const REPLAY_OLD_VERSION := "This replay is from an older version of the level, so it can't be played."
const REPLAY_COULD_NOT_OPEN := "This replay couldn't be opened. Try again."
const REPLAY_NOT_FOUND := "This replay can't be found anymore."

# Server refusals, one map for every screen (RoomsApi.error_message reads it). A line that ends
# with ROOM_TURN_KEPT is for a turn being sent, whose rehearsal stays on the phone.
const ERR_UNREACHED := "Couldn't reach the server. Check your connection and try again."
const ERR_SERVER_BUSY := "The server is busy right now. Try again in about a minute."
const CHALLENGE_OVER := "That challenge is over. Your list is updated."
const ERR_PUBLIC_WIFI := "Couldn't reach the server. If you're on public Wi-Fi, open its sign-in page first, then try again."
const ERR_FEATURE_OFF := "That's switched off for now. Check back soon."
const ERR_UNKNOWN := "Something went wrong on our side. Try again in a bit."
const ERR_SLOW_DOWN := "That's a lot of taps at once."
const ERR_WAIT_SOON := "Try again in a little while."
const ERR_WAIT_SECONDS := "Try again in a few seconds."
const ERR_WAIT_MINUTE := "Try again in about a minute."
const ERR_WAIT_MINUTES := "Try again in about %d minutes."
const ERR_WAIT_HOUR := "Try again in about an hour."
const ERR_WAIT_HOURS := "Try again in about %d hours."
const ERR_ROOM_FINISHED := "This room has just finished, so it was kept."
## The first half of a wait line, by code. The wait itself follows (wait_line). Any code ending in
## _rate_limited without its own entry gets ERR_SLOW_DOWN.
const ERR_WAIT_PREFIX := {
	"rate_limited": ERR_SLOW_DOWN,
	"friends_refresh_limited": "You're checking friends a lot.",
	"username_limited": "You've changed your name a few times lately.",
	"display_name_limited": "You've changed your name a few times lately.",
	"report_rate_limited": "You've sent as many reports as we can take today. That one wasn't sent.",
}
## This phone is too old for the room (the ERR_LINES entries); a send says so and keeps the rehearsal
## (TURN_PHONE_NEEDS_UPDATE, by the room coordinator). A room on a level the server dropped
## (unsupported_chapter) is retired: updating cannot help, so it says to host a new room (ROOM_BEFORE_UPDATE).
const JOIN_NEEDS_UPDATE := "This phone needs a newer After You for this room. Update, then try again."
const TURN_PHONE_NEEDS_UPDATE := "This phone needs a newer After You to send this turn. Update, then try again. " + ROOM_TURN_KEPT
const ERR_NEEDS_UPDATE := ["unsupported_simulation_version", "unsupported_catalog", "unsupported_recording_version"]
const ERR_LINES := {
	# An older server's refusal of anyone outside a duel's pair.
	"duel_pair_only": ROOMS_API_5CC5F70801E3,
	"turn_not_replayable": "That turn can't be played again.",
	"friend_list_full": FRIEND_LIST_FULL,
	"friend_list_full_peer": FRIEND_LIST_FULL_PEER,
	"friend_request_changed": "That request just changed. Your list is updating.",
	"friend_subscription_limit": "You can get hosting alerts from only so many friends. Turn one off to add another.",
	"friend_unavailable": "That friend isn't available right now. They may have taken back the request.",
	"friend_not_found": FRIEND_CODE_UNKNOWN,
	"player_blocked": "You can't do that with this player.",
	"friend_room_unavailable": "That friend's room isn't open right now.",
	"friend_not_joinable": "That room isn't open any more. Ask your friend to share it again.",
	"room_member_left": "Your friend left this room, so this turn can't be sent. " + ROOM_TURN_KEPT,
	"unsupported_chapter": ROOM_BEFORE_UPDATE,
	"unsupported_simulation_version": JOIN_NEEDS_UPDATE,
	"unsupported_catalog": JOIN_NEEDS_UPDATE,
	"unsupported_recording_version": JOIN_NEEDS_UPDATE,
	"hard_run_complete": HARD_RESET_REFUSED,
	"hard_not_your_turn": HARD_RESET_REFUSED,
	"hard_run_retry": "Hard runs have one try, so this turn can't be sent again. " + ROOM_TURN_KEPT,
	"recording_context_mismatch": "Your friend's turn changed before yours was sent. Open the room again. " + ROOM_TURN_KEPT,
	"turn_must_finish": "This last turn has to finish the stage. Play it through to the goal. " + ROOM_TURN_KEPT,
	"turn_already_seen": "Your friend already saw that turn, so it can't be played again. " + ROOM_TURN_KEPT,
	"hard_run_over": "This run is over, so this turn can't be sent. " + ROOM_TURN_KEPT,
	"history_offload_active": "This room is tidying up its memories. Try again in a minute. " + ROOM_TURN_KEPT,
	"open_turns_only": "This room plays with open turns. Update the game, then try again. " + ROOM_TURN_KEPT,
	"stale_replay_ack": "Your friend's turn changed while it played. Open the room again to see it. " + ROOM_TURN_KEPT,
	"stale_replay_restore": "Your friend's turn changed while it played. Open the room again to see it. " + ROOM_TURN_KEPT,
	"incomplete_first_turn": "That turn wasn't finished, so it wasn't sent. Play it through to the end.",
	"incomplete_second_turn": "That turn wasn't finished, so it wasn't sent. Play it through to the end.",
	"room_exists": "That room code is already taken. Make a new room and try again.",
	"duel_room_open": "Finish the duel before you close this room.",
	"room_finished": ERR_ROOM_FINISHED,
	"public_paused": PUBLIC_PAUSED,
	"entry_not_found": "That time is gone from the board, so there's nothing to report.",
	"duels_disabled": "Duels are switched off for now. Check back soon.",
	"duel_not_found": "That duel is no longer open.",
	"duel_not_running": "That duel is no longer open.",
	"duel_left": "That duel is no longer open.",
	"duel_host_first": "Your teammate opens this one first. Try again in a moment.",
	"duel_not_over": "That duel isn't over yet.",
	"duel_finished_for_you": "You've already finished this duel.",
	"give_up_capped": GIVE_UP_CAPPED,
	"give_up_alone": "You can't give up a duel you're playing alone.",
	"party_friends_only": "Only friends can do this. Add them as a friend first.",
	"duel_friends_only": "Only friends can do this. Add them as a friend first.",
	"opponent_busy": "They have a lot of ongoing duels. Try again later.",
	"block_list_full": "Your block list is full. Unblock someone to block another.",
	"provider_deletion_pending": "We're still clearing your account. Try again in a few minutes.",
	"deletion_in_progress": "Your rooms are still being cleared. Try again in a few minutes.",
	"deletion_not_ready": "Your account isn't ready to delete yet. Try again in a moment.",
	"room_partner_required": "You can only do this with a friend who is in a room with you.",
	"reported_photo_changed": "That photo changed. Open it again to report it.",
	"invalid_safety_request": "That didn't go through. Open it again from the room.",
	"request_busy": "Still working on your last tap. Give it a moment.",
	"usernames_disabled": "Usernames are switched off for now. Check back soon.",
	"service_unavailable": ERR_SERVER_BUSY,
	"server_busy": ERR_SERVER_BUSY,
	"energy_unavailable": ERR_SERVER_BUSY,
	"duels_busy": ERR_SERVER_BUSY,
	"challenge_withdrawn": CHALLENGE_OVER,
	"challenge_declined": CHALLENGE_OVER,
	"challenge_decided": CHALLENGE_OVER,
	"challenge_unfinished": CHALLENGE_OVER,
	"challenge_running": "That challenge already started. Your list is updated.",
	"challenge_expired": "That challenge ran out of time. Your list is updated.",
	"challenge_pair_gone": "Your pair split up, so that challenge closed. Your list is updated.",
	"party_invite_gone": "That invite was taken back.",
	"party_full": DUELS_PARTY_FULL,
	"duel_not_yours": "That duel isn't yours.",
	"queue_full": ERR_SERVER_BUSY,
}
## Server codes where trying the same thing again can help, whatever the status says: a tap that
## ran into another, or a wait that ends. Any other code helps only for no answer, 429 and 5xx,
## and never for a code that ends in _disabled.
const ERR_RETRY_HELPS := ["request_busy", "history_offload_active", "deletion_not_ready", "deletion_in_progress",
	"provider_deletion_pending", "friend_request_changed", "opponent_busy", "duels_busy"]

## "Try again in about N minutes." for a wait in milliseconds; the soft line when none is known.
static func wait_line(ms: int) -> String:
	if ms <= 0: return ERR_WAIT_SOON
	var seconds := ceili(ms / 1000.0)
	if seconds < 45: return ERR_WAIT_SECONDS
	var minutes := ceili(seconds / 60.0)
	if minutes <= 1: return ERR_WAIT_MINUTE
	if minutes < 90: return ERR_WAIT_MINUTES % minutes
	var hours := ceili(minutes / 60.0)
	return ERR_WAIT_HOUR if hours <= 1 else ERR_WAIT_HOURS % hours
# Shared replay collection labels and errors — Status or error (ready owner)
const SHARED_REPLAY_COLLECTION_56EB8B13F662 := "Failed to read replay list. Nothing was replaced."
# Shared replay collection labels and errors — Status or error (ready owner)
const SHARED_REPLAY_COLLECTION_B8854381546B := "A compatible app is required for the saved replay list."
# Shared replay collection labels and errors — Status or error (ready owner)
# Shared replay collection labels and errors — Status or error (refresh rooms)
const SHARED_REPLAY_COLLECTION_6599B5A786DB := "The list of shared rooms could not be understood."
# Shared replay collection labels and errors — Status or error (refresh memories)
const SHARED_REPLAY_COLLECTION_A28F454EF942 := "The list of common experiences was not comprehensible."
# Shared replay collection labels and errors — Status or error (refresh memories)
const SHARED_REPLAY_COLLECTION_9D9E39D6BA85 := "The shared memory list could not be verified."
# Shared replay collection labels and errors — Status or error (refresh memories)
const SHARED_REPLAY_COLLECTION_97C97316B16C := "Unexpected memory change. Its existing local copy was preserved."
# Shared replay collection labels and errors — Status or error (open memory)
const SHARED_REPLAY_COLLECTION_DEC15671DC42 := "The selected contribution does not match that memory."
# Shared replay collection labels and errors — Status or error (open memory)
# Shared replay collection labels and errors — Status or error (open memory)
const SHARED_REPLAY_COLLECTION_021757D055C8 := "Memory downloaded failed replay verification."
# Shared replay collection labels and errors — Status or error (remember room)
const SHARED_REPLAY_COLLECTION_6AC2E1B2141C := "The common chapter could not be confirmed."
# Shared replay collection labels and errors — Status or error (remember room)
const SHARED_REPLAY_COLLECTION_B198911049D6 := "The participants of this shared room were not as expected."
# Shared replay collection labels and errors — Status or error (remember room)
const SHARED_REPLAY_COLLECTION_84B86110B572 := "You have reached the maximum number of shared rooms you can save. Existing replays were kept."
# Shared replay collection labels and errors — Status or error (remember room)
const SHARED_REPLAY_COLLECTION_E2EA0728968C := "Your shared room list could not be saved."
# Shared replay collection labels and errors — Status or error (load memories)
const SHARED_REPLAY_COLLECTION_443522A1FE1C := "Your saved shared memories could not be read. Nothing was replaced."
# Shared replay collection labels and errors — Status or error (load memories)
const SHARED_REPLAY_COLLECTION_E4268D68D7C0 := "This memory cache needs a compatible app."
# Shared replay collection labels and errors — Status or error (load memories)
const SHARED_REPLAY_COLLECTION_358437D8CCC9 := "A memory that was saved was not verified. Nothing was replaced."
# Shared replay collection labels and errors — Status or error (cache)
const SHARED_REPLAY_COLLECTION_A8680E064CEB := "The same memory identifier was used in two different recordings. The original was retained."
# Shared replay collection labels and errors — Status or error (cache)
const SHARED_REPLAY_COLLECTION_E45145AF7D59 := "This room's saved memory cache is full. Existing recordings were kept."
# Shared replay collection labels and errors — Status or error (cache)
const SHARED_REPLAY_COLLECTION_4ACE7DB17681 := "This replay could not be saved for offline viewing."
# Shared replay collection labels and errors — Status or error (request get)
const SHARED_REPLAY_COLLECTION_790E8697F4D2 := "Connection unavailable. Replays that have already been saved on this device are still playable."
const SHARED_REPLAY_ON_FRIENDS_PHONE := "This part is saved on your friend's phone. It will be back here once they open this room again."
const MAIN_ROOM_HISTORY_SPACE := "Shared room replays kept on this phone: %s"
# Turn notification settings and status — Status or error
const TURN_NOTIFICATIONS_1875CCB77FB2 := "Notifications are off."
# Turn notification settings and status — Status or error (set enabled)
const TURN_NOTIFICATIONS_6B57E7FA9822 := "Checking Android notification permission…"
# Turn notification settings and status — Status or error (service)
const TURN_NOTIFICATIONS_F360625134B7 := "Open an online room with your saved identity to finish enabling notifications."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_93F91B5297EC := "Alerts couldn't be checked just now. Your game is fine."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_EBCCF05667BE := "The alert setup on this phone is from another version of the game, so it was left alone. Your game is fine."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_3ACFC48F089A := "Alerts aren't available right now. You can keep playing."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_F3CB97B22B0F := "This build does not have notifications for turns. You can continue to play."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_5015371169FE := "Android notifications are turned off. Turn them on in the Android settings and then try again here. Gameplay is unaffected."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_1DA0D2B61934 := "Alerts couldn't be set up safely, so none were turned on. You can keep playing."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_3B300B883B57 := "Android couldn't prepare notifications. Trying again… You can keep playing."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_D05B75D3C933 := "Turn notifications are on for this device."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_F20AF0DE21A8 := "Notifications could not be registered yet. Your room and drafts are unchanged."
# Turn notification settings and status — Status or error (reconcile)
const TURN_NOTIFICATIONS_9BF0800B5B39 := "The device token changed while turning on notifications. Checking it again…"
# Turn notification settings and status — Status or error (unregister)
const TURN_NOTIFICATIONS_A304E7C06EFD := "This device does not have notifications enabled. Service cleanup will attempt to be retried when connected."
# Turn notification settings and status — Status or error (unregister)
const TURN_NOTIFICATIONS_5EE708F03FC4 := "Notifications are off. Saving the cleanup result will be retried."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_818902F89094 := "Re-load or recover your identity before viewing photos."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_36FD256544BB := "The photo request could not be saved. Your game contribution is unaffected."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_F5147E8BD528 := "This is a photo request that requires a compatible app. It has been kept unchanged."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_2D9466B9AD57 := "This contribution needs a compatible app or an accepted turn receipt."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_D778CEB42110 := "The photo reply was not a match for the saved request. Re-check it before replacing."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_049CB6618C8B := "This photo has been altered since the request. Throw away the rejected photo request and then examine the current photo."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_500B53E60431 := "This room is at its photo limit. Old memories are still there."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_D0DF3995CEAD := "This room has been filled to its photo editing capacity. Old memories are still there."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_EB54DD379643 := "The local copy could not be deleted at this time. Repeat local cleanup."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_4BCECFC58CEF := "The photo stored locally has expired or is unreadable. Choose another photo."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_BA222EAF4AF7 := "New photo uploads are suspended. Your game contribution has been saved."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_E150E22B0DD1 := "Photo sharing is not available from this service yet."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_C58998DA3B39 := "Wait for the current photo request."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_4479F63911E2 := "Wait a bit before looking at this photo again."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_E08334A6C400 := "There is no picture with this turn."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_AD979EBCD53F := "Before replacing a photo request, review the saved photo request."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_12BFF20E238D := "Another room update is still in the works. Wait a second and then try photo again. Your photo that you kept has not been changed."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_48DD678C97F6 := "This contribution's saved receipt was not found. Go back to rooms and refresh before attempting again. Your kept photo is unchanged."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_AE5752E9DE40 := "The photo service was not available. Once connected, try again. Your photo remains the same, as does your game contribution."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_73EB9E586D0B := "This picture was sent to the original phones. Get its temporary photo transfer (if one was made) on this phone."
# Reaction photo request and storage errors — Status or error (fail)
const TURN_PHOTO_CONTROLLER_B32D65DAE5AF := "The image is not available. Try again or pass it up; it doesn't affect your game contribution."
# First Steps chapter catalog — initial display; hint a
const STAGE_CATALOG_2C27C6D030C4 := "Place your feet on the power pad. Maintain the glow and complete your recording."
# First Steps chapter catalog — initial display; hint b
const STAGE_CATALOG_9C41FEF5E8F3 := "Step on the low lift. Ride up, walk to the bell and ring it."
# First Steps chapter catalog — initial display; hint a
const STAGE_CATALOG_E2903051E240 := "Take the seed on the upper level. Throw it from the marked edge and open the garden with the other pad."
# First Steps chapter catalog — initial display; hint b
const STAGE_CATALOG_3B8B09C9B607 := "Catch the thrown seed at the bottom ring. Take it to the garden and plant it when the leaves open."
# Lighthouse chapter catalog — borrowed light; hint a
const STAGE_CATALOG_5CB0F8C748CE := "Leave a light on for your friend."
# Lighthouse chapter catalog — borrowed light; hint b
const STAGE_CATALOG_2D249B804408 := "Locate a bell to ring."
# Lighthouse chapter catalog — missing piece; hint a
const STAGE_CATALOG_3AC21DFE1370 := "Light a way to the missing lens."
# Lighthouse chapter catalog — missing piece; hint b
const STAGE_CATALOG_F928DF96CA2E := "Take the missing lens home."
# Lighthouse chapter catalog — two promises
const STAGE_CATALOG_AB2B94CAA7D7 := "Your friend requires additional time in the light."
# Lighthouse chapter catalog — two promises
const STAGE_CATALOG_73173CD29A96 := "Your friend should have a light to follow."
# Lighthouse chapter catalog — two promises
const STAGE_CATALOG_AD4DEFD472A8 := "The light was cut off. Try another turn."
# Lighthouse chapter catalog — two promises
const STAGE_CATALOG_93A249472FFA := "The light is not yet ready to save."
# Lighthouse chapter catalog — two promises; hint a
const STAGE_CATALOG_6020135FC748 := "Leave one light on for your friend."
# Lighthouse chapter catalog — two promises; hint b
const STAGE_CATALOG_AE526D45F8E5 := "Light both receivers."
# Lighthouse chapter catalog — two promises; completion message
const STAGE_CATALOG_FE222A57C423 := "Both receivers are illuminated. Preview your turn, then save it."
# Lighthouse chapter catalog — after the first bell
const STAGE_CATALOG_40BF95F22427 := "Light the first path"
# Lighthouse chapter catalog — after the first bell
const STAGE_CATALOG_96788A978EE0 := "Light the second path"
# Lighthouse chapter catalog — after the first bell
const STAGE_CATALOG_7220843FC24F := "Start the light sequence over from the beginning."
# Lighthouse chapter catalog — after the first bell; hint a
const STAGE_CATALOG_7C53331C7B69 := "Leave a trail of light for your friend."
# Lighthouse chapter catalog — after the first bell; hint b
const STAGE_CATALOG_76EEF9EFC796 := "Find a way to the tower bell."
# Lighthouse chapter catalog — after the first bell; completion message
const STAGE_CATALOG_1716777DE4B4 := "You reached the tower and rang its bell. Preview your turn, then save it."
# Lighthouse chapter catalog — what carried you; title
const STAGE_CATALOG_7EF4E1C96BAC := "What Carried You Can Come With You"
# Lighthouse chapter catalog — what carried you; hint a
const STAGE_CATALOG_269CDD6F2BE9 := "Leave the lens where your friend can reach it."
# Lighthouse chapter catalog — what carried you; hint b
const STAGE_CATALOG_383A6AD272C5 := "Bring the lens to the tower."
# Lighthouse chapter catalog — what carried you; completion message
const STAGE_CATALOG_0114C1D56C6E := "The lens is in the tower projector. Preview your turn, then save it."
# Lighthouse chapter catalog — a welcome left on
const STAGE_CATALOG_3C6C84A6D7BD := "Your friend should have a light to follow."
# Lighthouse chapter catalog — a welcome left on
const STAGE_CATALOG_2C0D4F05AB0E := "The light was cut off. Try another turn."
# Lighthouse chapter catalog — a welcome left on
const STAGE_CATALOG_E098029083B0 := "Your friend requires additional time in the light."
# Lighthouse chapter catalog — a welcome left on
const STAGE_CATALOG_44C1B603DE80 := "Complete when the upper light is on."
# Lighthouse chapter catalog — a welcome left on; hint a
const STAGE_CATALOG_0CC2BDA77E68 := "Leave your light shining."
# Lighthouse chapter catalog — a welcome left on; hint b
const STAGE_CATALOG_C838C3A12944 := "Wake the lighthouse."
# Lighthouse chapter catalog — a welcome left on; completion message
const STAGE_CATALOG_E5568B4B09C7 := "The lighthouse is on. Preview your turn, then save it."
# V2 chapter catalog — relay isles; hint a
const STAGE_CATALOG_9607D8DF8300 := "Hold the west plate and throw to the middle island."
# V2 chapter catalog — relay isles; hint b
const STAGE_CATALOG_24E735096121 := "Catch the seed and put it in the relay socket."
# V2 chapter catalog — relay isles; hint a
const STAGE_CATALOG_A4E97D8E7D9E := "Remove the seed from the relay. Stand on the next plate to hold it down and throw."
# V2 chapter catalog — relay isles; hint b
const STAGE_CATALOG_D433013BE215 := "Follow both bridges, collect the seed and plant it."





# Compact objective caption or numeric display.
const OBJECTIVE_PANEL_0D1AB3F4B1AF := "%.1f / %.1f s"

# Compact objective caption or numeric display.
const OBJECTIVE_PANEL_E08FF54FB4F9 := "%d / %d"


const COOPERATIVE_HIGH_SUMMARY := "I'm writing this from the deck, where the breeze is lovely and nobody's shouting. Well, you're shouting. You say the grass down below is warmer, and you've said it about nine times since lunch. I can see your hat from up here and it looks very small. Come up and see for yourself, or I'll come down, but only for a bit."
const COOPERATIVE_ROLLING_SUMMARY := "It's a short walk home across the meadow, or it should be. You've stopped to say hello to every bee, and some of them twice. We set off after lunch and I can still see the tree we sat under. I've started counting bees too, so I can't really tell you off. See you at the next hedge."
const COOPERATIVE_CHECKPOINT := "Your friend can carry on from here."
const COOPERATIVE_COMPLETION := "Your progress is saved."
const COOPERATIVE_HOST_ACCESS := "Only the host needs it; a friend joins free."
# Full Journey subscription offer, shared by the store card and locked hosting.
const SUBSCRIPTION_PURPOSE := "Pays for hosting and server costs. Unlocks every paid chapter, solo and hosting."
## The Full Journey card's two Pollen panels, after the chapters (presentation/full_journey_benefits.gd).
const FULL_JOURNEY_ROOM_BOOST := "10% more Pollen for everyone in your room"
const FULL_JOURNEY_GRANT := "%s Pollen a month, growing every month you stay"
## A returning subscriber already at the top step.
const FULL_JOURNEY_GRANT_TOP := "%s Pollen a month, the top step"
## The step and the top step.
const FULL_JOURNEY_GRANT_NOTE := "%s more each month, up to %s. Paid on each monthly anniversary on both plans. It never expires."
## The ladder line's parts, joined with " · ".
const FULL_JOURNEY_LADDER_NEXT := "Next month: %s"
const FULL_JOURNEY_LADDER_BY := "By month %d: %s"
const FULL_JOURNEY_LADDER_TOP := "Top step: %s"
## The Full Journey card's perk group and plan rows (presentation/kit/offer_rows.gd).
const FULL_JOURNEY_WHAT_YOU_GET := "What you get"
const FULL_JOURNEY_GIFTS_NOTE := "Pollen and Fruits come every month"
const FULL_JOURNEY_POLLEN_NOTE := "Pollen comes every month"
const PLAN_CHOOSE := "Choose a plan"
const PLAN_BOTH := "Both plans give everything above."
const PLAN_MONTHLY := "Monthly"
const PLAN_YEARLY := "Yearly"
const PLAN_SUBSCRIBE := "Subscribe"
## A store price over a month or a year, and the yearly price spread over twelve months.
const PLAN_PRICE_MONTH := "%s a month"
const PLAN_PRICE_YEAR := "%s a year"
const SUBSCRIPTION_MONTHLY := "Subscribe · %s a month"
const SUBSCRIPTION_YEARLY := "Subscribe · %s a year"
const SUBSCRIPTION_TERMS_PLAY := "It renews automatically until you cancel. You can cancel any time in Google Play under Payments & subscriptions, and Full Journey stays unlocked until the end of the period you paid for."
const SUBSCRIPTION_ACTIVE := "Your subscription pays for hosting and server costs. You can change or cancel it in Google Play."
const SUBSCRIPTION_MANAGE := "Manage subscription"
const SUBSCRIPTION_PRIVACY := "Privacy policy"
# iOS wording for text that names Android or Google Play. for_platform() picks it on iOS;
# every other build keeps the original text above or beside it, byte for byte.
const SUBSCRIPTION_TERMS_APP_STORE := "Payment is charged to your Apple Account when you confirm. The subscription renews automatically unless you cancel at least 24 hours before the current period ends. You can manage or cancel it in your App Store account settings, and Full Journey stays unlocked until the end of the period you paid for."
const SUBSCRIPTION_ACTIVE_IOS := "Your subscription pays for hosting and server costs. You can change or cancel it in the App Store."
const SUBSCRIPTION_TERMS_OF_USE := "Terms of Use"
const MAIN_3E8E7DA4CEE6_IOS := "This build has no secure storage for an online identity."
const MAIN_F890477C65DE_IOS := "Your identity isn't linked to your name or email. iOS keeps device credentials in its encrypted Keychain. Your recovery code gives access to your online identity; keep it private."
const MAIN_570EC629872D_IOS := "Creating or recovering an online identity requires two things: secure storage on this device and a connection to the service."
const MAIN_EF43E19393E4_IOS := "Decide if you want to receive notifications when your friend leaves a turn. Tap on a notification to go back to your shared room. Your current turn will not be interrupted."
const PURCHASES_49387E2DE82E_IOS := "Purchases aren't available in this version of the game."
const TURN_NOTIFICATIONS_6B57E7FA9822_IOS := "Checking notification permission…"
const TURN_NOTIFICATIONS_5015371169FE_IOS := "Notifications are off for After You. Turn them on in Settings, then try again here. Gameplay is unaffected."
const TURN_NOTIFICATIONS_3B300B883B57_IOS := "Notifications couldn't be set up. Trying again… You can keep playing."
const COOPERATIVE_UPPER_PATH_A := "Assist your friend to the loft."
const COOPERATIVE_UPPER_PATH_B := "Climb up to the trampoline above."
const COOPERATIVE_DOWN_AND_AROUND_A := "Open a way through the lower islands."
const COOPERATIVE_DOWN_AND_AROUND_B := "Arrive at the garden trampoline."
const COOPERATIVE_WEIGHT_OF_A_FRIEND_A := "Support your friend in crossing with the ball's weight."
const COOPERATIVE_WEIGHT_OF_A_FRIEND_B := "Find a way to keep both crossings open."
const COOPERATIVE_BRING_IT_HOME_A := "Return the ball to your friend."
const COOPERATIVE_BRING_IT_HOME_B := "Roll the ball home."
const COOPERATIVE_FINISH_ROUTE := "Complete the course with your friend."
const COOPERATIVE_LEAVE_BALL := "Leave the ball on the marker.\nYour friend will take over from there."
const COOPERATIVE_KEEP_CROSSING := "Your friend requires the crossing to remain open."
const COOPERATIVE_MORE_TIME := "Try again with more time left for your friend."
const RESERVED_SELECTOR := "Your friend's selector"
const RESERVED_MIRROR := "Your friend's mirror"
const RESERVED_CREST := "Your friend's crest"
const RESERVED_LENS := "Your friend's lens"
const RECORDING_FIRST_TURN := "The first turn can't have a friend's recording."
const RECORDING_NOT_READY := "Your friend's recording is not ready."
const RECORDING_MISMATCH := "Your friend's recording does not match."
const RECORDING_UNEXPECTED := "This turn should not have a friend's recording."
## The player's words for lines the simulators keep in their snapshots (pinned by snapshot digests).
const SNAPSHOT_FRIEND_1 := "Leave the lens where your friend can reach it."
const SNAPSHOT_FRIEND_2 := "From this moment on, your friend can take the lens."
const SNAPSHOT_FRIEND_3 := "The lens is not available to your friend yet."
const SNAPSHOT_FRIEND_4 := "Your friend does not have enough time to get to the lens."
const SNAPSHOT_FRIEND_5 := "Your friend requires additional light for the first crossing."
const SNAPSHOT_FRIEND_6 := "Your friend needs more light for the second crossing."
const SNAPSHOT_FRIEND_7 := "Your friend should have a light to follow."
const SNAPSHOT_FRIEND_8 := "Your friend requires additional time in the light."
const SNAPSHOT_FRIEND_9 := "Throw earlier so your friend has time to catch and deliver the seed."

# Notifications screen: the optional alert when a friend asks you to redo your turn.
const FRIEND_ALERTS := "Also tell me about friend requests and duels"
const TURN_REQUEST_NOTIFICATIONS := "Also tell me when my friend asks for a redo"
const TURN_REQUEST_NOTIFICATIONS_NEEDS_TURNS := "Turn on notifications first."

## A TEXT key with this suffix is the solo wording of the key before it: what
## the line says when the "friend" is the player's own memory.
const SOLO := ".solo"

const TEXT := {
	"first_steps.lift_a": FIRST_STEPS_LIFT_HINT_A_SHOWN,
	"first_steps.lift_b": FIRST_STEPS_LIFT_HINT_B_SHOWN,
	"long_way_home.path_a": LONG_WAY_HOME_PATH_HINT_A_SHOWN,
	"block.hold_door_a": BLOCK_HOLD_DOOR_HINT_A_SHOWN,
	"block.relay_lever_a": BLOCK_RELAY_LEVER_HINT_A_SHOWN,
	"block.selector_gate_a": BLOCK_SELECTOR_GATE_HINT_A_SHOWN,
	"sleeping_lighthouse.borrowed_b": SLEEPING_LIGHTHOUSE_BORROWED_HINT_B_SHOWN,
	"pip_school.stage_1_b": PIP_SCHOOL_STAGE_1_HINT_B_SHOWN,
	"house.open_the_house_a": HOUSE_OPEN_HINT_A,
	"house.open_the_house_b": HOUSE_OPEN_HINT_B,
	"house.the_room_below_a": HOUSE_BELOW_HINT_A,
	"house.the_room_below_b": HOUSE_BELOW_HINT_B,
	"wishing_well.go_on_ahead_a": WISHING_WELL_AHEAD_HINT_A,
	"wishing_well.go_on_ahead_b": WISHING_WELL_AHEAD_HINT_B,
	"wishing_well.back_for_you_a": WISHING_WELL_BACK_HINT_A,
	"wishing_well.back_for_you_b": WISHING_WELL_BACK_HINT_B,
	"turn_of_the_tide.set_the_tide_a": TURN_OF_THE_TIDE_SET_HINT_A_SHOWN,
	"turn_of_the_tide.set_the_tide_b": TURN_OF_THE_TIDE_SET_HINT_B,
	"turn_of_the_tide.slack_water_a": TURN_OF_THE_TIDE_SLACK_HINT_A,
	"turn_of_the_tide.slack_water_b": TURN_OF_THE_TIDE_SLACK_HINT_B,
	"turn_of_the_tide_v2.slack_water_b": TURN_OF_THE_TIDE_V2_SLACK_HINT_B_SHOWN,
	"journey.drowned_you": JOURNEY_DROWNED_YOU,
	"journey.drowned_friend": JOURNEY_DROWNED_FRIEND,
	"journey.drowned_friend" + SOLO: JOURNEY_DROWNED_MEMORY,
	"journey.fell_you": JOURNEY_FELL_YOU,
	"journey.fell_friend": JOURNEY_FELL_FRIEND,
	"journey.fell_friend" + SOLO: JOURNEY_FELL_MEMORY,
	"journey.floated": JOURNEY_FLOATED,
	"journey.thrown": JOURNEY_THROWN,
	"journey.dropped_you": JOURNEY_DROPPED_YOU,
	"journey.dropped_friend": JOURNEY_DROPPED_FRIEND,
	"journey.dropped_friend" + SOLO: JOURNEY_DROPPED_MEMORY,
	"journey.left_high": JOURNEY_LEFT_HIGH,
	"journey.in_flight": JOURNEY_IN_FLIGHT,
	"journey.on_closing": JOURNEY_ON_CLOSING,
	"cooperative.high_summary": COOPERATIVE_HIGH_SUMMARY,
	"cooperative.rolling_summary": COOPERATIVE_ROLLING_SUMMARY,
	"cooperative.checkpoint": COOPERATIVE_CHECKPOINT,
	"cooperative.completion": COOPERATIVE_COMPLETION,
	"cooperative.host_access": COOPERATIVE_HOST_ACCESS,
	"subscription.purpose": SUBSCRIPTION_PURPOSE,
	"subscription.monthly": SUBSCRIPTION_MONTHLY,
	"subscription.yearly": SUBSCRIPTION_YEARLY,
	"subscription.terms_play": SUBSCRIPTION_TERMS_PLAY,
	"subscription.active": SUBSCRIPTION_ACTIVE,
	"subscription.manage": SUBSCRIPTION_MANAGE,
	"subscription.privacy": SUBSCRIPTION_PRIVACY,
	"cooperative.upper_path_a": COOPERATIVE_UPPER_PATH_A,
	"cooperative.upper_path_b": COOPERATIVE_UPPER_PATH_B,
	"cooperative.down_and_around_a": COOPERATIVE_DOWN_AND_AROUND_A,
	"cooperative.down_and_around_b": COOPERATIVE_DOWN_AND_AROUND_B,
	"cooperative.weight_of_a_friend_a": COOPERATIVE_WEIGHT_OF_A_FRIEND_A,
	"cooperative.weight_of_a_friend_b": COOPERATIVE_WEIGHT_OF_A_FRIEND_B,
	"cooperative.bring_it_home_a": COOPERATIVE_BRING_IT_HOME_A,
	"cooperative.bring_it_home_b": COOPERATIVE_BRING_IT_HOME_B,
	"cooperative.finish_route": COOPERATIVE_FINISH_ROUTE,
	"cooperative.leave_ball": COOPERATIVE_LEAVE_BALL,
	"cooperative.keep_crossing": COOPERATIVE_KEEP_CROSSING,
	"cooperative.more_time": COOPERATIVE_MORE_TIME,
	"reserved.selector": RESERVED_SELECTOR,
	"reserved.mirror": RESERVED_MIRROR,
	"reserved.crest": RESERVED_CREST,
	"reserved.lens": RESERVED_LENS,
	"recording.first_turn": RECORDING_FIRST_TURN,
	"recording.not_ready": RECORDING_NOT_READY,
	"recording.mismatch": RECORDING_MISMATCH,
	"recording.unexpected": RECORDING_UNEXPECTED,
	"snapshot.friend_1": SNAPSHOT_FRIEND_1,
	"snapshot.friend_2": SNAPSHOT_FRIEND_2,
	"snapshot.friend_3": SNAPSHOT_FRIEND_3,
	"snapshot.friend_4": SNAPSHOT_FRIEND_4,
	"snapshot.friend_5": SNAPSHOT_FRIEND_5,
	"snapshot.friend_6": SNAPSHOT_FRIEND_6,
	"snapshot.friend_7": SNAPSHOT_FRIEND_7,
	"snapshot.friend_8": SNAPSHOT_FRIEND_8,
	"snapshot.friend_9": SNAPSHOT_FRIEND_9,
	"objective_panel.e08ff54fb4f9": OBJECTIVE_PANEL_E08FF54FB4F9,
	"objective_panel.0d1ab3f4b1af": OBJECTIVE_PANEL_0D1AB3F4B1AF,
	"lighthouse_preview.e52c132c24be": LIGHTHOUSE_PREVIEW_E52C132C24BE,
	"lighthouse_preview.da74c3a728fc": LIGHTHOUSE_PREVIEW_DA74C3A728FC,
	"lighthouse_preview.e51024e31751": LIGHTHOUSE_PREVIEW_E51024E31751,
	"lighthouse_preview.28d04cca22a1": LIGHTHOUSE_PREVIEW_28D04CCA22A1,
	"lighthouse_preview.95bca9ebb0c2": LIGHTHOUSE_PREVIEW_95BCA9EBB0C2,
	"lighthouse_preview.f16a117f0b10": LIGHTHOUSE_PREVIEW_F16A117F0B10,
	"lighthouse_preview.2485a17dbab1": LIGHTHOUSE_PREVIEW_2485A17DBAB1,
	"lighthouse_preview.1453a93a9bd0": LIGHTHOUSE_PREVIEW_1453A93A9BD0,
	"lighthouse_preview.8215c097b885": LIGHTHOUSE_PREVIEW_8215C097B885,
	"lighthouse_preview.7f3b08f42fed": LIGHTHOUSE_PREVIEW_7F3B08F42FED,
	"lighthouse_preview.e1352ba6d9ba": LIGHTHOUSE_PREVIEW_E1352BA6D9BA,
	"lighthouse_preview.ce5202bed332": LIGHTHOUSE_PREVIEW_CE5202BED332,
	"lighthouse_preview.dc7ede5d9a53": LIGHTHOUSE_PREVIEW_DC7EDE5D9A53,
	"main.6a7ecc3fd1b9": MAIN_6A7ECC3FD1B9,
	"main.73ebec98c7f5": MAIN_73EBEC98C7F5,
	"main.fcb8424b7f88": MAIN_FCB8424B7F88,
	"main.a776cd47c8d9": MAIN_A776CD47C8D9,
	"main.eb8856600899": MAIN_EB8856600899,
	"main.1e12325b0b49": MAIN_1E12325B0B49,
	"main.529cfae68df1": MAIN_529CFAE68DF1,
	"main.2cedb8f94036": MAIN_2CEDB8F94036,
	"main.a931aa250d92": MAIN_A931AA250D92,
	"main.c8f7a8fdc485": MAIN_C8F7A8FDC485,
	"main.de8ffd26387b": MAIN_DE8FFD26387B,
	"main.2bca37f28163": MAIN_2BCA37F28163,
	"main.27c2299c47ee": MAIN_27C2299C47EE,
	"main.e595640a21fc": MAIN_E595640A21FC,
	"main.0fee4c6e23f4": MAIN_0FEE4C6E23F4,
	"main.a1e007823ff0": MAIN_A1E007823FF0,
	"main.289d745f1246": MAIN_289D745F1246,
	"main.34b82590b663": MAIN_34B82590B663,
	"main.0a022ef54291": MAIN_0A022EF54291,
	"main.fc1f8bae026c": MAIN_FC1F8BAE026C,
	"main.dd823b20a782": MAIN_DD823B20A782,
	"main.5fe98b59e6ba": MAIN_5FE98B59E6BA,
	"main.8a2ff5596f1c": MAIN_8A2FF5596F1C,
	"main.a986d201176a": MAIN_A986D201176A,
	"main.ff5eb2a130cc": MAIN_FF5EB2A130CC,
	"main.b621c76a2638": MAIN_B621C76A2638,
	"main.199d5695599e": MAIN_199D5695599E,
	"main.b3b03d36065f": MAIN_B3B03D36065F,
	"main.3a4a78824ac3": MAIN_3A4A78824AC3,
	"main.c372e9dbd93a": MAIN_C372E9DBD93A,
	"main.8184deb41266": MAIN_8184DEB41266,
	"main.ed8e80825350": MAIN_ED8E80825350,
	"main.07713e9cc81e": MAIN_07713E9CC81E,
	"main.73fef220eaf1": MAIN_73FEF220EAF1,
	"main.6734074e99d4": MAIN_6734074E99D4,
	"main.a9ad59f7e952": MAIN_A9AD59F7E952,
	"main.0f8b4a22aefc": MAIN_0F8B4A22AEFC,
	"main.5bc549f4b951": MAIN_5BC549F4B951,
	"main.29b12de56eef": MAIN_29B12DE56EEF,
	"main.21155817127a": MAIN_21155817127A,
	"main.3e8e7da4cee6": MAIN_3E8E7DA4CEE6,
	"main.f0a53024d858": MAIN_F0A53024D858,
	"main.71b742112d9f": MAIN_71B742112D9F,
	"main.ec79109d7607": MAIN_EC79109D7607,
	"main.f890477c65de": MAIN_F890477C65DE,
	"main.93bf3a28c6f9": MAIN_93BF3A28C6F9,
	"main.3e50ef2b7ecb": MAIN_3E50EF2B7ECB,
	"main.570ec629872d": MAIN_570EC629872D,
	"main.3a0d8776e06f": MAIN_3A0D8776E06F,
	"main.f64c9883094a": MAIN_F64C9883094A,
	"main.65352ae6ee21": MAIN_65352AE6EE21,
	"main.632ffb4ba5d4": MAIN_632FFB4BA5D4,
	"main.5dccd071ae03": MAIN_5DCCD071AE03,
	"main.618916283742": MAIN_618916283742,
	"main.aa2b015d5d95": MAIN_AA2B015D5D95,
	"main.4e6353ebbdb9": MAIN_4E6353EBBDB9,
	"main.b1b6caa8087e": MAIN_B1B6CAA8087E,
	"main.6f5191162022": MAIN_6F5191162022,
	"main.b3745871eb1c": MAIN_B3745871EB1C,
	"main.a77ffd68f5e6": MAIN_A77FFD68F5E6,
	"main.01c351256351": MAIN_01C351256351,
	"main.41c32af5a224": MAIN_41C32AF5A224,
	"main.b3dd2f6125bc": MAIN_B3DD2F6125BC,
	"main.06d48ba3672c": MAIN_06D48BA3672C,
	"main.45d3b02f91ee": MAIN_45D3B02F91EE,
	"main.c1b99419085a": MAIN_C1B99419085A,
	"main.0e6d79faeec9": MAIN_0E6D79FAEEC9,
	"main.b49d9361392f": MAIN_B49D9361392F,
	"main.189e8206d026": MAIN_189E8206D026,
	"main.bde96f64e602": MAIN_BDE96F64E602,
	"main.3a8cb7c5d89f": MAIN_3A8CB7C5D89F,
	"main.4156ce133c4e": MAIN_4156CE133C4E,
	"main.2b7f40aee179": MAIN_2B7F40AEE179,
	"main.983ddfd98433": MAIN_983DDFD98433,
	"main.c93c27d9ab17": MAIN_C93C27D9AB17,
	"main.4335b260b3e1": MAIN_4335B260B3E1,
	"main.6fd20f7d08fa": MAIN_6FD20F7D08FA,
	"main.58f37d557118": MAIN_58F37D557118,
	"main.143d1d0db2c5": MAIN_143D1D0DB2C5,
	"main.6d018cbb9d68": MAIN_6D018CBB9D68,
	"main.9c9b9dfd3cc2": MAIN_9C9B9DFD3CC2,
	"main.88e7ac6a1f3d": MAIN_88E7AC6A1F3D,
	"main.7ee42fb6b934": MAIN_7EE42FB6B934,
	"main.35527882cda5": MAIN_35527882CDA5,
	"main.949ad8cb8bf2": MAIN_949AD8CB8BF2,
	"main.bcc9d85cf2c1": MAIN_BCC9D85CF2C1,
	"main.3820d398892a": MAIN_3820D398892A,
	"main.32a0d82e6871": MAIN_32A0D82E6871,
	"main.5367370eb8be": MAIN_5367370EB8BE,
	"main.db7add49f62d": MAIN_DB7ADD49F62D,
	"main.6fe6b224fd24": MAIN_6FE6B224FD24,
	"main.ef43e19393e4": MAIN_EF43E19393E4,
	"main.c4b947aaae59": MAIN_C4B947AAAE59,
	"main.55e41b8a33f9": MAIN_55E41B8A33F9,
	"main.15214ed7911c": MAIN_15214ED7911C,
	"main.310f42091578": MAIN_310F42091578,
	"main.f4f6af4420a6": MAIN_F4F6AF4420A6,
	"main.571e92f64ed1": MAIN_571E92F64ED1,
	"main.be8e691311ee": MAIN_BE8E691311EE,
	"main.8d6f750820dc": MAIN_8D6F750820DC,
	"relay_preview.7d6eecc5b2c3": RELAY_PREVIEW_7D6EECC5B2C3,
	"relay_preview.441e8d9c7d61": RELAY_PREVIEW_441E8D9C7D61,
	"relay_preview.dc436bb6f967": RELAY_PREVIEW_DC436BB6F967,
	"relay_preview.06fe980c1040": RELAY_PREVIEW_06FE980C1040,
	"relay_preview.53416f9c53e3": RELAY_PREVIEW_53416F9C53E3,
	"relay_preview.17179abfbe5c": RELAY_PREVIEW_17179ABFBE5C,
	"relay_preview.f8ebeb9fef49": RELAY_PREVIEW_F8EBEB9FEF49,
	"relay_preview.d4ff2d8d4cdf": RELAY_PREVIEW_D4FF2D8D4CDF,
	"relay_preview.6d5192f38dbe": RELAY_PREVIEW_6D5192F38DBE,
	"relay_preview.87ab91e6f763": RELAY_PREVIEW_87AB91E6F763,
	"relay_preview.e274b279c9cf": RELAY_PREVIEW_E274B279C9CF,
	"relay_preview.ae8554bd7c76": RELAY_PREVIEW_AE8554BD7C76,
	"relay_preview.7a4e91c6bb33": RELAY_PREVIEW_7A4E91C6BB33,
	"relay_preview.9d001b9a783f": RELAY_PREVIEW_9D001B9A783F,
	"relay_preview.8e35e137ea15": RELAY_PREVIEW_8E35E137EA15,
	"relay_preview.ef61644814da": RELAY_PREVIEW_EF61644814DA,
	"relay_preview.f85672e29deb": RELAY_PREVIEW_F85672E29DEB,
	"relay_preview.ae39b1e4a9f7": RELAY_PREVIEW_AE39B1E4A9F7,
	"relay_preview.34409dd3d3aa": RELAY_PREVIEW_34409DD3D3AA,
	"relay_preview.afc92040f3db": RELAY_PREVIEW_AFC92040F3DB,
	"relay_preview.9ddee52f0b85": RELAY_PREVIEW_9DDEE52F0B85,
	"relay_preview.93772d9a4da5": RELAY_PREVIEW_93772D9A4DA5,
	"relay_preview.faf7dfd92132": RELAY_PREVIEW_FAF7DFD92132,
	"relay_preview.d30d1660a268": RELAY_PREVIEW_D30D1660A268,
	"relay_preview.3db2a54beb93": RELAY_PREVIEW_3DB2A54BEB93,
	"relay_preview.ed3a094d0041": RELAY_PREVIEW_ED3A094D0041,
	"relay_preview.da6ba2478fe5": RELAY_PREVIEW_DA6BA2478FE5,
	"relay_preview.8d42d9e99baf": RELAY_PREVIEW_8D42D9E99BAF,
	"relay_preview.ff18c2378950": RELAY_PREVIEW_FF18C2378950,
	"relay_preview.761d2317cf80": RELAY_PREVIEW_761D2317CF80,
	"beam_field.d1d0a898da7f": BEAM_FIELD_D1D0A898DA7F,
	"beam_field.0a335806e9b1": BEAM_FIELD_0A335806E9B1,
	"beam_field.ca3d5f9cf1a7": BEAM_FIELD_CA3D5F9CF1A7,
	"beam_field.77e1faf2ac55": BEAM_FIELD_77E1FAF2AC55,
	"beam_field.d0bfb53373ea": BEAM_FIELD_D0BFB53373EA,
	"beam_field.0440ef189328": BEAM_FIELD_0440EF189328,
	"beam_field.db64d854e918": BEAM_FIELD_DB64D854E918,
	"beam_field.20ee8a8bc954": BEAM_FIELD_20EE8A8BC954,
	"beam_field.7ea321242b76": BEAM_FIELD_7EA321242B76,
	"beam_field.1dd95df05f20": BEAM_FIELD_1DD95DF05F20,
	"beam_field.ce0804510cbf": BEAM_FIELD_CE0804510CBF,
	"beam_field.c68bac8ba7a0": BEAM_FIELD_C68BAC8BA7A0,
	"beam_field.3cb4d3182e03": BEAM_FIELD_3CB4D3182E03,
	"beam_field.9517cdd989cb": BEAM_FIELD_9517CDD989CB,
	"beam_field.b901a58744e0": BEAM_FIELD_B901A58744E0,
	"beam_field.040a3b136a0e": BEAM_FIELD_040A3B136A0E,
	"beam_field.9d3f80045721": BEAM_FIELD_9D3F80045721,
	"beam_field.2ba97c2aa40e": BEAM_FIELD_2BA97C2AA40E,
	"action_buttons.720ad17c8cc7": ACTION_BUTTONS_720AD17C8CC7,
	"action_buttons.b35f6908bd12": ACTION_BUTTONS_B35F6908BD12,
	"action_buttons.e434ab682f32": ACTION_BUTTONS_E434AB682F32,
	"action_buttons.7ad5ed12d806": ACTION_BUTTONS_7AD5ED12D806,
	"action_buttons.6fb275114778": ACTION_BUTTONS_6FB275114778,
	"action_buttons.7b0d22bc0fec": ACTION_BUTTONS_7B0D22BC0FEC,
	"action_buttons.c3d6912e5e40": ACTION_BUTTONS_C3D6912E5E40,
	"action_buttons.09f37563336d": ACTION_BUTTONS_09F37563336D,
	"action_buttons.dcba5ab65e41": ACTION_BUTTONS_DCBA5AB65E41,
	"action_buttons.46c4ed81ff3a": ACTION_BUTTONS_46C4ED81FF3A,
	"action_buttons.2c04aa881c37": ACTION_BUTTONS_2C04AA881C37,
	"action_buttons.afc0afccc64c": ACTION_BUTTONS_AFC0AFCCC64C,
	"action_buttons.6abb187e5b3a": ACTION_BUTTONS_6ABB187E5B3A,
	"action_buttons.2ea711dfb723": ACTION_BUTTONS_2EA711DFB723,
	"action_buttons.d425c3411671": ACTION_BUTTONS_D425C3411671,
	"home_stage.88876ac2dd42": HOME_STAGE_88876AC2DD42,
	"home_stage.ca9aefeb7961": HOME_STAGE_CA9AEFEB7961,
	"photo_transfer_screen.7f9839ef5adf": PHOTO_TRANSFER_SCREEN_7F9839EF5ADF,
	"photo_transfer_screen.5a0341379e73": PHOTO_TRANSFER_SCREEN_5A0341379E73,
	"photo_transfer_screen.7ba87a5c7e5d": PHOTO_TRANSFER_SCREEN_7BA87A5C7E5D,
	"photo_transfer_screen.944dbfb9352b": PHOTO_TRANSFER_SCREEN_944DBFB9352B,
	"photo_transfer_screen.88ae6843b43c": PHOTO_TRANSFER_SCREEN_88AE6843B43C,
	"photo_transfer_screen.241593bbda11": PHOTO_TRANSFER_SCREEN_241593BBDA11,
	"photo_transfer_screen.f4cba4784de4": PHOTO_TRANSFER_SCREEN_F4CBA4784DE4,
	"photo_transfer_screen.df32364ec26c": PHOTO_TRANSFER_SCREEN_DF32364EC26C,
	"reaction_photo_flow.f22fd944c522": REACTION_PHOTO_FLOW_F22FD944C522,
	"reaction_photo_flow.f9cd4c279f7b": REACTION_PHOTO_FLOW_F9CD4C279F7B,
	"reaction_photo_flow.f33ab1cd15e0": REACTION_PHOTO_FLOW_F33AB1CD15E0,
	"reaction_photo_flow.501e887479cc": REACTION_PHOTO_FLOW_501E887479CC,
	"reaction_photo_flow.e4147f1f1b98": REACTION_PHOTO_FLOW_E4147F1F1B98,
	"reaction_photo_flow.c16aa580197e": REACTION_PHOTO_FLOW_C16AA580197E,
	"reaction_photo_flow.05242b763d6d": REACTION_PHOTO_FLOW_05242B763D6D,
	"reaction_photo_flow.116335adc805": REACTION_PHOTO_FLOW_116335ADC805,
	"reaction_photo_flow.a2e7a1295771": REACTION_PHOTO_FLOW_A2E7A1295771,
	"reaction_photo_flow.bd2f56f100b2": REACTION_PHOTO_FLOW_BD2F56F100B2,
	"reaction_photo_flow.6b20aca59ba8": REACTION_PHOTO_FLOW_6B20ACA59BA8,
	"reaction_photo_flow.156243cb54d5": REACTION_PHOTO_FLOW_156243CB54D5,
	"reaction_photo_flow.1db47511f697": REACTION_PHOTO_FLOW_1DB47511F697,
	"reaction_photo_flow.6a7f3cbb1bfe": REACTION_PHOTO_FLOW_6A7F3CBB1BFE,
	"reaction_photo_strip.12957d25e292": REACTION_PHOTO_STRIP_12957D25E292,
	"reaction_photo_strip.bea648a9f221": REACTION_PHOTO_STRIP_BEA648A9F221,
	"safety_screen.bf2f0442c98c": SAFETY_SCREEN_BF2F0442C98C,
	"safety_screen.9922536928e7": SAFETY_SCREEN_9922536928E7,
	"safety_screen.ea0ecd988d13": SAFETY_SCREEN_EA0ECD988D13,
	"safety_screen.fc4e2885e0d5": SAFETY_SCREEN_FC4E2885E0D5,
	"safety_screen.cee9d4103053": SAFETY_SCREEN_CEE9D4103053,
	"safety_screen.bc57296afa63": SAFETY_SCREEN_BC57296AFA63,
	"safety_screen.14484bcca0fd": SAFETY_SCREEN_14484BCCA0FD,
	"safety_screen.d83d834525f5": SAFETY_SCREEN_D83D834525F5,
	"safety_screen.7c2e596d74ab": SAFETY_SCREEN_7C2E596D74AB,
	"safety_screen.98cb7dc115e5": SAFETY_SCREEN_98CB7DC115E5,
	"safety_screen.258f2b933fd3": SAFETY_SCREEN_258F2B933FD3,
	"safety_screen.eb1718025ba7": SAFETY_SCREEN_EB1718025BA7,
	"safety_screen.084c3c974a7b": SAFETY_SCREEN_084C3C974A7B,
	"safety_screen.feb4a4f8b768": SAFETY_SCREEN_FEB4A4F8B768,
	"safety_screen.99c248c9e5d3": SAFETY_SCREEN_99C248C9E5D3,
	"shared_replay_view.1f82c26a6714": SHARED_REPLAY_VIEW_1F82C26A6714,
	"shared_replay_view.c46191b0894b": SHARED_REPLAY_VIEW_C46191B0894B,
	"shared_replay_view.91f0b52cd01e": SHARED_REPLAY_VIEW_91F0B52CD01E,
	"shared_replay_view.6ee4245dcd7f": SHARED_REPLAY_VIEW_6EE4245DCD7F,
	"shared_replay_view.da1e512354c7": SHARED_REPLAY_VIEW_DA1E512354C7,
	"shared_replay_view.8432676d063d": SHARED_REPLAY_VIEW_8432676D063D,
	"shared_replay_view.fbcf70672d83": SHARED_REPLAY_VIEW_FBCF70672D83,
	"shared_replay_view.b81950fa86bb": SHARED_REPLAY_VIEW_B81950FA86BB,
	"chapter_registry.49a82d1b1b0c": CHAPTER_REGISTRY_49A82D1B1B0C,
	"chapter_registry.f78f85ce3de5": CHAPTER_REGISTRY_F78F85CE3DE5,
	"chapter_registry.f13b5ac3829b": CHAPTER_REGISTRY_F13B5AC3829B,
	"chapter_registry.11371699affa": CHAPTER_REGISTRY_11371699AFFA,
	"chapter_registry.6fd55be1e08f": CHAPTER_REGISTRY_6FD55BE1E08F,
	"lighthouse_journey.4c9d52bc9431": LIGHTHOUSE_JOURNEY_4C9D52BC9431,
	"lighthouse_journey.11e2e859adf5": LIGHTHOUSE_JOURNEY_11E2E859ADF5,
	"lighthouse_journey.ee42c27d88e0": LIGHTHOUSE_JOURNEY_EE42C27D88E0,
	"lighthouse_journey.d2bf9fc4ad99": LIGHTHOUSE_JOURNEY_D2BF9FC4AD99,
	"lighthouse_journey.9e86081e1033": LIGHTHOUSE_JOURNEY_9E86081E1033,
	"lighthouse_journey.194a9f56b459": LIGHTHOUSE_JOURNEY_194A9F56B459,
	"lighthouse_journey.44a358eb95e9": LIGHTHOUSE_JOURNEY_44A358EB95E9,
	"lighthouse_journey.02ea99bbe9d2": LIGHTHOUSE_JOURNEY_02EA99BBE9D2,
	"lighthouse_journey.ba7ed957f6b2": LIGHTHOUSE_JOURNEY_BA7ED957F6B2,
	"lighthouse_journey.a50e1c712793": LIGHTHOUSE_JOURNEY_A50E1C712793,
	"lighthouse_journey.39cf13fecd8c": LIGHTHOUSE_JOURNEY_39CF13FECD8C,
	"lighthouse_journey.a3f995624f41": LIGHTHOUSE_JOURNEY_A3F995624F41,
	"lighthouse_journey.7d1ed48eeace": LIGHTHOUSE_JOURNEY_7D1ED48EEACE,
	"lighthouse_journey.e16beb3abb12": LIGHTHOUSE_JOURNEY_E16BEB3ABB12,
	"lighthouse_journey.1e2666f7f555": LIGHTHOUSE_JOURNEY_1E2666F7F555,
	"lighthouse_journey.66c3bef32753": LIGHTHOUSE_JOURNEY_66C3BEF32753,
	"lighthouse_journey.35fb35ad71ce": LIGHTHOUSE_JOURNEY_35FB35AD71CE,
	"lighthouse_journey.c0b7631108d8": LIGHTHOUSE_JOURNEY_C0B7631108D8,
	"lighthouse_journey.b8c082157f62": LIGHTHOUSE_JOURNEY_B8C082157F62,
	"lighthouse_journey.28364b9e3abb": LIGHTHOUSE_JOURNEY_28364B9E3ABB,
	"lighthouse_journey.f9f9cf94573d": LIGHTHOUSE_JOURNEY_F9F9CF94573D,
	"lighthouse_journey.5fb9d060e51b": LIGHTHOUSE_JOURNEY_5FB9D060E51B,
	"lighthouse_journey.550b2af9d241": LIGHTHOUSE_JOURNEY_550B2AF9D241,
	"lighthouse_journey.e45d0ddedd2f": LIGHTHOUSE_JOURNEY_E45D0DDEDD2F,
	"lighthouse_journey.3277ac1a21bd": LIGHTHOUSE_JOURNEY_3277AC1A21BD,
	"lighthouse_journey.1393cfb1623b": LIGHTHOUSE_JOURNEY_1393CFB1623B,
	"lighthouse_journey.2a6c3206c0fc": LIGHTHOUSE_JOURNEY_2A6C3206C0FC,
	"lighthouse_journey.3e836b83d99b": LIGHTHOUSE_JOURNEY_3E836B83D99B,
	"local_save.59005ed74543": LOCAL_SAVE_59005ED74543,
	"local_save.27dcfa34f3ad": LOCAL_SAVE_27DCFA34F3AD,
	"local_save.34fcc2945dc1": LOCAL_SAVE_34FCC2945DC1,
	"local_save.d4b7aba2bf24": LOCAL_SAVE_D4B7ABA2BF24,
	"local_save.2f0f16a1f066": LOCAL_SAVE_2F0F16A1F066,
	"local_save.5a7ddfc3534d": LOCAL_SAVE_5A7DDFC3534D,
	"local_save.f6541c60a66b": LOCAL_SAVE_F6541C60A66B,
	"local_save.4cb79ad2e17e": LOCAL_SAVE_4CB79AD2E17E,
	"photo_transfer_client.df5be7983de5": PHOTO_TRANSFER_CLIENT_DF5BE7983DE5,
	"photo_transfer_client.e6f94a342a5a": PHOTO_TRANSFER_CLIENT_E6F94A342A5A,
	"photo_transfer_client.02697535a42c": PHOTO_TRANSFER_CLIENT_02697535A42C,
	"photo_transfer_client.b1fa7a4a3dfa": PHOTO_TRANSFER_CLIENT_B1FA7A4A3DFA,
	"photo_transfer_client.ad42010c79b5": PHOTO_TRANSFER_CLIENT_AD42010C79B5,
	"photo_transfer_client.bb4817187b13": PHOTO_TRANSFER_CLIENT_BB4817187B13,
	"photo_transfer_client.f9a4a829d88a": PHOTO_TRANSFER_CLIENT_F9A4A829D88A,
	"photo_transfer_client.2bf67e9a3f2e": PHOTO_TRANSFER_CLIENT_2BF67E9A3F2E,
	"photo_transfer_client.852ab0ce2f74": PHOTO_TRANSFER_CLIENT_852AB0CE2F74,
	"photo_transfer_client.4deda82baea1": PHOTO_TRANSFER_CLIENT_4DEDA82BAEA1,
	"photo_transfer_client.4cc75b629ceb": PHOTO_TRANSFER_CLIENT_4CC75B629CEB,
	"photo_transfer_client.ce374aa315a9": PHOTO_TRANSFER_CLIENT_CE374AA315A9,
	"photo_transfer_client.318d68e3863c": PHOTO_TRANSFER_CLIENT_318D68E3863C,
	"photo_transfer_client.15570ff9f693": PHOTO_TRANSFER_CLIENT_15570FF9F693,
	"photo_transfer_client.73b2c3320e73": PHOTO_TRANSFER_CLIENT_73B2C3320E73,
	"photo_transfer_client.78ad3668830a": PHOTO_TRANSFER_CLIENT_78AD3668830A,
	"photo_transfer_client.b2ab55c00617": PHOTO_TRANSFER_CLIENT_B2AB55C00617,
	"photo_transfer_client.6bf6bb0ae3b6": PHOTO_TRANSFER_CLIENT_6BF6BB0AE3B6,
	"photo_transfer_client.d2712625e9c0": PHOTO_TRANSFER_CLIENT_D2712625E9C0,
	"photo_transfer_client.a2f984735d44": PHOTO_TRANSFER_CLIENT_A2F984735D44,
	"photo_transfer_client.c62607e0ec74": PHOTO_TRANSFER_CLIENT_C62607E0EC74,
	"photo_transfer_client.226ce43b8321": PHOTO_TRANSFER_CLIENT_226CE43B8321,
	"photo_transfer_client.21e01817a543": PHOTO_TRANSFER_CLIENT_21E01817A543,
	"photo_transfer_client.ec826b26af45": PHOTO_TRANSFER_CLIENT_EC826B26AF45,
	"photo_transfer_client.40a26ced3e51": PHOTO_TRANSFER_CLIENT_40A26CED3E51,
	"photo_transfer_client.3f06a8ad2ed4": PHOTO_TRANSFER_CLIENT_3F06A8AD2ED4,
	"photo_transfer_client.eb45998e4c92": PHOTO_TRANSFER_CLIENT_EB45998E4C92,
	"photo_transfer_client.a2c045c29b14": PHOTO_TRANSFER_CLIENT_A2C045C29B14,
	"photo_transfer_client.ffdc2731c383": PHOTO_TRANSFER_CLIENT_FFDC2731C383,
	"purchases.49387e2de82e": PURCHASES_49387E2DE82E,
	"purchases.79a34d6b63d8": PURCHASES_79A34D6B63D8,
	"purchases.1a3e50f05727": PURCHASES_1A3E50F05727,
	"recovery_details.ce7907464194": RECOVERY_DETAILS_CE7907464194,
	"relay_journey.aad38006e9e9": RELAY_JOURNEY_AAD38006E9E9,
	"relay_journey.2af0fce9863e": RELAY_JOURNEY_2AF0FCE9863E,
	"relay_journey.0b5e838fd37d": RELAY_JOURNEY_0B5E838FD37D,
	"relay_online_session.268ed4c8a12f": RELAY_ONLINE_SESSION_268ED4C8A12F,
	"relay_online_session.58edf3d26999": RELAY_ONLINE_SESSION_58EDF3D26999,
	"relay_online_session.edc8e84089ef": RELAY_ONLINE_SESSION_EDC8E84089EF,
	"relay_online_session.78b4a09b905d": RELAY_ONLINE_SESSION_78B4A09B905D,
	"relay_online_session.800ee194f524": RELAY_ONLINE_SESSION_800EE194F524,
	"relay_online_session.7805b3de8aeb": RELAY_ONLINE_SESSION_7805B3DE8AEB,
	"relay_online_session.8c3ac7311985": RELAY_ONLINE_SESSION_8C3AC7311985,
	"relay_online_session.da1fb43c8998": RELAY_ONLINE_SESSION_DA1FB43C8998,
	"relay_online_session.c0ad24fcb05a": RELAY_ONLINE_SESSION_C0AD24FCB05A,
	"relay_online_session.a992ab428735": RELAY_ONLINE_SESSION_A992AB428735,
	"relay_online_session.22a1e8b58248": RELAY_ONLINE_SESSION_22A1E8B58248,
	"relay_online_session.dd6b81f86f45": RELAY_ONLINE_SESSION_DD6B81F86F45,
	"relay_online_session.28632f597e2a": RELAY_ONLINE_SESSION_28632F597E2A,
	"relay_online_session.e8dd10d9aa25": RELAY_ONLINE_SESSION_E8DD10D9AA25,
	"relay_online_session.96b0dae51346": RELAY_ONLINE_SESSION_96B0DAE51346,
	"relay_online_session.89150fd11b4c": RELAY_ONLINE_SESSION_89150FD11B4C,
	"relay_online_session.a9b9b58dcc87": RELAY_ONLINE_SESSION_A9B9B58DCC87,
	"relay_online_session.d8b61e4543f4": RELAY_ONLINE_SESSION_D8B61E4543F4,
	"relay_online_session.e491f4f0f93a": RELAY_ONLINE_SESSION_E491F4F0F93A,
	"relay_online_session.9c59acb8fc3a": RELAY_ONLINE_SESSION_9C59ACB8FC3A,
	"relay_room_coordinator.d83fb37b5cfc": RELAY_ROOM_COORDINATOR_D83FB37B5CFC,
	"relay_room_coordinator.86b1462ad35e": RELAY_ROOM_COORDINATOR_86B1462AD35E,
	"relay_room_coordinator.51fa87ea6c7a": RELAY_ROOM_COORDINATOR_51FA87EA6C7A,
	"relay_room_coordinator.c4afe12fc876": RELAY_ROOM_COORDINATOR_C4AFE12FC876,
	"relay_room_coordinator.604a0bacd534": RELAY_ROOM_COORDINATOR_604A0BACD534,
	"relay_room_coordinator.09fed8c87561": RELAY_ROOM_COORDINATOR_09FED8C87561,
	"relay_room_coordinator.56c2b84ddcd8": RELAY_ROOM_COORDINATOR_56C2B84DDCD8,
	"relay_room_coordinator.d879b5a3d87c": RELAY_ROOM_COORDINATOR_D879B5A3D87C,
	"relay_room_coordinator.8f47c70fefca": RELAY_ROOM_COORDINATOR_8F47C70FEFCA,
	"relay_room_coordinator.52d3bb714bcd": RELAY_ROOM_COORDINATOR_52D3BB714BCD,
	"relay_room_coordinator.054b1fa46c85": RELAY_ROOM_COORDINATOR_054B1FA46C85,
	"relay_room_coordinator.53b70fa2233f": RELAY_ROOM_COORDINATOR_53B70FA2233F,
	"relay_room_coordinator.b17841629d7a": RELAY_ROOM_COORDINATOR_B17841629D7A,
	"relay_room_coordinator.710cc18e05e5": RELAY_ROOM_COORDINATOR_710CC18E05E5,
	"relay_room_coordinator.bbe0446f0fdd": RELAY_ROOM_COORDINATOR_BBE0446F0FDD,
	"relay_room_coordinator.d74ca6ba0a5a": RELAY_ROOM_COORDINATOR_D74CA6BA0A5A,
	"relay_room_coordinator.ff537a6505a8": RELAY_ROOM_COORDINATOR_FF537A6505A8,
	"relay_room_coordinator.827caa5e0407": RELAY_ROOM_COORDINATOR_827CAA5E0407,
	"relay_room_coordinator.cfe2d14056bd": RELAY_ROOM_COORDINATOR_CFE2D14056BD,
	"relay_room_coordinator.a65fc7edae81": RELAY_ROOM_COORDINATOR_A65FC7EDAE81,
	"relay_room_coordinator.327b5ac5686b": RELAY_ROOM_COORDINATOR_327B5AC5686B,
	"relay_room_coordinator.c3c090053e04": RELAY_ROOM_COORDINATOR_C3C090053E04,
	"relay_room_coordinator.e6c7811105b3": RELAY_ROOM_COORDINATOR_E6C7811105B3,
	"relay_room_coordinator.806ea219bfec": RELAY_ROOM_COORDINATOR_806EA219BFEC,
	"relay_room_coordinator.35b4466c889c": RELAY_ROOM_COORDINATOR_35B4466C889C,
	"relay_room_coordinator.cf423f666e23": RELAY_ROOM_COORDINATOR_CF423F666E23,
	"relay_room_coordinator.f62b6c5636fd": RELAY_ROOM_COORDINATOR_F62B6C5636FD,
	"relay_room_coordinator.84e284188722": RELAY_ROOM_COORDINATOR_84E284188722,
	"relay_room_coordinator.44f9e57ff773": RELAY_ROOM_COORDINATOR_44F9E57FF773,
	"relay_room_coordinator.666cd1f2c6f9": RELAY_ROOM_COORDINATOR_666CD1F2C6F9,
	"relay_room_coordinator.97b931d8dee0": RELAY_ROOM_COORDINATOR_97B931D8DEE0,
	"relay_room_coordinator.fe7e854e465f": RELAY_ROOM_COORDINATOR_FE7E854E465F,
	"relay_room_coordinator.98c0dd025da0": RELAY_ROOM_COORDINATOR_98C0DD025DA0,
	"relay_room_coordinator.f33051125010": RELAY_ROOM_COORDINATOR_F33051125010,
	"relay_room_coordinator.6b85bee93d9c": RELAY_ROOM_COORDINATOR_6B85BEE93D9C,
	"relay_room_coordinator.073a691cd782": RELAY_ROOM_COORDINATOR_073A691CD782,
	"relay_room_coordinator.deb2573fa986": RELAY_ROOM_COORDINATOR_DEB2573FA986,
	"relay_room_coordinator.66cfb3646b2c": RELAY_ROOM_COORDINATOR_66CFB3646B2C,
	"relay_room_coordinator.5dade5ecbd15": RELAY_ROOM_COORDINATOR_5DADE5ECBD15,
	"relay_room_coordinator.2acabc11d0d5": RELAY_ROOM_COORDINATOR_2ACABC11D0D5,
	"rooms_api.12a6d5364aab": ROOMS_API_12A6D5364AAB,
	"rooms_api.da75e6f7a674": ROOMS_API_DA75E6F7A674,
	"rooms_api.7795ad99e31e": ROOMS_API_7795AD99E31E,
	"rooms_api.d48ef12f6094": ROOMS_API_D48EF12F6094,
	"rooms_api.c28981b82853": ROOMS_API_C28981B82853,
	"rooms_api.5835c935b81a": ROOMS_API_5835C935B81A,
	"rooms_api.eafcf709f52f": ROOMS_API_EAFCF709F52F,
	"rooms_api.5cc5f70801e3": ROOMS_API_5CC5F70801E3,
	"rooms_api.62c9be05bac1": ROOMS_API_62C9BE05BAC1,
	"rooms_api.d49e99bbea43": ROOMS_API_D49E99BBEA43,
	"rooms_api.57b8aa801916": ROOMS_API_57B8AA801916,
	"rooms_api.a7acf38988ee": ROOMS_API_A7ACF38988EE,
	"rooms_api.1e67482a5fa2": ROOMS_API_1E67482A5FA2,
	"rooms_api.93ccdc2d04db": ROOMS_API_93CCDC2D04DB,
	"rooms_api.5e389f16d75a": ROOMS_API_5E389F16D75A,
	"rooms_api.0d1594f23669": ROOMS_API_0D1594F23669,
	"rooms_api.eb1d2050f3fd": ROOMS_API_EB1D2050F3FD,
	"rooms_api.e8b889fd37a2": ROOMS_API_E8B889FD37A2,
	"rooms_api.6b7e9bf8bfeb": ROOMS_API_6B7E9BF8BFEB,
	"rooms_api.b22d5d3f4aa1": ROOMS_API_B22D5D3F4AA1,
	"rooms_api.238b348b3278": ROOMS_API_238B348B3278,
	"rooms_api.c3ba080a81ff": ROOMS_API_C3BA080A81FF,
	"rooms_api.c35f1bdb3cb6": ROOMS_API_C35F1BDB3CB6,
	"rooms_api.b0f756999849": ROOMS_API_B0F756999849,
	"safety_client.e8dbb96c75e9": SAFETY_CLIENT_E8DBB96C75E9,
	"safety_client.e5b7bfad0236": SAFETY_CLIENT_E5B7BFAD0236,
	"safety_client.aa344a075ef9": SAFETY_CLIENT_AA344A075EF9,
	"safety_client.a6ded400422a": SAFETY_CLIENT_A6DED400422A,
	"safety_client.c1e9bd8057c5": SAFETY_CLIENT_C1E9BD8057C5,
	"safety_client.1f309e690a7e": SAFETY_CLIENT_1F309E690A7E,
	"safety_client.8c5ab045ff64": SAFETY_CLIENT_8C5AB045FF64,
	"safety_client.bf0e05cf44a2": SAFETY_CLIENT_BF0E05CF44A2,
	"safety_client.7b9885626c58": SAFETY_CLIENT_7B9885626C58,
	"safety_client.c000d9b0ccae": SAFETY_CLIENT_C000D9B0CCAE,
	"shared_replay_collection.56eb8b13f662": SHARED_REPLAY_COLLECTION_56EB8B13F662,
	"shared_replay_collection.b8854381546b": SHARED_REPLAY_COLLECTION_B8854381546B,
	"shared_replay_collection.6599b5a786db": SHARED_REPLAY_COLLECTION_6599B5A786DB,
	"shared_replay_collection.a28f454ef942": SHARED_REPLAY_COLLECTION_A28F454EF942,
	"shared_replay_collection.9d9e39d6ba85": SHARED_REPLAY_COLLECTION_9D9E39D6BA85,
	"shared_replay_collection.97c97316b16c": SHARED_REPLAY_COLLECTION_97C97316B16C,
	"shared_replay_collection.dec15671dc42": SHARED_REPLAY_COLLECTION_DEC15671DC42,
	"shared_replay_collection.021757d055c8": SHARED_REPLAY_COLLECTION_021757D055C8,
	"shared_replay_collection.6ac2e1b2141c": SHARED_REPLAY_COLLECTION_6AC2E1B2141C,
	"shared_replay_collection.b198911049d6": SHARED_REPLAY_COLLECTION_B198911049D6,
	"shared_replay_collection.84b86110b572": SHARED_REPLAY_COLLECTION_84B86110B572,
	"shared_replay_collection.e2ea0728968c": SHARED_REPLAY_COLLECTION_E2EA0728968C,
	"shared_replay_collection.443522a1fe1c": SHARED_REPLAY_COLLECTION_443522A1FE1C,
	"shared_replay_collection.e4268d68d7c0": SHARED_REPLAY_COLLECTION_E4268D68D7C0,
	"shared_replay_collection.358437d8ccc9": SHARED_REPLAY_COLLECTION_358437D8CCC9,
	"shared_replay_collection.a8680e064ceb": SHARED_REPLAY_COLLECTION_A8680E064CEB,
	"shared_replay_collection.e45145af7d59": SHARED_REPLAY_COLLECTION_E45145AF7D59,
	"shared_replay_collection.4ace7db17681": SHARED_REPLAY_COLLECTION_4ACE7DB17681,
	"shared_replay_collection.790e8697f4d2": SHARED_REPLAY_COLLECTION_790E8697F4D2,
	"turn_notifications.1875ccb77fb2": TURN_NOTIFICATIONS_1875CCB77FB2,
	"turn_notifications.6b57e7fa9822": TURN_NOTIFICATIONS_6B57E7FA9822,
	"turn_notifications.f360625134b7": TURN_NOTIFICATIONS_F360625134B7,
	"turn_notifications.93f91b5297ec": TURN_NOTIFICATIONS_93F91B5297EC,
	"turn_notifications.ebccf05667be": TURN_NOTIFICATIONS_EBCCF05667BE,
	"turn_notifications.3acfc48f089a": TURN_NOTIFICATIONS_3ACFC48F089A,
	"turn_notifications.f3cb97b22b0f": TURN_NOTIFICATIONS_F3CB97B22B0F,
	"turn_notifications.5015371169fe": TURN_NOTIFICATIONS_5015371169FE,
	"turn_notifications.1da0d2b61934": TURN_NOTIFICATIONS_1DA0D2B61934,
	"turn_notifications.3b300b883b57": TURN_NOTIFICATIONS_3B300B883B57,
	"turn_notifications.d05b75d3c933": TURN_NOTIFICATIONS_D05B75D3C933,
	"turn_notifications.f20af0de21a8": TURN_NOTIFICATIONS_F20AF0DE21A8,
	"turn_notifications.9bf0800b5b39": TURN_NOTIFICATIONS_9BF0800B5B39,
	"turn_notifications.a304e7c06efd": TURN_NOTIFICATIONS_A304E7C06EFD,
	"turn_notifications.5ee708f03fc4": TURN_NOTIFICATIONS_5EE708F03FC4,
	"turn_photo_controller.818902f89094": TURN_PHOTO_CONTROLLER_818902F89094,
	"turn_photo_controller.36fd256544bb": TURN_PHOTO_CONTROLLER_36FD256544BB,
	"turn_photo_controller.f5147e8bd528": TURN_PHOTO_CONTROLLER_F5147E8BD528,
	"turn_photo_controller.2d9466b9ad57": TURN_PHOTO_CONTROLLER_2D9466B9AD57,
	"turn_photo_controller.d778ceb42110": TURN_PHOTO_CONTROLLER_D778CEB42110,
	"turn_photo_controller.049cb6618c8b": TURN_PHOTO_CONTROLLER_049CB6618C8B,
	"turn_photo_controller.500b53e60431": TURN_PHOTO_CONTROLLER_500B53E60431,
	"turn_photo_controller.d0df3995cead": TURN_PHOTO_CONTROLLER_D0DF3995CEAD,
	"turn_photo_controller.eb54dd379643": TURN_PHOTO_CONTROLLER_EB54DD379643,
	"turn_photo_controller.4bcecfc58cef": TURN_PHOTO_CONTROLLER_4BCECFC58CEF,
	"turn_photo_controller.ba222eaf4af7": TURN_PHOTO_CONTROLLER_BA222EAF4AF7,
	"turn_photo_controller.e150e22b0dd1": TURN_PHOTO_CONTROLLER_E150E22B0DD1,
	"turn_photo_controller.c58998da3b39": TURN_PHOTO_CONTROLLER_C58998DA3B39,
	"turn_photo_controller.4479f63911e2": TURN_PHOTO_CONTROLLER_4479F63911E2,
	"turn_photo_controller.e08334a6c400": TURN_PHOTO_CONTROLLER_E08334A6C400,
	"turn_photo_controller.ad979ebcd53f": TURN_PHOTO_CONTROLLER_AD979EBCD53F,
	"turn_photo_controller.12bff20e238d": TURN_PHOTO_CONTROLLER_12BFF20E238D,
	"turn_photo_controller.48dd678c97f6": TURN_PHOTO_CONTROLLER_48DD678C97F6,
	"turn_photo_controller.ae5752e9de40": TURN_PHOTO_CONTROLLER_AE5752E9DE40,
	"turn_photo_controller.73eb9e586d0b": TURN_PHOTO_CONTROLLER_73EB9E586D0B,
	"turn_photo_controller.b32d65dae5af": TURN_PHOTO_CONTROLLER_B32D65DAE5AF,
	"stage_catalog.2c27c6d030c4": STAGE_CATALOG_2C27C6D030C4,
	"stage_catalog.9c41fef5e8f3": STAGE_CATALOG_9C41FEF5E8F3,
	"stage_catalog.e2903051e240": STAGE_CATALOG_E2903051E240,
	"stage_catalog.3b8b09c9b607": STAGE_CATALOG_3B8B09C9B607,
	"stage_catalog.5cb0f8c748ce": STAGE_CATALOG_5CB0F8C748CE,
	"stage_catalog.2d249b804408": STAGE_CATALOG_2D249B804408,
	"stage_catalog.3ac21dfe1370": STAGE_CATALOG_3AC21DFE1370,
	"stage_catalog.f928df96ca2e": STAGE_CATALOG_F928DF96CA2E,
	"stage_catalog.ab2b94caa7d7": STAGE_CATALOG_AB2B94CAA7D7,
	"stage_catalog.73173cd29a96": STAGE_CATALOG_73173CD29A96,
	"stage_catalog.ad4defd472a8": STAGE_CATALOG_AD4DEFD472A8,
	"stage_catalog.93a249472ffa": STAGE_CATALOG_93A249472FFA,
	"stage_catalog.6020135fc748": STAGE_CATALOG_6020135FC748,
	"stage_catalog.ae526d45f8e5": STAGE_CATALOG_AE526D45F8E5,
	"stage_catalog.fe222a57c423": STAGE_CATALOG_FE222A57C423,
	"stage_catalog.40bf95f22427": STAGE_CATALOG_40BF95F22427,
	"stage_catalog.96788a978ee0": STAGE_CATALOG_96788A978EE0,
	"stage_catalog.7220843fc24f": STAGE_CATALOG_7220843FC24F,
	"stage_catalog.7c53331c7b69": STAGE_CATALOG_7C53331C7B69,
	"stage_catalog.76eef9efc796": STAGE_CATALOG_76EEF9EFC796,
	"stage_catalog.1716777de4b4": STAGE_CATALOG_1716777DE4B4,
	"stage_catalog.7ef4e1c96bac": STAGE_CATALOG_7EF4E1C96BAC,
	"stage_catalog.269cdd6f2be9": STAGE_CATALOG_269CDD6F2BE9,
	"stage_catalog.383a6ad272c5": STAGE_CATALOG_383A6AD272C5,
	"stage_catalog.0114c1d56c6e": STAGE_CATALOG_0114C1D56C6E,
	"stage_catalog.3c6c84a6d7bd": STAGE_CATALOG_3C6C84A6D7BD,
	"stage_catalog.2c0d4f05ab0e": STAGE_CATALOG_2C0D4F05AB0E,
	"stage_catalog.e098029083b0": STAGE_CATALOG_E098029083B0,
	"stage_catalog.44c1b603de80": STAGE_CATALOG_44C1B603DE80,
	"stage_catalog.0cc2bda77e68": STAGE_CATALOG_0CC2BDA77E68,
	"stage_catalog.c838c3a12944": STAGE_CATALOG_C838C3A12944,
	"stage_catalog.e5568b4b09c7": STAGE_CATALOG_E5568B4B09C7,
	"stage_catalog.9607d8df8300": STAGE_CATALOG_9607D8DF8300,
	"stage_catalog.24e735096121": STAGE_CATALOG_24E735096121,
	"stage_catalog.a4e97d8e7d9e": STAGE_CATALOG_A4E97D8E7D9E,
	"stage_catalog.d433013be215": STAGE_CATALOG_D433013BE215,
}

# Legacy catalog values remain immutable. Only their presentation is overridden.
const CANONICAL_KEYS := {
	# Hints whose stored words say "your friend": shown with the name.
	FIRST_STEPS_LIFT_HINT_A: "first_steps.lift_a",
	FIRST_STEPS_LIFT_HINT_B: "first_steps.lift_b",
	LONG_WAY_HOME_PATH_HINT_A: "long_way_home.path_a",
	BLOCK_HOLD_DOOR_HINT_A: "block.hold_door_a",
	BLOCK_RELAY_LEVER_HINT_A: "block.relay_lever_a",
	BLOCK_SELECTOR_GATE_HINT_A: "block.selector_gate_a",
	SLEEPING_LIGHTHOUSE_BORROWED_HINT_B: "sleeping_lighthouse.borrowed_b",
	PIP_SCHOOL_STAGE_1_HINT_B: "pip_school.stage_1_b",
	TURN_OF_THE_TIDE_SET_HINT_A: "turn_of_the_tide.set_the_tide_a",
	TURN_OF_THE_TIDE_V2_SLACK_HINT_B: "turn_of_the_tide_v2.slack_water_b",
	"There's more than one way through the workshop.": "house.open_the_house_a",
	"Go to the bell in the loft.": "house.open_the_house_b",
	"Look for a way down and retrieve the ball.": "house.the_room_below_a",
	"Open the sunroom.": "house.the_room_below_b",
	"Hop down and hold the rope.": "wishing_well.go_on_ahead_a",
	"Go on ahead.": "wishing_well.go_on_ahead_b",
	"They're still holding on. Bring the ladder down.": "wishing_well.back_for_you_a",
	"Get out of the well and sound the bell.": "wishing_well.back_for_you_b",
	"Turn the tide to open a way for your partner, then wait on a step by the wheel.": "turn_of_the_tide.set_the_tide_a",
	"Cross when the tide is right and ring the harbour bell.": "turn_of_the_tide.set_the_tide_b",
	"Some moorings only catch while the sea is shut, so do those first. Then turn the sea, moor the rest, set your post's mark and wait there.": "turn_of_the_tide.slack_water_a",
	"Fetch the pin, key or line at the mill. Any crossing stays open once you step onto it, so take the tides in the right order, then light the lantern.": "turn_of_the_tide.slack_water_b",
	"Wait until your friend has crossed the harbour before you turn the tide. Then fetch the pin, key or line at the mill, each at its own tide, and light the lantern.": "turn_of_the_tide_v2.slack_water_b",
	"Oh no, you drowned! Try again?": "journey.drowned_you",
	"Oh no, your friend drowned! Try again?": "journey.drowned_friend",
	"Your pip fell! Try again?": "journey.fell_you",
	"Your friend fell! Try again?": "journey.fell_friend",
	"A pip is stuck up on the stones.": "journey.left_high",
	"Wait until you land.": "journey.in_flight",
	"Step off the crossing before it shuts.": "journey.on_closing",
	"Help your partner reach the loft.": "cooperative.upper_path_a",
	"Reach the bell above.": "cooperative.upper_path_b",
	"Open a way through the lower islands.": "cooperative.down_and_around_a",
	"Reach the garden bell.": "cooperative.down_and_around_b",
	"Help your partner cross with the ball's weight.": "cooperative.weight_of_a_friend_a",
	"Find what keeps both crossings open.": "cooperative.weight_of_a_friend_b",
	"Bring the ball back for your partner.": "cooperative.bring_it_home_a",
	"Roll the ball home.": "cooperative.bring_it_home_b",
	"Finish the route with your partner.": "cooperative.finish_route",
	"Leave the ball where your partner can take over.": "cooperative.leave_ball",
	"Keep the crossing ready for your partner.": "cooperative.keep_crossing",
	"Try again with more time left for your partner.": "cooperative.more_time",
	"Partner's selector": "reserved.selector",
	"Partner's mirror": "reserved.mirror",
	"Partner's crest": "reserved.crest",
	"Partner's lens": "reserved.lens",
	"The first turn cannot contain a partner recording.": "recording.first_turn",
	"The partner recording is not ready.": "recording.not_ready",
	"The partner recording does not match.": "recording.mismatch",
	"Unexpected partner recording.": "recording.unexpected",
	"Leave the lens where your partner can reach it.": "snapshot.friend_1",
	"From this moment on, your partner can take the lens.": "snapshot.friend_2",
	"The lens is not available to your partner yet.": "snapshot.friend_3",
	"Your partner does not have enough time to get to the lens.": "snapshot.friend_4",
	"Your partner requires additional light for the first crossing.": "snapshot.friend_5",
	"Your partner needs more light for the second crossing.": "snapshot.friend_6",
	"Your partner should have a light to follow.": "snapshot.friend_7",
	"Your partner requires additional time in the light.": "snapshot.friend_8",
	"Throw earlier so your partner has time to catch and deliver the seed.": "snapshot.friend_9",
	"You were here. I was here. We made this.": "relay_preview.afc92040f3db",
	"Stand on the power pad. Keep it glowing, then finish your recording.": "stage_catalog.2c27c6d030c4",
	"Step onto the low lift. Ride up, walk to the bell and ring it.": "stage_catalog.9c41fef5e8f3",
	"Take the seed upstairs. Throw from the marked edge, then open the garden with the other pad.": "stage_catalog.e2903051e240",
	"Catch the seed at the lower ring. Bring it to the garden and plant when the leaves open.": "stage_catalog.3b8b09c9b607",
	"Stand on the light pad. Keep it shining, then finish your recording.": "stage_catalog.5cb0f8c748ce",
	"Turn the mirror toward the receiver. Cross the lit bridge and ring the Court bell.": "stage_catalog.2d249b804408",
	"Turn the Court mirror toward North. Leave the path lit for your partner.": "stage_catalog.3ac21dfe1370",
	"Follow the lit bridge. Take the lens, then fit it into the matching Court cradle.": "stage_catalog.f928df96ca2e",
	"Align the upper mirror earlier so your partner can reach the South control.": "stage_catalog.ab2b94caa7d7",
	"Turn the upper mirror toward the North receiver.": "stage_catalog.73173cd29a96",
	"The North promise was interrupted. Leave the upper mirror aligned through Finish.": "stage_catalog.ad4defd472a8",
	"Leave the North promise steady for a moment before finishing.": "stage_catalog.93a249472ffa",
	"The fitted lens has two paths. Turn the upper mirror toward North and leave that promise lit.": "stage_catalog.6020135fc748",
	"Your friend's North light is kept. Cross the safe South bridge and align the other mirror so both symbols shine.": "stage_catalog.ae526d45f8e5",
	"Two promises, kept together. Preview, then save this contribution.": "stage_catalog.fe222a57c423",
	"Light the first path": "stage_catalog.40bf95f22427",
	"Light the second path": "stage_catalog.96788a978ee0",
	"Restart the light sequence": "stage_catalog.7220843fc24f",
	"Light the first path long enough for your partner to reach Rest Rock, then light the second. Record both parts before finishing.": "stage_catalog.7c53331c7b69",
	"Follow the first light to Rest Rock, then the second to the tower bell. A path keeps your footsteps once you enter it.": "stage_catalog.76eef9efc796",
	"The tower remembers the way you came. Preview, then save this contribution.": "stage_catalog.1716777de4b4",
	"What Carried You Can Come With You": "stage_catalog.7ef4e1c96bac",
	"The paths remember. Take the Court lens and leave it on the matching perch at Rest Rock for your partner.": "stage_catalog.269cdd6f2be9",
	"Meet your friend's recording at Rest Rock. Take the lens they leave, then fit it into the tower projector.": "stage_catalog.383a6ad272c5",
	"What carried you has come with you. Preview, then save this contribution.": "stage_catalog.0114c1d56c6e",
	"Align the upper mirror, then stand on its matching light pad.": "stage_catalog.3c6c84a6d7bd",
	"The upper light was interrupted. Keep the pad held and the mirror aligned through Finish.": "stage_catalog.2c0d4f05ab0e",
	"Light the upper branch earlier so your partner has time to reach the lower mirror and crest.": "stage_catalog.e098029083b0",
	"Finish while the upper light is shining.": "stage_catalog.44c1b603de80",
	"The lens has reached the tower. Turn the upper mirror, then hold its light pad. Leave that half of the welcome shining.": "stage_catalog.0cc2bda77e68",
	"Meet your friend's light at the tower. Align the lower mirror, then stand on the crest and leave the light on together.": "stage_catalog.c838c3a12944",
	"A welcome, left on. The lighthouse is awake. Preview, then save this contribution.": "stage_catalog.e5568b4b09c7",
	"Hold the west plate and throw to the middle island.": "stage_catalog.9607d8df8300",
	"Catch the seed, then place it in the relay socket.": "stage_catalog.24e735096121",
	"Take the seed from the relay. Hold the next plate and throw.": "stage_catalog.a4e97d8e7d9e",
	"Follow both bridges, catch the seed and plant it.": "stage_catalog.d433013be215",
}

## The one switch for player text that names a platform or its store: the iOS wording on
## iOS, the original (Android) wording everywhere else.
## True while photos are on for this player (RelayOnlineSession.publish_photo_words: the server switch and the player's Photos switch).
## Every line that mentions photos has a _NO_PHOTOS twin, picked with photo_words(), so nothing says "photo" while they are off.
static var photos_shown := false
static func photo_words(with_photos: String, without_photos: String) -> String:
	return with_photos if photos_shown else without_photos

static func for_platform(android_text: String, ios_text: String) -> String:
	return ios_text if PlatformSupport.is_ios() else android_text

static func text(key: String) -> String:
	assert(TEXT.has(key), "Unknown presentation copy key: " + key)
	return CastNames.fill(str(TEXT.get(key, key)))

## The editable line for a canonical value. solo: the player's partner is
## their own memory, so a line with a SOLO wording reads that instead. A value
## that is already the player's line (a chapter's stage copy) reads its SOLO
## wording too.
## The line a turn ended by a dropped item says: `yours` the player's own pip,
## else the friend's (the memory's in solo play); `item` the item's id and
## `crossing` a HANDS_CROSSING_NAMES kind.
static func dropped_line(yours: bool, solo: bool, item: String, crossing: String) -> String:
	var key := "journey.dropped_you" if yours else "journey.dropped_friend" + (SOLO if solo else "")
	var name: String = CARRIED_ITEM_NAMES.get(item, item.replace("-", " "))
	return text(key) % [name, str(HANDS_CROSSING_NAMES.get(crossing, HANDS_CROSSING_NAMES.ladder))]

## The line a turn ended by a current carrying `item` away says.
static func floated_line(item: String) -> String:
	return text("journey.floated") % str(CARRIED_ITEM_NAMES.get(item, item.replace("-", " ")))

## The line a turn ended by a throw losing `item` (water, off the map) says.
static func thrown_line(item: String) -> String:
	return text("journey.thrown") % str(CARRIED_ITEM_NAMES.get(item, item.replace("-", " ")))

static func from_canonical(value: String, solo: bool = false) -> String:
	var key: String = CANONICAL_KEYS.get(value, "")
	if key.is_empty(): return str(_solo_lines().get(value, value)) if solo else value
	return text(key + SOLO) if solo and TEXT.has(key + SOLO) else text(key)

## {line: its SOLO wording} for every TEXT line that has one, built once.
static var _solo_by_line: Dictionary = {}
static func _solo_lines() -> Dictionary:
	if _solo_by_line.is_empty():
		for key: String in TEXT:
			# Two keys sharing one line would share its solo wording too.
			if TEXT.has(key + SOLO): _solo_by_line[text(key)] = text(key + SOLO)
	return _solo_by_line

# Ordered formatting tokens are part of the call-site contract.
const FORMAT_TOKENS := {
	"journey.floated": ["%s"],
	"journey.thrown": ["%s"],
	"journey.dropped_you": ["%s", "%s"],
	"journey.dropped_friend": ["%s", "%s"],
	"journey.dropped_friend" + SOLO: ["%s", "%s"],
	"subscription.monthly": ["%s"],
	"subscription.yearly": ["%s"],
	"main.632ffb4ba5d4": ["%d"],
	"main.5dccd071ae03": ["%d"],
	"objective_panel.e08ff54fb4f9": ["%d", "%d"],
	"objective_panel.0d1ab3f4b1af": ["%.1f", "%.1f"],
	"relay_preview.ef61644814da": ["%d"],
	"photo_transfer_screen.7ba87a5c7e5d": ["%d"],
	"photo_transfer_client.ad42010c79b5": ["%d"],
	"photo_transfer_client.ce374aa315a9": ["%d"],
	"photo_transfer_client.c62607e0ec74": ["%d"],
	"photo_transfer_client.40a26ced3e51": ["%d"],
}

# The Falls (the-falls@1): placeholder copy from scripts/new_chapter.py.
const THE_FALLS_TITLE := "The Falls"
const THE_FALLS_SUMMARY := "The falls are so loud today that I've shouted at you for ten minutes, and you'd never hear me from there, so I'm writing instead. The wheel is turning, the stones in the pool keep hiding, and there's a raft tied up at the bottom. I think it's for us. Bring the pipsport, and keep a good grip on it."
const THE_FALLS_COMPLETION := "You're both at the top of the falls."
const THE_FALLS_LETTER_PLACE := "The Old Mill"
const THE_FALLS_LETTER_PLACE_LINE := "Under the Falls"
const THE_FALLS_LETTER_POSTMARK := "Brook Post"
const THE_FALLS_STAGE_1_TITLE := "Foot of the Falls"
const THE_FALLS_STAGE_1_HINT_A := "Turn the mill wheel and watch what the pool does."
const THE_FALLS_STAGE_1_HINT_B := "Load the far pan to lower the bridge. Stand by the crank to lift the bucket."
const THE_FALLS_STAGE_2_TITLE := "The Old Mill"
const THE_FALLS_STAGE_2_HINT_A := "Stand on the board by the river and the big wheel turns. Watch where the water goes."
const THE_FALLS_STAGE_2_HINT_B := "The sack lift only rises while a board is held. The attic ladder is bolted from above."
const THE_FALLS_STAGE_3_TITLE := "Behind the Falls"
const THE_FALLS_STAGE_3_HINT_A := "The rope bridge only holds while someone stands on a crank board. The west crank also winds the basket across."
const THE_FALLS_STAGE_3_HINT_B := "Pull the lever up top to dry the path behind the falls."
const THE_FALLS_STAGE_4_TITLE := "The Last Stones"
const THE_FALLS_STAGE_4_HINT_A := "Turn the stream wheel to see what it shows each way. The lookout crank keeps the bridge tight."
const THE_FALLS_STAGE_4_HINT_B := "The leap needs both hands, so set the pipsport down first. The far gate opens from a board or a bar."
const THE_FALLS_KEEPSAKE_NAME := "Mill Wheel"
const THE_FALLS_KEEPSAKE_ACTION := "Turn the wheel"
const THE_FALLS_KEEPSAKE_TOGETHER := "mint basket"
const THE_FALLS_KEEPSAKE_HARD := "rope bridge"
const THE_FALLS_KEEPSAKE_TOP := "gold rainbow"

# Fog Marsh (fog-marsh@1): placeholder copy from scripts/new_chapter.py.
const FOG_MARSH_TITLE := "Fog Marsh"
const FOG_MARSH_SUMMARY := "There's a windmill out here that leans more every time I look. Or the fog moves it, I can't tell. I've counted a lot of fireflies and no pipsport. Yours has a gold crest and is probably soggy by now. The stamp on the post office desk is ready whenever it turns up. Follow the lamps if the fog gets thick."
const FOG_MARSH_COMPLETION := "The pipsport is stamped."
const FOG_MARSH_LETTER_PLACE := "The Post Office"
const FOG_MARSH_LETTER_PLACE_LINE := "Out in the Fog"
const FOG_MARSH_LETTER_POSTMARK := "Marsh Post"
const FOG_MARSH_STAGE_1_TITLE := "Where the Stream Went"
const FOG_MARSH_STAGE_1_HINT_A := "Each lever lowers boards for the other one. Follow the boards to the jetty."
const FOG_MARSH_STAGE_1_HINT_B := "Light the lantern and watch the water move. The rope wheel on the jetty fetches the raft."
const FOG_MARSH_STAGE_2_TITLE := "Catch the Pipsport"
const FOG_MARSH_STAGE_2_HINT_A := "One of you holds the plank board while the other crosses. Turn the current wheel and see where the pipsport drifts."
const FOG_MARSH_STAGE_2_HINT_B := "Hold the board on the reed island to bring it ashore. Set it on the pedestal once the lantern is lit."
const FOG_MARSH_STAGE_3_TITLE := "Carry It Home"
const FOG_MARSH_STAGE_3_HINT_A := "The lift rises when its bottom pan is heavier than its top one. The ladder needs both hands."
const FOG_MARSH_STAGE_3_HINT_B := "Hold the post office door from the step outside. Put the pipsport on the stamp desk."
# The rope wheel's stop across from the boat steps, as its bubble names it.
const FOG_MARSH_ROPE_DOCK := "Dock"
const FOG_MARSH_KEEPSAKE_NAME := "Frog Tower"
const FOG_MARSH_KEEPSAKE_ACTION := "Make the frog hop"
const FOG_MARSH_KEEPSAKE_TOGETHER := "snail in a bag"
const FOG_MARSH_KEEPSAKE_HARD := "purple smoke"
const FOG_MARSH_KEEPSAKE_TOP := "gold cap"
# sleeping-lighthouse@3 (open turns, the shared rules, light pieces). Its
# summary, completion and stage titles are the Lighthouse's; the hints are
# drafts awaiting the owner.
const SLEEPING_LIGHTHOUSE_TITLE := "Sleeping Lighthouse"
const SLEEPING_LIGHTHOUSE_BORROWED_TITLE := "Borrowed Light"
const SLEEPING_LIGHTHOUSE_BORROWED_HINT_A := "The lamp shines while someone stands on the light pad."
const SLEEPING_LIGHTHOUSE_BORROWED_HINT_B := "Turn the mirrors toward the bridge. Leave a light on for your friend."
const SLEEPING_LIGHTHOUSE_BORROWED_HINT_B_SHOWN := "Turn the mirrors toward the bridge. Leave a light on for {other_name}."
const SLEEPING_LIGHTHOUSE_MISSING_TITLE := "The Missing Piece"
const SLEEPING_LIGHTHOUSE_MISSING_HINT_A := "The court lamp shines while someone stands on its pad."
const SLEEPING_LIGHTHOUSE_MISSING_HINT_B := "Bring the lens over the lit bridge and set it in its cradle."
const SLEEPING_LIGHTHOUSE_PROMISES_TITLE := "Two Promises"
const SLEEPING_LIGHTHOUSE_PROMISES_HINT_A := "Send the lens's light north, then hold the pad on the north isle."
const SLEEPING_LIGHTHOUSE_PROMISES_HINT_B := "Cross south while the bridge is lit and turn the mirror to the south promise."
const SLEEPING_LIGHTHOUSE_BELL_TITLE := "After the First Bell"
const SLEEPING_LIGHTHOUSE_BELL_HINT_A := "Hold the path pad and turn the selector: the first path, then the second."
const SLEEPING_LIGHTHOUSE_BELL_HINT_B := "Cross each path as it lights, and turn the mirrors to keep it lit."
const SLEEPING_LIGHTHOUSE_CARRIED_HINT_A := "Hold the tower pad so the tower bridge stays lit."
const SLEEPING_LIGHTHOUSE_CARRIED_HINT_B := "Taking the lens darkens its path. Throw it from the court's edge to Rest Rock."
const SLEEPING_LIGHTHOUSE_WELCOME_TITLE := "A Welcome, Left On"
const SLEEPING_LIGHTHOUSE_WELCOME_HINT_A := "Stand on the bellows by the tower door to keep the lamp burning."
const SLEEPING_LIGHTHOUSE_WELCOME_HINT_B := "Climb the ladder while the lamp burns, then turn the big lens until the beam lands on the harbour."

## The match queue (presentation/queue_kit.gd, world_picker_multi.gd): Duels' queue card and level pick, Play with a friend's Public switch and queue rows.
const QUEUE_WAITING := "Waiting for a match"
const QUEUE_LEVELS_ONE := "1 level"
const QUEUE_LEVELS := "%d levels"
const QUEUE_COUNT := "In %d of %d queues"
const QUEUE_COUNT_UNKNOWN := "Queues"
const QUEUE_SHORTEST := "Shortest wait"
const QUEUE_WAIT_MIN := "%d min"
const QUEUE_WAIT_SHORT := "under a minute"
const QUEUE_WAIT_NONE := "···"
const QUEUE_WAIT_HOUR := "over an hour"
const QUEUE_WAIT_LINE := "Wait: %s"
const QUEUE_PAUSED := "On hold: too many games open"
## The same hold as one short chip on a queue row.
const QUEUE_HOLD_SHORT := "On hold"
const QUEUE_LEAVE := "Leave"
const QUEUE_LEVELS_BUTTON := "Levels"
const QUEUE_PUBLIC := "Public"
const QUEUE_HOST := "Host a room"
const QUEUE_TOGETHER := "Queued together as a pair"
const QUEUE_PICK_TITLE := "Start a duel"
const QUEUE_PICK_FRIEND_TITLE := "Levels"
const QUEUE_PICKED := "%d of %d picked"
const QUEUE_PICK_ALL := "Pick all"
const QUEUE_PICK_CLEAR := "Clear"
const QUEUE_PARTY_LINE := "%s and %s queue together"
const QUEUE_BUTTON := "Queue"
const QUEUE_BUTTON_LEVELS := "Queue for %d levels"
const QUEUE_BUTTON_ONE := "Queue for 1 level"
const QUEUE_SAVE := "Save levels"
const QUEUE_LEAVE_PAGE := "You can leave this page. We tell you when a match is found."
const QUEUE_LEAVE_TITLE := "Leave this queue?"
const QUEUE_LEAVE_NOTE := "You lose your place in line."
const QUEUE_LEAVE_CONFIRM := "Leave queue"
const QUEUE_FULL := "You are in %d queues already. Leave one to join another."
const QUEUE_FAILED := "Couldn't change your queues. Try again."
const QUEUE_MATCH_GONE := "That match is gone. Join the queue again and we'll find you another."
const QUEUE_MATCHING := "A match was just found for you. It shows up in a moment."
const QUEUE_SERVICE_FULL := "Queues are full right now. Try again in a few minutes."
const QUEUE_FULL_JOURNEY := "One of you needs the Full Journey for some of these levels. Pick other levels."
const QUEUE_NOT_OPEN := "One of you hasn't opened some of these levels yet. Pick other levels."
const QUEUE_MATCH_TITLE := "Match found"
const QUEUE_MATCH_WITH := "You and %s"
const QUEUE_MATCH_BOTH := "You both picked this level."
const QUEUE_MATCH_PLAY := "Play"
const QUEUE_MATCH_LATER := "Not now"
## The cross on the Match found pop-up: leaves the queue entry, as the queue screens' Leave does.
const QUEUE_MATCH_DECLINE := "Not now"
const QUEUE_MATCH_STAYS := "Accept within 2 days to keep this match."
const QUEUE_REFUND := "Your sprout is back."
const EXPIRED_CHALLENGE_MINE := "Your duel challenge got no answer, so it ended."
const EXPIRED_CHALLENGE_THEIRS := "A duel challenge waited for you and ended."
const EXPIRED_DUEL_STALLED := "Nobody played in time, so your duel ended."
const EXPIRED_DUEL_NOBODY := "Nobody joined your public duel, so it ended."
const EXPIRED_QUEUE := "Your queue ended with no game played."
const EXPIRED_QUEUE_ROOM := "Your match ended after a week with no turns."
## The other player of a queue match room closed it or erased their account: the notice (in-app and as a notification).
const QUEUE_ROOM_LEFT := "Your match left this room."
const EXPIRED_INVITE := "This invitation ran out. Ask for a new room code."
const EXPIRED_GO_CHALLENGE := "Challenge again"
const EXPIRED_GO_DUEL := "New duel"
const EXPIRED_GO_QUEUE := "Find a new match"
const EXPIRED_GO_INVITE := "Join another room"
const QUEUE_ENERGY_OUT := "Out of energy. Your next sprout comes soon."
const DUELS_CHALLENGE_FRIEND := "Challenge a friend"

## The player profile page (presentation/profile_page.gd).
const PROFILE_BACK := "Back"
const PROFILE_NAME_FALLBACK := "Player"
const PROFILE_LEVEL := "Level %s"
const PROFILE_TALKS := "Talks: %s"
const PROFILE_TALK_TITLE := "How your pip talks"
const PROFILE_ID := "ID %s"
const PROFILE_TAB_GENERAL := "General"
const PROFILE_TAB_OUTFIT := "Outfit"
const PROFILE_CHANGE_OUTFIT := "Change outfit"
const PROFILE_SHARE_ID := "Share my id"
const PROFILE_ADD_FRIEND := "Add friend"
const PROFILE_FRIENDS := "Friends"
const PROFILE_REQUEST_SENT := "Request sent"
const PROFILE_FRIEND_UNAVAILABLE := "They can't get a friend request right now."
const PROFILE_BLOCK := "Block"
const PROFILE_REPORT := "Report"
const PROFILE_TIME_PLAYED := "Time played"
const PROFILE_GAMES := "Games played"
const PROFILE_DUELS := "Duels played"
const PROFILE_SOLO := "Solo games"
const PROFILE_DUELS_WON := "Duels won"
const PROFILE_POLLEN := "Pollen, all time"
const PROFILE_FRUITS := "Fruits, all time"
const PROFILE_FULL_JOURNEY := "Full Journey"
const PROFILE_SINCE := "since %s"
const PROFILE_BEST_TIMES := "Best time per level"
const PROFILE_HOURS_MINUTES := "%s h %s m"
const PROFILE_MINUTES := "%s m"
const PROFILE_LOADING := "Loading"
const PROFILE_MISSING := "This profile isn't available right now."
const PROFILE_FAILED := "The profile didn't load. Try again in a moment."
## A toast: someone else's overview cannot open (the server has no profiles yet, or it cannot be read).
const PROFILE_UNAVAILABLE := "Profiles aren't open yet."
## A toast: a tap that is turned down for a reason with no screen of its own.
const REFUSED_UNAVAILABLE := "That isn't available right now."
const REFUSED_DUELS_OFF := "Duels aren't open right now."
const REFUSED_ITEM_LOCKED := "Keep playing to unlock this."
const REFUSED_ITEM_LOCKED_BY := "Finish %s to unlock this."
const REFUSED_REFRESH_WAIT := "Just refreshed. Give it a moment."
const REFUSED_REPLAY_NOT_STARTED := "The replay could not start. Try again in a moment."
const REFUSED_ACCOUNT_OPENING := "Your account is still opening. Try again in a moment."
const PROFILE_RETRY := "Try again"
const PROFILE_NOTHING_WORN := "None"
const PROFILE_BLOCK_TITLE := "Block %s?"
const PROFILE_BLOCK_BODY := "You won't be put together again, and they come off your friends list."
const PROFILE_BLOCK_BODY_STRANGER := "You won't be put together again."
const PROFILE_BLOCK_KEEP := "Keep"
const PROFILE_BLOCKED := "Blocked."
const PROFILE_REPORT_NEEDS_MATCH := "You can report players you've played with in the last month."
const PROFILE_SLOT_WORDS := {"hat": "Hat", "body": "Body", "leaf": "Leaf", "trail": "Trail", "rest_face": "Face", "record": "Record", "back": "Ability pack"}

## The people strip under the duel result and Turn saved (presentation/kit/people_strip.gd).
const PEOPLE_ADD := "Add friend"
const PEOPLE_FRIENDS := "Friends"
const PEOPLE_SENT := "Sent"
const PEOPLE_VIEW := "View"
const PEOPLE_PARTNER := "Your partner"
const PEOPLE_OTHER_PAIR := "Other pair"
const PEOPLE_FAILED := "That didn't work. Try again in a moment."

# Quick chat (services/quick_chat.gd, presentation/quick_chat_picker.gd).
const QUICK_CHAT_TITLE := "Say something"
const QUICK_CHAT_WAIT_TITLE := "Wait how long?"
const QUICK_CHAT_OFF_TOAST := "Quick chat is off. Turn it on in Settings."
const QUICK_CHAT_COOLDOWN_TOAST := "Wait a moment."
const QUICK_CHAT_FULL_TOAST := "That's all the lines for this turn."
const QUICK_CHAT_ADD_LINE := "Add a line"
const QUICK_CHAT_CLOSE := "Close"
# Typed chat (presentation/typed_chat_*.gd). Every line here waits for the owner's text pass.
const TYPED_WRITE_TO := "Write to %s"
const TYPED_WRITE_SHORT := "Write here"
const TYPED_REPLYING := "Replying to %s"
const TYPED_SEND := "Send"
const TYPED_QUICK_LINES := "Quick lines"
const TYPED_CHAT_TAB := "Chat"
const TYPED_CHAT_TAB_UNREAD := "Chat, %d new"
const TYPED_CANT_SEND := "That message can't be sent. Try other words."
const TYPED_SLOW_DOWN := "Slow down a little. Try again in a moment."
const TYPED_UNAVAILABLE := "Typing isn't working right now. Quick lines still work."
const TYPED_QUICK_ONLY := "Quick lines only in this room."
const TYPED_PAUSED_FILTER := "Typing is paused after blocked messages. Quick lines still work."
const TYPED_PAUSED_REPORTS := "Typing is paused after reports. Quick lines still work."
const TYPED_PAUSED_SAFETY := "Typing is paused to keep everyone safe. Quick lines still work."
const TYPED_BACK_ON := "Back on %s"
const TYPED_STRANGER_RULES := "No links or contact info here."
const TYPED_REPORTED := "Reported. That message is hidden for you."
const TYPED_REPORT_FAILED := "That report didn't send. Try again in a moment."
const TYPED_AGE_TITLE := "One quick question"
const TYPED_AGE_ASK := "What year were you born?"
const TYPED_AGE_CONTINUE := "Continue"
const TYPED_AGE_NOT_NOW := "Not now"
const TYPED_READY_TITLE := "Typed chat is ready"
const TYPED_READY_FRIENDS := "With friends"
const TYPED_READY_FRIENDS_NOTE := "Type or use quick chat"
const TYPED_READY_OTHERS := "With people you don't know"
const TYPED_READY_OTHERS_TYPE := "Type or use quick chat"
const TYPED_READY_OTHERS_QUICK := "Quick chat only"
const TYPED_READY_GOT_IT := "Got it"
const SETTINGS_QUICK_CHAT := "Show quick chat"
const SETTINGS_QUICK_CHAT_NOTE := "Lines from other players show over their pip. Turn off to hide them and stop sending."

# Pip School (pip-school@1).
## The first level for a new player, on its line in Play Solo.
const START_HERE := "Start here"
const PIP_SCHOOL_TITLE := "Pip School"
const PIP_SCHOOL_SUMMARY := "{elder}'s lunch is at the wrong end of school. Walk it over, throw it over the water, and catch it."
const PIP_SCHOOL_COMPLETION := "{elder} has his lunch, and everyone heard the bell."
const PIP_SCHOOL_LETTER_PLACE := "Pip School"
const PIP_SCHOOL_LETTER_PLACE_LINE := "The path by the pond"
const PIP_SCHOOL_LETTER_POSTMARK := "Pip School"
const PIP_SCHOOL_STAGE_1_TITLE := "First walk"
const PIP_SCHOOL_STAGE_1_HINT_A := "Walk to the glowing ring."
const PIP_SCHOOL_STAGE_1_HINT_B := "Now walk your other pip to the ring."
const PIP_SCHOOL_STAGE_1_HINT_B_SHOWN := "Now walk {played_name} to the ring."
const PIP_SCHOOL_STAGE_2_TITLE := "Hold the plank"
const PIP_SCHOOL_STAGE_2_HINT_A := "Stand on the plate. The plank comes down."
const PIP_SCHOOL_STAGE_2_HINT_B := "Cross while the plank is down, then hold the next plate."
const PIP_SCHOOL_STAGE_3_TITLE := "{elder_short}'s lunch"
const PIP_SCHOOL_STAGE_3_HINT_A := "Pick up the basket and throw it over the water."
const PIP_SCHOOL_STAGE_3_HINT_B := "Hop over the stones and catch the basket."
const PIP_SCHOOL_STAGE_4_TITLE := "The school bell"
const PIP_SCHOOL_STAGE_4_HINT_A := "Hold the plate so the plank stays down."
const PIP_SCHOOL_STAGE_4_HINT_B := "Take the basket to {elder_short}'s bench."
const PIP_SCHOOL_KEEPSAKE_NAME := "School bell"
const PIP_SCHOOL_KEEPSAKE_ACTION := "Ring the bell"
# Talks (presentation/level_talk.gd): the buttons, and the tag of both pips speaking at once. The words themselves are the level's data.
const TALK_SKIP := "Skip"
const TALK_GO_ON := "Tap to continue"
const TALK_BOTH := "Both pips"
## The stamp book (presentation/stamp_book/).
const STAMP_BOOK := "Pipsport"
const STAMP_NEW := "New stamp"

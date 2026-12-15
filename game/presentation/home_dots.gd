extends RefCounted
## Home's unread dots (presentation/home_menu.gd set_dots): what each row shows, worked out from local data
## only (services/unread_sources.gd and the marks in services/unread_marks.gd), so it is the same offline and
## costs no request. Main asks states() whenever one of its inputs may have changed.
##
## - Play with your friend: a friend room with new activity or a redo or start over request for you, or a new chapter.
## - Play Solo: a chapter the chain has just reached.
## - Friends: the number of requests waiting (the room list's own count, else the last friends list), plus each
##   friend whose request this player sent and who has since accepted.
## - Duels: a party invite, a duel room with news, a challenge to you, a duel waiting for your move or a result not seen.
## - Wardrobe: an item owned or newly offered that was not seen, or an ability step that can be taken now.
const UnreadMarks = preload("res://services/unread_marks.gd")
const Sources = preload("res://services/unread_sources.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const AbilityState = preload("res://services/ability_state.gd")
const FriendRoster = preload("res://services/friend_roster.gd")

var host: Node

func _init(main: Node = null) -> void:
	host = main

func states() -> Dictionary:
	var scope: Dictionary = host._names_scope()
	if scope.is_empty(): return {}
	var server := str(scope.server)
	var owner := str(scope.owner)
	var marks := UnreadMarks.shared()
	var rooms := Sources.rooms(host.room_hub_flow.rooms_client(), host.duels_flow.room_kind)
	var chapters := Sources.chapter_ids(host._chapter_unlocks())
	var new_chapter: bool = marks.has_unseen(Sources.CHAPTERS, chapters.ids, chapters.ready)
	var wardrobe := Sources.wardrobe_ids(Wardrobe.shared().active_view())
	var abilities := Sources.ability_ids(AbilityState.shared(), server, owner)
	var wardrobe_new: bool = marks.has_unseen(Sources.WARDROBE, wardrobe.ids, wardrobe.ready) or marks.has_unseen(Sources.ABILITIES, abilities.ids, abilities.ready)
	var friends: int = FriendRoster.shared().incoming_count(server, owner) + marks.raised(Sources.FRIEND_ACCEPTED).size()
	return {
		"play": bool(rooms.play) or new_chapter,
		"solo": new_chapter,
		"friends": friends,
		"duels": bool(rooms.duels) or bool(rooms.invites) or not marks.raised(Sources.DUELS).is_empty(),
		"wardrobe": wardrobe_new,
	}

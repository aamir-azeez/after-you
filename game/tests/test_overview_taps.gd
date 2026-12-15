extends SceneTree
## Every place that shows another player opens that player's overview on a tap, through the one shared opener
## (friends_flow.gd show_profile_over / show_room_partner). The player widgets that take a tap callback keep their
## size, run the callback on a pip or name tap, and show no tap while there is nobody to open. The list of surfaces
## lives in test_shared_paths.gd (PLAYER_SURFACES); this suite presses each widget. Synthetic ids only.
const RoomFriendStrip = preload("res://presentation/room_friend_strip.gd")
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")
const FriendsFlow = preload("res://presentation/friends_flow.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_strip()
	_tap_kit()
	_room_members()
	print("OVERVIEW TAPS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _strip() -> void:
	var opened: Array[String] = []
	var friend := "F".repeat(22)
	var strip := RoomFriendStrip.build(friend, "Meadow 61", RoomFriendStrip.line("Friend offline"), ThemeDB.fallback_font, 52.0, false, func() -> void: opened.append("view"))
	root.add_child(strip)
	var pip := strip.find_child("RoomFriendPipTap", true, false) as Button
	var name_tap := strip.find_child("RoomFriendNameTap", true, false) as Button
	_check(pip != null and name_tap != null, "The room's friend strip has a tap over the pip and over the name")
	if pip != null: pip.pressed.emit()
	if name_tap != null: name_tap.pressed.emit()
	_check(opened == ["view", "view"], "Each tap opens the friend's overview once: %s" % [opened])
	_check(strip.find_child("RoomFriendStatus", true, false) is Label, "The name stays a Label for what reads it")
	strip.free()
	var plain := RoomFriendStrip.build("", "Waiting for your friend", null, ThemeDB.fallback_font, 52.0)
	root.add_child(plain)
	_check(plain.find_children("*", "Button", true, false).is_empty(), "A strip with nobody to open (no view, or before a friend joins) has no tap")
	plain.free()

func _tap_kit() -> void:
	var fired := [0]
	var label := Label.new()
	label.text = "Name"
	var holder := ProfileTap.over(label, "Probe", func() -> void: fired[0] += 1)
	root.add_child(holder)
	(holder.find_child("Probe", true, false) as Button).pressed.emit()
	_check(fired[0] == 1 and holder.get_child(0) == label, "ProfileTap runs its callback and keeps the content")
	holder.free()

func _room_members() -> void:
	var me := "M".repeat(22)
	var other := "O".repeat(22)
	_check(FriendsFlow.room_members({"member_ids": [me, other]}) == [me, other], "A room list entry's members are member_ids")
	_check(FriendsFlow.room_members({"host_id": me, "guest_id": other}) == [me, other], "A room snapshot's are host_id and guest_id")
	_check(FriendsFlow.room_members({"host_id": me, "guest_id": null}).is_empty() and FriendsFlow.room_members({"member_ids": [me]}).is_empty(), "A room of one has no other member")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)

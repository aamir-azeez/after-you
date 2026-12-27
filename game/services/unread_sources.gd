extends RefCounted
## Where each unread dot gets its list (services/unread_marks.gd keeps what was seen). Every function reads
## local data only, so Home's dots show offline and cost no request. A source name is the key in UnreadMarks.
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const DuelModel = preload("res://services/duel_model.gd")

const WARDROBE := "wardrobe"
const ABILITIES := "abilities"
const CHAPTERS := "chapters"
## A friend whose request this player sent and who has since accepted it (raised flag, one id per friend).
const FRIEND_ACCEPTED := "friend_accepted"
## Pending friend requests (their request ids); the Friends screen's Requests section shows a dot for one not yet opened.
const FRIEND_REQUESTS := "friend_requests"
## Duel news the lobby read found: "challenge:<id>" (a challenge to you), "turn:<id>" (your move), "result:<id>" (a finished duel not seen).
const DUELS := "duels"
const RESULT_SEEN := "duel_results"

## Every cosmetic the player owns or the server now offers, with `ready` once the wardrobe has been read.
static func wardrobe_ids(view: Dictionary) -> Dictionary:
	var ids: Array = []
	for list: String in ["items", "offered"]:
		for id: Variant in view.get(list, []):
			if not ids.has(str(id)): ids.append(str(id))
	return {"ids": ids, "ready": not view.is_empty()}

## One id per ability step that can be taken now: a first buy of a sold ability, or the next level once its XP is there.
static func ability_ids(state: RefCounted, server: String, owner: String) -> Dictionary:
	var ids: Array = []
	if state == null or not state.on(server, owner): return {"ids": ids, "ready": false}
	for id: String in state.sold_ids(server, owner):
		var step: Dictionary = state.next_step(server, owner, id)
		if step.is_empty() or (int(state.level(server, owner, id)) > 0 and not bool(step.ready)): continue
		ids.append("%s:%d" % [id, int(step.level)])
	return {"ids": ids, "ready": true}

## The chain chapters the player has reached, but no Full Journey one they have not bought; `ready` is false while the keepsake ledger is not trusted (every chapter then reads reached).
static func chapter_ids(unlocks: Dictionary) -> Dictionary:
	var ids: Array = []
	for key: String in ChapterUnlocks.chain():
		if ChapterUnlocks.reached(key, unlocks) and not ChapterUnlocks.paywalled(key, unlocks): ids.append(key)
	return {"ids": ids, "ready": not bool(unlocks.get("unsettled", false))}

## True when a room has news for you: unread activity, or a redo or start over request waiting on you.
## Home and every room hub surface (card dot, tab dot, footer count) use this one answer.
static func room_news(client: RefCounted, room: Dictionary) -> bool:
	if client == null: return false
	if client.unread(room): return true
	var redo: Variant = room.get("redo")
	return redo is Dictionary and str(redo.get("state", "")) in ["asked_you", "start_over_asked_you"]

## What the room list says is new: {play: a friend room is unread or has a redo or start over request for you, duels: the same for a duel's room, invites: friends asking you into their party}.
## `duel_room`: Callable(room_id) -> String, non-empty for a duel's room.
static func rooms(client: RefCounted, duel_room: Callable) -> Dictionary:
	var out := {"play": false, "duels": false, "invites": false}
	if client == null: return out
	for room: Dictionary in client.view().get("rooms", []):
		if not room_news(client, room): continue
		if duel_room.is_valid() and not str(duel_room.call(str(room.get("room_id", "")))).is_empty(): out.duels = true
		else: out.play = true
	out.invites = not client.duel_invites().is_empty()
	return out

## A duels lobby read (the Duels page's own answer) brings the raised duel news up to date: a challenge to you
## and a duel waiting for your move stay raised while they are so, and a finished duel the player has not
## looked at is raised once (the first read only takes what is already finished, so an update shows none).
static func sync_duels(marks: RefCounted, lobby: Dictionary, me: String) -> void:
	if not lobby.has("duels"): return
	var wanted := {}
	var finished: Array = []
	for view: Dictionary in lobby.get("duels", []):
		var id := str(view.get("duel_id", ""))
		match str(DuelModel.section(view)):
			"challenge":
				if int(view.get("mine", 0)) == 1: wanted["challenge:" + id] = true
			"going":
				if str(DuelModel.action(view, me)) == "play": wanted["turn:" + id] = true
			"finished": finished.append(id)
	for id: String in marks.unseen(RESULT_SEEN, finished, lobby.has("duels")):
		wanted["result:" + id] = true
	for flag: String in marks.raised(DUELS):
		# A result stays raised until the Finished tab shows it, even when this read no longer lists it.
		if not wanted.has(flag) and not flag.begins_with("result:"): marks.lower(DUELS, flag)
	for flag: String in wanted: marks.raise(DUELS, flag)

## The raised flags of one kind ("challenge", "turn" or "result") as duel ids.
static func duel_news(marks: RefCounted, kind: String) -> Array:
	var ids: Array = []
	for flag: String in marks.raised(DUELS):
		if flag.begins_with(kind + ":"): ids.append(flag.substr(kind.length() + 1))
	return ids

## The Finished tab showed these results: they are seen and no longer raised.
static func results_seen(marks: RefCounted, ids: Array) -> void:
	marks.mark_seen(RESULT_SEEN, ids)
	for id: Variant in ids: marks.lower(DUELS, "result:" + str(id))

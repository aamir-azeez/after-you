extends Node
## The Replays library: Your replays (solo), Shared replays (Together),
## Watch/Play launches, and saving a finished room's replay to this phone with
## its friend photos.
##
## Main hosts it as a child and keeps the shared replay collection, the replay
## viewer child. The flow keeps its own state and screens,
## asks Main to navigate through the signals below, and reads Main only through
## this host contract (read at call time, so Main or a test can swap a service):
## - services: api, saves, shared_replays, relay_session, ensure_relay_session,
##   _wire_shared_history, friend_nicknames, _room_context_factory, app_status,
##   _update_gate_active, _relay_identity, identity_loading
## - screen: mode, store_view_generation, application_backgrounded,
##   lifecycle_generation, _retry_cancel, ui, overlay,
##   overlay_shade, _clear_overlay, _bounded_card_scroll,
##   _bounded_card_stack, _set_world_visible, soundscape, title_font
## - play: relay_child, _open_chapter_preview, _open_premium_chapter
## - Together viewer: shared_replay_child (this flow adds it to Main and removes it)
## - card kit: _card, _label, _paragraph, _button, _list_button, _back_button,
##   _scroll_list, _style, _fit_icon_button, _replay_preview_thumb, _toast
## - node: get_tree, is_inside_tree, add_child, remove_child
## Main calls deliver_completed_replay after a chapter room's play ends, the
## service_* methods each frame, cancel_solo_collection_scan when the mode leaves Your
## replays, invalidate_identity when the identity changes and release_workers
## when it leaves the tree.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RoomPartnerNames = preload("res://services/room_partner_names.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const ReplayLoadingBar = preload("res://presentation/replay_loading_bar.gd")
const UpdateGate = preload("res://presentation/update_gate_screen.gd")
const WhenLabel = preload("res://presentation/when_label.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SharedReplayLaunch = preload("res://presentation/shared_replay_launch.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const RoomStages = preload("res://services/room_stages.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const RefreshClock = preload("res://services/refresh_schedule.gd")
const SharedReplays = preload("res://services/shared_replay_collection.gd")
const SoloReplayCollection = preload("res://services/solo_replay_collection.gd")
const SoloReplayIndex = preload("res://services/solo_replay_index.gd")
const SoloReplayVisibility = preload("res://services/solo_replay_visibility.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardReplays = preload("res://presentation/hard_replays.gd")
const Typed = preload("res://services/typed_values.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const TurnTries = preload("res://services/turn_tries.gd")
const TryPill = preload("res://presentation/try_pill.gd")
const TurnChipsRow = preload("res://presentation/turn_chips_row.gd")
const DisplayNames = preload("res://services/display_names.gd")
const EndReactionStore = preload("res://services/end_reaction_store.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const RunExport = preload("res://services/run_export.gd")
const FileShare = preload("res://services/file_share.gd")
const TesterSwitches = preload("res://services/tester_switches.gd")
const SHARE_ICON = preload("res://assets/ui/social/share-network.svg")
const OPTIONS_ICON = preload("res://assets/ui/room/dots.svg")
const SLOT_COLORS: Dictionary = preload("res://presentation/spirit_look.gd").SLOT_COLOR_NAMES
const CREAM := UiTokens.CREAM
const MINT := Color("a6d9c4")
const MUTED := Color("9dbeb4")
## Main's mode on each screen of this flow.
const MODE_COLLECTION := "collection"
const MODE_SOLO_REPLAY_ATTEMPT := "solo_replay_attempt"
const MODE_CONFIRM_DELETE := "confirm_delete_replay"
const MODE_SHARED_REPLAYS := "shared_replays"
const MODE_SHARED_MEMORIES := "shared_memories"
## A Together replay is playing in Main's viewer child.
const MODE_SHARED_REPLAY := "shared_replay"
## Replay library shows the row list beside a fixed preview card once the safe
## width reaches this; narrower screens stack the preview under the list.
const REPLAY_SPLIT_MIN_WIDTH := 1000.0
const EMPTY_SOLO_COLLECTION := PlayerCopy.EMPTY_SOLO_TEXT
const SOLO_COLLECTION_SCANNING := "Looking for more saved replays…"
## Newly settled solo rows are revealed at most this often during a scan.
const SOLO_COLLECTION_REDRAW_MS := 400
## Together waits this long for the startup account read before showing the
## sign-in explanation.
const SHARED_IDENTITY_WAIT_MS := 10000
## Most friend turn photos one Together photo fetch asks the server for.
const SHARED_PHOTO_FETCH_LIMIT := 16
## Export this run: after a tap opens the share sheet, the button waits this
## long, so a second tap never opens another.
const EXPORT_SETTLE_MS := 1500
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")

signal home_requested
signal account_requested

var host: Node
# Optional hook so a friend-nickname lookup (which lives in the C client) can
# supply a saved partner's display name. Default playback shows a neutral label.
var replay_partner_label: Callable = Callable()
var _shared_replay_loading_bar: VBoxContainer
var _replay_library_header: VBoxContainer
var _replay_title_style: StyleBoxFlat
var _replay_hit_style: StyleBoxEmpty
var _replay_card_styles: Dictionary = {}
var solo_replays: RefCounted
var solo_replay_visibility: RefCounted = SoloReplayVisibility.new()
## Display-only rows of the last finished scan, drawn unplayable at once.
var solo_replay_index: RefCounted
var _selected_solo_attempt: Dictionary = {}
## Kept hard runs (presentation/hard_replays.gd) for this visit, by mode.
var _hard_runs: Dictionary = {}
var _solo_collection_message := ""
var _solo_collection_started := false
## Solo scan feedback: the bar in the open list, the settled row count drawn
## with it, and when newly settled rows may next be drawn.
var _solo_scan_bar: VBoxContainer
var _solo_scan_found := false
var _solo_collection_shown := ""
var _solo_collection_dirty := false
var _solo_collection_redraw_at := 0
## The open Solo list as drawn, so a check that only makes rows playable leaves
## the screen as it is.
var _solo_drawn_layout := ""
var _solo_entries_by_key: Dictionary = {}
var _solo_preview_box: VBoxContainer
var _solo_refresh_button: Button
## View generation of a Watch/Play wait in progress; -1 when none.
var _replay_launch_view := -1
var _shared_identity_wait_until := -1
var _shared_drawn_room := ""
## Which saved shared memory is shown in the Together preview card.
var _shared_preview_id := ""
var shared_replay_room := ""
var _shared_photo_sync := false
## The Together room a Watch replay tap asked for, shown as soon as this phone
## holds it; never another room in its place.
var _shared_wanted_room := ""
## Quiet retries (seconds) when saving a finished room's replay meets a busy or
## offline moment; then the next leave or Watch replay tries again.
var replay_save_retry_s: Array[float] = [2.0, 6.0, 20.0]
## Finished rooms whose replay is being saved now, by room id.
var replay_saves: Dictionary = {}
var _shared_archive_sync := false
var _shared_archive_attempts: Dictionary = {}
## Together rooms whose friend's photos this session already looked for.
var _shared_photo_checked: Dictionary = {}
## Together rooms whose parts this session already asked the server about.
var _shared_parts_checked: Dictionary = {}
## Export this run, the owner's phone only (TesterSwitches run_export, noted by
## every capabilities read). Tests set their own.
var run_export_allowed: Callable = func() -> bool: return TesterSwitches.shared().run_export()
## (bytes, file_name) -> bool: hands the exported run to the share sheet
## (services/file_share.gd). Tests set their own.
var share_file: Callable = func(bytes: PackedByteArray, file_name: String) -> bool: return FileShare.share_file(bytes, file_name)
## Until when (ticks ms) an Export this run tap opens nothing more.
var _export_settle_until := 0

func _init(main: Node = null) -> void:
	host = main

## Main's identity changed: this session's per-room checks start again.
func invalidate_identity() -> void:
	_shared_archive_attempts.clear()
	_shared_photo_checked.clear()
	_shared_parts_checked.clear()

## Main is leaving the tree.
func release_workers() -> void:
	# Opening a chapter from Solo replays changes scene mid-scan. Keep what the
	# scan has settled, then let the reaper join its verifier instead of this
	# frame (the service's own teardown would block on it).
	if solo_replays != null and solo_replays.has_method("release_workers"):
		cancel_solo_collection_scan()
		solo_replays.release_workers()

func show_collection(message: String="") -> void:
	# Redrawing the open list (scan results, selection) keeps its scroll offset.
	var kept_scroll := _list_scroll("solo",host.mode == MODE_COLLECTION)
	if host.mode != MODE_COLLECTION: _hard_runs={}
	host.mode=MODE_COLLECTION
	_solo_collection_message=message
	_turn_tries=TurnTries.new()
	_faces=EndReactionStore.new()
	if solo_replays == null: solo_replays=SoloReplayCollection.new()
	if not _solo_collection_started:
		_solo_collection_started=solo_replays.begin_scan()
	var scanning: bool=solo_replays.scan_pending()
	var entries := _solo_collection_entries()
	_solo_collection_shown=_solo_scan_signature(solo_replays.scan_progress()) if scanning else ""
	_solo_collection_dirty=false
	_solo_collection_redraw_at=Time.get_ticks_msec()+SOLO_COLLECTION_REDRAW_MS
	_select_solo_entry(entries)
	var shell := _begin_replay_split("solo")
	var wide: bool=shell.wide
	var left: VBoxContainer=shell.left
	_solo_entries_by_key={}
	_solo_preview_box=null
	_solo_refresh_button=null
	_solo_drawn_layout=_solo_layout(entries,scanning,wide)
	left.add_child(host._label("Your recordings",24,CREAM,true))
	left.add_child(host._label("Completed turns",17,MUTED))
	_solo_scan_bar=null
	# "Looking for more" only once a playable row is listed; snapshot rows
	# still being checked keep the general loading text.
	_solo_scan_found=entries.any(func(entry: Dictionary) -> bool: return not entry.get("checking",false))
	if scanning:
		# Present from the first frame of the screen until the scan finishes.
		_solo_scan_bar=ReplayLoadingBar.new()
		_solo_scan_bar.reduced_motion=bool(host.saves.data.settings.get("reduced_motion",false))
		_add_replay_wait_bar(left,_solo_scan_bar,wide and (entries.is_empty() or _selected_solo_attempt.is_empty()))
		_solo_scan_bar.update_progress(_solo_scan_progress())
	for entry: Dictionary in entries:
		var selected: bool=wide and str(entry.get("key",""))==str(_selected_solo_attempt.get("key",""))
		_solo_entries_by_key[str(entry.get("key",""))]=entry
		left.add_child(_solo_collection_row(entry,selected,wide))
	# Failed sources simply drop out; the error shows only when nothing could be checked.
	var unchecked: bool=not scanning and not solo_replays.last_error.is_empty() and solo_replays.items().is_empty()
	if unchecked and not entries.is_empty(): left.add_child(host._paragraph(solo_replays.last_error,620))
	if not _solo_collection_message.is_empty(): left.add_child(host._paragraph(_solo_collection_message,620))
	var hard := hard_runs(HardMode.SOLO)
	HardReplays.add_section(self,left,hard)
	# "Nothing saved" only after a finished scan has found nothing. When nothing
	# could be checked, replays may exist: the art carries that error instead.
	if entries.is_empty() and hard.is_empty() and not scanning:
		ControlTheme.empty_state(left,"replays_solo","" if unchecked else PlayerCopy.EMPTY_SOLO_TITLE,solo_replays.last_error if unchecked else EMPTY_SOLO_COLLECTION,null,wide)
	if not wide:
		var refresh: Button = host._button("Refresh saved replays",func(): _solo_collection_started=false; show_collection(),false)
		refresh.disabled=scanning
		left.add_child(refresh)
		_solo_refresh_button=refresh
	if wide and not entries.is_empty() and not _selected_solo_attempt.is_empty():
		_solo_preview_box=shell.right
		_fill_solo_preview(shell.right)
	else:
		shell.preview_panel.visible=false
	if kept_scroll>0: _restore_replay_scroll.call_deferred(shell.scroll,kept_scroll)

## What decides the screen's layout: every row's identity and text, the
## messages and the wait bar's placement. Rows turning playable change none
## of it.
func _solo_layout(entries: Array, scanning: bool, wide: bool) -> String:
	var parts := PackedStringArray([str(wide),_solo_collection_message,str(entries.is_empty() and not scanning),str(scanning and wide and _selected_solo_attempt.is_empty())])
	parts.append(solo_replays.last_error if not scanning and solo_replays.items(false).is_empty() else "")
	for entry: Dictionary in entries: parts.append("%s|%s|%d" % [entry.get("key",""),entry.get("title",""),int(entry.get("parts",1))])
	return "\n".join(parts)

## Applies a scan step to the open list. Rows already on screen stay where they
## are; only a changed layout redraws the screen.
func _refresh_solo_collection() -> void:
	var scanning: bool=solo_replays.scan_pending()
	var entries := _solo_collection_entries()
	var wide: bool=is_instance_valid(host._bounded_card_scroll) and host.ui.size.x>=REPLAY_SPLIT_MIN_WIDTH
	var previous_key := str(_selected_solo_attempt.get("key",""))
	_select_solo_entry(entries)
	if str(_selected_solo_attempt.get("key",""))!=previous_key or _solo_layout(entries,scanning,wide)!=_solo_drawn_layout:
		# New or removed rows redraw at most every SOLO_COLLECTION_REDRAW_MS.
		if Time.get_ticks_msec()>=_solo_collection_redraw_at: show_collection(_solo_collection_message)
		return
	_solo_collection_shown=_solo_scan_signature(solo_replays.scan_progress()) if scanning else ""
	_solo_collection_dirty=false
	_solo_scan_found=entries.any(func(entry: Dictionary) -> bool: return not entry.get("checking",false))
	var preview_changed := false
	for entry: Dictionary in entries:
		var key := str(entry.get("key",""))
		var was: Dictionary=_solo_entries_by_key.get(key,{})
		_solo_entries_by_key[key]=entry
		if bool(was.get("checking",false))==bool(entry.get("checking",false)): continue
		if key==previous_key: preview_changed=true
	if preview_changed and is_instance_valid(_solo_preview_box):
		for child: Node in _solo_preview_box.get_children():
			_solo_preview_box.remove_child(child)
			child.queue_free()
		_solo_preview_box.remove_meta("thumbnail")
		_fill_solo_preview(_solo_preview_box)
	if is_instance_valid(_solo_scan_bar):
		if scanning: _solo_scan_bar.update_progress(_solo_scan_progress())
		else:
			# Its wide-screen wrapper row goes with it.
			var holder: Node=_solo_scan_bar.get_parent()
			var gone: Node=holder if holder is HBoxContainer else _solo_scan_bar
			gone.get_parent().remove_child(gone)
			gone.queue_free()
			_solo_scan_bar=null
	if is_instance_valid(_solo_refresh_button): _solo_refresh_button.disabled=scanning

## Writes the display snapshot as the list currently stands: checked rows of
## settled chapters, and the snapshot's own rows for chapters still pending.
func _store_solo_snapshot() -> void:
	if solo_replays == null: return
	if solo_replay_index == null: solo_replay_index=SoloReplayIndex.new()
	solo_replay_index.store_display(solo_replays.settled_items(false),solo_replays.pending_chapters())

func _add_replay_wait_bar(parent: VBoxContainer, bar: Control, without_preview: bool) -> void:
	# On a wide screen with no preview card the list spans the whole width;
	# keep the bar to the width the list has beside that card.
	if not without_preview:
		parent.add_child(bar)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",18)
	bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bar.size_flags_stretch_ratio=1.15
	row.add_child(bar)
	var rest := Control.new()
	rest.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rest.mouse_filter=Control.MOUSE_FILTER_IGNORE
	row.add_child(rest)
	parent.add_child(row)

func _solo_scan_signature(progress: Dictionary) -> String:
	return "%d:%d" % [int(progress.get("settled",0)),int(progress.get("pending",0))]

func _solo_scan_progress() -> Dictionary:
	var progress: Dictionary=solo_replays.scan_progress()
	if _solo_scan_found: progress["label"]=SOLO_COLLECTION_SCANNING
	return progress

## Puts a new list where the last one was. Its rows get their height over the next frames.
func _restore_replay_scroll(scroll: ScrollContainer, value: int) -> void:
	for _frame in range(4):
		if not is_instance_valid(scroll) or not scroll.is_inside_tree(): return
		scroll.scroll_vertical=value
		if scroll.scroll_vertical==value: return
		await host.get_tree().process_frame

## The list a card, the part list or a replay opened over: {"page","scroll"}
## ("solo" or the shared room's key), for the next draw of that page.
var _left_list: Dictionary = {}

func _leave_list() -> void:
	if host.mode in [MODE_COLLECTION,MODE_SHARED_MEMORIES]:
		_left_list={"page":"solo" if host.mode==MODE_COLLECTION else shared_replay_room,"scroll":_drawn_scroll()}

func _drawn_scroll() -> int:
	return host._bounded_card_scroll.scroll_vertical if is_instance_valid(host._bounded_card_scroll) else 0

## Where a list starts: where it is now when it is only redrawn, where it was
## left when coming back to it, else the top.
func _list_scroll(page: String, redrawn: bool) -> int:
	var left := _left_list
	_left_list={}
	if redrawn: return _drawn_scroll()
	# A fresh visit from Home starts at the top, unless a replay just led back here.
	return int(left.scroll) if left.get("page")==page and (host.mode!="home" or left.get("replay",false)) else 0

## The page a solo replay or a watched Hard run was opened from. It opens
## another scene and Home is built again after it, so this outlives the flow.
static var _opened_from: Dictionary = {}

func _note_opened_from() -> void:
	_opened_from={"together":host.mode in [MODE_SHARED_REPLAYS,MODE_SHARED_MEMORIES],"key":str(_selected_solo_attempt.get("key","")),"part":int(_selected_solo_attempt.get("part",0)),"room":shared_replay_room,"part_id":_shared_preview_id,"scroll":int(_left_list.get("scroll",0)) if host.mode==MODE_SOLO_REPLAY_ATTEMPT else _drawn_scroll()}

## Back from a replay that opened another scene (Main, on LeaveRoute.REPLAYS):
## the same tab, room or attempt, part and place in the list.
func show_after_replay() -> void:
	var from := _opened_from
	_opened_from={}
	if from.get("together",false):
		shared_replay_room=from.room
		_shared_preview_id=from.part_id
		_left_list={"page":shared_replay_room,"scroll":from.scroll,"replay":true}
		show_shared_replays()
		return
	if not from.is_empty():
		_selected_solo_attempt={"key":from.key,"part":from.part}
		_left_list={"page":"solo","scroll":from.scroll,"replay":true}
	show_collection()

func _solo_collection_entries() -> Array:
	# Flat, ordered list of saved solo recordings: every discovered chapter
	# attempt grouped by its stages. Each entry carries a stable key so the
	# preview selection can survive a redraw.
	var entries: Array=[]
	# During a scan only chapters with every source checked are listed, so an
	# attempt keeps the number it is first shown with. Chapters still pending
	# show the last finished scan's display rows, which are never playable.
	var scanning: bool=solo_replays.scan_pending()
	# Scan rows are shared read-only; nothing here or in playback mutates them.
	var scanned: Array=solo_replays.settled_items(false) if scanning else solo_replays.items(false)
	if scanning:
		if solo_replay_index == null: solo_replay_index=SoloReplayIndex.new()
		var pending: Dictionary=solo_replays.pending_chapters()
		for row: Dictionary in solo_replay_index.rows():
			if pending.has(str(row.chapter_key)): scanned.append(row)
	var groups: Dictionary={}
	for row: Dictionary in scanned:
		var group_key := str(row.get("chapter_key",""))+":"+str(row.get("attempt_id",row.get("source_id","")))
		if not groups.has(group_key): groups[group_key]=[]
		groups[group_key].append(row)
	var attempts: Array=[]
	for group_key: String in groups:
		var every_row: Array=groups[group_key]
		every_row.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return int(a.stage_index)<int(b.stage_index))
		attempts.append({"key":group_key,"rows":every_row,"contents":every_row.map(func(row: Dictionary) -> String: return str(row.content_id)),"at":int(every_row[0].get("updated_at",0)),"current":not every_row[0].get("archived",false)})
	# Oldest first while they are numbered, the one still being played last of all.
	attempts.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if a.at!=b.at: return a.at<b.at
		return b.current if a.current!=b.current else a.key<b.key)
	var by_chapter: Dictionary={}
	for item: Dictionary in attempts:
		var chapter_key := str(item.rows[0].chapter_key)
		if not by_chapter.has(chapter_key): by_chapter[chapter_key]=[]
		by_chapter[chapter_key].append(item)
	for chapter_key: String in by_chapter:
		var number := 0
		var played: Array=by_chapter[chapter_key]
		for index in range(played.size()):
			var item: Dictionary=played[index]
			if _inside_another(item.contents,played,index): continue
			number+=1
			# A removed part is not listed, but a later part still plays from it.
			var rows: Array=item.rows.filter(func(row: Dictionary) -> bool: return not solo_replay_visibility.is_hidden(row))
			if rows.is_empty(): continue
			var checking: bool=rows.any(func(row: Dictionary) -> bool: return row.get("checking",false))
			entries.append({"family":"chapter","key":"chapter:"+str(item.key),"rows":rows,"playback_rows":item.rows,"title":"%s · Attempt %d" % [str(rows[0].chapter_title),number],"attempt":number,"chapter_key":chapter_key,"parts":rows.size(),"checking":checking,"at":item.at})
	entries.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if a.at!=b.at: return a.at>b.at
		return a.attempt>b.attempt if a.chapter_key==b.chapter_key else a.chapter_key<b.chapter_key)
	return entries

## Whether another attempt holds these same parts and maybe more: trying a later
## stage again keeps the whole attempt and plays on from a copy of its start.
static func _inside_another(contents: Array, attempts: Array, own: int) -> bool:
	for index in range(attempts.size()):
		var other: Array=attempts[index].contents
		if index==own or other.size()<contents.size() or other.slice(0,contents.size())!=contents: continue
		# Of two alike, the later one is listed.
		if other.size()>contents.size() or index>own: return true
	return false

func _select_solo_entry(entries: Array) -> void:
	# Keep the previewed recording selected across redraws; default to the first
	# entry and clamp the chosen part if the attempt changed under us.
	if entries.is_empty():
		_selected_solo_attempt={}
		return
	var current := str(_selected_solo_attempt.get("key",""))
	for entry: Dictionary in entries:
		if str(entry.get("key",""))==current:
			var part: int=clampi(int(_selected_solo_attempt.get("part",0)),0,maxi(0,int(entry.get("parts",1))-1))
			_selected_solo_attempt=entry.duplicate()
			_selected_solo_attempt["part"]=part
			return
	_selected_solo_attempt=entries[0].duplicate()
	_selected_solo_attempt["part"]=0

## The kept hard runs of `mode`, read once a visit to the list.
func hard_runs(mode: String) -> Array:
	if not _hard_runs.has(mode): _hard_runs[mode]=HardReplays.runs(mode)
	return _hard_runs[mode]

## Opens a kept hard run's chapter to watch it from `part` (HardMode.hand_over "watch").
func launch_hard_run(run: Dictionary, part: int) -> void:
	if host.mode not in [MODE_COLLECTION,MODE_SHARED_REPLAYS,MODE_SHARED_MEMORIES]: return
	var chapter_key := str(run.get("chapter_key",""))
	var scene := ChapterRegistry.solo_scene(chapter_key)
	if scene.is_empty():
		host._toast(PlayerCopy.REPLAY_OLD_VERSION)
		return
	_note_opened_from()
	var request := {"chapter_key":chapter_key,"kind":"watch","id":str(run.get("id","")),"part":part}
	if ChapterRegistry.descriptor(chapter_key).premium: await host._open_premium_chapter(scene,{},request)
	else: await host._open_chapter_preview(scene,{},request)

func _solo_part_subtitle(parts: int) -> String:
	return "%d %s · Saved offline" % [parts,"part" if parts==1 else "parts"]

func _begin_replay_split(selected: String, back_text: String="Back", back_callback: Callable=Callable()) -> Dictionary:
	# Shared full-screen Replays shell for Solo and Together. A fixed header
	# (Back + title + Solo/Together tabs) sits above one bounded scroller. On
	# wide screens it holds only the row list, beside a fixed preview card whose
	# picture shrinks to keep every action visible; on narrow screens the list
	# and the stacked preview scroll together.
	host._clear_overlay()
	var shade := ColorRect.new()
	shade.color=Color(0.025,0.10,0.10,0.9)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SafeArea.bleed(shade)
	host.overlay.add_child(shade)
	host.overlay_shade=shade
	var wide: bool=host.ui.size.x>=REPLAY_SPLIT_MIN_WIDTH
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","top","right","bottom"]:
		margin.add_theme_constant_override("margin_"+side,22)
	host.overlay.add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",12)
	margin.add_child(outer)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",14)
	var back: Button = host._back_button(back_text,back_callback if back_callback.is_valid() else (func(): home_requested.emit()),false,host.BACK_LOOK)
	back.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	back.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	header.add_child(back)
	header.add_child(host._label("Replays",34,CREAM,true))
	outer.add_child(header)
	_add_replay_library_tabs(outer,selected)
	_replay_library_header=outer
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var body := BoxContainer.new()
	body.vertical=not wide
	body.add_theme_constant_override("separation",18)
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var list_column := VBoxContainer.new()
	list_column.add_theme_constant_override("separation",10)
	list_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if wide:
		# The list fills its scroller, so an empty list's art gets the space.
		list_column.size_flags_vertical=Control.SIZE_EXPAND_FILL
		# Side by side, only the list scrolls; the preview card stays put.
		body.size_flags_vertical=Control.SIZE_EXPAND_FILL
		outer.add_child(body)
		scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		scroll.size_flags_stretch_ratio=1.15
		body.add_child(scroll)
		scroll.add_child(list_column)
	else:
		outer.add_child(scroll)
		scroll.add_child(body)
		body.add_child(list_column)
	var preview_panel := PanelContainer.new()
	preview_panel.add_theme_stylebox_override("panel",host._style(Color("12332f"),20,Color("3f6b61")))
	preview_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	# Side by side, a short window scrolls the card instead of cutting it off.
	var preview_slot: Control=preview_panel
	if wide:
		var preview_scroll := ScrollContainer.new()
		preview_scroll.name="PreviewScroll"
		preview_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		preview_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		preview_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
		ControlTheme.touch_scroll(preview_scroll)
		preview_scroll.add_child(preview_panel)
		preview_slot=preview_scroll
	body.add_child(preview_slot)
	var preview_margin := MarginContainer.new()
	for side in ["left","top","right","bottom"]:
		preview_margin.add_theme_constant_override("margin_"+side,16)
	preview_panel.add_child(preview_margin)
	var preview := VBoxContainer.new()
	preview.add_theme_constant_override("separation",10)
	preview_margin.add_child(preview)
	var available: Control = body if wide else scroll
	preview.set_meta("available_scroll",available)
	preview.set_meta("preview_panel",preview_panel)
	available.resized.connect(_fit_replay_preview.bind(preview).call_deferred)
	ControlTheme.touch_scroll(scroll)
	host._bounded_card_scroll=scroll
	host._bounded_card_stack=null
	return {"outer":outer,"scroll":scroll,"body":body,"left":list_column,"right":preview,"preview_panel":preview_slot,"wide":wide}

func _fit_replay_preview(preview: VBoxContainer) -> void:
	if not is_instance_valid(preview) or not preview.has_meta("thumbnail"): return
	var available: Control=preview.get_meta("available_scroll")
	var panel: PanelContainer=preview.get_meta("preview_panel")
	var thumbnail: Control=preview.get_meta("thumbnail")
	if not is_instance_valid(available) or not is_instance_valid(panel) or not is_instance_valid(thumbnail): return
	# Spend remaining safe height on the picture after reserving every label,
	# part selector and action. A short viewport shrinks the picture first,
	# never touch targets, and stacked layouts still scroll.
	var controls_height: float=panel.get_combined_minimum_size().y-thumbnail.custom_minimum_size.y
	thumbnail.custom_minimum_size.y=clampf(available.size.y-controls_height-2.0,96.0,220.0)

func _part_chip(label: String, selected: bool, callback: Callable) -> Button:
	var chip: Button = host._button(label,callback,false)
	chip.custom_minimum_size=Vector2(0,48)
	chip.disabled=selected
	if selected: _selected_look(chip)
	return chip

func _selected_look(button: Button) -> void:
	## The current tab or part can't be pressed again, but it should read as
	## selected rather than unavailable: the hub's lighter teal pill. Cream stays
	## reserved for the screen's primary action.
	ControlTheme.selected_tab(button)

func _replay_row_title(title: Button) -> void:
	## A row title reads as a heading that starts flush with its caption below.
	title.add_theme_font_override("font",host.title_font)
	title.add_theme_font_size_override("font_size",24)
	if _replay_title_style == null:
		_replay_title_style=host._style(Color.TRANSPARENT,10)
		_replay_title_style.content_margin_left=0
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		title.add_theme_stylebox_override(state,_replay_title_style)
	title.add_theme_color_override("font_color",CREAM)
	title.add_theme_color_override("font_focus_color",CREAM)
	for state: String in ["hover","pressed","hover_pressed"]:
		title.add_theme_color_override("font_"+state+"_color",MINT)

func _replay_row_card(thumb_key: String, title_text: String, caption_text: String, selected: bool, open: Callable, below: Control=null) -> Dictionary:
	## Shared Solo/Together replay row. The whole card is one tap target: an
	## invisible full-card button sits under the art, title and caption, which
	## let presses through, so the caption, art and padding select the row like
	## the title does. Play and delete stay their own targets on top.
	var panel := PanelContainer.new()
	panel.mouse_filter=Control.MOUSE_FILTER_PASS
	# Two shared looks; the card's inset lives in the margin below so the tap
	# target reaches every edge.
	if not _replay_card_styles.has(selected):
		var look: StyleBoxFlat = host._style(Color("27564e") if selected else Color("1b443e"),16,Color("6fb39d") if selected else Color.TRANSPARENT)
		for edge: String in ["left","top","right","bottom"]: look.set("content_margin_"+edge,0)
		_replay_card_styles[selected]=look
	panel.add_theme_stylebox_override("panel",_replay_card_styles[selected])
	var hit := Button.new()
	hit.name="RowTapTarget"
	hit.flat=true
	hit.focus_mode=Control.FOCUS_NONE
	hit.mouse_filter=Control.MOUSE_FILTER_PASS
	hit.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	if _replay_hit_style == null: _replay_hit_style=StyleBoxEmpty.new()
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]: hit.add_theme_stylebox_override(state,_replay_hit_style)
	hit.pressed.connect(open)
	panel.add_child(hit)
	var pad := MarginContainer.new()
	for side in ["left","right"]: pad.add_theme_constant_override("margin_"+side,28)
	for side in ["top","bottom"]: pad.add_theme_constant_override("margin_"+side,20)
	pad.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_child(pad)
	var rowbox := HBoxContainer.new()
	rowbox.add_theme_constant_override("separation",12)
	rowbox.mouse_filter=Control.MOUSE_FILTER_IGNORE
	pad.add_child(rowbox)
	rowbox.add_child(host._replay_preview_thumb(thumb_key,Vector2(128,72),10))
	var textcol := VBoxContainer.new()
	textcol.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	textcol.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	textcol.add_theme_constant_override("separation",0)
	textcol.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var title: Button = host._list_button(title_text,open,false)
	title.set_meta("replay_row",true)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.alignment=HORIZONTAL_ALIGNMENT_LEFT
	title.clip_text=true
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.y=48
	_replay_row_title(title)
	textcol.add_child(title)
	var caption: Label = host._paragraph(caption_text,260)
	caption.add_theme_font_size_override("font_size",17)
	if selected: caption.add_theme_color_override("font_color",MINT)
	textcol.add_child(caption)
	if below != null:
		var gap := Control.new()
		gap.custom_minimum_size.y = 6
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		textcol.add_child(gap)
		textcol.add_child(below)
	rowbox.add_child(textcol)
	return {"panel":panel,"rowbox":rowbox}

## Try counts for the list being drawn (services/turn_tries.gd), read once a draw.
var _turn_tries: RefCounted

## A part's pills: each of its turns' ([who, recording hash, spirit colour,
## the player's own]) try count, or the First try chip for a turn that took
## one, then each turn's end-of-run face; null when there is none. A turn from
## a build that kept no count shows no count.
func _tries_row(turns: Array) -> Control:
	var pills := _tries_pills(turns)
	if pills.is_empty(): return null
	var row := HFlowContainer.new()
	row.name = "TryCounts"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("h_separation",8)
	row.add_theme_constant_override("v_separation",6)
	for pill: Control in pills: row.add_child(pill)
	return row

## The pills alone, to sit in a line beside other controls.
func _tries_pills(turns: Array) -> Array[Control]:
	if _turn_tries == null: _turn_tries = TurnTries.new()
	var pills: Array[Control] = []
	for turn: Array in turns:
		var tries: int = _turn_tries.tries(str(turn[1]))
		if tries < 1: continue
		var pill := TryPill.new(16, true)
		pill.show_turn(str(turn[0]),tries)
		pills.append(pill)
	pills.append_array(_reaction_chips(turns))
	return pills

## End-of-run faces for the list being drawn (services/end_reaction_store.gd), read once a draw.
var _faces: RefCounted

## Each turn's end-of-run face as a chip, named by who sent it.
func _reaction_chips(turns: Array) -> Array[Control]:
	if _faces == null: _faces = EndReactionStore.new()
	var chips: Array[Control] = []
	for turn: Array in turns:
		var face: String = _faces.kept(str(turn[1]))
		if face.is_empty(): continue
		var who := str(turn[0])
		var own := turn.size() > 3 and bool(turn[3])
		var named := EndReactions.face_name(face)
		var accessible := PlayerCopy.END_REACTIONS_YOU_NAMED % named if own else PlayerCopy.END_REACTIONS_FRIEND_NAMED % [who, named]
		var chip := EndReactions.chip(face, str(turn[2]) if turn.size() > 2 else "peach", who, accessible)
		if chip != null: chips.append(chip)
	return chips

## A preview's "Part N / M" label with the part's turn chips beside it: the
## ones that fit, then the All turns button (TurnChipsRow), so the line never
## outgrows the card. `watch` makes a button that plays the part from a label.
func _part_line(first: Control, turns: Array, subtitle: String, watch: Callable) -> Control:
	var chips := _turn_chips(turns)
	if chips.is_empty(): return first
	return _chips_line(first, chips, turns, subtitle, watch)

func _chips_line(lead: Control, chips: Array[Control], turns: Array, subtitle: String, watch: Callable) -> Control:
	var more: Button = host._button(PlayerCopy.TURNS_ALL,_open_turns_menu.bind(turns,subtitle,watch),false)
	more.name="AllTurns"
	more.custom_minimum_size=Vector2(0,40)
	var line := TurnChipsRow.new()
	line.setup(lead,chips,more)
	return line

## Each turn's chips, in turn order: its try count, then its end-of-run face.
func _turn_chips(turns: Array) -> Array[Control]:
	var chips: Array[Control] = []
	for turn: Array in turns: chips.append_array(_tries_pills([turn]))
	return chips

## A turn's line in the All turns menu: who or which turn, and how it went.
func _turn_line_text(turn: Array) -> String:
	if _turn_tries == null: _turn_tries = TurnTries.new()
	var who := str(turn[0])
	var tries: int = _turn_tries.tries(str(turn[1]))
	var short := DisplayNames.short(who, TryPill.MAX_NAME)
	if tries == 1: return PlayerCopy.TRY_FIRST % short
	if tries > 1: return PlayerCopy.TRY_COUNT % [short, tries]
	return who

## Every turn of the part in the in-game pop-up, each row a Watch button for the
## part. Opens once; a second tap while it is up does nothing.
func _open_turns_menu(turns: Array, subtitle: String, watch: Callable) -> void:
	if is_instance_valid(host.ui.get_node_or_null("ReplayTurnsMenu")): return
	var modal := InGameModal.open(host.ui,"ReplayTurnsMenu",PlayerCopy.TURNS_ALL,subtitle)
	modal.widen(460.0)
	var scroll := ScrollContainer.new()
	scroll.name="TurnRows"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	ControlTheme.touch_scroll(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",8)
	scroll.add_child(list)
	for turn: Array in turns:
		var row: Button = watch.call(_turn_line_text(turn))
		row.custom_minimum_size.y=52
		row.clip_text=true
		list.add_child(row)
	# As tall as its rows, never taller than the safe screen leaves below the heading.
	var screen := SafeArea.rect(host.get_viewport()).size.y if SafeArea.applies() else host.get_viewport().get_visible_rect().size.y
	scroll.custom_minimum_size.y=clampf(float(turns.size())*60.0,60.0,maxf(60.0,screen-190.0))
	modal.content.add_child(scroll)
	modal.refresh_focus_order()

## A solo part's turns, all this player's: first and second, or under open
## turns every turn of the stage (OpenTurns.pair_turns), each in the colour of
## the spirit that played it.
static func _solo_turns(row: Dictionary) -> Array:
	var pair: Variant = row.get("pair")
	if not pair is Dictionary: return []
	var turns := OpenTurns.pair_turns(pair)
	# A turn kept before turns named their spirit: the stage's first slot plays first.
	var slot := _first_slot(str(row.get("chapter_key","")), str(Typed.as_dict(turns[0]).get("stage_id","")))
	var result: Array = []
	for index in range(turns.size()):
		var turn := Typed.as_dict(turns[index])
		var own := str(turn.get("player_slot",""))
		var label: String = (PlayerCopy.TRY_FIRST_TURN if index == 0 else PlayerCopy.TRY_SECOND_TURN) if turns.size() == 2 else PlayerCopy.TRY_TURN % (index + 1)
		result.append([label, str(turn.get("recording_hash","")), SLOT_COLORS.get(own if own in ["p0","p1"] else slot,"peach"), true])
		slot = "p1" if slot == "p0" else "p0"
	return result

## Each chapter's first slot by stage id, worked out once per chapter: bundled
## definitions never change while the game runs.
static var _first_slots: Dictionary = {}
## Each chapter's first slots in stage order, worked out once per chapter the same way.
static var _slots_in_order: Dictionary = {}
static func _stage_slots(chapter_key: String) -> PackedStringArray:
	if not _slots_in_order.has(chapter_key):
		var slots := PackedStringArray()
		for stage: Variant in ChapterRegistry.definition(chapter_key).get("stages",[]):
			slots.append(str(stage.get("first_player_slot","")) if stage is Dictionary else "")
		_slots_in_order[chapter_key] = slots
	return _slots_in_order[chapter_key]
static func _first_slot(chapter_key: String, stage_id: String) -> String:
	if not _first_slots.has(chapter_key):
		var slots := {}
		for stage: Variant in ChapterRegistry.definition(chapter_key).get("stages",[]):
			if stage is Dictionary: slots[str(stage.get("id",""))] = str(stage.get("first_player_slot","p0"))
		_first_slots[chapter_key] = slots
	return str(_first_slots[chapter_key].get(stage_id,"p0"))

## A shared part's turns, named by who played them: you or the friend. Only
## a part with a count to show looks up its room and chapter.
func _shared_turns(row: Dictionary) -> Array:
	var a_hash := str(row.get("a_hash","")); var b_hash := str(row.get("b_hash",""))
	# Open turns: the row names every turn's hash and spirit (SharedReplayCollection.summary).
	var played: Array = row.get("turns") if row.get("turns") is Array else []
	var hashes: Array = played.map(func(turn: Variant) -> String: return str(turn[0]) if turn is Array and turn.size() == 2 else "") if not played.is_empty() else [a_hash, b_hash]
	if _turn_tries == null: _turn_tries = TurnTries.new()
	if _faces == null: _faces = EndReactionStore.new()
	if hashes.all(func(turn_hash: String) -> bool: return _turn_tries.tries(turn_hash) < 1 and _faces.kept(turn_hash).is_empty()): return []
	var room := _current_shared_room()
	if room.get("family") != "chapter": return []
	var you_host: bool = str(room.get("host_id","")) == str(host._relay_identity().player_id)
	var friend := FriendNicknames.sentence_start(_room_partner_name(room))
	if not played.is_empty(): return _slot_owners(played, you_host, friend)
	var slots := _stage_slots(str(room.get("chapter_key","")))
	var index := int(row.get("stage_index",-1))
	if index < 0 or index >= slots.size(): return []
	return _turn_owners(slots[index], you_host, friend, a_hash, b_hash)

## Each of a stage's turns ([recording hash, spirit slot]) named by who played
## it: the host plays p0, the guest p1.
static func _slot_owners(played: Array, you_host: bool, friend: String) -> Array:
	var result: Array = []
	for turn: Variant in played:
		if not turn is Array or turn.size() != 2 or str(turn[1]) not in ["p0","p1"]: return []
		var yours := (str(turn[1]) == "p0") == you_host
		result.append([PlayerCopy.TRY_YOU if yours else friend, str(turn[0]), SLOT_COLORS[str(turn[1])], yours])
	return result

## The stage's first turn is the host's when its first slot is p0, the
## guest's when it is p1; the second turn is the other player's.
static func _turn_owners(first_slot: String, you_host: bool, friend: String, a_hash: String, b_hash: String) -> Array:
	if first_slot not in ["p0","p1"]: return []
	var you_first := (first_slot == "p0") == you_host
	var second_slot := "p1" if first_slot == "p0" else "p0"
	return [[PlayerCopy.TRY_YOU if you_first else friend, a_hash, SLOT_COLORS[first_slot], you_first], [friend if you_first else PlayerCopy.TRY_YOU, b_hash, SLOT_COLORS[second_slot], not you_first]]

func _solo_collection_row(entry: Dictionary, selected: bool, wide: bool) -> Control:
	# One saved-recording row: real chapter art, a human title, a short "N parts
	# · Saved offline" caption and a quick Play. On wide screens the title selects
	# the row for the preview card; on narrow screens it opens the part preview.
	var key := str(entry.get("key",""))
	var open := func():
		# The row may have been checked since it was drawn.
		var tapped: Dictionary=_solo_entries_by_key.get(key,entry).duplicate()
		if not wide and tapped.get("checking",false):
			host._toast(PlayerCopy.REPLAY_CANT_PLAY_NOW)
			return
		_selected_solo_attempt=tapped
		_selected_solo_attempt["part"]=0
		if wide: show_collection()
		else: _show_solo_replay_attempt()
	var card := _replay_row_card(str(entry.get("chapter_key","")),str(entry.get("title","Replay")),_solo_part_subtitle(int(entry.get("parts",1))),selected,open)
	var panel: PanelContainer=card.panel
	var rowbox: HBoxContainer=card.rowbox
	# The row is the whole attempt, so its Play plays every part.
	var play := _solo_watch_button("Play",entry,int(entry.get("parts",1))-1,false,true,true)
	play.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	rowbox.add_child(play)
	return panel

## A solo part's number is its stage's, so the parts left keep theirs when one is removed.
static func _solo_part_number(rows: Array, part: int) -> int:
	return int(rows[part].stage_index)+1 if part<rows.size() else part+1

func _fill_solo_preview(preview: VBoxContainer) -> void:
	var entry := _selected_solo_attempt
	var parts: int=int(entry.get("parts",1))
	var part: int=clampi(int(entry.get("part",0)),0,maxi(0,parts-1))
	var thumbnail: Control = host._replay_preview_thumb(str(entry.get("chapter_key","")),Vector2(0,220),16)
	preview.add_child(thumbnail)
	preview.set_meta("thumbnail",thumbnail)
	preview.add_child(_preview_title(str(entry.get("title","Replay"))))
	if entry.get("family")=="chapter" and parts>1:
		preview.add_child(host._label("Choose a part",17,MUTED))
		var chips := HFlowContainer.new()
		chips.add_theme_constant_override("h_separation",8)
		chips.add_theme_constant_override("v_separation",6)
		for index in range(parts):
			chips.add_child(_part_chip("Part %d" % _solo_part_number(entry.rows,index),index==part,func(selected_index=index): _selected_solo_attempt["part"]=selected_index; show_collection()))
		preview.add_child(chips)
		var part_rows: Array=entry.get("rows",[])
		if part<part_rows.size():
			var part_turns := _solo_turns(part_rows[part])
			var turn_chips := _turn_chips(part_turns)
			if not turn_chips.is_empty(): preview.add_child(_chips_line(host._label("Turns",17,MUTED),turn_chips,part_turns,_part_title(part_rows[part]),_solo_turn_watch.bind(entry,part)))
	else:
		var part_rows: Array=entry.get("rows",[])
		var line_turns: Array=_solo_turns(part_rows[part]) if part<part_rows.size() else []
		preview.add_child(_part_line(host._label("Part %d / %d" % [_solo_part_number(part_rows,part),RoomStages.count(ChapterRegistry.definition(str(entry.get("chapter_key",""))))],17,MUTED),line_turns,_part_title(part_rows[part]) if part<part_rows.size() else "",_solo_turn_watch.bind(entry,part)))
	preview.add_child(_solo_watch_button("Watch replay",entry,part,true))
	var secondary := HBoxContainer.new()
	secondary.add_theme_constant_override("separation",10)
	if parts>1:
		var watch_all := _solo_watch_button("Watch all parts",entry,parts-1,false,false,true)
		_squeezable(watch_all)
		secondary.add_child(watch_all)
	var export := _solo_export_button(entry)
	if export != null: secondary.add_child(export)
	secondary.add_child(_options_button(_open_solo_options,export != null))
	var rows: Array=entry.get("rows",[])
	if part<rows.size():
		var remove := _collection_delete_button(func(): _confirm_remove_solo_part(rows[part]),_part_title(rows[part]))
		remove.disabled=remove.disabled or entry.get("checking",false)
		secondary.add_child(remove)
	preview.add_child(secondary)
	_fit_replay_preview.call_deferred(preview)

## `from_first`: play every listed part from the first to the last, whatever `part` says.
func _play_solo_entry(entry: Dictionary, part: int, from_first: bool = false) -> void:
	var rows: Array=entry.get("rows",[])
	if rows.is_empty(): return
	var chosen := clampi(part,0,rows.size()-1)
	if entry.get("checking",false):
		var view: int=host.store_view_generation
		var checked := await _checked_solo_entry(entry,rows[chosen])
		if view!=host.store_view_generation: return
		if checked.is_empty():
			host._toast(PlayerCopy.REPLAY_CANT_PLAY_NOW)
			return
		entry=checked
		rows=entry.rows
		chosen=entry.part
	# A play of every part leaves the part picked on the page as it was.
	var picked := int(_selected_solo_attempt.get("part",0)) if _selected_solo_attempt.get("key")==entry.get("key") else 0
	if from_first: chosen=rows.size()-1
	_selected_solo_attempt=entry.duplicate(true)
	_selected_solo_attempt["part"]=picked if from_first else chosen
	await _launch_modern_solo_replay(rows[chosen],int(rows[0].get("stage_index",0)) if from_first else -1)

## The view whose Watch/Play tap waits for its row's check (service_solo_collection goes on with the scan).
var _solo_check_wait := -1

## `entry` once its level's recordings are checked, with `row`'s place as
## "part"; {} when the check does not list that part, or the page moved on.
func _checked_solo_entry(entry: Dictionary, row: Dictionary) -> Dictionary:
	var view: int=host.store_view_generation
	_solo_check_wait=view
	while host.is_inside_tree() and view==host.store_view_generation and solo_replays.scan_pending() and solo_replays.pending_chapters().has(entry.chapter_key):
		await host.get_tree().process_frame
	if not host.is_inside_tree() or view!=host.store_view_generation: return {}
	_solo_check_wait=-1
	for fresh: Dictionary in _solo_collection_entries():
		if fresh.key!=entry.key or fresh.checking: continue
		for index in range(fresh.rows.size()):
			if fresh.rows[index].id==row.id: return fresh.merged({"part":index})
	return {}

## A button in the All turns menu that plays the part, whatever the turn tapped.
func _solo_turn_watch(text: String, entry: Dictionary, part: int) -> Button:
	return _solo_watch_button(text,entry,part,false,true)

## The preview's title: wraps to two lines and then trims, so a long one never widens the card.
func _preview_title(text: String) -> Label:
	var title: Label = host._label(text,28,CREAM,true)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible=2
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	return title

## An action that shares its row: it takes what is left and trims its words, never pushes the row wider.
func _squeezable(button: Button) -> void:
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.clip_text=true
	button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _solo_watch_button(text: String, entry: Dictionary, part: int, primary: bool, row: bool=false, from_first: bool=false) -> Button:
	## Chapter replays open another scene, so their wait shows before it loads.
	## A row still being checked opens once its check ends, with the same wait.
	return _replay_launch_button(text,func(): await _play_solo_entry(_solo_entries_by_key.get(str(entry.get("key","")),entry),part,from_first),primary,row)

func _replay_launch_button(text: String, launch: Callable, primary: bool, row: bool=false) -> Button:
	var button: Button = host._list_button(text,launch,primary) if row else host._button(text,launch,primary)
	button.pressed.disconnect(launch)
	button.pressed.connect(_begin_replay_launch.bind(button,launch))
	button.set_meta("replay_launch",true)
	return button

func _begin_replay_launch(control: Button, launch: Callable) -> void:
	# One launch per screen: every Watch/Play control is disabled and a wait bar
	# sits under the tapped one until the replay opens or is refused.
	var view: int = host.store_view_generation
	if _replay_launch_view == view or not is_instance_valid(control) or control.disabled: return
	_replay_launch_view=view
	var paused: Array[Button]=[]
	for node: Node in host.overlay.find_children("*","Button",true,false):
		var button := node as Button
		if button.has_meta("replay_launch") and not button.disabled:
			button.disabled=true
			paused.append(button)
	var wait := ReplayLoadingBar.new()
	wait.name="ReplayLaunchWait"
	wait.reduced_motion=bool(host.saves.data.settings.get("reduced_motion",false))
	var anchor: Node=control
	while anchor.get_parent() != null and not anchor.get_parent() is VBoxContainer: anchor=anchor.get_parent()
	if anchor.get_parent() != null:
		anchor.get_parent().add_child(wait)
		anchor.get_parent().move_child(wait,anchor.get_index()+1)
	wait.update_progress({"phase":"preparing"})
	var preview := wait.get_parent() as VBoxContainer
	if preview != null and preview.has_meta("thumbnail"): _fit_replay_preview.call_deferred(preview)
	elif is_instance_valid(host._bounded_card_scroll) and host._bounded_card_scroll.is_ancestor_of(wait): host._bounded_card_scroll.ensure_control_visible.call_deferred(wait)
	# Two frame boundaries put the disabled control and the bar on screen before
	# a scene load or store check can hold this thread.
	for frame in range(2):
		if not host.is_inside_tree(): return
		await host.get_tree().process_frame
	# The chapter opens at once even while the Solo scan's verifier is checking
	# a source: chapter rules are safe on both threads. Leaving this screen
	# hands that verifier to the reaper (see release_workers), so nothing waits on it.
	if view == host.store_view_generation: await launch.call()
	# A scene change removes this node and navigation redraws the screen; only a
	# refused launch on the same screen restores its controls.
	if not host.is_inside_tree() or view != host.store_view_generation: return
	_replay_launch_view=-1
	for button: Button in paused:
		if is_instance_valid(button): button.disabled=false
	if is_instance_valid(wait): wait.queue_free()

func _open_solo_options() -> void:
	var modal := InGameModal.open(host.ui,"SoloReplayOptions","Options")
	var refresh: Button = modal.add_actions("Refresh saved replays",func():
		modal.close()
		_solo_collection_started=false
		show_collection())
	refresh.disabled=solo_replays!=null and solo_replays.scan_pending()

func cancel_solo_collection_scan() -> void:
	if solo_replays != null and solo_replays.has_method("cancel_scan") and solo_replays.scan_pending():
		_store_solo_snapshot()
		solo_replays.cancel_scan()
		_solo_collection_started=false

func service_solo_collection() -> void:
	if host.mode != MODE_COLLECTION: return
	# A Watch/Play wait owns the screen until the replay opens or is refused.
	var launching: bool=_replay_launch_view == host.store_view_generation
	if solo_replays == null or (launching and _solo_check_wait != host.store_view_generation): return
	if solo_replays.scan_pending():
		var finished: bool=not solo_replays.advance_scan()
		var progress: Dictionary=_solo_scan_progress()
		if is_instance_valid(_solo_scan_bar): _solo_scan_bar.update_progress(progress)
		if finished:
			_solo_collection_started=true
			_solo_collection_dirty=true
			_solo_collection_redraw_at=Time.get_ticks_msec()
			_store_solo_snapshot()
		elif _solo_scan_signature(progress) != _solo_collection_shown:
			_solo_collection_dirty=true
			# Each settled chapter is kept at once, so leaving early or closing
			# the app still opens the full list next time.
			_store_solo_snapshot()
	var now := Time.get_ticks_msec()
	if launching or not _solo_collection_dirty: return
	# Do not change rows under a press or drag on the list; a stuck pointer
	# state can hold them back only briefly. A press on a button always waits.
	if TouchInput.press_held(host.overlay): return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and now < _solo_collection_redraw_at+2000: return
	_refresh_solo_collection()

func _show_solo_replay_attempt() -> void:
	# From the list, or back from removing one of its parts.
	if host.mode not in [MODE_COLLECTION,MODE_CONFIRM_DELETE] or _selected_solo_attempt.is_empty() or _selected_solo_attempt.get("checking",false): return
	_leave_list()
	host.mode=MODE_SOLO_REPLAY_ATTEMPT
	_turn_tries=TurnTries.new()
	_faces=EndReactionStore.new()
	var card: VBoxContainer = host._card(740,true)
	var rows: Array=_selected_solo_attempt.get("rows",[])
	var title := str(rows[0].get("chapter_title","Your replay"))
	card.add_child(host._label(title,34,CREAM,true))
	var list: VBoxContainer = host._scroll_list(card,false)
	for row: Dictionary in rows:
		var frozen := row.duplicate(true)
		var part_index := int(row.get("stage_index",0))
		var action_row := HBoxContainer.new()
		var watch := _replay_launch_button("Part %d · %s" % [part_index+1,_part_title(row)],func(): await _launch_modern_solo_replay(frozen),true,true)
		watch.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		action_row.add_child(watch)
		action_row.add_child(_collection_delete_button(func(): _confirm_remove_solo_part(frozen),_part_title(row)))
		var tries := _tries_row(_solo_turns(row))
		if tries == null:
			list.add_child(action_row)
			continue
		# A part's pills sit tight under its button, set in a little.
		var part_box := VBoxContainer.new()
		part_box.add_theme_constant_override("separation",4)
		part_box.add_child(action_row)
		var inset := MarginContainer.new()
		inset.add_theme_constant_override("margin_left",12)
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset.add_child(tries)
		part_box.add_child(inset)
		list.add_child(part_box)
	if rows.is_empty(): list.add_child(host._paragraph(PlayerCopy.REPLAY_NOT_FOUND,600))
	var export := _solo_export_button(_selected_solo_attempt)
	if export != null: list.add_child(export)
	card.add_child(host._back_button("Back to Solo replays",show_collection,false,host.BACK_LOOK))

static func _solo_replay_context_from_rows(chapter_key: String, rows: Array, selected: Dictionary) -> Dictionary:
	# Build the replay-only playback context from the accepted prefix of a
	# discovered attempt. Pure (no scene or disk side effects) so the exact
	# bytes the preview scene later consumes can be verified end to end.
	if ChapterRegistry.descriptor(chapter_key).is_empty(): return {}
	var ordered := rows.duplicate(true)
	ordered.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return int(a.stage_index)<int(b.stage_index))
	var index := int(selected.get("stage_index",-1))
	if index<0 or index>=ordered.size() or ordered[index].get("id")!=selected.get("id"): return {}
	var accepted_pairs: Array=[]
	for row_index in range(index+1): accepted_pairs.append(ordered[row_index].pair.duplicate(true))
	return {"schema_version":1,"chapter_key":chapter_key,"selected_stage_index":index,"accepted_pairs":accepted_pairs,"visibility_key":str(selected.get("visibility_key",""))}

func _part_title(row: Dictionary) -> String:
	## Older saves name a part by its stage id; show it as words instead.
	var title := str(row.get("title","")).strip_edges()
	if title.is_empty(): return "Saved turn"
	if title == title.to_lower() and not title.contains(" "): return title.replace("-"," ").replace("_"," ").capitalize()
	return title

## `start`: the part playback starts from (>= 0), playing on to `selected`;
## otherwise `selected` alone.
func _launch_modern_solo_replay(selected: Dictionary, start: int = -1) -> void:
	if host.mode not in [MODE_COLLECTION,MODE_SOLO_REPLAY_ATTEMPT] or _selected_solo_attempt.get("family")!="chapter": return
	if _selected_solo_attempt.get("checking",false) or not selected.has("pair"):
		host._toast(PlayerCopy.REPLAY_CANT_PLAY_NOW)
		return
	var chapter_key := str(selected.get("chapter_key",""))
	var context := _solo_replay_context_from_rows(chapter_key,_selected_solo_attempt.get("playback_rows",[]),selected)
	if context.is_empty():
		host._toast(PlayerCopy.REPLAY_OLD_VERSION)
		return
	_note_opened_from()
	if start >= 0 and start <= int(context.selected_stage_index):
		context["start_stage_index"] = start
		# A removed part is not played; the parts after it still start from what it left.
		context["skipped_stage_indexes"] = _selected_solo_attempt.get("playback_rows",[]).filter(solo_replay_visibility.is_hidden).map(func(row: Dictionary) -> int: return int(row.stage_index))
	var scene: String = ChapterRegistry.solo_scene(chapter_key)
	if scene.is_empty():
		host._toast(PlayerCopy.REPLAY_OLD_VERSION)
		return
	if ChapterRegistry.descriptor(chapter_key).premium:
		await host._open_premium_chapter(scene,context)
	else:
		await host._open_chapter_preview(scene,context)

func _confirm_remove_solo_part(row: Dictionary) -> void:
	# From a part list (narrow) or the list's preview card (wide).
	if host.mode not in [MODE_COLLECTION,MODE_SOLO_REPLAY_ATTEMPT] or solo_replay_visibility.is_hidden(row): return
	var from_parts: bool=host.mode==MODE_SOLO_REPLAY_ATTEMPT
	_leave_list()
	host.mode=MODE_CONFIRM_DELETE
	var card: VBoxContainer = host._card(700)
	card.add_child(host._label("Remove this replay?",32,CREAM,true))
	card.add_child(host._paragraph(str(row.get("chapter_title","Replay"))+" · "+_part_title(row),590))
	card.add_child(host._paragraph("This will hide the replay on this device only.",590))
	card.add_child(host._button("Remove",func():
		if host.mode!=MODE_CONFIRM_DELETE or host.application_backgrounded: return
		var okay: bool=solo_replay_visibility.hide(row)
		show_collection("Replay removed" if okay else solo_replay_visibility.last_error),false))
	# Cancel and Android Back return to where the icon was.
	host._retry_cancel = func():
		if host.mode!=MODE_CONFIRM_DELETE: return
		if from_parts: _show_solo_replay_attempt()
		else: show_collection()
	card.add_child(host._back_button("Cancel",host._retry_cancel,false))

func _collection_delete_button(callback: Callable, title: String) -> Button:
	var remove: Button = host._list_button("",callback,false)
	remove.icon=preload("res://assets/ui/social/trash.svg")
	remove.expand_icon=true
	remove.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	remove.custom_minimum_size=Vector2(48,48)
	remove.add_theme_constant_override("icon_max_width",22)
	host._fit_icon_button(remove)
	ControlTheme.danger(remove,remove.icon)
	remove.tooltip_text="Delete replay: "+title
	remove.accessibility_name=remove.tooltip_text
	remove.disabled=host.saves.read_only or host.application_backgrounded
	return remove

func show_shared_replays(wanted: String = "") -> void:
	_shared_wanted_room = wanted
	# The Together tab opens straight into the parts/preview screen for the most
	# recent room (or the one last viewed this session). "Choose another room"
	# switches rooms from inside that view, so there is no separate room-list
	# entry point. The empty, loading, offline and unsupported states still show
	# here, and Back leaves to Home like Solo's Back.
	if host.mode not in [MODE_SHARED_REPLAYS,MODE_SHARED_MEMORIES]: _hard_runs={}
	host.mode=MODE_SHARED_REPLAYS
	if not host._relay_identity().ready:
		var now := Time.get_ticks_msec()
		if host.identity_loading and (_shared_identity_wait_until < 0 or now < _shared_identity_wait_until):
			# The saved account is still being read after a cold start.
			if _shared_identity_wait_until < 0: _shared_identity_wait_until=now+SHARED_IDENTITY_WAIT_MS
			var shell := _begin_replay_split("together","Back",func(): home_requested.emit())
			var left: VBoxContainer=shell.left
			left.add_child(host._label("Together",24,MINT,true))
			left.add_child(host._paragraph(PlayerCopy.MAIN_529CFAE68DF1,630))
			_shared_replay_loading_bar=ReplayLoadingBar.new()
			_shared_replay_loading_bar.reduced_motion=bool(host.saves.data.settings.get("reduced_motion",false))
			_add_replay_wait_bar(left,_shared_replay_loading_bar,shell.wide)
			_shared_replay_loading_bar.update_progress({})
			var account: Button = host._button("Account & recovery",func(): account_requested.emit(),false)
			account.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
			left.add_child(account)
			shell.preview_panel.visible=false
			return
		_shared_identity_wait_until=-1
		var held: VBoxContainer = host._card(700)
		held.add_child(host._label("Your shared replays",34,CREAM,true))
		held.add_child(host._paragraph(PlayerCopy.MAIN_1E12325B0B49,600))
		held.add_child(host._button("Account & recovery",func(): account_requested.emit()))
		held.add_child(host._back_button("Back",func(): home_requested.emit(),false,host.BACK_LOOK))
		return
	_shared_identity_wait_until=-1
	if host.shared_replays==null: host.shared_replays=SharedReplays.new(host.api,host._relay_identity)
	host._wire_shared_history()
	host.shared_replays.configure_context_factory(host._room_context_factory())
	# Queue the local check before the only draw, so the first frame already
	# carries its loading bar rather than an empty state.
	host.shared_replays.begin_local_load(shared_replay_room)
	_open_default_shared_room()

## Rooms whose local verification still retains at least one saved replay and
## that the player is allowed to open here. The picker also offers the room on
## screen and finished rooms a refresh found that this phone holds nothing of.
func _listed_shared_rooms(picker: bool = false) -> Array:
	if host.shared_replays == null: return []
	var rooms: Array = host.shared_replays.rooms().filter(func(room: Dictionary) -> bool:
		var key: String = SharedReplays._room_key(room)
		return not host.shared_replays.memories(key,true).is_empty() or (picker and (key == shared_replay_room or host.shared_replays.elsewhere(key)))).filter(_replay_room_allowed)
	# Newest first; rooms this phone has no time for keep their order after them.
	var order: Array = []
	for index in range(rooms.size()): order.append([host.shared_replays.updated_at(rooms[index]),index])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	return order.map(func(item: Array) -> Dictionary: return rooms[item[1]])

func _default_shared_replay_key() -> String:
	# Prefer the room viewed earlier this session; otherwise the newest saved
	# room, then one a refresh found. Returns "" when nothing can be shown yet
	# (still loading or empty).
	var rooms := _listed_shared_rooms()
	if rooms.is_empty(): rooms = host.shared_replays.rooms().filter(func(room: Dictionary) -> bool: return host.shared_replays.elsewhere(SharedReplays._room_key(room))).filter(_replay_room_allowed)
	if rooms.is_empty(): return ""
	for room: Dictionary in rooms:
		if SharedReplays._room_key(room) == shared_replay_room: return shared_replay_room
	return SharedReplays._room_key(rooms[0])

func _open_default_shared_room() -> void:
	if not _shared_wanted_room.is_empty():
		_open_wanted_shared_room()
		return
	var key := _default_shared_replay_key()
	if key.is_empty():
		_draw_shared_replay_empty()
		return
	show_shared_replay_room(key)

func service_shared_replays() -> void:
	if _shared_identity_wait_until >= 0:
		if host.mode != MODE_SHARED_REPLAYS: _shared_identity_wait_until=-1
		elif not host.identity_loading or Time.get_ticks_msec() >= _shared_identity_wait_until:
			show_shared_replays(_shared_wanted_room)
			return
	if host.shared_replays == null or host.mode not in [MODE_SHARED_REPLAYS, MODE_SHARED_MEMORIES] or not host.shared_replays.local_loading(): return
	# A step can redraw the page; it waits for a tap in progress to finish.
	if TouchInput.press_held(host.overlay): return
	if not host.shared_replays.advance_local_load():
		if is_instance_valid(_shared_replay_loading_bar): _shared_replay_loading_bar.update_progress(host.shared_replays.local_progress())
		return
	# Every open checks each saved room again; one that lists what is already
	# shown no longer rebuilds the whole page. The last one always redraws.
	var changed: bool = host.shared_replays.local_load_changed() or not host.shared_replays.local_loading()
	if not changed and is_instance_valid(_shared_replay_loading_bar): _shared_replay_loading_bar.update_progress(host.shared_replays.local_progress())
	if host.mode == MODE_SHARED_REPLAYS:
		if changed: _open_default_shared_room()
	else:
		if changed: _draw_shared_replay_memories(host.shared_replays.listed(shared_replay_room))
		_check_shared_room_parts(shared_replay_room)
		_fetch_missing_shared_photos(shared_replay_room)

func _add_shared_replay_loading_bar(card: VBoxContainer, without_preview: bool = false) -> void:
	_shared_replay_loading_bar=null
	if not host.shared_replays.local_loading(): return
	_shared_replay_loading_bar=ReplayLoadingBar.new()
	_shared_replay_loading_bar.reduced_motion=bool(host.saves.data.settings.get("reduced_motion",false))
	_add_replay_wait_bar(card,_shared_replay_loading_bar,without_preview)
	_shared_replay_loading_bar.update_progress(host.shared_replays.local_progress())

## Chapter rooms. Replays this phone kept from the withdrawn Story feature show
## like any chapter's; requests for that room are refused by the server and held
## by the room context.
func _replay_room_allowed(room: Dictionary) -> bool:
	return room.get("family") == "chapter" and host._relay_identity().ready

func _replay_key_allowed(key: String) -> bool:
	if host.shared_replays == null: return false
	for room: Dictionary in host.shared_replays.rooms():
		if SharedReplays._room_key(room) == key: return _replay_room_allowed(room)
	return false

func _current_shared_room() -> Dictionary:
	if host.shared_replays == null: return {}
	for room: Dictionary in host.shared_replays.rooms():
		if SharedReplays._room_key(room) == shared_replay_room: return room
	return {}

## One line that tells shared rooms apart: the chapter (when asked), the friend
## and when the room last changed, in local time.
func _shared_room_line(room: Dictionary, with_title: bool) -> String:
	var parts: Array[String] = []
	if with_title: parts.append(str(room.get("title","Shared room")))
	var partner := _room_partner_name(room)
	if not partner.is_empty(): parts.append("With "+partner)
	var when := WhenLabel.text(host.shared_replays.updated_at(room)) if host.shared_replays != null and not room.is_empty() else ""
	if not when.is_empty(): parts.append(when)
	return " · ".join(parts)

## Whether the room's other member has an overview to open (profiles on, a room of two).
func _partner_overview_ready(room: Dictionary) -> bool:
	var friends: Variant = host.get("friends_flow")
	return friends != null and not room.is_empty() and not friends.room_partner_ref(str(room.get("room_id","")),str(room.get("host_id","")),str(room.get("guest_id",""))).is_empty()

## The friend in a shared room, by the nickname this player gave them, or
## "a friend". Never a raw id.
func _room_partner_name(room: Dictionary) -> String:
	if room.is_empty(): return ""
	# A public duel's room names its partner by the duel (services/room_partner_names.gd).
	var public := RoomPartnerNames.public_partner(str(room.get("room_id", "")), func(friend: String) -> String: return str(host._friend_display_name(friend)))
	if not public.is_empty(): return public
	var shown := _room_partner_nickname(room)
	return shown if not shown.is_empty() else FriendNicknames.FALLBACK

## The other player in a shared room as the one resolver names them
## (Main._friend_display_name: nickname, then their chosen name), or "".
func _room_partner_nickname(room: Dictionary) -> String:
	var owner := str(host._relay_identity().player_id)
	var friend := str(room.get("guest_id","")) if str(room.get("host_id",""))==owner else str(room.get("host_id",""))
	if friend.is_empty() or friend == "<null>": return ""
	if replay_partner_label.is_valid():
		var resolved := str(replay_partner_label.call(friend))
		if not resolved.is_empty(): return resolved
	var shown := str(host._friend_display_name(friend))
	return "" if shown == FriendNicknames.FALLBACK else shown

## settled is false while a refresh is starting: the list may not be empty.
func _draw_shared_replay_empty(message: String="", settled: bool=true) -> void:
	# Shown only when there is no room to open yet: still loading, nothing saved,
	# or offline. Keeps the Together shell, loading bar, offline/error text and a
	# refresh, with Back leaving to Home like Solo's Back.
	var shell := _begin_replay_split("together","Back",func(): home_requested.emit())
	host.mode=MODE_SHARED_REPLAYS
	var left: VBoxContainer=shell.left
	left.add_child(host._label("Together",24,MINT,true))
	left.add_child(host._paragraph(PlayerCopy.MAIN_529CFAE68DF1,630))
	_add_shared_replay_loading_bar(left,shell.wide)
	var status: String=message
	for line: String in [host.shared_replays.last_error,host.shared_replays.local_error()]:
		if status.is_empty(): status=line
	var refresh: Button = host._button("Refresh shared rooms",func(): _shared_refresh_tap(_refresh_shared_replay_rooms),false)
	refresh.disabled=host.shared_replays.busy()
	if host.shared_replays.local_loading():
		if not status.is_empty(): left.add_child(host._paragraph(status,630))
		left.add_child(refresh)
	elif not settled or host.shared_replays.busy() or not _shared_wanted_room.is_empty():
		# Checking or saving: the art stays, with that status as its line rather
		# than "nothing saved", which may not be true yet.
		ControlTheme.empty_state(left,"replays_together","",status if not status.is_empty() else PlayerCopy.MAIN_2CEDB8F94036,refresh,shell.wide)
	else:
		if not status.is_empty(): left.add_child(host._paragraph(status,630))
		ControlTheme.empty_state(left,"replays_together",PlayerCopy.EMPTY_TOGETHER_TITLE,PlayerCopy.EMPTY_TOGETHER_TEXT,refresh,shell.wide)
	HardReplays.add_section(self,left,hard_runs(HardMode.TOGETHER))
	shell.preview_panel.visible=false

## The Refresh buttons of the Together pages share one manual gap (services/refresh_schedule.gd).
var _shared_refresh_gap := RefreshClock.ManualGap.new()

func _shared_refresh_gap_open() -> bool:
	if _shared_refresh_gap.wait_ms(Time.get_ticks_msec()) > 0:
		OfflineHold.say_reason(PlayerCopy.REFUSED_REFRESH_WAIT, host._toast)
		return false
	return true

func _shared_refresh_tap(read: Callable) -> void:
	if _shared_refresh_gap_open(): await read.call()

func _refresh_shared_replay_rooms() -> void:
	# Replays already on this phone stay; new downloads wait for the update.
	if host._update_gate_active():
		host._toast(UpdateGate.notice(str(host.app_status.result.get("min_version",""))))
		return
	if host.shared_replays==null or host.shared_replays.busy() or not host._relay_identity().ready: return
	if host.mode==MODE_SHARED_REPLAYS: _draw_shared_replay_empty(PlayerCopy.MAIN_2CEDB8F94036,false)
	var view: int = host.store_view_generation
	var owner: Dictionary = host._relay_identity()
	var okay: bool=await host.shared_replays.refresh_rooms()
	_shared_refresh_gap.done(Time.get_ticks_msec())
	if host.mode not in [MODE_SHARED_REPLAYS,MODE_SHARED_MEMORIES] or view!=host.store_view_generation or owner!=host._relay_identity(): return
	if _default_shared_replay_key().is_empty():
		_draw_shared_replay_empty(PlayerCopy.MAIN_A931AA250D92 if okay else host.shared_replays.last_error)
		return
	_open_default_shared_room()

func show_shared_replay_room(key: String) -> void:
	if host.shared_replays==null or not host._relay_identity().ready or not _replay_key_allowed(key): return
	if key!=shared_replay_room: _shared_preview_id=""
	shared_replay_room=key
	# A room saved since the last check is read now; while rooms are checked, only what is.
	if not host.shared_replays.local_loading(): host.shared_replays.memories(key)
	_draw_shared_replay_memories(host.shared_replays.listed(key))
	_check_shared_room_parts(key)
	_fetch_missing_shared_photos(key)

func open_shared_replay_room(room_id: String) -> void:
	# Public entry for the room hub: open the Together library on one room.
	# While this phone is still checking its saved rooms the loading view
	# stays up; a room it does not hold yet is saved from the server first.
	# It never shows a different room in its place.
	show_shared_replays("chapter:" + room_id if not room_id.is_empty() else "")

func _open_wanted_shared_room() -> void:
	var key := _shared_wanted_room
	var room_id := key.substr(8)
	if not key.begins_with("chapter:") or not _replay_room_allowed({"family": "chapter", "room_id": room_id}):
		_shared_wanted_room = ""
		_open_default_shared_room()
		return
	# A finished room this phone holds whole opens at once; one it holds only
	# part of (the friend finished it) is saved whole first.
	if not _shared_replay_key_for_room(room_id).is_empty() and not host.shared_replays.local_sequence(key).is_empty():
		_shared_wanted_room = ""
		show_shared_replay_room(key)
		# Room history: the friend's phone may have asked for an attempt this phone keeps.
		if RoomsApi.history_supported: save_finished_replay(room_id)
		return
	if host.shared_replays.local_loading():
		_draw_shared_replay_empty()
		return
	_draw_shared_replay_empty("Saving replays…")
	# A save already running (leaving that room's play) opens it when done.
	save_finished_replay(room_id)

## A finished room's save ended: show it when a Watch replay tap is waiting.
func _finished_replay_saved(room_id: String, saved: bool) -> void:
	var key := "chapter:" + room_id
	if _shared_wanted_room != key or host.mode not in [MODE_SHARED_REPLAYS,MODE_SHARED_MEMORIES] or not host._relay_identity().ready: return
	if host.shared_replays != null and not _shared_replay_key_for_room(room_id).is_empty():
		_shared_wanted_room = ""
		show_shared_replay_room(key)
	elif not saved and replay_saves.is_empty():
		_shared_wanted_room = ""
		_draw_shared_replay_empty("Could not save replays")

func _shared_replay_key_for_room(room_id: String) -> String:
	if host.shared_replays==null or room_id.is_empty(): return ""
	for room: Dictionary in host.shared_replays.rooms():
		if str(room.get("room_id",""))!=room_id: continue
		var key: String=SharedReplays._room_key(room)
		if not host.shared_replays.memories(key,true).is_empty() and _replay_room_allowed(room): return key
	return ""

func _draw_shared_replay_memories(rows: Array, message: String="") -> void:
	if not _replay_key_allowed(shared_replay_room): return
	# A redraw of the same room (a checked room arriving) keeps the scroll offset.
	var kept_scroll := _list_scroll(shared_replay_room,host.mode == MODE_SHARED_MEMORIES and _shared_drawn_room == shared_replay_room)
	_shared_drawn_room=shared_replay_room
	_turn_tries=TurnTries.new()
	_faces=EndReactionStore.new()
	var back_text := "Back"
	var back_callback: Callable = func(): home_requested.emit()
	var shell := _begin_replay_split("together",back_text,back_callback)
	host.mode=MODE_SHARED_MEMORIES
	var wide: bool=shell.wide
	var left: VBoxContainer=shell.left
	var room := _current_shared_room()
	left.add_child(host._label(str(room.get("title",PlayerCopy.MAIN_C8F7A8FDC485)) if not room.is_empty() else PlayerCopy.MAIN_C8F7A8FDC485,24,CREAM,true))
	var about := _shared_room_line(room, false)
	if not about.is_empty():
		var about_label: Label = host._label(about,17,MUTED)
		var partner_ref := _partner_overview_ready(room)
		# The partner's name opens their overview through the shared path (friends_flow.gd show_room_partner).
		left.add_child(ProfileTap.over(about_label,"ReplayPartner",func() -> void: host.friends_flow.show_room_partner(self,str(room.get("room_id","")),str(room.get("host_id","")),str(room.get("guest_id","")))) if partner_ref else about_label)
	_add_shared_room_selector(left)
	_add_shared_replay_loading_bar(left,wide and rows.is_empty())
	_select_shared_memory(rows)
	for index in range(rows.size()):
		var row: Dictionary=rows[index].duplicate(true)
		var selected: bool=wide and str(row.get("id",""))==_shared_preview_id
		left.add_child(_shared_memory_row(row,_shared_part(row,index),selected,wide))
	if rows.is_empty() and not host.shared_replays.local_loading(): left.add_child(host._paragraph(PlayerCopy.MAIN_DE8FFD26387B,640))
	if not message.is_empty(): left.add_child(host._paragraph(message,650))
	elif not host.shared_replays.last_error.is_empty(): left.add_child(host._paragraph(host.shared_replays.last_error,650))
	# The selection hint only makes sense once there is a stage to select.
	if not rows.is_empty(): left.add_child(host._paragraph(PlayerCopy.MAIN_4CACA12BCD58,650))
	HardReplays.add_section(self,left,hard_runs(HardMode.TOGETHER))
	var has_preview: bool=wide and not rows.is_empty() and not _shared_preview_id.is_empty()
	if not has_preview:
		var options: Button = host._button("Options",_open_shared_options,false)
		options.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		left.add_child(options)
	if has_preview:
		_fill_shared_preview(shell.right,rows)
	else:
		shell.preview_panel.visible=false
	if kept_scroll>0: _restore_replay_scroll.call_deferred(shell.scroll,kept_scroll)

func _add_shared_room_selector(left: VBoxContainer) -> void:
	# "Choose another room" lists every shared room by chapter title and
	# partner, so switching stays on this view.
	var rooms: Array=_listed_shared_rooms(true)
	if rooms.size()<=1: return
	var option := OptionButton.new()
	# A selector is a secondary control; Watch replay stays the one cream action.
	ControlTheme.secondary(option)
	for state: String in ["hover","pressed","hover_pressed"]:
		option.add_theme_stylebox_override(state,ControlTheme.padded(ControlTheme.rounded(Color("2b5550"),14,Color("54766a"))))
		option.add_theme_color_override("font_"+state+"_color",CREAM)
	option.custom_minimum_size.y=48
	option.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	option.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var current := 0
	for i in range(rooms.size()):
		var room: Dictionary=rooms[i]
		var key: String=SharedReplays._room_key(room)
		option.add_item(_shared_room_line(room, true))
		option.set_item_metadata(i,key)
		if key==shared_replay_room: current=i
	option.select(current)
	option.item_selected.connect(func(index: int):
		var key := str(option.get_item_metadata(index))
		if not key.is_empty() and key!=shared_replay_room: show_shared_replay_room(key))
	left.add_child(option)

func _shared_room_thumb_key() -> String:
	var room := _current_shared_room()
	return str(room.get("chapter_key","")) if not room.is_empty() else ""

func _select_shared_memory(rows: Array) -> void:
	if rows.is_empty():
		_shared_preview_id=""
		return
	for row: Dictionary in rows:
		if str(row.get("id",""))==_shared_preview_id: return
	_shared_preview_id=str(rows[0].get("id",""))

func _shared_memory_row(row: Dictionary, part: int, selected: bool, wide: bool) -> Control:
	var key := shared_replay_room
	var open := func():
		if wide:
			# A tap anywhere selects the part; one not saved yet starts saving.
			_shared_preview_id=str(row.get("id",""))
			_draw_shared_replay_memories(host.shared_replays.listed(key))
			if not row.get("cached",false): _save_shared_memory(key,row)
		else:
			_open_shared_memory(key,row)
	var card := _replay_row_card(_shared_room_thumb_key(),str(row.get("title","Replay")),"Part %d · %s" % [part,"Saved offline" if row.get("cached",false) else "Download replay"],selected,open,_tries_row(_shared_turns(row)))
	var panel: PanelContainer=card.panel
	var rowbox: HBoxContainer=card.rowbox
	var play := _shared_watch_button("Play",key,row,false,true)
	play.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	rowbox.add_child(play)
	if not wide and row.get("cached",false):
		var remove := _collection_delete_button(func(): _confirm_delete_shared_memory(key,row),str(row.get("title","")))
		remove.disabled=not _can_delete_shared_memory(key)
		rowbox.add_child(remove)
	return panel

## A shared chapter memory's part is its stage; a row without one keeps its
## place in the list.
static func _shared_part(row: Dictionary, index: int) -> int:
	return int(row.stage_index) + 1 if row.has("stage_index") else index + 1

## Parts in the current shared room's chapter, or the rows listed when it has none.
func _shared_part_count(rows: Array) -> int:
	var room := _current_shared_room()
	var stages := RoomStages.count(ChapterRegistry.definition(str(room.get("chapter_key","")))) if not room.is_empty() else 0
	return stages if stages > 0 else rows.size()

func _fill_shared_preview(preview: VBoxContainer, rows: Array) -> void:
	var key := shared_replay_room
	var part := 0
	var current: Dictionary={}
	for index in range(rows.size()):
		if str(rows[index].get("id",""))==_shared_preview_id:
			current=rows[index].duplicate(true)
			part=index
			break
	if current.is_empty(): return
	var thumbnail: Control = host._replay_preview_thumb(_shared_room_thumb_key(),Vector2(0,220),16)
	preview.add_child(thumbnail)
	preview.set_meta("thumbnail",thumbnail)
	preview.add_child(_preview_title(str(current.get("title","Replay"))))
	preview.add_child(_part_line(host._label("Part %d / %d" % [_shared_part(current,part),_shared_part_count(rows)],17,MUTED),_shared_turns(current),str(current.get("title","")),_shared_turn_watch.bind(key,current)))
	preview.add_child(_shared_watch_button("Watch replay",key,current,true))
	var secondary := HBoxContainer.new()
	secondary.add_theme_constant_override("separation",10)
	var sequence: Array=host.shared_replays.local_sequence(key)
	if not sequence.is_empty():
		var watch_all: Button = host._button("Watch all parts",func(): _play_shared_entries(sequence),false)
		_squeezable(watch_all)
		secondary.add_child(watch_all)
	var export := _shared_export_button(_current_shared_room(),current)
	if export != null: secondary.add_child(export)
	secondary.add_child(_options_button(_open_shared_options,export != null))
	if current.get("cached",false):
		var remove := _collection_delete_button(func(): _confirm_delete_shared_memory(key,current),str(current.get("title","")))
		remove.disabled=not _can_delete_shared_memory(key)
		secondary.add_child(remove)
	preview.add_child(secondary)
	_fit_replay_preview.call_deferred(preview)

## A button in the All turns menu that plays the part, whatever the turn tapped.
func _shared_turn_watch(text: String, key: String, row: Dictionary) -> Button:
	return _shared_watch_button(text,key,row,false,true)

func _shared_watch_button(text: String, key: String, row: Dictionary, primary: bool, list_row: bool=false) -> Button:
	## A saved replay opens its viewer, with its own loading bar, at once; one
	## that must be downloaded first shows the launch wait while it arrives.
	var launch := func(): await _open_shared_memory(key,row)
	if not row.get("cached",false): return _replay_launch_button(text,launch,primary,list_row)
	return host._list_button(text,launch,primary) if list_row else host._button(text,launch,primary)

## Export this run: the whole attempt as one file (services/run_export.gd),
## offered to the share sheet. Shown beside Watch all parts for the owner only.
## `bytes` reads the file when tapped, so drawing the row reads nothing.
func _export_button(bytes: Callable, file_name: String) -> Button:
	var button: Button = host._button(PlayerCopy.EXPORT_RUN,Callable(),false)
	button.name="ExportRun"
	button.icon=SHARE_ICON
	button.add_theme_constant_override("icon_max_width",24)
	for state: String in ["normal","focus"]: button.add_theme_color_override("icon_%s_color" % state,CREAM)
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.set_meta("export_file_name",file_name)
	button.pressed.connect(_export_run.bind(button,bytes,file_name))
	ControlTheme.center_icon_label(button)
	return button

## A solo chapter attempt's export, every part (removed ones too) in stage
## order; null unless the owner may export and the attempt is checked.
func _solo_export_button(entry: Dictionary) -> Button:
	if entry.get("family")!="chapter" or entry.get("checking",false) or not run_export_allowed.call(): return null
	var chapter_key := str(entry.get("chapter_key",""))
	var rows: Array=entry.get("playback_rows",entry.get("rows",[])).duplicate()
	return _export_button(func() -> PackedByteArray: return RunExport.solo_blob(chapter_key,rows),RunExport.file_name(chapter_key,int(entry.get("attempt",1))))

## A Together chapter attempt's export: the room attempt this phone keeps for
## the selected part's branch, byte for byte. null unless the owner may export.
func _shared_export_button(room: Dictionary, row: Dictionary) -> Button:
	if room.get("family")!="chapter" or not run_export_allowed.call(): return null
	var found := RegEx.create_from_string("^p([0-9]{1,2})-[0-9]$").search(str(row.get("id","")))
	if found == null: return null
	var room_id := str(room.get("room_id",""))
	var position := int(found.get_string(1))
	return _export_button(func() -> PackedByteArray: return _kept_attempt(room_id,position),RunExport.file_name(str(room.get("chapter_key","")),position+1))

func _kept_attempt(room_id: String, position: int) -> PackedByteArray:
	host.ensure_relay_session()
	return host.relay_session.history_attempt(room_id,position) if host.relay_session != null else PackedByteArray()

## One share sheet per tap: a second tap while it opens does nothing, and a run
## with no file (or no sheet on this device) says so instead.
func _export_run(button: Button, bytes: Callable, file_name: String) -> void:
	var now := Time.get_ticks_msec()
	if now<_export_settle_until or host.application_backgrounded: return
	_export_settle_until=now+EXPORT_SETTLE_MS
	var file: PackedByteArray=bytes.call()
	if file.is_empty() or share_file.call(file,file_name) != true:
		_export_settle_until=0
		host._toast(PlayerCopy.EXPORT_RUN_FAILED)
		return
	button.disabled=true
	host.get_tree().create_timer(EXPORT_SETTLE_MS/1000.0).timeout.connect(_export_settled.bind(button))

func _export_settled(button: Variant) -> void:
	if is_instance_valid(button): button.disabled=false

## The preview's Options control. Beside Export this run it is the "…" icon,
## as drawn, so the row keeps its width; otherwise its label as before.
func _options_button(callback: Callable, compact: bool) -> Button:
	var options: Button = host._button("Options",callback,false)
	if not compact:
		options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		return options
	options.text=""
	options.icon=OPTIONS_ICON
	options.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	options.add_theme_constant_override("icon_max_width",24)
	options.custom_minimum_size=Vector2(64,54)
	host._fit_icon_button(options)
	options.tooltip_text="Options"
	options.accessibility_name="Options"
	return options

func _open_shared_options() -> void:
	if host.shared_replays==null: return
	var modal := InGameModal.open(host.ui,"SharedReplayOptions","Options")
	var busy: bool=host.shared_replays.busy() or _shared_photo_sync or _shared_archive_sync
	var refresh: Button = host._button("Refresh memories",func(): if not _shared_refresh_gap_open(): return; modal.close(); _refresh_shared_replay_memories(),false)
	refresh.disabled=busy
	modal.content.add_child(refresh)
	# Keep server room discovery reachable now that Together opens straight
	# into a room instead of a list; it refreshes the "Choose another room"
	# set and stays on the current room when it is still present.
	var rooms: Button = host._button("Find more rooms",func(): if not _shared_refresh_gap_open(): return; modal.close(); _refresh_shared_replay_rooms(),false)
	rooms.disabled=busy
	modal.content.add_child(rooms)
	var photos: Button = null
	if PlayerCopy.photos_shown:
		photos = host._button("Sync photos",func(): modal.close(); _sync_shared_photos(),false)
		photos.disabled=busy or host.shared_replays.local_entries(shared_replay_room).is_empty()
		modal.content.add_child(photos)
	if shared_replay_room.begins_with("chapter:"):
		var offline: Button = host._button("Save all replays offline",func(): modal.close(); _sync_shared_archive(),false)
		offline.disabled=busy or (host.relay_session!=null and host.relay_session.busy())
		modal.content.add_child(offline)
		OfflineHold.hold(offline)
	# Each asks the server: greyed while offline (presentation/offline_hold.gd).
	for button: Button in [refresh, rooms, photos]:
		if button != null: OfflineHold.hold(button)

func _add_replay_library_tabs(parent: VBoxContainer, selected: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	var solo: Button = host._button("Solo",show_collection,false)
	var together: Button = host._button("Together",show_shared_replays,false)
	solo.disabled=selected=="solo"
	together.disabled=selected=="together"
	_selected_look(solo if selected=="solo" else together)
	ControlTheme.plain_tab(together if selected=="solo" else solo)
	row.add_child(solo)
	row.add_child(together)
	parent.add_child(row)

func _can_delete_shared_memory(key: String) -> bool:
	return host.shared_replays != null and not host.shared_replays.busy() and not _shared_photo_sync and not _shared_archive_sync and (host.relay_session == null or not host.relay_session.busy()) and not host.application_backgrounded and host._relay_identity().ready and key == shared_replay_room and _replay_key_allowed(key)

func _confirm_delete_shared_memory(key: String, row: Dictionary) -> void:
	if host.mode != MODE_SHARED_MEMORIES or not row.get("cached",false): return
	if not _can_delete_shared_memory(key):
		host._toast(PlayerCopy.REFUSED_UNAVAILABLE)
		return
	var expected: Dictionary = {}
	for entry: Dictionary in host.shared_replays.local_entries(key):
		if SharedReplays.summary(entry) == row:
			expected=entry
			break
	if expected.is_empty(): return
	var owner: Dictionary = host._relay_identity()
	_leave_list()
	host.mode=MODE_CONFIRM_DELETE
	var card: VBoxContainer = host._card(700)
	card.add_child(host._label("Delete replay?",32,CREAM,true))
	card.add_child(host._paragraph(str(row.title),590))
	card.add_child(host._paragraph(PlayerCopy.photo_words(PlayerCopy.SHARED_REPLAY_DELETE_CONFIRM, PlayerCopy.SHARED_REPLAY_DELETE_CONFIRM_NO_PHOTOS),590))
	var card_reference: WeakRef = weakref(card)
	var current := func() -> bool:
		var current_card: Variant = card_reference.get_ref()
		return is_instance_valid(current_card) and current_card.is_inside_tree() and host.mode == MODE_CONFIRM_DELETE
	card.add_child(host._button("Delete",func():
		if not current.call() or owner != host._relay_identity(): return
		if not _can_delete_shared_memory(key):
			host._toast(PlayerCopy.REFUSED_UNAVAILABLE)
			return
		var removed: bool = host.shared_replays.remove_memory(key,str(row.id),expected)
		_draw_shared_replay_memories(host.shared_replays.listed(key),"Replay deleted" if removed else host.shared_replays.last_error),false,host.DELETE_LOOK))
	host._retry_cancel = func():
		if not current.call(): return
		if owner == host._relay_identity() and host._relay_identity().ready and _replay_key_allowed(key): show_shared_replay_room(key)
		else: show_shared_replays()
	card.add_child(host._button("Cancel",host._retry_cancel))

## Opening a chapter room asks the server once a session for parts this phone
## has not saved, so a room the friend finished elsewhere lists every part.
func _check_shared_room_parts(key: String) -> void:
	if host._update_gate_active(): return
	if _shared_parts_checked.has(key) or not key.begins_with("chapter:") or host.shared_replays == null or host.shared_replays.local_loading() or key != shared_replay_room: return
	if not host.shared_replays.local_sequence(key).is_empty(): return
	# The replay collection may be saving a part for this room: wait for it
	# briefly rather than skip the check until the player refreshes by hand.
	_shared_parts_checked[key] = false
	if await _shared_replays_idle(key) and await _refresh_shared_replay_memories(): _shared_parts_checked[key] = true
	else: _shared_parts_checked.erase(key)

## Waits, at most 10 s, for the collection to end what it is doing (checking the
## saved rooms, saving a part). False when it did not or the room was left.
func _shared_replays_idle(key: String) -> bool:
	var here := func() -> bool: return host.is_inside_tree() and key == shared_replay_room and host.mode == MODE_SHARED_MEMORIES
	var deadline := Time.get_ticks_msec() + 10000
	while here.call() and host.shared_replays.busy() and Time.get_ticks_msec() < deadline: await host.get_tree().create_timer(0.1).timeout
	return here.call() and not host.shared_replays.busy()

## True when the server answered; a check that failed is made again on the next visit.
func _refresh_shared_replay_memories() -> bool:
	if host._update_gate_active(): return false
	if host.shared_replays==null or host.shared_replays.busy() or not host._relay_identity().ready or not _replay_key_allowed(shared_replay_room): return false
	var context := _shared_room_context()
	var key: String = context.key
	# A finger on the page lifts first; then the checks above hold again or nothing starts.
	if not await TouchInput.redraw_when_released(host.overlay,func() -> bool: return _shared_room_current(context) and not host.shared_replays.busy(),
		func() -> void: _draw_shared_room_status(context,host.shared_replays.listed(key),"Checking completed stages…")): return false
	await host.shared_replays.refresh_memories(key)
	var answered: bool = host.shared_replays.last_error.is_empty()
	_shared_refresh_gap.done(Time.get_ticks_msec())
	if _shared_room_current(context): await _redraw_shared_room(context)
	return answered

## The Together page as one task found it, captured once as
## _friends_route_context does for Friends: its room, its view and the player.
## A task that draws its own status takes that view (_draw_shared_room_status).
## any_view: a background task that only needs the same room and player.
func _shared_room_context(any_view: bool = false) -> Dictionary:
	return {"key": shared_replay_room, "view": -1 if any_view else host.store_view_generation, "owner": host._relay_identity()}

func _shared_room_current(context: Dictionary) -> bool:
	return host.mode == MODE_SHARED_MEMORIES and context.key == shared_replay_room and context.owner == host._relay_identity() and (int(context.view) < 0 or context.view == host.store_view_generation) and not is_instance_valid(host.shared_replay_child)

## Draws the room with a task's status line; the task then owns the view the draw starts.
func _draw_shared_room_status(context: Dictionary, rows: Array, message: String) -> void:
	_draw_shared_replay_memories(rows,message)
	if int(context.view) >= 0: context.view = host.store_view_generation

## Automatic Together-page redraws (parts or photos that landed, a task that
## ended) wait for a finger on the page to lift, then redraw only while the page
## is still the context's and `still` holds, so a row never rebuilds under a tap.
## False when the page moved on.
func _redraw_shared_room(context: Dictionary, message: String = "", still: Callable = Callable()) -> bool:
	var key: String = context.key
	return await TouchInput.redraw_when_released(host.overlay,func() -> bool: return _shared_room_current(context) and (not still.is_valid() or still.call()),
		func() -> void: _draw_shared_replay_memories(host.shared_replays.listed(key),message))

func _sync_shared_photos() -> void:
	if host._update_gate_active(): return
	if _shared_photo_sync or _shared_archive_sync or host.shared_replays == null or host.shared_replays.busy() or not host._relay_identity().ready or not _replay_key_allowed(shared_replay_room): return
	var context := _shared_room_context()
	_draw_shared_room_status(context, host.shared_replays.listed(context.key), "Syncing photos…")
	var result := await _fetch_shared_room_photos(context.key, false)
	await _redraw_shared_room(context,str(result.get("error","")))

## Looks once a session for the friend's photos of a Together room that are not
## on this phone yet, without holding up the room or its replay; photos that
## arrive show in the list and in a replay already playing.
func _fetch_missing_shared_photos(key: String) -> void:
	if host._update_gate_active(): return
	if _shared_photo_checked.has(key) or _shared_photo_sync or not key.begins_with("chapter:") or host.shared_replays == null or not host._relay_identity().ready or not _replay_key_allowed(key): return
	if host.shared_replays.local_entries(key).is_empty(): return
	_shared_photo_checked[key] = true
	var context := _shared_room_context(true)
	context.key = key
	var result := await _fetch_shared_room_photos(key, true)
	if int(result.get("fetched",0)) == 0 or context.owner != host._relay_identity(): return
	if is_instance_valid(host.shared_replay_child): host.shared_replay_child.refresh_photos()
	else: await _redraw_shared_room(context,"",func() -> bool: return not _shared_archive_sync and not _shared_photo_sync)

## The one path that brings a friend's turn photos for a Together room into this
## phone's photo library. With missing_only it asks only for the friend's turns
## not saved here; the photo controller then downloads bytes only for a digest
## the library lacks, saves them durably, then sends the delivery ACK. Requests
## go one at a time when the API is free and stop at SHARED_PHOTO_FETCH_LIMIT
## turns. The server still checks membership and blocking for every request,
## and the replay's photo strip applies its own hiding rules when it shows them.
func _fetch_shared_room_photos(key: String, missing_only: bool) -> Dictionary:
	if _shared_photo_sync or host.shared_replays == null or not host._relay_identity().ready or not key.begins_with("chapter:"): return {"fetched":0,"error":""}
	var owner: Dictionary = host._relay_identity()
	var session: RefCounted = LazyScripts.fetch(SharedReplayLaunch.VIEW_PATH).ReadSession.new(host.api, host._relay_identity)
	session.photo_context_factory = host._room_context_factory()
	var targets: Array = []
	for entry: Dictionary in host.shared_replays.local_entries(key):
		for target: Dictionary in SharedReplays._verified_photo_turns(entry, owner.player_id):
			if missing_only and target.own: continue
			if not targets.has(target): targets.append(target)
	session.photo_targets = targets
	_shared_photo_sync = true
	var wanted: Array = []
	if missing_only:
		var saved: RefCounted = session.create_photo_controller(Callable())
		for target: Dictionary in targets:
			if (await saved.read_shared(target.room_id, target.turn_id, target.recording_hash)).is_empty(): wanted.append(target)
	else: wanted = targets
	if wanted.size() > SHARED_PHOTO_FETCH_LIMIT: wanted.resize(SHARED_PHOTO_FETCH_LIMIT)
	session.local_replay_only = false
	var controller: RefCounted = session.create_photo_controller(Callable())
	var fetched := 0
	for target: Dictionary in wanted:
		# Each photo takes its turn in the one request queue with whatever the player does meanwhile.
		if owner != host._relay_identity(): break
		var photo: Dictionary = await controller.read_shared(target.room_id, target.turn_id, target.recording_hash)
		if not photo.get("bytes", PackedByteArray()).is_empty(): fetched += 1
	var error := str(controller.last_error) if owner == host._relay_identity() else ""
	session.invalidate_identity()
	_shared_photo_sync = false
	return {"fetched":fetched,"error":error}

func _sync_shared_archive() -> void:
	if _shared_archive_sync or _shared_photo_sync or host.shared_replays == null or host.shared_replays.busy() or host.relay_session == null or host.relay_session.busy() or not host._relay_identity().ready or not shared_replay_room.begins_with("chapter:") or not _replay_key_allowed(shared_replay_room): return
	var context := _shared_room_context()
	var key: String = context.key
	var session: RefCounted = host.relay_session
	_shared_archive_sync = true
	_draw_shared_room_status(context, host.shared_replays.listed(key), "Saving replays…")
	var result := {"ok": false}
	if await session.load_capabilities(func() -> bool: return _shared_room_current(context)) and _shared_room_current(context):
		result = await session.sync_complete_replay(key.substr(8))
	_shared_archive_sync = false
	await _redraw_shared_room(context,"Saved offline" if result.get("ok", false) else "Could not save replays")
	if result.get("ok", false) and context.owner == host._relay_identity():
		_shared_photo_checked.erase(key)
		_fetch_missing_shared_photos(key)

## Downloads and saves one listed part without playing it, then shows it saved.
func _save_shared_memory(key: String, row: Dictionary) -> void:
	if host.shared_replays==null or not host._relay_identity().ready or not _replay_key_allowed(key): return
	if not await _shared_part_turn(key): return
	var context := _shared_room_context()
	var entry: Dictionary=await host.shared_replays.open_memory(key,str(row.id),row)
	if not _shared_room_current(context): return
	if entry.is_empty(): _toast_open_failed(); return
	await _redraw_shared_room(context)
	_shared_photo_checked.erase(key)
	_fetch_missing_shared_photos(key)

## The tap on a part not saved yet that still counts: the last one on this page.
var _shared_part_tap := 0

## Its download waits for what the collection is doing. False when it can't
## start, which it says, or when the page was left or another part was tapped.
func _shared_part_turn(key: String) -> bool:
	_shared_part_tap += 1
	var tap := _shared_part_tap
	var idle := await _shared_replays_idle(key)
	if tap != _shared_part_tap or key != shared_replay_room or host.mode != MODE_SHARED_MEMORIES: return false
	if not idle: host._toast(PlayerCopy.REPLAY_CANT_PLAY_NOW)
	return idle

## A part that did not open says why when the collection knows, and never nothing.
func _toast_open_failed() -> void:
	var line: String = host.shared_replays.last_error
	host._toast(line if not line.is_empty() else PlayerCopy.REPLAY_COULD_NOT_OPEN)

func _open_shared_memory(key: String, row: Dictionary) -> void:
	if host.shared_replays==null or is_instance_valid(host.shared_replay_child) or not _replay_key_allowed(key): return
	if not host._relay_identity().ready:
		host._toast(PlayerCopy.REPLAY_CANT_PLAY_NOW)
		return
	if not row.get("cached",false) and not await _shared_part_turn(key): return
	var view: int = host.store_view_generation
	var owner: Dictionary = host._relay_identity()
	var entry: Dictionary=await host.shared_replays.open_memory(key,str(row.id),row)
	if host.mode!=MODE_SHARED_MEMORIES or view!=host.store_view_generation or owner!=host._relay_identity() or key!=shared_replay_room or not _replay_key_allowed(key): return
	if entry.is_empty(): _toast_open_failed(); return
	_play_shared_entries([entry])
	if not row.get("cached",false):
		# A part saved just now may bring the friend's photos; they appear as they arrive.
		_shared_photo_checked.erase(key)
		_fetch_missing_shared_photos(key)

func _play_shared_entries(entries: Array) -> void:
	if entries.is_empty() or host.mode != MODE_SHARED_MEMORIES or not host._relay_identity().ready or is_instance_valid(host.shared_replay_child) or not _replay_key_allowed(shared_replay_room): return
	_leave_list()
	host.lifecycle_generation+=1
	host.mode=MODE_SHARED_REPLAY
	host.ui.visible=false
	var view: Node3D=SharedReplayLaunch.make(host,entries)
	view.context_factory=host._room_context_factory()
	view.friend_name=_room_partner_nickname(_current_shared_room())
	view.closed.connect(_leave_shared_replay)
	SharedReplayLaunch.show(host,view)

func _leave_shared_replay() -> void:
	SharedReplayLaunch.close(host)
	host.ui.visible=true
	host.lifecycle_generation+=1
	if host._relay_identity().ready: show_shared_replay_room(shared_replay_room)
	else: show_shared_replays()

## After leaving a chapter room's play (Main's _leave_online_relay), saves that
## room's replay to this phone.
func deliver_completed_replay() -> void:
	# After leaving completed play, save that room's replay to this phone. It is
	# never a playback/tick poll: a few quiet retries cover a busy or offline
	# moment, then the next leave or Watch replay tries again.
	if host.relay_session == null or host.relay_session.coordinator == null or not host._relay_identity().ready: return
	var room: Dictionary = host.relay_session.coordinator.snapshot()
	if not host.relay_session.coordinator.pending().is_empty(): return
	if room.get("active_role") != "complete":
		# With room history, a room still in play also keeps its finished attempts here.
		if _history_mode(host.relay_session) and int(room.get("branch", 0)) > 0: await save_finished_replay(str(room.room_id), int(room.revision), true)
		return
	await save_finished_replay(str(room.room_id), int(room.revision))

## Room history is on for this session (older test doubles have no such method).
static func _history_mode(session: RefCounted) -> bool:
	return session != null and session.has_method("history_mode") and session.history_mode()

## Brings a finished room's whole replay to this phone and, once both phones
## hold it, lets the server keep only a compact record; then fetches the
## friend's photos for it. Safe to repeat: the download and its ACK are keyed
## by the room's replay epoch, and a room already saved is not asked again.
## With a revision (leaving that room's play) it stops once the room moves
## on, such as a redo. Not while a turn or a replay plays: it runs on an idle
## screen. True when this phone holds the replay afterwards.
func save_finished_replay(room_id: String, revision: int = -1, in_play: bool = false) -> bool:
	# One save per room at a time; a second caller is served by the first.
	if replay_saves.has(room_id): return false
	replay_saves[room_id] = true
	var saved: bool = await _save_finished_replay_once(room_id, revision, in_play)
	replay_saves.erase(room_id)
	_finished_replay_saved(room_id, saved)
	return saved

func _save_finished_replay_once(room_id: String, revision: int, in_play: bool = false) -> bool:
	var owner: Dictionary = host._relay_identity()
	var key := str(owner.player_id) + ":" + room_id + ":" + str(revision)
	if not owner.ready or _shared_archive_attempts.has(key): return Typed.equal(_shared_archive_attempts.get(key, false), true)
	host.ensure_relay_session()
	var session: RefCounted = host.relay_session
	var delays: Array[float] = [0.0]
	delays.append_array(replay_save_retry_s)
	for delay: float in delays:
		if delay > 0.0: await host.get_tree().create_timer(delay).timeout
		# A turn still on its way for another room holds this save no longer than a tap.
		host.let_turn_go(room_id)
		var deadline := Time.get_ticks_msec() + 5000
		while (session.busy() or _shared_archive_sync or _shared_photo_sync) and Time.get_ticks_msec() < deadline:
			await host.get_tree().create_timer(0.1).timeout
		if owner != host._relay_identity() or session != host.relay_session or host.application_backgrounded or not _replay_save_idle(): return false
		if revision >= 0:
			var bound: Dictionary = session.coordinator.snapshot() if session.coordinator != null else {}
			if bound.get("room_id") != room_id or int(bound.get("revision", -1)) != revision or (bound.get("active_role") != "complete" and not in_play) or not session.coordinator.pending().is_empty(): return false
		if session.busy() or _shared_archive_sync or _shared_photo_sync: continue
		if session.capabilities.is_empty() and not await session.load_capabilities(): continue
		if owner != host._relay_identity() or session != host.relay_session: return false
		if session.has_method("last_room"): session.last_room() # Loads the saved room index the proof below reads.
		if (not Typed.equal(session.capabilities.get("replay_transfer_version"), 1) and not _history_mode(session)) or (in_play and not _history_mode(session)) or (not _history_mode(session) and not session.standalone_room_proven(room_id)): return false
		if session.busy() or _shared_archive_sync: continue
		_shared_archive_sync = true
		var result: Dictionary
		if in_play: result = await session.sync_room_history(room_id)
		else: result = await session.sync_complete_replay(room_id)
		_shared_archive_sync = false
		if owner != host._relay_identity(): return false
		if result.get("ok", false):
			# A room history pass from Watch replay may run again on a later tap.
			if revision >= 0 or not _history_mode(session): _shared_archive_attempts[key] = true
			# The replay now plays from this phone, so bring the friend's photos with it.
			await _fetch_shared_room_photos("chapter:" + room_id, true)
			return true
		if not _replay_save_transient(result):
			_shared_archive_attempts[key] = false
			return false
	return false

## Saving reads and verifies a whole replay: never during a turn or playback.
func _replay_save_idle() -> bool:
	return host.mode != MODE_SHARED_REPLAY and not is_instance_valid(host.shared_replay_child) and not (is_instance_valid(host.relay_child) and host.relay_child.running)

## A save that met a busy API, a lost connection or an outage; worth repeating.
static func _replay_save_transient(result: Dictionary) -> bool:
	var status := int(result.get("status", 0))
	if str(result.get("code", "")) == "public_duel_history_off": return false
	return status == 0 or status == 429 or status >= 500 or str(result.get("code", "")) in ["request_busy", "connection_interrupted", "replay_transfer_busy", "replay_transfer_unavailable", "replay_transfer_context_changed", "rate_limited", "replay_transfer_rate_limited"]

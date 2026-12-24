extends Node
## Writes again, as the app goes away, what a failed save left only in memory (a claim, a receipt, an owned item):
## the next request that would do it may never come. It lives under the root, so it works in every scene: Main is
## gone while a solo level is open.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const AbilityState = preload("res://services/ability_state.gd")
const BundleClaims = preload("res://services/bundle_claims.gd")
const NODE_NAME := "WaitingSaves"
const SCRIPT_PATH := "res://services/waiting_saves.gd"

## Main calls this at launch; a second call keeps the first node.
static func ensure(tree: SceneTree) -> void:
	# The root is busy adding the scene that asks.
	Callable(LazyScripts.fetch(SCRIPT_PATH), "_add").call_deferred(tree)

static func _add(tree: SceneTree) -> void:
	if tree.root.has_node(NODE_NAME): return
	var node: Node = LazyScripts.fetch(SCRIPT_PATH).new()
	node.name = NODE_NAME
	tree.root.add_child(node)

## Only stores this run already made: one nobody opened has nothing waiting.
static func save() -> void:
	for store: RefCounted in [PollenWallet._shared, FruitWallet._shared, AbilityState._shared, BundleClaims._shared]:
		if store != null: store.retry_save()

func _notification(what: int) -> void:
	# Leaving the tree is the app quitting from inside (Close After You).
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_EXIT_TREE]: save()

extends RefCounted
## What the store's failure codes say to the player. The native layers send
## "revenuecat_<name>" on Android (the SDK's error name) and "revenuecat_<number>" on iPhone
## (its error number), plus a few codes of their own; every line is in presentation/player_copy.gd.
## A line says whether the player was charged only when that is known, and points to Restore
## when a payment may have gone through.
const PlayerCopy = preload("res://presentation/player_copy.gd")

const CANCELLED := "cancelled"
const PENDING := "pending"
const OWNED := "owned"
const NETWORK := "network"
const STORE := "store"
const OTHER := "other"

## The SDK's error names (Android) and numbers (iPhone) for each kind.
const KINDS := {
	"PurchaseCancelledError": CANCELLED, "1": CANCELLED,
	"PaymentPendingError": PENDING, "20": PENDING,
	"ProductAlreadyPurchasedError": OWNED, "ReceiptAlreadyInUseError": OWNED, "6": OWNED, "7": OWNED,
	"NetworkError": NETWORK, "OfflineConnectionError": NETWORK, "10": NETWORK, "35": NETWORK,
	"StoreProblemError": STORE, "PurchaseNotAllowedError": STORE, "ProductNotAvailableForPurchaseError": STORE, "ConfigurationError": STORE,
	"2": STORE, "3": STORE, "5": STORE, "23": STORE,
}

## Which kind a native code is: OTHER for a code of ours or one the SDK adds later.
static func kind(code: String) -> String:
	return KINDS.get(code.trim_prefix("revenuecat_"), OTHER) if code.begins_with("revenuecat_") else OTHER

## The line for a failed store request. `message` is the native layer's own plain line, kept for
## codes that are not the SDK's (reopen the app, store off); an SDK code gets its own line.
static func line(code: String, operation: String, cancelled: bool, message: String) -> String:
	if cancelled or kind(code) == CANCELLED: return PlayerCopy.MAIN_B621C76A2638
	if not code.begins_with("revenuecat_"): return message if not message.is_empty() else PlayerCopy.PURCHASE_FAILED_OTHER
	var buying := operation == "purchase_package"
	match kind(code):
		PENDING: return PlayerCopy.PURCHASE_FAILED_PENDING
		OWNED: return PlayerCopy.PURCHASE_FAILED_OWNED
		NETWORK: return PlayerCopy.PURCHASE_FAILED_NETWORK if buying else PlayerCopy.PURCHASE_READ_NETWORK
		STORE: return PlayerCopy.PURCHASE_FAILED_STORE
	return PlayerCopy.PURCHASE_FAILED_OTHER if buying else PlayerCopy.PURCHASE_READ_FAILED

## The line after a finished purchase or restore that left no active Full Journey.
static func not_found_line(operation: String) -> String:
	return PlayerCopy.PURCHASE_PAID_NOT_UNLOCKED if operation == "purchase_package" else PlayerCopy.MAIN_FF5EB2A130CC

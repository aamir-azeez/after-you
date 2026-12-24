// Host test for the platform-independent parts of the iOS plugin: validation rules and the
// notification ledger. Built and run on the macOS CI runner:
//   clang -fobjc-arc -fmodules -I native/ios/src native/ios/tests/policy_test.m \
//     native/ios/src/AYPolicy.m native/ios/src/AYNotificationStore.m native/ios/src/AYGamesPolicy.m -lsqlite3 -o policy_test
#import <Foundation/Foundation.h>

#import "AYGamesPolicy.h"
#import "AYNotificationStore.h"
#import "AYPolicy.h"

static int failures = 0;
static int checks = 0;

static void check(BOOL condition, NSString *message) {
	checks++;
	if (!condition) {
		failures++;
		fprintf(stderr, "FAIL: %s\n", message.UTF8String);
	}
}

static NSString *repeat(NSString *text, NSUInteger count) {
	return [@"" stringByPaddingToLength:text.length * count withString:text startingAtIndex:0];
}

static NSDictionary *turnEvent(NSString *eventId, NSString *room, NSString *revision, NSString *epoch) {
	return @{ @"schema_version" : @"1", @"event_id" : eventId, @"kind" : @"turn_ready", @"room_id" : room, @"room_family" : @"relay", @"revision" : revision, @"binding_epoch" : epoch };
}

static NSDictionary *pollenEvent(NSString *eventId, NSString *amount, NSString *epoch) {
	return @{ @"schema_version" : @"1", @"event_id" : eventId, @"kind" : @"pollen_monthly", @"amount" : amount, @"binding_epoch" : epoch };
}

int main(void) {
	@autoreleasepool {
		NSString *player = repeat(@"P", 22);
		NSString *link = [@"https://aamirazeez.com/after-you/link#friend-" stringByAppendingString:player];
		check([AYPolicy validInviteLink:link], @"Fragment invite link is accepted");
		check([AYPolicy validInviteLink:[@"https://aamirazeez.com/after-you/link/?c=friend-" stringByAppendingString:player]], @"Query form with a trailing slash is accepted");
		check([AYPolicy validInviteLink:@"HTTPS://AAMIRAZEEZ.COM/after-you/link#friend-aamir"], @"Scheme and host are case-insensitive; short names are accepted");
		check(![AYPolicy validInviteLink:@"https://aamirazeez.com/after-you#friend-aamir"], @"The bare /after-you path is rejected");
		check(![AYPolicy validInviteLink:@"https://aamirazeez.com:443/after-you/link#friend-aamir"], @"Ports are rejected");
		check(![AYPolicy validInviteLink:@"https://aamirazeez.com/after-you/link#room-ABCDEF"], @"Other code types are rejected");
		check(![AYPolicy validInviteLink:[link stringByAppendingString:@"&x=1"]], @"Extra parameters are rejected");
		check([[AYPolicy inboxValueForURL:[NSURL URLWithString:@"https://aamirazeez.com/elsewhere"]] isEqualToString:@"invalid"], @"A rejected opened URL becomes the generic invalid value");
		check([[AYPolicy inboxValueForURL:[NSURL URLWithString:link]] isEqualToString:link], @"A valid opened URL is passed unchanged");

		check([AYPolicy validStorageName:@"device_token"] && ![AYPolicy validStorageName:@"Device"] && ![AYPolicy validStorageName:@""], @"Storage names follow the Android pattern");
		check([AYPolicy keptAcrossReinstall:@"player_identity"] && [AYPolicy keptAcrossReinstall:@"recovery_pending"] && [AYPolicy keptAcrossReinstall:@"platform_restore_pending"], @"A reinstall keeps the identity and a recovery or restore still waiting");
		check(![AYPolicy keptAcrossReinstall:@"notification_binding"] && ![AYPolicy keptAcrossReinstall:@"device_token"] && ![AYPolicy keptAcrossReinstall:@"player_identity2"], @"Every other Keychain item starts fresh with the install");
		check([AYPolicy validStorageValue:repeat(@"a", 16384)] && ![AYPolicy validStorageValue:repeat(@"a", 16385)], @"Storage values are capped at 16 KiB");
		NSString *recovery = [AYPolicy recoveryTextForPlayer:repeat(@"i", 22) code:repeat(@"r", 43)];
		check([recovery isEqualToString:[NSString stringWithFormat:@"After You recovery details\nIdentity: %@\nRecovery code: %@", repeat(@"i", 22), repeat(@"r", 43)]], @"Recovery text matches Android exactly");
		check([AYPolicy recoveryTextForPlayer:@"short" code:repeat(@"r", 43)] == nil, @"Malformed recovery details are refused");

		NSString *key = @"appl_abcdefghijklmnop";
		check([AYPolicy configErrorForKey:key player:repeat(@"p", 22) mode:@"app_store"] == nil, @"App Store key and mode are accepted in release");
		check([[AYPolicy configErrorForKey:@"goog_abcdefghijklmnop" player:repeat(@"p", 22) mode:@"github"] isEqualToString:@"unsupported_store"], @"Only the App Store is an iOS store mode");
		check([[AYPolicy configErrorForKey:@"goog_abcdefghijklmnop" player:repeat(@"p", 22) mode:@"google_play"] isEqualToString:@"unsupported_store"], @"Google Play mode is not an iOS store");
		check([[AYPolicy configErrorForKey:@"test_abcdefghijklmnop" player:repeat(@"p", 22) mode:@"app_store"] isEqualToString:@"store_key_mismatch"], @"A key for another store is refused");
		check([[AYPolicy configErrorForKey:key player:@"bad id" mode:@"app_store"] isEqualToString:@"invalid_player_id"], @"Player IDs are validated");

		NSString *epoch = repeat(@"E", 22);
		NSString *room = repeat(@"R", 22);
		NSString *eventA = repeat(@"a", 20);
		NSMutableDictionary *push = [turnEvent(eventA, room, @"5", epoch) mutableCopy];
		push[@"aps"] = @{ @"content-available" : @1 };
		push[@"gcm.message_id"] = @"1234";
		push[@"google.c.sender.id"] = @"5678";
		check([[AYPolicy notificationFromPayload:push] isEqualToDictionary:turnEvent(eventA, room, @"5", epoch)], @"APNs and FCM keys are ignored; the hint fields remain");
		NSMutableDictionary *extra = [push mutableCopy];
		extra[@"title"] = @"x";
		check([AYPolicy notificationFromPayload:extra] == nil, @"Unknown keys are rejected");
		check([AYPolicy notificationFromPayload:turnEvent(eventA, room, @"0", epoch)] == nil, @"Revision zero is rejected");
		NSDictionary *hosting = @{ @"schema_version" : @"1", @"event_id" : [room stringByAppendingString:@"_7"], @"kind" : @"friend_room_available", @"host_id" : room, @"room_id" : room, @"room_family" : @"relay", @"publication_epoch" : @"7", @"binding_epoch" : epoch };
		check([AYPolicy notificationFromPayload:hosting] != nil, @"Friend room hints are accepted when the event ID matches host and epoch");
		NSMutableDictionary *badHost = [hosting mutableCopy];
		badHost[@"publication_epoch"] = @"8";
		check([AYPolicy notificationFromPayload:badHost] == nil, @"A friend room event ID must match its publication epoch");

		// Monthly Pollen: its own exact five keys, no room.
		NSString *pollenId = [@"pollen_" stringByAppendingString:repeat(@"0a", 16)];
		NSDictionary *pollen = pollenEvent(pollenId, @"4500", epoch);
		NSMutableDictionary *pollenPush = [pollen mutableCopy];
		pollenPush[@"aps"] = @{ @"alert" : @{ @"title" : @"Your monthly Pollen is here" } };
		pollenPush[@"gcm.message_id"] = @"1234";
		check([[AYPolicy notificationFromPayload:pollenPush] isEqualToDictionary:pollen], @"A monthly Pollen hint is accepted with its five fields");
		check([AYPolicy notificationFromPayload:pollenEvent(pollenId, @"1", epoch)] != nil && [AYPolicy notificationFromPayload:pollenEvent(pollenId, @"9999999", epoch)] != nil, @"Pollen amounts from 1 to 7 digits are accepted");
		for (NSString *amount in @[ @"", @"0", @"01", @"-1", @"+1", @"1.0", @"4,500", @" 1", @"1\n", @"12345678" ]) {
			check([AYPolicy notificationFromPayload:pollenEvent(pollenId, amount, epoch)] == nil, [@"A malformed Pollen amount is rejected: " stringByAppendingString:amount]);
		}
		for (NSString *badId in @[ [@"pollen_" stringByAppendingString:repeat(@"0a", 15)], [@"pollen_" stringByAppendingString:repeat(@"0A", 16)], [@"pollen_" stringByAppendingString:repeat(@"g", 32)], eventA, [@"redo_" stringByAppendingString:repeat(@"a1", 32)] ]) {
			check([AYPolicy notificationFromPayload:pollenEvent(badId, @"4500", epoch)] == nil, [@"A Pollen event ID must be pollen_ and 32 lowercase hex: " stringByAppendingString:badId]);
		}
		for (NSString *key in pollen) {
			NSMutableDictionary *missing = [pollen mutableCopy];
			[missing removeObjectForKey:key];
			check([AYPolicy notificationFromPayload:missing] == nil, [@"A Pollen hint missing a key is rejected: " stringByAppendingString:key]);
		}
		for (NSString *key in @[ @"room_id", @"room_family", @"revision", @"host_id", @"title" ]) {
			NSMutableDictionary *more = [pollen mutableCopy];
			more[key] = room;
			check([AYPolicy notificationFromPayload:more] == nil, [@"A Pollen hint with an extra key is rejected: " stringByAppendingString:key]);
		}
		NSMutableDictionary *turnShapedPollen = [turnEvent(pollenId, room, @"5", epoch) mutableCopy];
		turnShapedPollen[@"kind"] = AYPollenKind;
		check([AYPolicy notificationFromPayload:turnShapedPollen] == nil, @"A Pollen kind in a room hint's shape is rejected");
		NSMutableDictionary *pollenShapedTurn = [pollen mutableCopy];
		pollenShapedTurn[@"kind"] = @"turn_ready";
		check([AYPolicy notificationFromPayload:pollenShapedTurn] == nil, @"A room kind in the Pollen shape is rejected");
		// A found match: its own exact six keys, a mode and the duel or room made.
		NSString *matchId = [@"match_" stringByAppendingString:repeat(@"0a", 16)];
		NSDictionary *duelMatch = @{ @"schema_version" : @"1", @"event_id" : matchId, @"kind" : @"match_found", @"mode" : @"duel", @"target_id" : repeat(@"b1", 16), @"binding_epoch" : epoch };
		NSMutableDictionary *roomMatch = [duelMatch mutableCopy];
		roomMatch[@"mode"] = @"friend";
		roomMatch[@"target_id"] = room;
		check([[AYPolicy notificationFromPayload:duelMatch] isEqualToDictionary:duelMatch] && [[AYPolicy notificationFromPayload:roomMatch] isEqualToDictionary:roomMatch], @"A found duel or room match is accepted with its six fields");
		for (NSString *key in duelMatch) {
			NSMutableDictionary *missing = [duelMatch mutableCopy];
			[missing removeObjectForKey:key];
			check([AYPolicy notificationFromPayload:missing] == nil, [@"A match hint missing a key is rejected: " stringByAppendingString:key]);
		}
		NSMutableDictionary *crossed = [duelMatch mutableCopy];
		crossed[@"target_id"] = room;
		check([AYPolicy notificationFromPayload:crossed] == nil, @"A duel match naming a room id is rejected");
		crossed = [roomMatch mutableCopy];
		crossed[@"target_id"] = repeat(@"b1", 16);
		check([AYPolicy notificationFromPayload:crossed] == nil, @"A room match naming a duel id is rejected");
		crossed = [duelMatch mutableCopy];
		crossed[@"mode"] = @"solo";
		check([AYPolicy notificationFromPayload:crossed] == nil, @"An unknown match mode is rejected");
		crossed = [duelMatch mutableCopy];
		crossed[@"url"] = @"x";
		check([AYPolicy notificationFromPayload:crossed] == nil, @"A match hint with an extra key is rejected");
		// A teammate's give-up: its own exact five keys, the duel and an event id made from it.
		NSDictionary *gaveUp = @{ @"schema_version" : @"1", @"event_id" : [@"gaveup_" stringByAppendingString:repeat(@"d1", 16)], @"kind" : @"duel_partner_gave_up", @"duel_id" : repeat(@"d1", 16), @"binding_epoch" : epoch };
		check([[AYPolicy notificationFromPayload:gaveUp] isEqualToDictionary:gaveUp], @"A teammate's give-up is accepted with its five fields");
		for (NSString *key in gaveUp) {
			NSMutableDictionary *missing = [gaveUp mutableCopy];
			[missing removeObjectForKey:key];
			check([AYPolicy notificationFromPayload:missing] == nil, [@"A give-up hint missing a key is rejected: " stringByAppendingString:key]);
		}
		NSMutableDictionary *wrongEvent = [gaveUp mutableCopy];
		wrongEvent[@"event_id"] = [@"gaveup_" stringByAppendingString:repeat(@"e1", 16)];
		check([AYPolicy notificationFromPayload:wrongEvent] == nil, @"A give-up whose event id names another duel is rejected");
		NSMutableDictionary *gaveUpExtra = [gaveUp mutableCopy];
		gaveUpExtra[@"url"] = @"x";
		check([AYPolicy notificationFromPayload:gaveUpExtra] == nil, @"A give-up hint with an extra key is rejected");
		// A queue room partner's leave: its own exact five keys, the room and an event id made from it.
		NSDictionary *left = @{ @"schema_version" : @"1", @"event_id" : [@"left_" stringByAppendingString:repeat(@"R", 22)], @"kind" : @"match_partner_left", @"room_id" : repeat(@"R", 22), @"binding_epoch" : epoch };
		check([[AYPolicy notificationFromPayload:left] isEqualToDictionary:left], @"A queue room partner's leave is accepted with its five fields");
		for (NSString *key in left) {
			NSMutableDictionary *missing = [left mutableCopy];
			[missing removeObjectForKey:key];
			check([AYPolicy notificationFromPayload:missing] == nil, [@"A leave hint missing a key is rejected: " stringByAppendingString:key]);
		}
		NSMutableDictionary *otherRoom = [left mutableCopy];
		otherRoom[@"event_id"] = [@"left_" stringByAppendingString:repeat(@"S", 22)];
		check([AYPolicy notificationFromPayload:otherRoom] == nil, @"A leave whose event id names another room is rejected");
		NSMutableDictionary *shortRoom = [left mutableCopy];
		shortRoom[@"room_id"] = @"short";
		shortRoom[@"event_id"] = @"left_short";
		check([AYPolicy notificationFromPayload:shortRoom] == nil, @"A leave with a malformed room id is rejected");
		NSMutableDictionary *leftExtra = [left mutableCopy];
		leftExtra[@"url"] = @"x";
		check([AYPolicy notificationFromPayload:leftExtra] == nil, @"A leave hint with an extra key is rejected");
		// The social alerts: an exact four keys each, an event id made of the kind's word and 32 hex, and nothing else.
		NSDictionary *socialWords = @{ @"friend_request" : @"freq", @"friend_accepted" : @"facc", @"duel_invite" : @"dinv", @"duel_result" : @"dres" };
		for (NSString *kind in socialWords) {
			NSString *word = socialWords[kind];
			NSDictionary *social = @{ @"schema_version" : @"1", @"event_id" : [word stringByAppendingString:@"_abababababababababababababababab"], @"kind" : kind, @"binding_epoch" : epoch };
			check([[AYPolicy notificationFromPayload:social] isEqualToDictionary:social], [@"A social alert is accepted with its four fields: " stringByAppendingString:kind]);
			for (NSString *key in social) {
				NSMutableDictionary *missing = [social mutableCopy];
				[missing removeObjectForKey:key];
				check([AYPolicy notificationFromPayload:missing] == nil, [@"A social alert missing a key is rejected: " stringByAppendingString:key]);
			}
			NSMutableDictionary *wrongWord = [social mutableCopy];
			wrongWord[@"event_id"] = @"x_abababababababababababababababab";
			check([AYPolicy notificationFromPayload:wrongWord] == nil, [@"A social alert with another kind's event id is rejected: " stringByAppendingString:kind]);
			NSMutableDictionary *shortHex = [social mutableCopy];
			shortHex[@"event_id"] = [word stringByAppendingString:@"_abab"];
			check([AYPolicy notificationFromPayload:shortHex] == nil, [@"A social alert with a short event id is rejected: " stringByAppendingString:kind]);
			NSMutableDictionary *socialExtra = [social mutableCopy];
			socialExtra[@"url"] = @"x";
			check([AYPolicy notificationFromPayload:socialExtra] == nil, [@"A social alert with an extra key is rejected: " stringByAppendingString:kind]);
		}
		NSMutableDictionary *newerKind = [@{ @"schema_version" : @"1", @"event_id" : @"freq_abababababababababababababababab", @"kind" : @"newer_kind", @"binding_epoch" : epoch } mutableCopy];
		check([AYPolicy notificationFromPayload:newerKind] == nil, @"A kind a newer server sends is dropped");
		NSDictionary *grouping = @{ @"1" : @"1", @"999" : @"999", @"1000" : @"1,000", @"4500" : @"4,500", @"576000" : @"576,000", @"1234567" : @"1,234,567" };
		for (NSString *digits in grouping) {
			check([[AYPolicy groupedAmount:digits] isEqualToString:grouping[digits]], [@"Pollen amounts are grouped with commas: " stringByAppendingString:digits]);
		}
		NSDictionary *exportNames = @{ @"relay-isles-attempt-1.afteryou" : @"relay-isles-attempt-1.afteryou", @" Relay Isles  attempt 1.afteryou " : @"relay-isles-attempt-1.afteryou", @"../../etc/passwd" : @"etc-passwd" };
		for (NSString *name in exportNames) {
			check([[AYPolicy exportFileName:name] isEqualToString:exportNames[name]], [@"An export file name is cleaned like Android's: " stringByAppendingString:name]);
		}
		check([AYPolicy exportFileName:@"..."] == nil && [AYPolicy exportFileName:@""] == nil && [AYPolicy exportFileName:repeat(@"a", 97)] == nil, @"An empty or overlong export name is refused");

		NSDictionary *firebase = @{ @"GOOGLE_APP_ID" : @"1:123456789:ios:0123456789abcdef", @"API_KEY" : [@"AIza" stringByAppendingString:repeat(@"x", 35)], @"GCM_SENDER_ID" : @"123456789", @"PROJECT_ID" : @"after-you-game", @"BUNDLE_ID" : @"com.aamirazeez.afteryou" };
		check([AYPolicy validFirebaseOptions:firebase bundleId:@"com.aamirazeez.afteryou"], @"A complete iOS Firebase configuration is accepted");
		check(![AYPolicy validFirebaseOptions:firebase bundleId:@"com.example.other"], @"A configuration for another bundle is refused");

		NSURL *directory = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:[NSUUID UUID].UUIDString];
		AYNotificationStore *store = [AYNotificationStore openInDirectory:directory];
		check(store != nil, @"The ledger opens");
		check([store registration].generation == 0 && ![store registration].optedIn, @"A new ledger starts opted out at generation 0");
		check(![store receive:turnEvent(eventA, room, @"5", epoch) now:1000], @"Hints are ignored before opt-in");
		AYNotificationRegistration *opted = [store setOptedIn:YES];
		check(opted.optedIn && opted.generation == 1 && opted.pending, @"Opting in bumps the generation and leaves registration pending");
		NSString *token = repeat(@"t", 40);
		check([store noteToken:token], @"A valid token is noted by hash only");
		check(![store bindEpoch:epoch token:token generation:0], @"A stale generation cannot bind");
		check([store bindEpoch:epoch token:token generation:1] && ![store registration].pending, @"Binding completes registration");
		check([store receive:turnEvent(eventA, room, @"5", epoch) now:1000], @"A new hint is accepted");
		check([store pendingPosts:1000].count == 1, @"An unposted hint stays pending");
		[store markPosted:turnEvent(eventA, room, @"5", epoch)];
		check(![store receive:turnEvent(eventA, room, @"5", epoch) now:1001], @"A posted hint is not delivered twice");
		check(![store receive:turnEvent(repeat(@"b", 20), room, @"4", epoch) now:1002], @"An older revision for the same room is ignored");
		check(![store receive:turnEvent(repeat(@"c", 20), room, @"6", repeat(@"Z", 22)) now:1003], @"A hint for another binding is ignored");
		check([store markTapped:eventA], @"A tap marks the event");
		check([[store pendingRoute:1004][@"event_id"] isEqualToString:eventA], @"The tapped event becomes the pending route");
		check([store acknowledge:eventA] && [store pendingRoute:1005] == nil, @"Acknowledging clears the route");
		check([store receive:turnEvent(repeat(@"d", 20), room, @"9", epoch) now:1000 + 8LL * 24 * 3600 * 1000], @"A newer hint after retention is accepted");
		NSString *pollenA = [@"pollen_" stringByAppendingString:repeat(@"1b", 16)];
		NSString *pollenB = [@"pollen_" stringByAppendingString:repeat(@"2c", 16)];
		check([store receive:pollenEvent(pollenA, @"9000", epoch) now:1000 + 8LL * 24 * 3600 * 1000 + 1], @"A monthly Pollen hint is stored without a room");
		check([store receive:pollenEvent(pollenB, @"4500", epoch) now:1000 + 8LL * 24 * 3600 * 1000 + 2], @"A later Pollen hint with a smaller amount is still new");
		check([store markTapped:pollenB] && [[store pendingRoute:1000 + 8LL * 24 * 3600 * 1000 + 4] isEqualToDictionary:pollenEvent(pollenB, @"4500", epoch)], @"A tapped Pollen route keeps its exact five fields");
		check([store acknowledge:pollenB], @"A Pollen route is acknowledged like any other");
		check(![store categoryEnabled:AYPollenKind], @"Monthly Pollen is off until the categories are saved");
		check([store categoryEnabled:@"turn_ready"] && ![store categoryEnabled:@"friend_room_available"] && ![store categoryEnabled:@"redo_requested"], @"Category defaults match Android");
		check([store setCategoriesTurns:NO hosting:YES requests:YES] && ![store categoryEnabled:@"turn_ready"] && [store categoryEnabled:@"friend_room_available"], @"Saved categories apply");
		check(![store categoryEnabled:AYPollenKind] && [store setCategoriesTurns:YES hosting:NO requests:NO] && [store categoryEnabled:AYPollenKind], @"Monthly Pollen follows the main turns switch");
		AYNotificationRegistration *cleared = [store clearBinding];
		check(cleared.optedIn && cleared.epoch.length == 0 && cleared.generation == 2 && cleared.pending, @"Clearing the binding keeps the preference and bumps the generation");
		AYNotificationRegistration *off = [store setOptedIn:NO];
		check(!off.optedIn && off.generation == 3, @"Opting out bumps the generation");
		store = nil;
		AYNotificationStore *reopened = [AYNotificationStore openInDirectory:directory];
		check(reopened != nil && [reopened registration].generation == 3, @"The ledger persists across opens");
		[[NSFileManager defaultManager] removeItemAtURL:directory error:nil];

		// Game Center: the same request shapes as Android's PlayGamesPolicy, and a one-way key.
		check([[AYGamesPolicy playerKey:@"T:_synthetic_team_player"] isEqualToString:@"d814ecfc33e4de3163fcacc697464f16a476e0fa6c17ceab191a280c45ed5f51"], @"The Game Center player key is SHA-256 of the prefixed team player id");
		check(![[AYGamesPolicy playerKey:@"T:_a"] isEqualToString:[AYGamesPolicy playerKey:@"T:_b"]], @"Different players get different keys");
		check([AYGamesPolicy validLeaderboardId:@"afteryou.first_steps.v1"] && ![AYGamesPolicy validLeaderboardId:@""] && ![AYGamesPolicy validLeaderboardId:@"first-steps@1"] && ![AYGamesPolicy validLeaderboardId:repeat(@"a", 101)], @"Leaderboard ids are Game Center ids only");
		check([AYGamesPolicy validScore:22203] && ![AYGamesPolicy validScore:0] && ![AYGamesPolicy validScore:-5] && ![AYGamesPolicy validScore:8640001], @"Scores are hundredths above 0 and at most a day");
		check([AYGamesPolicy validSnapshotName:@"after-you-progress"] && ![AYGamesPolicy validSnapshotName:@"../x"] && ![AYGamesPolicy validSnapshotName:repeat(@"a", 65)], @"Saved game names are bounded");
		NSString *handle = [AYGamesPolicy newHandle];
		check([AYGamesPolicy validHandle:handle] && ![handle isEqualToString:[AYGamesPolicy newHandle]] && ![AYGamesPolicy validHandle:@"zz"], @"Slot handles are random 32-hex strings");
		check([AYGamesPolicy validDescription:@"After You progress"] && ![AYGamesPolicy validDescription:@"line\nbreak"] && ![AYGamesPolicy validDescription:repeat(@"x", 101)], @"Slot descriptions are short plain text");
		check([AYGamesPolicy decodeSnapshot:@""].length == 0 && [[AYGamesPolicy decodeSnapshot:@"QVlDMQ=="] isEqualToData:[@"AYC1" dataUsingEncoding:NSUTF8StringEncoding]], @"Slot bytes decode from base64");
		check([AYGamesPolicy validPlayerName:@"Synthetic Player"] && [AYGamesPolicy validPlayerName:repeat(@"x", 64)] && ![AYGamesPolicy validPlayerName:repeat(@"x", 65)] && ![AYGamesPolicy validPlayerName:@""] && ![AYGamesPolicy validPlayerName:nil], @"The Game Center alias is only bounded, 1 to 64 UTF-16 units");
		check([AYGamesPolicy decodeSnapshot:@"not base64!"] == nil && [AYGamesPolicy decodeSnapshot:repeat(@"A", 4 * 1024 * 1024 + 8)] == nil, @"Bad or oversized slot text is refused");

		// iCloud backup: the user folder is backed up (an older build's whole-folder mark is cleared),
		// and only the excluded items are left out, matching Android's backup rules.
		NSURL *backupRoot = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:[NSUUID UUID].UUIDString isDirectory:YES];
		[[NSFileManager defaultManager] createDirectoryAtURL:backupRoot withIntermediateDirectories:YES attributes:nil error:nil];
		[backupRoot setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
		for (NSString *name in @[ @"journey.json", @"platform-games-v1.json" ]) {
			[[NSData data] writeToURL:[backupRoot URLByAppendingPathComponent:name] atomically:YES];
		}
		[AYPolicy applyBackupRulesAt:backupRoot];
		BOOL (^excluded)(NSString *) = ^BOOL(NSString *name) {
			NSURL *url = name.length ? [NSURL fileURLWithPath:[backupRoot.path stringByAppendingPathComponent:name]] : [NSURL fileURLWithPath:backupRoot.path isDirectory:YES];
			NSNumber *value = nil;
			[url getResourceValue:&value forKey:NSURLIsExcludedFromBackupKey error:nil];
			return value.boolValue;
		};
		// The host applies the flag a few milliseconds after setResourceValue returns, and the folder's
		// earlier mark can land again in between (macOS 27). Read only once the expected state has held.
		BOOL (^settledState)(void) = ^BOOL {
			return !excluded(@"") && !excluded(@"journey.json") && excluded(@"platform-games-v1.json") && excluded(@"relay-online");
		};
		NSDate *settleDeadline = [NSDate dateWithTimeIntervalSinceNow:5];
		NSDate *heldSince = nil;
		while (settleDeadline.timeIntervalSinceNow > 0 && (heldSince == nil || -heldSince.timeIntervalSinceNow < 0.25)) {
			heldSince = settledState() ? (heldSince ?: [NSDate date]) : nil;
			usleep(5000);
		}
		check(!excluded(@"") && !excluded(@"journey.json"), @"The user folder and its saves are backed up again");
		check(excluded(@"platform-games-v1.json") && excluded(@"relay-online") && excluded(@"photo-library") && excluded(@"cloud-save-staging"), @"Platform bookkeeping, device-bound room state, photos and staging stay out");
		NSString *rules = [NSString stringWithContentsOfFile:@"native/plugin/src/main/res/xml/after_you_full_backup_rules.xml" encoding:NSUTF8StringEncoding error:nil];
		NSRegularExpression *fileRule = [NSRegularExpression regularExpressionWithPattern:@"domain=\"file\" path=\"([^\"]+)\"" options:0 error:nil];
		NSArray<NSTextCheckingResult *> *androidFolders = rules ? [fileRule matchesInString:rules options:0 range:NSMakeRange(0, rules.length)] : @[];
		check(androidFolders.count > 0, @"Android's backup rules are readable from the repository root");
		for (NSTextCheckingResult *match in androidFolders) {
			NSString *folder = [rules substringWithRange:[match rangeAtIndex:1]];
			check([[AYPolicy backupExcludedFolders] containsObject:folder] && excluded(folder), [NSString stringWithFormat:@"iCloud backup excludes %@ as Android does", folder]);
		}
		[[NSFileManager defaultManager] removeItemAtURL:backupRoot error:nil];

		printf("AFTER YOU iOS POLICY: %d checks, %d failures\n", checks, failures);
	}
	return failures == 0 ? 0 : 1;
}

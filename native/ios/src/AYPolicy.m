#import "AYPolicy.h"

static BOOL AYMatches(NSString *pattern, NSString *value) {
	if (value == nil) {
		return NO;
	}
	NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
	NSRange whole = NSMakeRange(0, value.length);
	NSTextCheckingResult *match = [expression firstMatchInString:value options:NSMatchingAnchored range:whole];
	return match != nil && NSEqualRanges(match.range, whole);
}

NSString *const AYPollenKind = @"pollen_monthly";
NSString *const AYMatchKind = @"match_found";
NSString *const AYGaveUpKind = @"duel_partner_gave_up";
NSString *const AYLeftKind = @"match_partner_left";
NSString *const AYFriendRequestKind = @"friend_request";
NSString *const AYFriendAcceptedKind = @"friend_accepted";
NSString *const AYDuelInviteKind = @"duel_invite";
NSString *const AYDuelResultKind = @"duel_result";

@implementation AYPolicy

+ (nullable NSString *)socialWordForKind:(nullable NSString *)kind {
	if (kind == nil) {
		return nil;
	}
	return @{ AYFriendRequestKind : @"freq", AYFriendAcceptedKind : @"facc", AYDuelInviteKind : @"dinv", AYDuelResultKind : @"dres" }[kind];
}

+ (NSString *)groupedAmount:(NSString *)digits {
	// Text only, never a number formatter: the comma stays whatever the phone's locale.
	NSMutableString *grouped = [NSMutableString stringWithCapacity:digits.length + digits.length / 3];
	for (NSUInteger i = 0; i < digits.length; i++) {
		if (i > 0 && (digits.length - i) % 3 == 0) {
			[grouped appendString:@","];
		}
		[grouped appendFormat:@"%C", [digits characterAtIndex:i]];
	}
	return grouped;
}

+ (NSString *)exportFileName:(NSString *)name {
	NSString *lower = [[name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
	NSString *cleaned = [[NSRegularExpression regularExpressionWithPattern:@"[^a-z0-9._-]+" options:0 error:nil] stringByReplacingMatchesInString:lower options:0 range:NSMakeRange(0, lower.length) withTemplate:@"-"];
	cleaned = [[NSRegularExpression regularExpressionWithPattern:@"-{2,}" options:0 error:nil] stringByReplacingMatchesInString:cleaned options:0 range:NSMakeRange(0, cleaned.length) withTemplate:@"-"];
	cleaned = [cleaned stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-."]];
	return cleaned.length == 0 || cleaned.length > 96 ? nil : cleaned;
}

+ (BOOL)validStorageName:(NSString *)name {
	return AYMatches(@"[a-z][a-z0-9_.-]{0,63}", name);
}

+ (BOOL)keptAcrossReinstall:(NSString *)name {
	return [@[ @"player_identity", @"recovery_pending", @"platform_restore_pending" ] containsObject:name];
}

+ (BOOL)validStorageValue:(NSString *)value {
	return [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 16384;
}

+ (NSString *)recoveryTextForPlayer:(NSString *)playerId code:(NSString *)recoveryCode {
	if (!AYMatches(@"[A-Za-z0-9_-]{22}", playerId) || !AYMatches(@"[A-Za-z0-9_-]{43}", recoveryCode)) {
		return nil;
	}
	return [NSString stringWithFormat:@"After You recovery details\nIdentity: %@\nRecovery code: %@", playerId, recoveryCode];
}

+ (NSString *)configErrorForKey:(NSString *)apiKey player:(NSString *)playerId mode:(NSString *)mode {
	NSString *prefix = nil;
	if ([mode isEqualToString:@"app_store"]) {
		prefix = @"appl_";
	} else {
		return @"unsupported_store";
	}
	if (!AYMatches(@"[A-Za-z0-9_-]{8,128}", playerId)) {
		return @"invalid_player_id";
	}
	if (apiKey.length < 12 || apiKey.length > 256 || !AYMatches(@"[A-Za-z0-9_-]+", apiKey)) {
		return @"invalid_public_key";
	}
	return [apiKey hasPrefix:prefix] ? nil : @"store_key_mismatch";
}

+ (NSString *)invalidLink {
	return @"invalid";
}

+ (BOOL)validInviteLink:(NSString *)link {
	// Code in the fragment, or the ?c= fallback; optional trailing slash. The bare /after-you
	// path, other paths, ports, user info, extra parameters and other code types never match.
	return link != nil && link.length <= 256 &&
			AYMatches(@"(?i:https)://(?i:aamirazeez\\.com)/after-you/link/?(?:#|\\?c=)friend-(?:[A-Za-z0-9_-]{22}|[A-Za-z][A-Za-z0-9]{2,15})", link);
}

+ (NSString *)inboxValueForURL:(NSURL *)url {
	if (url == nil) {
		return nil;
	}
	NSString *text = url.absoluteString;
	return [self validInviteLink:text] ? text : [self invalidLink];
}

+ (BOOL)validToken:(NSString *)token {
	if (token == nil || token.length < 16 || token.length > 4096) {
		return NO;
	}
	for (NSUInteger i = 0; i < token.length; i++) {
		unichar c = [token characterAtIndex:i];
		if (c < 33 || c > 126) {
			return NO;
		}
	}
	return YES;
}

+ (BOOL)validEpoch:(NSString *)epoch {
	return AYMatches(@"[A-Za-z0-9_-]{22}", epoch);
}

+ (BOOL)validEventId:(NSString *)eventId {
	return AYMatches(@"[A-Za-z0-9_-]{16,128}", eventId);
}

+ (NSDictionary<NSString *, NSString *> *)notificationFromPayload:(NSDictionary *)payload {
	NSSet *turnKeys = [NSSet setWithArray:@[ @"schema_version", @"event_id", @"kind", @"room_id", @"room_family", @"revision", @"binding_epoch" ]];
	NSSet *friendKeys = [NSSet setWithArray:@[ @"schema_version", @"event_id", @"kind", @"host_id", @"room_id", @"room_family", @"publication_epoch", @"binding_epoch" ]];
	NSMutableDictionary<NSString *, NSString *> *data = [NSMutableDictionary dictionary];
	NSUInteger total = 0;
	for (id key in payload) {
		if (![key isKindOfClass:[NSString class]]) {
			return nil;
		}
		NSString *name = key;
		if ([name isEqualToString:@"aps"] || [name hasPrefix:@"gcm."] || [name hasPrefix:@"google."]) {
			continue;
		}
		id value = payload[key];
		if (![value isKindOfClass:[NSString class]]) {
			return nil;
		}
		data[name] = value;
		total += [(NSString *)value length];
	}
	NSSet *keys = [NSSet setWithArray:data.allKeys];
	if (total > 1024) {
		return nil;
	}
	// Monthly Pollen has its own exact key set and names no room; it is checked before any room key.
	NSSet *pollenKeys = [NSSet setWithArray:@[ @"schema_version", @"event_id", @"kind", @"amount", @"binding_epoch" ]];
	if ([keys isEqualToSet:pollenKeys]) {
		BOOL valid = [data[@"schema_version"] isEqualToString:@"1"] && [data[@"kind"] isEqualToString:AYPollenKind] &&
				AYMatches(@"pollen_[a-f0-9]{32}", data[@"event_id"]) && [self validEventId:data[@"event_id"]] &&
				AYMatches(@"[1-9][0-9]{0,6}", data[@"amount"]) && [self validEpoch:data[@"binding_epoch"]];
		return valid ? [data copy] : nil;
	}
	// A teammate's give-up has its own exact five keys: the duel it ended, and an event id made from it.
	NSSet *gaveUpKeys = [NSSet setWithArray:@[ @"schema_version", @"event_id", @"kind", @"duel_id", @"binding_epoch" ]];
	if ([keys isEqualToSet:gaveUpKeys]) {
		BOOL valid = [data[@"schema_version"] isEqualToString:@"1"] && [data[@"kind"] isEqualToString:AYGaveUpKind] &&
				AYMatches(@"[a-f0-9]{32}", data[@"duel_id"]) && [data[@"event_id"] isEqualToString:[@"gaveup_" stringByAppendingString:data[@"duel_id"]]] &&
				[self validEpoch:data[@"binding_epoch"]];
		return valid ? [data copy] : nil;
	}
	// A queue room partner's leave has its own exact five keys: the room it closed, and an event id made from it.
	NSSet *leftKeys = [NSSet setWithArray:@[ @"schema_version", @"event_id", @"kind", @"room_id", @"binding_epoch" ]];
	if ([keys isEqualToSet:leftKeys]) {
		BOOL valid = [data[@"schema_version"] isEqualToString:@"1"] && [data[@"kind"] isEqualToString:AYLeftKind] &&
				AYMatches(@"[A-Za-z0-9_-]{22}", data[@"room_id"]) && [data[@"event_id"] isEqualToString:[@"left_" stringByAppendingString:data[@"room_id"]]] &&
				[self validEpoch:data[@"binding_epoch"]];
		return valid ? [data copy] : nil;
	}
	// A social alert has its own exact four keys: no player, room or duel, and an event id made of its kind's word and 32 hex.
	NSSet *socialKeys = [NSSet setWithArray:@[ @"schema_version", @"event_id", @"kind", @"binding_epoch" ]];
	if ([keys isEqualToSet:socialKeys]) {
		NSString *word = [self socialWordForKind:data[@"kind"]];
		BOOL valid = word != nil && [data[@"schema_version"] isEqualToString:@"1"] &&
				AYMatches([word stringByAppendingString:@"_[a-f0-9]{32}"], data[@"event_id"]) && [self validEpoch:data[@"binding_epoch"]];
		return valid ? [data copy] : nil;
	}
	// A found match has its own exact six keys too: a mode and the duel or room it made.
	NSSet *matchKeys = [NSSet setWithArray:@[ @"schema_version", @"event_id", @"kind", @"mode", @"target_id", @"binding_epoch" ]];
	if ([keys isEqualToSet:matchKeys]) {
		BOOL isFriend = [data[@"mode"] isEqualToString:@"friend"];
		BOOL valid = [data[@"schema_version"] isEqualToString:@"1"] && [data[@"kind"] isEqualToString:AYMatchKind] &&
				AYMatches(@"match_[a-f0-9]{32}", data[@"event_id"]) && [self validEpoch:data[@"binding_epoch"]] &&
				(isFriend ? AYMatches(@"[A-Za-z0-9_-]{22}", data[@"target_id"]) : ([data[@"mode"] isEqualToString:@"duel"] && AYMatches(@"[a-f0-9]{32}", data[@"target_id"])));
		return valid ? [data copy] : nil;
	}
	if (![keys isEqualToSet:turnKeys] && ![keys isEqualToSet:friendKeys]) {
		return nil;
	}
	if (![data[@"schema_version"] isEqualToString:@"1"]) {
		return nil;
	}
	NSString *event = data[@"event_id"];
	NSString *kind = data[@"kind"];
	BOOL hosting = [kind isEqualToString:@"friend_room_available"];
	if (hosting && (![keys isEqualToSet:friendKeys] || !AYMatches(@"[A-Za-z0-9_-]{22}", data[@"host_id"]))) {
		return nil;
	}
	if (!hosting && ![keys isEqualToSet:turnKeys]) {
		return nil;
	}
	NSString *rawRevision = data[hosting ? @"publication_epoch" : @"revision"];
	if (![self validEventId:event] || !AYMatches(@"[A-Za-z0-9_-]{22}", data[@"room_id"]) || ![self validEpoch:data[@"binding_epoch"]]) {
		return nil;
	}
	if (![@[ @"turn_ready", @"friend_room_available", @"redo_requested", @"redo_accepted", @"redo_declined" ] containsObject:kind] || ![@[ @"legacy", @"relay" ] containsObject:data[@"room_family"]]) {
		return nil;
	}
	if ([kind isEqualToString:@"redo_requested"] && !AYMatches(@"redo_[a-f0-9]{64}", event)) {
		return nil;
	}
	if (([kind isEqualToString:@"redo_accepted"] || [kind isEqualToString:@"redo_declined"]) && !AYMatches([kind stringByAppendingString:@"_[a-f0-9]{64}"], event)) {
		return nil;
	}
	if (!AYMatches(@"[1-9][0-9]{0,15}", rawRevision) || rawRevision.longLongValue > 9007199254740991LL) {
		return nil;
	}
	if (hosting && ![event isEqualToString:[NSString stringWithFormat:@"%@_%@", data[@"host_id"], rawRevision]]) {
		return nil;
	}
	return [data copy];
}

+ (NSArray<NSString *> *)backupExcludedFolders {
	return @[ @"relay-online", @"photo-transfer", @"safety", @"photo-library", @"turn-photos", @"photo-capture-resume", @"cloud-save-staging", @"logs", @"shader_cache" ];
}

+ (NSArray<NSString *> *)backupExcludedFiles {
	return @[ @"platform-games-v1.json", @"platform-boards-v1.json" ];
}

+ (void)applyBackupRulesAt:(NSURL *)root {
	NSFileManager *files = [NSFileManager defaultManager];
	if (![files createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:nil]) {
		return;
	}
	[root setResourceValue:@NO forKey:NSURLIsExcludedFromBackupKey error:nil];
	for (NSString *name in [self backupExcludedFolders]) {
		NSURL *folder = [root URLByAppendingPathComponent:name isDirectory:YES];
		if ([files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil]) {
			[folder setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
		}
	}
	for (NSString *name in [self backupExcludedFiles]) {
		NSURL *file = [root URLByAppendingPathComponent:name isDirectory:NO];
		if ([files fileExistsAtPath:file.path]) {
			[file setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
		}
	}
}

+ (BOOL)validFirebaseOptions:(NSDictionary *)options bundleId:(NSString *)bundleId {
	id appId = options[@"GOOGLE_APP_ID"];
	id apiKey = options[@"API_KEY"];
	id sender = options[@"GCM_SENDER_ID"];
	id project = options[@"PROJECT_ID"];
	id bundle = options[@"BUNDLE_ID"];
	for (id value in @[ appId ?: [NSNull null], apiKey ?: [NSNull null], sender ?: [NSNull null], project ?: [NSNull null], bundle ?: [NSNull null] ]) {
		if (![value isKindOfClass:[NSString class]]) {
			return NO;
		}
	}
	if (!AYMatches(@"1:[0-9]{6,20}:ios:[A-Fa-f0-9]{16,64}", appId) || !AYMatches(@"AIza[A-Za-z0-9_-]{35}", apiKey) ||
			!AYMatches(@"[0-9]{6,20}", sender) || !AYMatches(@"[a-z][a-z0-9-]{4,62}", project)) {
		return NO;
	}
	NSArray *parts = [(NSString *)appId componentsSeparatedByString:@":"];
	return parts.count > 1 && [parts[1] isEqualToString:sender] && [bundle isEqualToString:bundleId];
}

@end

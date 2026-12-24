package com.aamirazeez.afteryou.nativebridge

/** FCM values are strings. This deliberately accepts only the agreed hint schema. */
internal object NotificationPolicy {
    private val keys = setOf("schema_version", "event_id", "kind", "room_id", "room_family", "revision", "binding_epoch")
    private val friendKeys = setOf("schema_version", "event_id", "kind", "host_id", "room_id", "room_family", "publication_epoch", "binding_epoch")
    private val pollenKeys = setOf("schema_version", "event_id", "kind", "amount", "binding_epoch")
    private val gaveUpKeys = setOf("schema_version", "event_id", "kind", "duel_id", "binding_epoch")
    private val leftKeys = setOf("schema_version", "event_id", "kind", "room_id", "binding_epoch")
    private val matchKeys = setOf("schema_version", "event_id", "kind", "mode", "target_id", "binding_epoch")
    private val socialKeys = setOf("schema_version", "event_id", "kind", "binding_epoch")
    private val opaque = Regex("[A-Za-z0-9_-]{16,128}")
    private val redoEvent = Regex("redo_[a-f0-9]{64}")
    /** The friend's answer to this player's redo request: its kind's word and the request id. */
    private val redoAnswerEvent = mapOf("redo_accepted" to Regex("redo_accepted_[a-f0-9]{64}"), "redo_declined" to Regex("redo_declined_[a-f0-9]{64}"))
    private val room = Regex("[A-Za-z0-9_-]{22}")
    private val integer = Regex("[1-9][0-9]{0,15}")
    private val pollenEvent = Regex("pollen_[a-f0-9]{32}")
    private val pollenAmount = Regex("[1-9][0-9]{0,6}")
    private val matchEvent = Regex("match_[a-f0-9]{32}")
    private val duelId = Regex("[a-f0-9]{32}")
    /** The monthly Full Journey Pollen the server just paid. It names no room. */
    const val POLLEN_KIND = "pollen_monthly"
    /** A queue just matched this player: its mode is "duel" or "friend", its target the duel or room made. */
    const val MATCH_KIND = "match_found"
    /** A duel teammate gave up and the duel is over for the pair. Its id is the 32 hex duel; the event id is "gaveup_" and that id. */
    const val GAVE_UP_KIND = "duel_partner_gave_up"
    /** A queue match room's other player closed it or erased their account. Its id is the room's 22 characters; the event id is "left_" and that id. */
    const val LEFT_KIND = "match_partner_left"
    /**
     * A friend request, its acceptance, a duel team invite and a duel result. They name no player, room or duel: the
     * event id is the kind's word, "_" and 32 hex. A kind this build does not list is not parsed, so newer kinds are dropped.
     */
    val SOCIAL_WORDS = mapOf("friend_request" to "freq", "friend_accepted" to "facc", "duel_invite" to "dinv", "duel_result" to "dres")
    const val MAX_REVISION = 9_007_199_254_740_991L
    const val MAX_EVENTS = 256
    const val MAX_ROOMS = 128
    const val RETENTION_MS = 7L * 24 * 60 * 60 * 1000

    fun validEpoch(value: String) = value.matches(Regex("[A-Za-z0-9_-]{22}"))
    fun validEventId(value: String) = opaque.matches(value)
    fun validToken(value: String) = value.length in 16..4096 && value.all { it.code in 33..126 }

    fun parse(data: Map<String, String>): TurnNotification? {
        if (data.values.sumOf { it.length } > 1024) return null
        // Its own exact key set, checked before any room key is read.
        if (data.keys == pollenKeys) return parsePollen(data)
        if (data.keys == matchKeys) return parseMatch(data)
        if (data.keys == gaveUpKeys) return parseGaveUp(data)
        if (data.keys == leftKeys) return parseLeft(data)
        if (data.keys == socialKeys) return parseSocial(data)
        if (data.keys != keys && data.keys != friendKeys) return null
        if (data["schema_version"] != "1") return null
        val event = data.getValue("event_id")
        val kind = data.getValue("kind")
        val roomId = data.getValue("room_id")
        val family = data.getValue("room_family")
        val epoch = data.getValue("binding_epoch")
        val hosting = kind == "friend_room_available"
        if (hosting && (data.keys != friendKeys || !room.matches(data.getValue("host_id")))) return null
        if (!hosting && data.keys != keys) return null
        val rawRevision = data.getValue(if (hosting) "publication_epoch" else "revision")
        if (!validEventId(event) || !room.matches(roomId) || !validEpoch(epoch)) return null
        if (kind !in setOf("turn_ready", "friend_room_available", "redo_requested", "redo_accepted", "redo_declined") || family !in setOf("legacy", "relay")) return null
        if (kind == "redo_requested" && !redoEvent.matches(event)) return null
        if (redoAnswerEvent[kind]?.matches(event) == false) return null
        if (!integer.matches(rawRevision)) return null
        val revision = rawRevision.toLongOrNull() ?: return null
        if (revision > MAX_REVISION) return null
        if (hosting && event != data.getValue("host_id") + "_" + rawRevision) return null
        return TurnNotification(event, kind, roomId, family, revision, epoch)
    }

    private fun parseGaveUp(data: Map<String, String>): TurnNotification? {
        if (data["schema_version"] != "1" || data["kind"] != GAVE_UP_KIND) return null
        val event = data.getValue("event_id")
        val duel = data.getValue("duel_id")
        val epoch = data.getValue("binding_epoch")
        if (!duelId.matches(duel) || event != "gaveup_$duel" || !validEpoch(epoch)) return null
        return TurnNotification.gaveUp(event, duel, epoch)
    }

    private fun parseSocial(data: Map<String, String>): TurnNotification? {
        val kind = data.getValue("kind")
        val word = SOCIAL_WORDS[kind] ?: return null
        val event = data.getValue("event_id")
        val epoch = data.getValue("binding_epoch")
        if (data["schema_version"] != "1" || !Regex("${word}_[a-f0-9]{32}").matches(event) || !validEpoch(epoch)) return null
        return TurnNotification.social(event, kind, epoch)
    }

    private fun parseLeft(data: Map<String, String>): TurnNotification? {
        if (data["schema_version"] != "1" || data["kind"] != LEFT_KIND) return null
        val event = data.getValue("event_id")
        val roomId = data.getValue("room_id")
        val epoch = data.getValue("binding_epoch")
        if (!room.matches(roomId) || event != "left_$roomId" || !validEpoch(epoch)) return null
        return TurnNotification.left(event, roomId, epoch)
    }

    private fun parseMatch(data: Map<String, String>): TurnNotification? {
        if (data["schema_version"] != "1" || data["kind"] != MATCH_KIND) return null
        val event = data.getValue("event_id")
        val mode = data.getValue("mode")
        val target = data.getValue("target_id")
        val epoch = data.getValue("binding_epoch")
        if (!matchEvent.matches(event) || !validEpoch(epoch)) return null
        if (!(if (mode == "duel") duelId.matches(target) else mode == "friend" && room.matches(target))) return null
        return TurnNotification.match(event, mode, target, epoch)
    }

    private fun parsePollen(data: Map<String, String>): TurnNotification? {
        if (data["schema_version"] != "1" || data["kind"] != POLLEN_KIND) return null
        val event = data.getValue("event_id")
        val amount = data.getValue("amount")
        val epoch = data.getValue("binding_epoch")
        if (!pollenEvent.matches(event) || !validEventId(event) || !pollenAmount.matches(amount) || !validEpoch(epoch)) return null
        return TurnNotification.pollen(event, amount.toLong(), epoch)
    }
}

/**
 * One stored hint, in the ledger's row shape. A room hint fills every field. A monthly Pollen
 * hint names no room: its roomId and family are empty and revision holds its amount, so the
 * stored rows keep the schema older versions wrote and read.
 */
internal data class TurnNotification(
    val eventId: String,
    val kind: String,
    val roomId: String,
    val family: String,
    val revision: Long,
    val epoch: String
) {
    companion object {
        fun pollen(eventId: String, amount: Long, epoch: String) =
            TurnNotification(eventId, NotificationPolicy.POLLEN_KIND, "", "", amount, epoch)
        /** A teammate's give-up fills roomId with the duel id; it has no family or revision. */
        fun gaveUp(eventId: String, duelId: String, epoch: String) =
            TurnNotification(eventId, NotificationPolicy.GAVE_UP_KIND, duelId, "", 0, epoch)
        /** A queue room partner's leave fills roomId with the room id; it has no family or revision. */
        fun left(eventId: String, roomId: String, epoch: String) =
            TurnNotification(eventId, NotificationPolicy.LEFT_KIND, roomId, "", 0, epoch)
        /** A social alert has no room, family or revision: the kind and its event id are all there is. */
        fun social(eventId: String, kind: String, epoch: String) =
            TurnNotification(eventId, kind, "", "", 0, epoch)
        /** A found match fills roomId with the duel or room id and family with its mode; it has no revision. */
        fun match(eventId: String, mode: String, targetId: String, epoch: String) =
            TurnNotification(eventId, NotificationPolicy.MATCH_KIND, targetId, mode, 0, epoch)
    }
    val isPollen: Boolean get() = kind == NotificationPolicy.POLLEN_KIND
    val isMatch: Boolean get() = kind == NotificationPolicy.MATCH_KIND
    val isGaveUp: Boolean get() = kind == NotificationPolicy.GAVE_UP_KIND
    val isLeft: Boolean get() = kind == NotificationPolicy.LEFT_KIND
    val isSocial: Boolean get() = kind in NotificationPolicy.SOCIAL_WORDS
    /** "duel" or "friend", for a found match only. */
    val mode: String get() = family
    /** The Pollen paid, for a monthly Pollen hint only. */
    val amount: Long get() = revision

    fun fields(): Map<String, String> = if (isPollen) mapOf(
        "schema_version" to "1", "event_id" to eventId, "kind" to kind, "amount" to amount.toString(), "binding_epoch" to epoch
    ) else if (isGaveUp) mapOf(
        "schema_version" to "1", "event_id" to eventId, "kind" to kind, "duel_id" to roomId, "binding_epoch" to epoch
    ) else if (isSocial) mapOf(
        "schema_version" to "1", "event_id" to eventId, "kind" to kind, "binding_epoch" to epoch
    ) else if (isLeft) mapOf(
        "schema_version" to "1", "event_id" to eventId, "kind" to kind, "room_id" to roomId, "binding_epoch" to epoch
    ) else if (isMatch) mapOf(
        "schema_version" to "1", "event_id" to eventId, "kind" to kind, "mode" to mode, "target_id" to roomId, "binding_epoch" to epoch
    ) else if (kind == "friend_room_available") mapOf(
        "schema_version" to "1", "event_id" to eventId, "kind" to kind, "host_id" to eventId.substringBeforeLast("_"),
        "room_id" to roomId, "room_family" to family, "publication_epoch" to revision.toString(), "binding_epoch" to epoch
    ) else mapOf("schema_version" to "1", "event_id" to eventId, "kind" to kind,
        "room_id" to roomId, "room_family" to family, "revision" to revision.toString(), "binding_epoch" to epoch)
}

package com.aamirazeez.afteryou.nativebridge

import android.app.Activity
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.SnapshotsClient
import com.google.android.gms.games.leaderboard.LeaderboardVariant
import com.google.android.gms.games.snapshot.Snapshot
import com.google.android.gms.games.snapshot.SnapshotMetadata
import com.google.android.gms.games.snapshot.SnapshotMetadataChange
import java.util.concurrent.Executor

/** An open Saved Games slot: its bytes and, in a conflict, the other copy's bytes. */
internal class OpenedSnapshot(val snapshot: Any, val data: ByteArray, val conflict: Any?, val conflictData: ByteArray?)

/** What the bridge needs from Play Games. Callbacks carry a result or a Google status code. */
internal interface GamesClient {
    fun available(): Boolean
    fun authenticate(interactive: Boolean, done: (Boolean?, Int?) -> Unit)
    fun playerId(done: (String?, Int?) -> Unit)
    /** The Play Games display (gamer) name only; read only for the game's player_name request. */
    fun playerName(done: (String?, Int?) -> Unit)
    fun serverAuthCode(webClientId: String, done: (String?, Int?) -> Unit)
    fun open(name: String, done: (OpenedSnapshot?, Int?) -> Unit)
    fun resolve(opened: OpenedSnapshot, bytes: ByteArray, done: (OpenedSnapshot?, Int?) -> Unit)
    fun commit(opened: OpenedSnapshot, bytes: ByteArray, description: String, done: (Boolean, Int?) -> Unit)
    fun discard(opened: OpenedSnapshot, done: (Boolean) -> Unit)
    /** Deletes every saved game with this name from the player's account (account deletion); true also when none exists. */
    fun deleteByName(name: String, done: (Boolean, Int?) -> Unit)
    /** A chapter time on one leaderboard (milliseconds on a Time board). */
    fun submitScore(boardId: String, score: Long, done: (Boolean, Int?) -> Unit)
    /** Opens Play Games' own screen of one leaderboard, all time, public. Answers once it is started. */
    fun showBoard(boardId: String, done: (Boolean, Int?) -> Unit)
    /** Unlocks one achievement; Play Games ignores one already unlocked. */
    fun unlockAchievement(achievementId: String, done: (Boolean, Int?) -> Unit)
}

/**
 * Play Games Services v2 through Google's own SDK. The SDK is initialised on first use (the
 * game asks a few seconds after launch), never at process start: the merged manifest removes
 * PlayGamesInitProvider (see the plugin manifest and build-android.ps1). A build without a
 * Play Games project id is never initialised and reports unavailable.
 */
internal class GooglePlayGamesClient(private val activity: Activity, private val worker: Executor) : GamesClient {
    private val context = activity.applicationContext
    private val appId: String = try { context.getString(R.string.game_services_project_id) } catch (_: Exception) { "" }
    @Volatile private var initialized = false

    private fun ready(): Boolean {
        if (!PlayGamesPolicy.configured(appId)) return false
        if (!initialized) synchronized(this) {
            if (!initialized) { PlayGamesSdk.initialize(context); initialized = true }
        }
        return true
    }
    private fun status(error: Exception?): Int? = (error as? ApiException)?.statusCode

    override fun available(): Boolean = try {
        PlayGamesPolicy.configured(appId) &&
            GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context) == ConnectionResult.SUCCESS
    } catch (_: Exception) { false }

    override fun authenticate(interactive: Boolean, done: (Boolean?, Int?) -> Unit) {
        if (!ready()) { done(null, 10); return }
        val client = PlayGames.getGamesSignInClient(activity)
        val task = if (interactive) client.signIn() else client.isAuthenticated()
        task.addOnCompleteListener { result ->
            if (result.isSuccessful) done(result.result?.isAuthenticated == true, null) else done(null, status(result.exception))
        }
    }

    override fun playerId(done: (String?, Int?) -> Unit) {
        if (!ready()) { done(null, 10); return }
        PlayGames.getPlayersClient(activity).currentPlayerId.addOnCompleteListener { result ->
            if (result.isSuccessful && !result.result.isNullOrEmpty()) done(result.result, null) else done(null, status(result.exception))
        }
    }

    override fun playerName(done: (String?, Int?) -> Unit) {
        if (!ready()) { done(null, 10); return }
        // Only the display name is read from the Player; nothing else on it is kept or passed on.
        PlayGames.getPlayersClient(activity).currentPlayer.addOnCompleteListener { result ->
            if (result.isSuccessful) done(result.result?.displayName, null) else done(null, status(result.exception))
        }
    }

    override fun serverAuthCode(webClientId: String, done: (String?, Int?) -> Unit) {
        if (!ready()) { done(null, 10); return }
        // Default scopes only (games_lite, drive.appdata): no extra consent screen.
        PlayGames.getGamesSignInClient(activity).requestServerSideAccess(webClientId, false).addOnCompleteListener { result ->
            if (result.isSuccessful && !result.result.isNullOrEmpty()) done(result.result, null) else done(null, status(result.exception))
        }
    }

    private fun snapshots() = PlayGames.getSnapshotsClient(activity)

    private fun read(result: SnapshotsClient.DataOrConflict<Snapshot>?): OpenedSnapshot? = try {
        if (result == null) null
        else if (result.isConflict) {
            val conflict = result.conflict ?: return null
            OpenedSnapshot(conflict.snapshot, conflict.snapshot.snapshotContents.readFully() ?: ByteArray(0), conflict,
                conflict.conflictingSnapshot.snapshotContents.readFully() ?: ByteArray(0))
        } else {
            val snapshot = result.data ?: return null
            OpenedSnapshot(snapshot, snapshot.snapshotContents.readFully() ?: ByteArray(0), null, null)
        }
    } catch (_: Exception) { null }

    override fun open(name: String, done: (OpenedSnapshot?, Int?) -> Unit) {
        if (!ready()) { done(null, 10); return }
        // Manual resolution: the game joins both copies itself, so no progress is dropped by a policy.
        snapshots().open(name, true, SnapshotsClient.RESOLUTION_POLICY_MANUAL).addOnCompleteListener(worker) { result ->
            if (!result.isSuccessful) done(null, status(result.exception)) else done(read(result.result), null)
        }
    }

    override fun resolve(opened: OpenedSnapshot, bytes: ByteArray, done: (OpenedSnapshot?, Int?) -> Unit) {
        val conflict = opened.conflict as? SnapshotsClient.SnapshotConflict
        if (conflict == null || !ready()) { done(null, null); return }
        val snapshot = conflict.snapshot
        if (!snapshot.snapshotContents.writeBytes(bytes)) { done(null, null); return }
        snapshots().resolveConflict(conflict.conflictId, snapshot).addOnCompleteListener(worker) { result ->
            if (!result.isSuccessful) done(null, status(result.exception)) else done(read(result.result), null)
        }
    }

    override fun commit(opened: OpenedSnapshot, bytes: ByteArray, description: String, done: (Boolean, Int?) -> Unit) {
        val snapshot = opened.snapshot as? Snapshot
        if (snapshot == null || opened.conflict != null || !ready() || !snapshot.snapshotContents.writeBytes(bytes)) { done(false, null); return }
        val change = SnapshotMetadataChange.Builder().setDescription(description).build()
        snapshots().commitAndClose(snapshot, change).addOnCompleteListener(worker) { result -> done(result.isSuccessful, status(result.exception)) }
    }

    override fun discard(opened: OpenedSnapshot, done: (Boolean) -> Unit) {
        val snapshot = opened.snapshot as? Snapshot
        if (snapshot == null || !ready()) { done(false); return }
        snapshots().discardAndClose(snapshot).addOnCompleteListener(worker) { result -> done(result.isSuccessful) }
    }

    override fun deleteByName(name: String, done: (Boolean, Int?) -> Unit) {
        if (!ready()) { done(false, 10); return }
        snapshots().load(true).addOnCompleteListener(worker) { listed ->
            if (!listed.isSuccessful) { done(false, status(listed.exception)); return@addOnCompleteListener }
            // A conflict leaves two saved games under one name: both go.
            val matches = ArrayList<SnapshotMetadata>()
            try {
                val buffer = listed.result?.get()
                if (buffer != null) {
                    try { for (item in buffer) if (item.uniqueName == name) matches.add(item.freeze()) } finally { buffer.release() }
                }
            } catch (_: Exception) { done(false, null); return@addOnCompleteListener }
            deleteAll(matches, done)
        }
    }

    private fun deleteAll(left: List<SnapshotMetadata>, done: (Boolean, Int?) -> Unit) {
        val next = left.firstOrNull()
        if (next == null) { done(true, null); return }
        snapshots().delete(next).addOnCompleteListener(worker) { result ->
            if (result.isSuccessful) deleteAll(left.drop(1), done) else done(false, status(result.exception))
        }
    }

    override fun submitScore(boardId: String, score: Long, done: (Boolean, Int?) -> Unit) {
        if (!ready()) { done(false, 10); return }
        // Immediate, so a failure is known now and the game tries again at its next moment.
        PlayGames.getLeaderboardsClient(activity).submitScoreImmediate(boardId, score).addOnCompleteListener(worker) { result ->
            done(result.isSuccessful, status(result.exception))
        }
    }

    override fun showBoard(boardId: String, done: (Boolean, Int?) -> Unit) {
        if (!ready()) { done(false, 10); return }
        PlayGames.getLeaderboardsClient(activity).getLeaderboardIntent(boardId, LeaderboardVariant.TIME_SPAN_ALL_TIME, LeaderboardVariant.COLLECTION_PUBLIC)
            .addOnCompleteListener { result ->
                // Main thread: the listener runs there by default, as starting an Activity needs.
                val intent = if (result.isSuccessful) result.result else null
                if (intent == null) { done(false, status(result.exception)); return@addOnCompleteListener }
                try { activity.startActivityForResult(intent, PlayGamesPolicy.SHOW_BOARD_REQUEST); done(true, null) } catch (_: Exception) { done(false, null) }
            }
    }

    override fun unlockAchievement(achievementId: String, done: (Boolean, Int?) -> Unit) {
        if (!ready()) { done(false, 10); return }
        // Immediate, so a failure is known now and the game tries again at its next moment.
        PlayGames.getAchievementsClient(activity).unlockImmediate(achievementId).addOnCompleteListener(worker) { result ->
            done(result.isSuccessful, status(result.exception))
        }
    }
}

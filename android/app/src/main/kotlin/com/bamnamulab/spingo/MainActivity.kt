package com.bamnamulab.spingo

import android.content.ActivityNotFoundException
import android.os.Bundle
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.leaderboard.LeaderboardVariant
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var rewarded: RewardedContinue? = null
    private var leaderboardRequest = 0
    private val leaderboardId get() = getString(R.string.leaderboard_spingo_world_ranking)
    private val playGamesConfigured get() =
        packageName == getString(R.string.package_name) &&
            getString(R.string.app_id).isNotBlank() && leaderboardId.isNotBlank()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (playGamesConfigured) PlayGamesSdk.initialize(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        rewarded = RewardedContinue(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "spingo/leaderboard")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "cancel" -> {
                        leaderboardRequest++
                        result.success(null)
                    }
                    "show" -> {
                        val score = call.argument<Number>("score")?.toLong()
                        val interactive = call.argument<Boolean>("interactive") == true
                        if (!playGamesConfigured) {
                            result.error("not_configured", "Play Games is not configured", null)
                        } else if (score == null || score < 0) {
                            result.success(false)
                        } else {
                            showLeaderboard(leaderboardId, score, interactive, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        leaderboardRequest++
        rewarded?.dispose()
        rewarded = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun showLeaderboard(
        id: String, score: Long, interactive: Boolean, result: MethodChannel.Result
    ) {
        // A silent submission must never supersede an explicit tap or need
        // an Activity result. Cancel only outstanding interactive requests.
        val request = if (interactive) ++leaderboardRequest else leaderboardRequest
        fun active() = (!interactive || request == leaderboardRequest) && !isFinishing && !isDestroyed
        val signIn = PlayGames.getGamesSignInClient(this)

        fun open() {
            if (!active()) {
                result.success(false)
                return
            }
            val boards = PlayGames.getLeaderboardsClient(this)
            // Do not put a leaderboard activity on top of the continue offer.
            if (!interactive) {
                boards.submitScore(id, score)
                result.success(true)
                return
            }
            boards.submitScoreImmediate(id, score).continueWithTask { submitted ->
                submitted.getResult()
                boards.getLeaderboardIntent(
                    id, LeaderboardVariant.TIME_SPAN_ALL_TIME, LeaderboardVariant.COLLECTION_PUBLIC
                )
            }.addOnCompleteListener { board ->
                if (active() && board.isSuccessful && hasWindowFocus()) {
                    try {
                        startActivityForResult(board.result, 701)
                        result.success(true)
                    } catch (_: ActivityNotFoundException) {
                        result.success(false)
                    }
                } else {
                    result.success(false)
                }
            }
        }

        signIn.isAuthenticated.addOnCompleteListener { session ->
            if (!active()) {
                result.success(false)
            } else if (session.isSuccessful && session.result.isAuthenticated) {
                open()
            } else if (interactive) {
                signIn.signIn().addOnCompleteListener { signedIn ->
                    if (signedIn.isSuccessful && signedIn.result.isAuthenticated) open()
                    else result.success(false)
                }
            } else {
                result.success(false)
            }
        }
    }
}

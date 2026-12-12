package com.bamnamulab.spingo

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.google.android.gms.ads.AdError
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.AgeRestrictedTreatment
import com.google.android.gms.ads.FullScreenContentCallback
import com.google.android.gms.ads.LoadAdError
import com.google.android.gms.ads.MobileAds
import com.google.android.gms.ads.RequestConfiguration
import com.google.android.gms.ads.rewarded.RewardedAd
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback
import com.google.android.ump.ConsentInformation
import com.google.android.ump.ConsentRequestParameters
import com.google.android.ump.UserMessagingPlatform
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Android only. Consent refresh is silent. No ad request until the user opts in. */
internal class RewardedContinue(
    private val activity: Activity,
    messenger: BinaryMessenger
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "spingo/rewarded")
    private val handler = Handler(Looper.getMainLooper())
    private val consent = UserMessagingPlatform.getConsentInformation(activity)
    private val unit = activity.getString(R.string.rewarded_unit_id)
    private val audience = activity.getString(R.string.ad_audience)
    private val demo = unit == "ca-app-pub-3940256099942544/5224354917"
    private var updated = false
    private var disposed = false
    private var loading: MethodChannel.Result? = null
    private var loaded: RewardedAd? = null
    private var showing: MethodChannel.Result? = null
    private val timeout = Runnable { cancelLoad() }

    init { channel.setMethodCallHandler(this) }

    private fun active() = !disposed && !activity.isFinishing && !activity.isDestroyed
    private fun allowed() = demo || (updated && consent.canRequestAds())
    private fun needsPrivacy() = !demo && consent.privacyOptionsRequirementStatus ==
        ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED

    private fun update(done: (Boolean) -> Unit) {
        if (demo || updated) {
            done(true)
            return
        }
        val params = ConsentRequestParameters.Builder()
            .setTagForUnderAgeOfConsent(audience == "child")
            .build()
        consent.requestConsentInfoUpdate(activity, params, {
            updated = true
            done(true)
        }, { done(false) })
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "privacyRequired" -> update { if (!disposed) result.success(needsPrivacy()) }
            "privacy" -> {
                if (!active() || !needsPrivacy() || showing != null || loading != null) {
                    result.success(false)
                    return
                }
                loaded = null
                UserMessagingPlatform.showPrivacyOptionsForm(activity) { error ->
                    if (!disposed) result.success(error == null)
                }
            }
            "load" -> {
                if (!active() || loading != null || showing != null || unit.isBlank()) {
                    result.success(false)
                    return
                }
                loaded = null
                loading = result
                update { ok ->
                    if (loading !== result) return@update
                    if (!ok || !active() || !activity.hasWindowFocus()) cancelLoad()
                    else if (demo) load(result)
                    else UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity) { error ->
                        if (loading === result) {
                            if (error == null && allowed() && active()) load(result)
                            else cancelLoad()
                        }
                    }
                }
            }
            "show" -> show(result, call.argument<Boolean>("muted") == true)
            "cancel" -> {
                cancelLoad()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun load(result: MethodChannel.Result) {
        handler.postDelayed(timeout, 18000)
        val treatment = when (audience) {
            "adult" -> AgeRestrictedTreatment.UNSPECIFIED
            "teen" -> AgeRestrictedTreatment.TEEN
            else -> AgeRestrictedTreatment.CHILD
        }
        val config = MobileAds.getRequestConfiguration().toBuilder()
            .setAgeRestrictedTreatment(treatment)
            .setMaxAdContentRating(RequestConfiguration.MAX_AD_CONTENT_RATING_G)
            .setPublisherPrivacyPersonalizationState(
                RequestConfiguration.PublisherPrivacyPersonalizationState.DISABLED
            ).build()
        MobileAds.setRequestConfiguration(config)
        MobileAds.putPublisherFirstPartyIdEnabled(false)
        MobileAds.initialize(activity.applicationContext) {
            handler.post {
                if (loading !== result) return@post
                if (!active() || !allowed()) {
                    cancelLoad()
                    return@post
                }
                RewardedAd.load(activity, unit, AdRequest.Builder().build(),
                    object : RewardedAdLoadCallback() {
                        override fun onAdLoaded(ad: RewardedAd) {
                            if (loading !== result) return
                            handler.removeCallbacks(timeout)
                            loaded = ad
                            loading = null
                            result.success(true)
                        }

                        override fun onAdFailedToLoad(error: LoadAdError) {
                            if (loading === result) cancelLoad()
                        }
                    })
            }
        }
    }

    private fun cancelLoad() {
        handler.removeCallbacks(timeout)
        loaded = null
        val pending = loading
        loading = null
        pending?.success(false)
    }

    private fun show(result: MethodChannel.Result, muted: Boolean) {
        val ad = loaded
        loaded = null
        if (ad == null || !active() || !activity.hasWindowFocus() || !allowed() || showing != null) {
            result.success("failed")
            return
        }
        showing = result
        // For Google-served ads onUserEarnedReward precedes dismissal. Never
        // resume underneath a fullscreen activity or pay on dismissal alone.
        var earned = false
        fun finish(outcome: String) {
            if (showing !== result) return
            showing = null
            result.success(outcome)
        }
        ad.fullScreenContentCallback = object : FullScreenContentCallback() {
            override fun onAdDismissedFullScreenContent() {
                finish(if (earned) "earned" else "skipped")
            }
            override fun onAdFailedToShowFullScreenContent(error: AdError) {
                finish("failed")
            }
        }
        MobileAds.setAppMuted(muted)
        ad.setImmersiveMode(true)
        try {
            ad.show(activity) { earned = true }
        } catch (_: RuntimeException) {
            finish("failed")
        }
    }

    fun dispose() {
        disposed = true
        cancelLoad()
        showing?.success("failed")
        showing = null
        channel.setMethodCallHandler(null)
    }
}

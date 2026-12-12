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
    messenger: BinaryMessenger,
    private val handler: Handler = Handler(Looper.getMainLooper())
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "spingo/rewarded")
    private val consent = UserMessagingPlatform.getConsentInformation(activity)
    private val unit = activity.getString(R.string.rewarded_unit_id)
    private val audience = activity.getString(R.string.ad_audience)
    private val demo = unit == "ca-app-pub-3940256099942544/5224354917"
    private var updated = false
    private var disposed = false
    private var loading: MethodChannel.Result? = null
    private var loaded: RewardedAd? = null
    private var showing: MethodChannel.Result? = null
    private var sdkReady = false
    private val initTimeout = Runnable { cancelLoad("AD_INIT_TIMEOUT") }
    private val loadTimeout = Runnable { cancelLoad("AD_LOAD_TIMEOUT") }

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
                    if (!ok) cancelLoad("AD_CONSENT")
                    else if (!active() || !activity.hasWindowFocus()) cancelLoad("AD_FOCUS")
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
        if (sdkReady) {
            requestAd(result)
            return
        }
        // The SDK can take 30 seconds to initialize. The network timeout is
        // separate and starts only when we actually request a rewarded ad.
        handler.postDelayed(initTimeout, 35_000)
        try {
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
            MobileAds.initialize(activity.applicationContext) {
                handler.post {
                    if (loading !== result) return@post
                    handler.removeCallbacks(initTimeout)
                    sdkReady = true
                    requestAd(result)
                }
            }
        } catch (_: RuntimeException) {
            if (loading === result) cancelLoad("AD_INIT")
        }
    }

    private fun requestAd(result: MethodChannel.Result) {
        if (loading !== result) return
        if (!active() || !allowed() || !activity.hasWindowFocus()) {
            cancelLoad("AD_FOCUS")
            return
        }
        // GMA requires initialization before this setting. Do not request
        // an ad if the SDK could not persist the opt-out.
        val optedOut = try {
            MobileAds.putPublisherFirstPartyIdEnabled(false)
        } catch (_: RuntimeException) {
            false
        }
        if (!optedOut) {
            cancelLoad("AD_PRIVACY")
            return
        }
        handler.postDelayed(loadTimeout, 18_000)
        try {
            RewardedAd.load(activity, unit, AdRequest.Builder().build(),
                object : RewardedAdLoadCallback() {
                    override fun onAdLoaded(ad: RewardedAd) {
                        if (loading !== result) return
                        handler.removeCallbacks(loadTimeout)
                        loaded = ad
                        loading = null
                        result.success(true)
                    }

                    override fun onAdFailedToLoad(error: LoadAdError) {
                        if (loading === result) cancelLoad("AD_LOAD_${error.code}")
                    }
                })
        } catch (_: RuntimeException) {
            if (loading === result) cancelLoad("AD_LOAD")
        }
    }

    private fun cancelLoad(code: String? = null) {
        handler.removeCallbacks(initTimeout)
        handler.removeCallbacks(loadTimeout)
        loaded = null
        val pending = loading
        loading = null
        if (demo && code != null) pending?.error(code, null, null)
        else pending?.success(false)
    }

    private fun show(result: MethodChannel.Result, muted: Boolean) {
        val ad = loaded
        loaded = null
        if (ad == null || !active() || !activity.hasWindowFocus() || !allowed() || showing != null) {
            if (demo) result.error("AD_NOT_READY", null, null)
            else result.success("failed")
            return
        }
        showing = result
        // For Google-served ads onUserEarnedReward precedes dismissal. Never
        // resume underneath a fullscreen activity or pay on dismissal alone.
        var earned = false
        fun finish(outcome: String, code: String? = null) {
            if (showing !== result) return
            showing = null
            if (demo && code != null) result.error(code, null, null)
            else result.success(outcome)
        }
        try {
            ad.fullScreenContentCallback = object : FullScreenContentCallback() {
                override fun onAdDismissedFullScreenContent() {
                    finish(if (earned) "earned" else "skipped")
                }
                override fun onAdFailedToShowFullScreenContent(error: AdError) {
                    finish("failed", "AD_SHOW_${error.code}")
                }
            }
            MobileAds.setAppMuted(muted)
            ad.setImmersiveMode(true)
            ad.show(activity) { earned = true }
        } catch (_: RuntimeException) {
            finish("failed", "AD_SHOW")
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

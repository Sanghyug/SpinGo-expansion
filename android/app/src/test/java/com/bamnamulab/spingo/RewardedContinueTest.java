package com.bamnamulab.spingo;

import static org.mockito.Mockito.*;

import android.app.Activity;
import android.os.Handler;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.RequestConfiguration;
import com.google.android.gms.ads.initialization.InitializationStatus;
import com.google.android.gms.ads.initialization.OnInitializationCompleteListener;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.UserMessagingPlatform;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import org.junit.After;
import org.junit.Before;
import org.junit.Test;
import org.mockito.ArgumentCaptor;
import org.mockito.MockedConstruction;
import org.mockito.MockedStatic;

/** Exercise the Android handler, including the asynchronous initialization boundary. */
public class RewardedContinueTest {
    private static final String DEMO = "ca-app-pub-3940256099942544/5224354917";
    private final Activity activity = mock(Activity.class);
    private final Handler handler = mock(Handler.class);
    private final MethodChannel.Result first = mock(MethodChannel.Result.class);
    private final MethodChannel.Result retry = mock(MethodChannel.Result.class);
    private final MockedStatic<MobileAds> sdk = mockStatic(MobileAds.class);
    private final MockedStatic<RewardedAd> ads = mockStatic(RewardedAd.class);
    private final MockedConstruction<AdRequest.Builder> builders =
            mockConstruction(AdRequest.Builder.class, (builder, context) -> {
                AdRequest request = mock(AdRequest.class);
                when(builder.build()).thenReturn(request);
            });
    private RewardedContinue bridge;

    @Before public void setup() {
        when(activity.getString(R.string.rewarded_unit_id)).thenReturn(DEMO);
        when(activity.getString(R.string.ad_audience)).thenReturn("child");
        when(activity.getApplicationContext()).thenReturn(activity);
        when(activity.hasWindowFocus()).thenReturn(true);
        when(handler.post(any(Runnable.class))).thenAnswer(call -> {
            call.getArgument(0, Runnable.class).run();
            return true;
        });
        RequestConfiguration config = new RequestConfiguration.Builder().build();
        sdk.when(MobileAds::getRequestConfiguration).thenReturn(config);
        sdk.when(() -> MobileAds.putPublisherFirstPartyIdEnabled(false)).thenReturn(true);
        try (MockedStatic<UserMessagingPlatform> ump = mockStatic(UserMessagingPlatform.class)) {
            ConsentInformation info = mock(ConsentInformation.class);
            ump.when(() -> UserMessagingPlatform.getConsentInformation(activity)).thenReturn(info);
            bridge = new RewardedContinue(activity, mock(BinaryMessenger.class), handler);
        }
    }

    @After public void teardown() {
        builders.close();
        ads.close();
        sdk.close();
    }

    private void load(MethodChannel.Result result) {
        bridge.onMethodCall(new MethodCall("load", null), result);
    }

    private OnInitializationCompleteListener initCallback() {
        ArgumentCaptor<OnInitializationCompleteListener> cb =
                ArgumentCaptor.forClass(OnInitializationCompleteListener.class);
        sdk.verify(() -> MobileAds.initialize(eq(activity), cb.capture()));
        return cb.getValue();
    }

    @Test public void firstRequestWaitsForInitializationAndOptOut() {
        load(first);
        OnInitializationCompleteListener ready = initCallback();
        sdk.verify(() -> MobileAds.putPublisherFirstPartyIdEnabled(false), never());
        ads.verifyNoInteractions();
        ready.onInitializationComplete(mock(InitializationStatus.class));
        sdk.verify(() -> MobileAds.putPublisherFirstPartyIdEnabled(false));
        ArgumentCaptor<RewardedAdLoadCallback> loaded =
                ArgumentCaptor.forClass(RewardedAdLoadCallback.class);
        ads.verify(() -> RewardedAd.load(eq(activity), eq(DEMO), any(AdRequest.class), loaded.capture()));
        loaded.getValue().onAdLoaded(mock(RewardedAd.class));
        verify(first).success(true);
    }

    @Test public void optOutExceptionDoesNotSendRequestOrBlockRetry() {
        sdk.when(() -> MobileAds.putPublisherFirstPartyIdEnabled(false))
                .thenThrow(new IllegalStateException()).thenReturn(true);
        load(first);
        initCallback().onInitializationComplete(mock(InitializationStatus.class));
        verify(first).error("AD_PRIVACY", null, null);
        ads.verifyNoInteractions();
        load(retry);
        sdk.verify(() -> MobileAds.initialize(eq(activity), any()), times(1));
        ads.verify(() -> RewardedAd.load(eq(activity), eq(DEMO), any(AdRequest.class), any()));
    }

    @Test public void canceledInitializationCannotLoadOverTheNextGame() {
        load(first);
        OnInitializationCompleteListener ready = initCallback();
        bridge.onMethodCall(new MethodCall("cancel", null), mock(MethodChannel.Result.class));
        ready.onInitializationComplete(mock(InitializationStatus.class));
        verify(first).success(false);
        verifyNoMoreInteractions(first);
        ads.verifyNoInteractions();
    }
}

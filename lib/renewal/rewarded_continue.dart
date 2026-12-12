import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Only Android has an AdMob placement. The game remains playable offline.
class RewardedContinue {
  static const _channel = MethodChannel('spingo/rewarded');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<T?> _call<T>(
    String method, {
    Object? args,
    ValueChanged<String>? onFailure,
  }) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (error) {
      // Only diagnostic codes from a demo placement may reach the results UI.
      if (RegExp(r'^AD_[A-Z_0-9]{1,24}$').hasMatch(error.code)) {
        onFailure?.call(error.code);
      }
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> privacyRequired() async =>
      await _call<bool>('privacyRequired') ?? false;
  static Future<bool> privacy() async => await _call<bool>('privacy') ?? false;

  static Future<bool> load({ValueChanged<String>? onFailure}) async =>
      await _call<bool>('load', onFailure: onFailure) ?? false;
  static Future<String?> show({
    required bool muted,
    ValueChanged<String>? onFailure,
  }) => _call<String>('show', args: {'muted': muted}, onFailure: onFailure);
  static Future<void> cancel() async {
    await _call<void>('cancel');
  }
}

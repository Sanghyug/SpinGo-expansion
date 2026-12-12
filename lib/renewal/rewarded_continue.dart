import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Only Android has an AdMob placement. The game remains playable offline.
class RewardedContinue {
  static const _channel = MethodChannel('spingo/rewarded');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<T?> _call<T>(String method, [Object? args]) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> privacyRequired() async =>
      await _call<bool>('privacyRequired') ?? false;
  static Future<bool> privacy() async => await _call<bool>('privacy') ?? false;

  static Future<bool> load() async => await _call<bool>('load') ?? false;
  static Future<String?> show({required bool muted}) =>
      _call<String>('show', {'muted': muted});
  static Future<void> cancel() async {
    await _call<void>('cancel');
  }
}

import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spingo/sound_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spingo/renewal/monkey_voice_gate.dart';

class AssetCache extends AudioCache {
  @override
  Future<String> loadPath(String fileName) async => fileName;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  const codec = StandardMethodCodec();
  Completer<void>? blockContext;
  double voiceTime = 0;
  Future<void> emit(String id, String event, {Object? value}) async {
    await messenger.handlePlatformMessage(
      'xyz.luan/audioplayers/events/$id',
      codec.encodeSuccessEnvelope({'event': event, 'value': value}),
      (_) {},
    );
  }

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AudioCache.instance = AssetCache();
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global/events'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async {
        calls.add(call);
        final a = call.arguments as Map;
        final id = a['playerId'] as String;
        if (call.method == 'create') {
          messenger.setMockMethodCallHandler(
            MethodChannel('xyz.luan/audioplayers/events/$id'),
            (call) async => null,
          );
        }
        if (call.method == 'setAudioContext' &&
            a['audioFocus'] == 0 &&
            blockContext != null) {
          await blockContext!.future;
        }
        if (call.method == 'setSourceUrl') {
          scheduleMicrotask(() => emit(id, 'audio.onPrepared', value: true));
        }
        if (call.method == 'getCurrentPosition') return 1234;
        if (call.method == 'getDuration') return 58000;
        return null;
      },
    );
  });
  tearDownAll(() {
    debugDefaultTargetPlatformOverride = null;
  });
  setUp(() async {
    await SoundManager.stopAllSfx();
    await SoundManager.stopBgm();
    if (SoundManager.isMuted) await SoundManager.toggleMute();
    calls.clear();
    SoundManager.voiceGate = MonkeyVoiceGate();
    voiceTime = 0;
    SoundManager.voiceClockSeconds = () => voiceTime;
    SoundManager.traceAudio = true;
    SoundManager.audioTrace.clear();
  });
  tearDown(() async {
    blockContext = null;
    await SoundManager.stopAllSfx();
    await SoundManager.stopBgm();
  });
  String latestMonkey() =>
      SoundManager.audioTrace.lastWhere(
            (e) => e['action'] == 'monkeyPlay',
          )['player']
          as String;
  List<MethodCall> bgmCalls(String id) =>
      calls.where((c) => (c.arguments as Map)['playerId'] == id).toList();
  test(
    '3 monkey completions never stop, duck or restart existing music',
    () async {
      await SoundManager.forceMainLoop();
      final id = (await SoundManager.snapshot())['bgmId'] as String;
      calls.clear();
      for (var i = 0; i < 3; i++) {
        await SoundManager.playMonkeySfx();
        final monkey = latestMonkey();
        expect(
          calls.any(
            (c) =>
                c.method == 'setAudioContext' &&
                (c.arguments as Map)['playerId'] == monkey &&
                (c.arguments as Map)['audioFocus'] == 0,
          ),
          true,
        );
        await emit(monkey, 'audio.onComplete');
        await Future<void>.delayed(Duration.zero);
        voiceTime += 13;
      }
      final methods = bgmCalls(id).map((c) => c.method).toList();
      expect(
        methods.where(
          (m) => [
            'stop',
            'pause',
            'resume',
            'setSourceUrl',
            'setVolume',
          ].contains(m),
        ),
        isEmpty,
      );
    },
  );
  test(
    'late completion after failure cannot restart; respawn starts music once',
    () async {
      await SoundManager.forceMainLoop();
      await SoundManager.playMonkeySfx();
      final old = latestMonkey();
      await SoundManager.stopBgm(reason: 'failure');
      await SoundManager.stopAllSfx();
      calls.clear();
      await emit(old, 'audio.onComplete');
      await Future<void>.delayed(Duration.zero);
      expect(calls.where((c) => c.method == 'resume'), isEmpty);
      await SoundManager.forceMainLoop();
      await SoundManager.requestMainLoop();
      final id = (await SoundManager.snapshot())['bgmId'] as String;
      expect(bgmCalls(id).where((c) => c.method == 'resume'), hasLength(1));
    },
  );
  test('pending effect is invalidated by pause and mute', () async {
    blockContext = Completer<void>();
    final pending = SoundManager.playMonkeySfx();
    await Future<void>.delayed(Duration.zero);
    SoundManager.invalidatePendingSfx();
    await SoundManager.stopBgm(reason: 'paused');
    blockContext!.complete();
    await pending;
    expect(
      SoundManager.audioTrace.where((e) => e['action'] == 'monkeyPlay'),
      isEmpty,
    );
    blockContext = null;
    await SoundManager.toggleMute();
    await SoundManager.playMonkeySfx();
    expect(
      SoundManager.audioTrace.where((e) => e['action'] == 'monkeyPlay'),
      isEmpty,
    );
  });
  test(
    'immediate lifecycle cancellation before effect setup prevents late start',
    () async {
      final pending = SoundManager.playMonkeySfx();
      SoundManager.invalidatePendingSfx();
      await pending;
      expect(
        SoundManager.audioTrace.where((e) => e['action'] == 'monkeyPlay'),
        isEmpty,
      );
    },
  );
  test('mute persists across settings restoration', () async {
    await SoundManager.toggleMute();
    expect(SoundManager.isMuted, true);
    await SoundManager.restoreSettings();
    expect(SoundManager.isMuted, true);
    await SoundManager.toggleMute();
    expect(
      (await SharedPreferences.getInstance()).getBool('spingo_muted'),
      false,
    );
  });
  test(
    'legacy stop argument never resurrects music while paused or muted',
    () async {
      await SoundManager.forceMainLoop();
      await SoundManager.playMonkeySfx();
      await SoundManager.stopBgm(reason: 'background');
      calls.clear();
      await SoundManager.stopMonkeySfx(restartBgm: true);
      expect(calls.where((c) => c.method == 'resume'), isEmpty);
      await SoundManager.toggleMute();
      calls.clear();
      await SoundManager.stopMonkeySfx(restartBgm: true);
      expect(calls.where((c) => c.method == 'resume'), isEmpty);
    },
  );
}

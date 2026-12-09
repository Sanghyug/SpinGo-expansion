// lib/sound_manager.dart
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'renewal/monkey_voice_gate.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

/// 게임 전역 사운드 매니저 (audioplayers ^6.x)
class SoundManager {
  static final AudioPlayer _bgm = AudioPlayer();
  static String? _currentBgm; // 현재 세팅된 BGM 파일명
  static bool _muted = false;

  static bool get isMuted => _muted;
  static Future<void> restoreSettings() async {
    _muted =
        (await SharedPreferences.getInstance()).getBool('spingo_muted') ??
        _muted;
  }

  static final _voiceClock = Stopwatch()..start();
  static double Function() voiceClockSeconds = () =>
      _voiceClock.elapsedMicroseconds / 1000000;
  static MonkeyVoiceGate voiceGate = MonkeyVoiceGate();
  static int _bgmEpoch = 0, _sfxEpoch = 0, _monkeyEpoch = 0;
  static Future<void>? _bgmContext;
  static StreamSubscription<void>? _monkeyComplete;
  static bool traceAudio = const bool.fromEnvironment('SPINGO_AUDIO_TRACE');
  static final List<Map<String, Object?>> audioTrace = [];
  static void Function(Map<String, Object?>)? traceSink;
  static void recordAudio(
    String action, [
    Map<String, Object?> details = const {},
  ]) {
    if (!traceAudio) return;
    final entry = <String, Object?>{
      'wallMicros': DateTime.now().microsecondsSinceEpoch,
      'action': action,
      'bgmState': _bgm.state.name,
      'muted': _muted,
      'bgmId': _bgm.playerId,
      ...details,
    };
    if (audioTrace.length >= 256) audioTrace.removeAt(0);
    audioTrace.add(entry);
    traceSink?.call(entry);
  }

  static Future<Map<String, Object?>> snapshot() async => {
    'bgmId': _bgm.playerId,
    'bgm': _bgm.state.name,
    'positionMs': (await _bgm.getCurrentPosition())?.inMilliseconds,
    'muted': _muted,
    'monkey': _monkeyPlayer?.state.name,
  };
  // Only BGM requests audio focus. SFX mix into the same app without taking it.
  static final _musicContext = AudioContext(
    android: const AudioContextAndroid(
      usageType: AndroidUsageType.game,
      audioFocus: AndroidAudioFocus.gain,
    ),
  );
  static final _effectContext = AudioContext(
    android: const AudioContextAndroid(
      usageType: AndroidUsageType.game,
      contentType: AndroidContentType.sonification,
      audioFocus: AndroidAudioFocus.none,
    ),
  );
  static void invalidatePendingSfx() {
    _sfxEpoch++;
    _monkeyEpoch++;
  }

  static Future<void> _initOnce() async {
    await (_bgmContext ??= _bgm.setAudioContext(_musicContext));
    await _bgm.setReleaseMode(ReleaseMode.loop);
    await _bgm.setVolume(_muted ? 0.0 : 1.0);
  }

  /// 내부 공통: 주어진 파일을 루프로 "확실히" 재생
  static Future<void> _startLoop(String file, {bool force = false}) async {
    final epoch = ++_bgmEpoch;
    await _initOnce();
    if (epoch != _bgmEpoch) return;

    // 1. 현재 재생 중인 BGM과 같고, 실제로 재생 중이라면 건너뜀 (끊김 방지)
    if (!force && _currentBgm == file && _bgm.state == PlayerState.playing) {
      recordAudio('bgmReuse', {'file': file});
      return;
    }

    // 2. 다른 곡이거나 멈춰있다면 정지 후 재설정
    await _bgm.stop();
    if (epoch != _bgmEpoch) return;
    _currentBgm = file;

    await _bgm.setReleaseMode(ReleaseMode.loop);
    await _bgm.setVolume(_muted ? 0.0 : 1.0);

    // ▼▼▼ [핵심 수정] resume() 대신 play() 사용! ▼▼▼
    // play()는 소스 설정과 재생을 동시에 처리하며, 멈춘 상태에서도 확실하게 시작합니다.
    if (epoch != _bgmEpoch) return;
    recordAudio('bgmPlay', {'file': file, 'force': force});
    await _bgm.play(AssetSource('audio/$file'));
  }

  static Future<void> requestWelcomeLoop() => _startLoop('welcome.mp3');

  static Future<void> requestMainLoop() => _startLoop('main.mp3');

  static Future<void> forceMainLoop() => _startLoop('main.mp3', force: true);

  static Future<void> forceWelcomeLoop() =>
      _startLoop('welcome.mp3', force: true);

  static Future<void> stopBgm({String reason = 'show state'}) async {
    _bgmEpoch++;
    recordAudio('bgmStop', {'reason': reason});
    await _bgm.stop();
  }

  static Future<void> toggleMute() async {
    _muted = !_muted;
    await (await SharedPreferences.getInstance()).setBool(
      'spingo_muted',
      _muted,
    );
    if (_muted) invalidatePendingSfx();
    recordAudio('mute', {'value': _muted});
    await _bgm.setVolume(_muted ? 0.0 : 1.0);
    if (_muted) await stopAllSfx();
  }

  static final List<AudioPlayer> _sfxPlayers = [];
  static AudioPlayer? _monkeyPlayer;

  static Future<void> playSfxSafe(String file, {double volume = 1.0}) async {
    if (_muted) return;

    final epoch = _sfxEpoch;
    try {
      final p = AudioPlayer();
      _sfxPlayers.add(p);

      await p.setAudioContext(_effectContext);
      if (epoch != _sfxEpoch || _muted) return;
      await p.setReleaseMode(ReleaseMode.release);
      await p.setVolume(volume.clamp(0.0, 1.0));

      p.onPlayerComplete.listen((_) async {
        recordAudio('sfxComplete', {'file': file});
        if (_sfxPlayers.remove(p)) await p.dispose();
      });

      if (epoch != _sfxEpoch || _muted) return;
      recordAudio('sfxPlay', {'file': file, 'player': p.playerId});
      await p.play(AssetSource('audio/$file'));
    } catch (e) {
      debugPrint('[SoundManager] SFX play failed: $file / $e');
    }
  }

  // ▲▲▲ [추가 끝] ▲▲▲

  // ───────────────────────────────────────────────────────────
  //             🔒 안전한 효과음 재생 유틸
  // ───────────────────────────────────────────────────────────

  /// 에셋 존재 여부 확인 (assets/ 접두어 자동 부착)
  static Future<bool> _assetExists(String relPathFromAssets) async {
    try {
      await rootBundle.load('assets/$relPathFromAssets');
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> playMonkeySfx({bool warning = false}) async {
    final requestEpoch = _sfxEpoch;
    if (_muted || !voiceGate.begin(voiceClockSeconds(), warning: warning)) {
      recordAudio('monkeySkip', {
        'reason': _muted ? 'muted' : 'playing/cooldown',
        'warning': warning,
      });
      return;
    }
    await stopMonkeySfx(updateVoiceGate: false);
    if (requestEpoch != _sfxEpoch || _muted) {
      voiceGate.finish(voiceClockSeconds());
      return;
    }
    final epoch = _monkeyEpoch;
    final player = AudioPlayer();
    _monkeyPlayer = player;
    bool current() =>
        !_muted && epoch == _monkeyEpoch && identical(_monkeyPlayer, player);
    try {
      await player.setAudioContext(_effectContext);
      if (!current()) return;
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(.8);
      if (!current()) return;
      _monkeyComplete = player.onPlayerComplete.listen((_) {
        recordAudio('monkeyComplete', {'player': player.playerId});
        if (current()) unawaited(stopMonkeySfx());
      });
      recordAudio('monkeyPlay', {'player': player.playerId, 'focus': 'none'});
      await player.play(AssetSource('audio/monkey_chirp.wav'));
    } catch (e) {
      debugPrint('[SoundManager] Monkey SFX play failed: $e');
    } finally {
      if (!current() && identical(_monkeyPlayer, player)) {
        await stopMonkeySfx();
      }
    }
  }

  // Keep the named argument source-compatible for legacy callers. Music is now
  // owned exclusively by show lifecycle, never by an effect's completion.
  static Future<void> stopMonkeySfx({
    bool restartBgm = false,
    bool updateVoiceGate = true,
  }) async {
    if (updateVoiceGate) voiceGate.finish(voiceClockSeconds());
    _monkeyEpoch++;
    final player = _monkeyPlayer;
    final subscription = _monkeyComplete;
    _monkeyPlayer = null;
    _monkeyComplete = null;
    await subscription?.cancel();
    if (player == null) return;
    recordAudio('monkeyStop', {'player': player.playerId});
    try {
      await player.stop();
      await player.dispose();
    } catch (e) {
      debugPrint('[SoundManager] Monkey SFX stop failed: $e');
    }
  }

  static Future<void> stopAllSfx({bool stopMonkey = true}) async {
    _sfxEpoch++;
    if (stopMonkey) {
      await stopMonkeySfx(restartBgm: false);
    }

    final players = List<AudioPlayer>.from(_sfxPlayers);
    _sfxPlayers.clear();

    for (final p in players) {
      try {
        await p.stop();
        await p.dispose();
      } catch (e) {
        debugPrint('[SoundManager] SFX stop failed: $e');
      }
    }
  }

  /// 효과음 1회 재생(폴백): primary 없으면 fallback 시도, 그것도 없으면 무음
  static Future<void> playSfxWithFallback(
    String primary, {
    String? fallback,
    double volume = 1.0,
  }) async {
    final relPrimary = 'audio/$primary';
    if (await _assetExists(relPrimary)) {
      return playSfxSafe(primary, volume: volume);
    }
    if (fallback != null) {
      final relFallback = 'audio/$fallback';
      if (await _assetExists(relFallback)) {
        return playSfxSafe(fallback, volume: volume);
      }
    }
    debugPrint(
      '[SoundManager] SFX not found: $primary'
      '${fallback != null ? ' (and fallback: $fallback)' : ''}. Silenced.',
    );
  }

  static Future<void> playSfx(String file, {double volume = 1.0}) =>
      playSfxSafe(file, volume: volume);
}

class SoundLifecycleObserver with WidgetsBindingObserver {
  SoundLifecycleObserver() {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      SoundManager.stopBgm(); // 앱 백그라운드 시 즉시 정지
    } else if (state == AppLifecycleState.resumed) {
      // 복귀 시 재개하지 않음 (심사 요구사항)
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
  }
}

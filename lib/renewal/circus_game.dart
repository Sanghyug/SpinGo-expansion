import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import '../sound_manager.dart';
import 'circus_model.dart';
import 'circus_painter.dart';
import 'circus_intro.dart';

class CircusApp extends StatelessWidget {
  const CircusApp({super.key, this.enableAudio = true});
  final bool enableAudio;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'SpinGo : 접시를 돌려라!',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      fontFamily: 'NotoSansKR',
      colorScheme: ColorScheme.fromSeed(seedColor: circusCoral),
      scaffoldBackgroundColor: const Color(0xFFB85C49),
      useMaterial3: true,
    ),
    home: CircusHome(enableAudio: enableAudio),
  );
}

class CircusHome extends StatefulWidget {
  const CircusHome({super.key, this.enableAudio = true});
  final bool enableAudio;
  @override
  State<CircusHome> createState() => _CircusHomeState();
}

class _CircusHomeState extends State<CircusHome> {
  bool playing = false, launching = false;
  int session = 0;
  Future<void> start() async {
    if (playing || launching) return;
    launching = true;
    try {
      await precacheImage(
        const AssetImage('assets/renewal/circus_stage.png'),
        context,
      );
      if (!mounted) return;
      await precacheImage(
        const AssetImage('assets/renewal/monkey.png'),
        context,
      );
      if (mounted) {
        setState(() {
          session++;
          playing = true;
        });
      }
    } finally {
      launching = false;
    }
  }

  @override
  Widget build(BuildContext context) => playing
      ? TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
          builder: (context, opacity, child) => Stack(
            fit: StackFit.expand,
            children: [
              const Image(
                image: AssetImage('assets/intro/intro_backstage.png'),
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
              ),
              Opacity(opacity: opacity, child: child),
            ],
          ),
          child: CircusGamePage(
            key: ValueKey(session),
            enableAudio: widget.enableAudio,
            autoStart: true,
            allowScoreSubmission: !const bool.fromEnvironment(
              'SPINGO_TEST_RUN',
            ),
            onExit: () {
              if (mounted) setState(() => playing = false);
            },
          ),
        )
      : CircusIntro(onStart: start, enableAudio: widget.enableAudio);
}

class CircusGamePage extends StatefulWidget {
  const CircusGamePage({
    super.key,
    this.model,
    this.enableAudio = true,
    this.autoStart = false,
    this.onExit,
    this.allowScoreSubmission = true,
  });
  final bool autoStart, allowScoreSubmission;
  final VoidCallback? onExit;
  final CircusModel? model;
  final bool enableAudio;
  @override
  State<CircusGamePage> createState() => _CircusGamePageState();
}

class _CircusGamePageState extends State<CircusGamePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final CircusModel game = widget.model ?? CircusModel();
  late final Ticker _ticker;
  Duration? _lastTick;
  ui.Image? _monkeyImage;
  final Map<String, ui.Image> _monkeyHeads = {};
  final Set<int> _outsidePointers = {};
  bool _muted = false,
      _disposed = false,
      _exiting = false,
      _exitComplete = false;
  Future<void> _audioQueue = Future.value();
  static const _leaderboard = MethodChannel('spingo/leaderboard');
  bool _openingLeaderboard = false;
  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _muted = SoundManager.isMuted;
    // Diagnostic builds only: stream decisions to adb logcat, not every raw move.
    if (const bool.fromEnvironment('SPINGO_INPUT_TRACE')) {
      game.traceSink = (entry) {
        if (entry['event'] != 'raw' && entry['event'] != 'candidate') {
          debugPrint('SpinGoInput ${jsonEncode(entry)}');
        }
      };
    }
    unawaited(_loadMonkey());
    _ticker = createTicker(_tick)..start();
  }

  Future<void> _loadMonkey() async {
    for (final view in ['front', 'three_quarter_right', 'profile_right']) {
      final data = await rootBundle.load(
        'assets/monkey/heads/monkey_head_$view.png',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      _monkeyHeads[view] = frame.image;
    }
    final data = await rootBundle.load('assets/renewal/monkey.png');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() {
      _monkeyImage = frame.image;
    });
    if (widget.autoStart && game.state == ShowState.ready) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && game.state == ShowState.ready) _start();
      });
    }
  }

  void _tick(Duration time) {
    final dt = _lastTick == null
        ? 0.0
        : (time - _lastTick!).inMicroseconds / 1000000;
    _lastTick = time;
    final previousState = game.state;
    game.advance(dt);
    if (previousState == ShowState.playing && game.state != ShowState.playing) {
      _clearPointers();
    }
    for (final event in game.events) {
      _onEvent(event);
    }
    game.events.clear();
    if (mounted && game.state != ShowState.paused) setState(() {});
  }

  void _onEvent(ShowEvent event) {
    if (const bool.fromEnvironment('SPINGO_PLAY_TRACE')) {
      debugPrint(
        'SpinGoPlay ${jsonEncode({'event': event.name, 'elapsed': game.elapsed, 'state': game.state.name, 'lives': game.lives, 'score': game.score, 'wallMicros': DateTime.now().microsecondsSinceEpoch})}',
      );
    }
    if (event == ShowEvent.gameOver &&
        _isAndroid &&
        widget.allowScoreSubmission) {
      unawaited(_showLeaderboard(interactive: false));
    }
    if (!widget.enableAudio) return;
    SoundManager.recordAudio('showEvent', {
      'event': event.name,
      'state': game.state.name,
    });
    switch (event) {
      case ShowEvent.started:
      case ShowEvent.respawned:
        _syncMusic(stopEffects: true, force: true);
      case ShowEvent.fell:
      case ShowEvent.flew:
        SoundManager.invalidatePendingSfx();
        _queueAudio(() async {
          await SoundManager.stopBgm(reason: game.state.name);
          await SoundManager.stopAllSfx();
          if (!_disposed && game.state == ShowState.recovering) {
            await SoundManager.playSfxSafe(
              event == ShowEvent.flew ? 'renewal_fly_crash.wav' : 'crash.wav',
              volume: .5,
            );
          }
        });
      case ShowEvent.monkeyExcited:
      case ShowEvent.monkeyDecoration:
      case ShowEvent.monkeyWarning:
        _queueAudio(() async {
          if (!_disposed && game.state == ShowState.playing) {
            await SoundManager.playMonkeySfx(
              warning: event == ShowEvent.monkeyWarning,
            );
          }
        });
      case ShowEvent.defended:
        _queueAudio(() => SoundManager.stopMonkeySfx(restartBgm: false));
      case ShowEvent.gameOver:
        _syncMusic();
      default:
        break;
    }
  }

  void _queueAudio(Future<void> Function() work) {
    _audioQueue = _audioQueue.then((_) => work()).catchError((Object error) {
      debugPrint('SpinGo audio: $error');
    });
  }

  void _syncMusic({bool stopEffects = false, bool force = false}) {
    if (!widget.enableAudio) return;
    if (_disposed || game.state != ShowState.playing) {
      SoundManager.invalidatePendingSfx();
    }
    SoundManager.recordAudio('showSync', {
      'state': game.state.name,
      'disposed': _disposed,
    });
    _queueAudio(() async {
      if (stopEffects) await SoundManager.stopAllSfx();
      if (_disposed || game.state != ShowState.playing) {
        await SoundManager.stopBgm(reason: game.state.name);
        if (_disposed || game.state != ShowState.gameOver) {
          await SoundManager.stopAllSfx();
        }
      } else if (force) {
        await SoundManager.forceMainLoop();
      } else {
        await SoundManager.requestMainLoop();
      }
    });
  }

  Future<void> _showLeaderboard({required bool interactive}) async {
    if (!widget.allowScoreSubmission ||
        _openingLeaderboard ||
        game.state != ShowState.gameOver) {
      return;
    }
    _openingLeaderboard = true;
    try {
      final opened = await _leaderboard.invokeMethod<bool>('show', {
        'score': game.score,
        'interactive': interactive,
        'leaderboardId': const String.fromEnvironment('SPINGO_LEADERBOARD_ID'),
      });
      if (opened == true ||
          !interactive ||
          !mounted ||
          game.state != ShowState.gameOver) {
        return;
      }
      _leaderboardUnavailable();
    } on PlatformException {
      if (interactive && mounted && game.state == ShowState.gameOver) {
        _leaderboardUnavailable();
      }
    } on MissingPluginException {
      if (interactive && mounted && game.state == ShowState.gameOver) {
        _leaderboardUnavailable();
      }
    } finally {
      _openingLeaderboard = false;
    }
  }

  void _leaderboardUnavailable() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('점수판을 열 수 없어요. Play Games 로그인과 인터넷 연결을 확인해 주세요.'),
      ),
    );
  }

  void _cancelLeaderboard() {
    if (_isAndroid && _openingLeaderboard) {
      unawaited(
        _leaderboard.invokeMethod<void>('cancel').catchError((Object error) {
          debugPrint('SpinGo leaderboard: $error');
        }),
      );
    }
  }

  Future<void> _exitShow() async {
    if (_exiting) return;
    _exiting = true;
    _cancelLeaderboard();
    setState(() {
      _clearPointers();
      game.reset();
    });
    _syncMusic(stopEffects: true);
    await _audioQueue;
    if (!mounted) return;
    _exitComplete = widget.onExit != null;
    widget.onExit?.call();
    if (widget.onExit == null) _exiting = false;
  }

  void _clearPointers() {
    _outsidePointers.clear();
    game.cancelTouches();
  }

  void _pause() {
    setState(() {
      game.pause();
      _clearPointers();
    });
    _syncMusic(stopEffects: true);
  }

  void _resume() {
    setState(game.resume);
    _syncMusic();
  }

  void _start() {
    if (_exiting) return;
    setState(game.start);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _pause();
  }

  Future<void> _restart() async {
    if (game.state == ShowState.ready) return;
    final wasRunning =
        game.state == ShowState.playing || game.state == ShowState.recovering;
    _pause();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: circusCream,
        title: const Text('공연을 처음부터 할까요?'),
        content: const Text('현재 점수와 진행 시간은 초기화돼요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('계속하기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('다시 시작'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      setState(() {
        _clearPointers();
        game.reset();
        game.start();
      });
    } else if (wasRunning) {
      setState(game.resume);
    }
    _syncMusic();
  }

  Future<void> _confirmExit() async {
    if (_exiting) return;
    final running =
        game.state == ShowState.playing || game.state == ShowState.recovering;
    _pause();
    final exit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('공연을 나갈까요?'),
        content: const Text('공연을 나가면 현재 기록은 저장되지 않아요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('계속하기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('나가기'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (exit == true) {
      _exitShow();
    } else if (running) {
      _resume();
    }
  }

  Future<void> _toggleSound() async {
    if (!widget.enableAudio) {
      setState(() {
        _muted = !_muted;
      });
      return;
    }
    _queueAudio(() async {
      await SoundManager.toggleMute();
      if (SoundManager.isMuted) {
        await SoundManager.stopAllSfx();
      } else if (game.state == ShowState.playing) {
        await SoundManager.requestMainLoop();
      }
      if (mounted) setState(() => _muted = SoundManager.isMuted);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelLeaderboard();
    _ticker.dispose();
    _clearPointers();
    WidgetsBinding.instance.removeObserver(this);
    _monkeyImage?.dispose();
    for (final image in _monkeyHeads.values) {
      image.dispose();
    }
    if (!_exitComplete) _syncMusic();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: widget.onExit == null,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && widget.onExit != null) _confirmExit();
    },
    child: Scaffold(
      body: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.space) {
            if (game.state == ShowState.ready) {
              _start();
            } else if (game.state == ShowState.paused) {
              _resume();
            } else {
              _pause();
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: LayoutBuilder(
          builder: (context, outer) {
            if (outer.maxWidth < outer.maxHeight) {
              if (game.state == ShowState.playing ||
                  game.state == ShowState.recovering) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _pause();
                });
              }
              return _portrait();
            }
            return SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final g = StageGeometry(size), s = g.scale;
                  void raw(PointerEvent event, String phase) {
                    game.recordInput({
                      'event': 'raw',
                      'phase': phase,
                      'pointer': event.pointer,
                      'deviceMicros': event.timeStamp.inMicroseconds,
                      'screenX': event.position.dx,
                      'screenY': event.position.dy,
                      'x': event.localPosition.dx,
                      'y': event.localPosition.dy,
                      'gameX': event.localPosition.dx / s,
                      'gameY': event.localPosition.dy / s,
                      'scale': s,
                      'dish': game.dishForPointer(event.pointer),
                    });
                  }

                  return Listener(
                    key: const Key('input-surface'),
                    onPointerDown: (e) => raw(e, 'down'),
                    onPointerMove: (e) => raw(e, 'move'),
                    onPointerUp: (e) => raw(e, 'up'),
                    onPointerCancel: (e) => raw(e, 'cancel'),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const RepaintBoundary(
                          child: Image(
                            image: AssetImage(
                              'assets/renewal/circus_stage.png',
                            ),
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                        Listener(
                          key: const Key('stage'),
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (event) {
                            final id = g.hitTest(event.localPosition);
                            game.recordInput({
                              'event': 'stageDown',
                              'pointer': event.pointer,
                              'x': event.localPosition.dx,
                              'y': event.localPosition.dy,
                              'dish': id,
                              'reason': id == null
                                  ? 'outside grip'
                                  : 'inside grip',
                            });
                            if (id == null && game.state == ShowState.playing) {
                              _outsidePointers.add(event.pointer);
                            }
                            if (id != null) {
                              game.pointerDown(
                                event.pointer,
                                id,
                                x: event.localPosition.dx,
                                y: event.localPosition.dy,
                              );
                            }
                          },
                          onPointerMove: (event) {
                            if (_outsidePointers.contains(event.pointer)) {
                              final id = g.hitTest(event.localPosition);
                              final previous = game.dishForPointer(
                                event.pointer,
                              );
                              if (previous != id) {
                                if (previous != null) {
                                  game.pointerUp(event.pointer);
                                }
                                if (id != null) {
                                  // Entry is a swipe, never a fresh defensive hold.
                                  // Start at entry so travel outside the guide adds no boost.
                                  game.pointerDown(
                                    event.pointer,
                                    id,
                                    x: event.localPosition.dx,
                                    y: event.localPosition.dy,
                                    swipeOnly: true,
                                  );
                                }
                                return;
                              }
                              if (id == null) return;
                            }
                            game.pointerMoveTo(
                              event.pointer,
                              x: event.localPosition.dx,
                              y: event.localPosition.dy,
                              gameScale: s,
                            );
                          },
                          onPointerUp: (event) {
                            _outsidePointers.remove(event.pointer);
                            game.pointerUp(event.pointer);
                          },
                          onPointerCancel: (event) {
                            _outsidePointers.remove(event.pointer);
                            game.pointerUp(event.pointer, cancelled: true);
                          },
                          child: CustomPaint(
                            painter: CircusPainter(
                              game,
                              monkeyImage: _monkeyImage,
                              monkeyHeads: _monkeyHeads,
                            ),
                          ),
                        ),
                        Positioned(
                          top: 9 * s,
                          left: 18 * s,
                          right: 18 * s,
                          child: _hud(s),
                        ),
                        Positioned(
                          left: 12 * s,
                          right: 12 * s,
                          bottom: 7 * s,
                          child: Row(
                            children: [
                              _roundButton(
                                _muted
                                    ? Icons.volume_off_rounded
                                    : Icons.volume_up_rounded,
                                _toggleSound,
                                _muted ? '소리 켜기' : '소리 끄기',
                                s,
                              ),
                              Expanded(
                                child: Center(
                                  child: _pill(
                                    Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 12 * s,
                                        vertical: 4 * s,
                                      ),
                                      child: Text(
                                        _hint(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: circusInk,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5 * s,
                                        ),
                                      ),
                                    ),
                                    s,
                                  ),
                                ),
                              ),
                              _roundButton(
                                Icons.replay_rounded,
                                _restart,
                                '다시 시작',
                                s,
                              ),
                              if (game.state != ShowState.ready) ...[
                                SizedBox(width: 7 * s),
                                _roundButton(
                                  Icons.exit_to_app_rounded,
                                  _confirmExit,
                                  '공연 나가기',
                                  s,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (game.state == ShowState.ready ||
                            game.state == ShowState.paused ||
                            game.state == ShowState.gameOver)
                          _overlay(s),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    ),
  );

  String _hint() {
    if (game.state == ShowState.recovering) return game.notice;
    if (game.attacking) {
      return game.holdProgress > 0
          ? '좋아요! 그대로 꾹 눌러요'
          : '${game.target + 1}번 빛나는 구역을 움직이지 말고 꾹!';
    }
    if (game.monkey == MonkeyPhase.warning ||
        game.monkey == MonkeyPhase.entering) {
      return '원숭이가 와요! ${game.target + 1}번 빛나는 구역을 꾹 누를 준비!';
    }
    if (game.noticeTime > 0) return game.notice;
    return '막대를 흔들어 접시를 돌려라!';
  }

  Widget _hud(double s) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _pill(
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 15 * s, vertical: 4 * s),
          child: Text(
            'SpinGo',
            style: TextStyle(
              fontSize: 28 * s,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: circusCoral,
              height: 1.25,
            ),
          ),
        ),
        s,
      ),
      const Spacer(),
      _pill(
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 20 * s, vertical: 3 * s),
          child: Column(
            children: [
              Text(
                '${(game.elapsed ~/ 60).toString().padLeft(2, '0')}:${(game.elapsed.toInt() % 60).toString().padLeft(2, '0')}',
                style: TextStyle(
                  fontSize: 24 * s,
                  fontWeight: FontWeight.w900,
                  color: circusInk,
                  height: 1.15,
                ),
              ),
              Text(
                'ACT ${game.act.toString().padLeft(2, '0')}',
                style: TextStyle(
                  fontSize: 8 * s,
                  fontWeight: FontWeight.w800,
                  color: circusInk,
                  letterSpacing: 2 * s,
                ),
              ),
            ],
          ),
        ),
        s,
        color: const Color(0xFFFFDC89),
      ),
      const Spacer(),
      _pill(
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 13 * s, vertical: 6 * s),
          child: Row(
            children: [
              Text(
                '${game.score}',
                key: const Key('score'),
                style: TextStyle(
                  fontSize: 23 * s,
                  color: circusInk,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(width: 12 * s),
              ...List.generate(
                3,
                (i) => Icon(
                  i < game.lives
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 21 * s,
                  color: i < game.lives
                      ? circusCoral
                      : circusInk.withValues(alpha: .35),
                ),
              ),
            ],
          ),
        ),
        s,
      ),
      SizedBox(width: 7 * s),
      _roundButton(
        Icons.pause_rounded,
        _pause,
        '일시정지',
        s,
        key: const Key('pause'),
      ),
    ],
  );

  Widget _pill(Widget child, double s, {Color color = circusCream}) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(22 * s),
          border: Border.all(color: circusInk, width: 2 * s),
          boxShadow: [
            BoxShadow(
              color: circusInk.withValues(alpha: .16),
              offset: Offset(0, 3 * s),
            ),
          ],
        ),
        child: child,
      );

  Widget _roundButton(
    IconData icon,
    VoidCallback action,
    String label,
    double s, {
    Key? key,
  }) => SizedBox(
    width: 46 * s < 44 ? 44 : 46 * s,
    height: 46 * s < 44 ? 44 : 46 * s,
    child: IconButton(
      key: key,
      onPressed: action,
      tooltip: label,
      style: IconButton.styleFrom(
        backgroundColor: circusCream,
        foregroundColor: circusInk,
        side: BorderSide(color: circusInk, width: 2 * s),
        padding: EdgeInsets.zero,
      ),
      icon: Icon(icon, size: 25 * s),
    ),
  );

  Widget _overlay(double s) {
    final ready = game.state == ShowState.ready,
        over = game.state == ShowState.gameOver;
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xFF66372D).withValues(alpha: .22),
        child: Center(
          child: Container(
            width: 325 * s,
            padding: EdgeInsets.symmetric(horizontal: 23 * s, vertical: 17 * s),
            decoration: BoxDecoration(
              color: circusCream,
              borderRadius: BorderRadius.circular(24 * s),
              border: Border.all(color: circusInk, width: 3 * s),
              boxShadow: [
                BoxShadow(
                  color: circusInk.withValues(alpha: .25),
                  offset: Offset(0, 7 * s),
                  blurRadius: 10 * s,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ready
                      ? '오늘의 주인공은 나!'
                      : over
                      ? '멋진 공연이었어요!'
                      : '잠깐, 쉬어가요',
                  style: TextStyle(
                    fontSize: 22 * s,
                    color: circusInk,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 10 * s),
                Text(
                  ready
                      ? '다섯 접시를 끝까지 빙글빙글'
                      : over
                      ? '${game.score}점 · ${game.elapsed.toInt()}초 공연'
                      : '접시도 원숭이도 기다리고 있어요.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5 * s, color: circusInk),
                ),
                if (ready) ...[
                  SizedBox(height: 11 * s),
                  Text(
                    '막대의 표시 구역을 잡고 흔들어요!\n너무 빨라도, 너무 느려도 안 돼요.\n원숭이가 난입하면 그 막대를 꾹!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5 * s,
                      height: 1.7,
                      color: circusInk,
                    ),
                  ),
                ],
                SizedBox(height: 15 * s),
                SizedBox(
                  width: double.infinity,
                  height: 42 * s < 44 ? 44 : 42 * s,
                  child: FilledButton(
                    key: const Key('primary-action'),
                    style: FilledButton.styleFrom(
                      backgroundColor: circusCoral,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14 * s),
                        side: BorderSide(color: circusInk, width: 1.5 * s),
                      ),
                    ),
                    onPressed: ready
                        ? _start
                        : over
                        ? () {
                            _cancelLeaderboard();
                            setState(() {
                              game.reset();
                              game.start();
                            });
                          }
                        : _resume,
                    child: Text(
                      ready
                          ? '공연 시작'
                          : over
                          ? '다시 도전'
                          : '계속하기',
                      style: TextStyle(
                        fontSize: 15 * s,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (!ready)
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      if (over && _isAndroid)
                        TextButton(
                          onPressed: () => _showLeaderboard(interactive: true),
                          child: const Text('전체 점수판'),
                        ),
                      TextButton(
                        onPressed: over ? _exitShow : _confirmExit,
                        child: const Text('공연 나가기'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _portrait() => ColoredBox(
    color: circusCream,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.screen_rotation_rounded,
              size: 58,
              color: circusCoral,
            ),
            const SizedBox(height: 20),
            const Text(
              '가로로 돌리면 공연이 시작돼요',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: circusInk,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              '다섯 접시가 나란히 설 넓은 무대가 필요해요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: circusInk, fontSize: 13),
            ),
          ],
        ),
      ),
    ),
  );
}

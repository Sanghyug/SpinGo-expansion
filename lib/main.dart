import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'renewal/circus_game.dart';
import 'sound_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await SoundManager.restoreSettings();
  if (const bool.fromEnvironment('SPINGO_AUDIO_TRACE')) {
    SoundManager.traceSink = (entry) =>
        debugPrint('SpinGoAudio ${jsonEncode(entry)}');
  }
  runApp(const CircusApp());
}

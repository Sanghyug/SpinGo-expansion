/// Shared voice pacing, independent of animation loops and frame rate.
class MonkeyVoiceGate {
  static const quietSeconds = 12.0;
  bool playing = false;
  double nextAllowed = 0;
  bool begin(double now, {bool warning = false}) {
    if (playing || (!warning && now < nextAllowed)) return false;
    playing = true;
    return true;
  }

  void finish(double now) {
    if (playing) nextAllowed = now + quietSeconds;
    playing = false;
  }
}

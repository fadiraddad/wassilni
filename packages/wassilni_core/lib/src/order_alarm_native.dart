import 'package:audioplayers/audioplayers.dart';

// Android / iOS: play the recorded phrase from the app's files.
final _player = AudioPlayer()..audioCache = AudioCache(prefix: 'packages/wassilni_core/assets/sounds/');

Future<void> unlock() async {}

Future<void> play(String phrase) async {
  try {
    await _player.stop();
    await _player.play(AssetSource('new_order.mp3'), volume: 1);
  } catch (_) {}
}

void stop() {
  _player.stop();
}

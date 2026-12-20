import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

// Browser: the store alarm plays the real recorded file (bell + voice).
// Other phrases use the phone's own Arabic voice, else the recorded file.
// Both need one tap first (autoplay rules).
const _base = 'assets/packages/wassilni_core/assets/sounds/';
web.HTMLAudioElement? _voiceFile;
web.HTMLAudioElement? _chime;
final _others = <String, web.HTMLAudioElement>{};
web.SpeechSynthesisVoice? _arabic;

web.HTMLAudioElement _el(String name) => web.HTMLAudioElement()
  ..src = '$_base$name'
  ..preload = 'auto';

void _pickVoice() {
  try {
    final voices = web.window.speechSynthesis.getVoices().toDart;
    var best = -1;
    for (final v in voices) {
      final lang = v.lang.toLowerCase();
      if (!lang.startsWith('ar')) continue;
      final n = v.name.toLowerCase();
      var score = 0;
      if (n.contains('natural') || n.contains('neural') || n.contains('online')) score += 4;
      if (n.contains('enhanced') || n.contains('premium')) score += 3;
      if (n.contains('google')) score += 2;
      if (lang.contains('sa') || lang.contains('jo') || lang.contains('ps')) score += 1;
      if (score > best) {
        best = score;
        _arabic = v;
      }
    }
  } catch (_) {}
}

Future<void> unlock() async {
  _voiceFile ??= _el('new_order.mp3');
  _chime ??= _el('chime.mp3');
  for (final a in [_voiceFile!, _chime!]) {
    try {
      a.muted = true;
      await a.play().toDart;
      a.pause();
      a.currentTime = 0;
      a.muted = false;
    } catch (_) {
      a.muted = false;
    }
  }
  try {
    final synth = web.window.speechSynthesis;
    synth.speak(web.SpeechSynthesisUtterance('')..volume = 0);
    _pickVoice();
    synth.onvoiceschanged = ((web.Event _) => _pickVoice()).toJS;
  } catch (_) {}
}

Future<void> play(String phrase, double volume, {bool recorded = false, String file = 'new_order.mp3'}) async {
  _voiceFile ??= _el('new_order.mp3');
  final voice = file == 'new_order.mp3' ? _voiceFile! : (_others[file] ??= _el(file));
  _chime ??= _el('chime.mp3');
  if (_arabic == null) _pickVoice();
  try {
    if (!recorded && _arabic != null) {
      // ding-dong, then the voice while the bell fades
      _chime!
        ..currentTime = 0
        ..volume = volume;
      await _chime!.play().toDart;
      await Future<void>.delayed(const Duration(milliseconds: 650));
      final u = web.SpeechSynthesisUtterance(phrase)
        ..voice = _arabic
        ..lang = _arabic!.lang
        ..rate = 1.15
        ..pitch = 1.0
        ..volume = volume;
      web.window.speechSynthesis.cancel();
      web.window.speechSynthesis.speak(u);
    } else {
      voice
        ..currentTime = 0
        ..volume = volume;
      await voice.play().toDart;
    }
  } catch (_) {}
}

void stop() {
  try {
    _voiceFile?.pause();
    web.window.speechSynthesis.cancel();
  } catch (_) {}
}

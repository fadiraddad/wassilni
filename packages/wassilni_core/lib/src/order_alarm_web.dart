import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

// Browser: prefer the phone's own Arabic voice (natural); otherwise play the
// recorded file. Both need one tap first (autoplay rules).
const _base = 'assets/packages/wassilni_core/assets/sounds/';
web.HTMLAudioElement? _voiceFile;
web.HTMLAudioElement? _chime;
web.SpeechSynthesisVoice? _arabic;

web.HTMLAudioElement _el(String name) => web.HTMLAudioElement()
  ..src = '$_base$name'
  ..preload = 'auto';

void _pickVoice() {
  try {
    final voices = web.window.speechSynthesis.getVoices().toDart;
    for (final v in voices) {
      if (v.lang.toLowerCase().startsWith('ar')) {
        _arabic = v;
        return;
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

Future<void> play(String phrase, double volume) async {
  _voiceFile ??= _el('new_order.mp3');
  _chime ??= _el('chime.mp3');
  if (_arabic == null) _pickVoice();
  try {
    if (_arabic != null) {
      // ding-dong, then the voice while the bell fades
      _chime!
        ..currentTime = 0
        ..volume = volume;
      await _chime!.play().toDart;
      await Future<void>.delayed(const Duration(milliseconds: 1150));
      final u = web.SpeechSynthesisUtterance(phrase)
        ..voice = _arabic
        ..lang = _arabic!.lang
        ..rate = 0.95
        ..pitch = 1.2
        ..volume = volume;
      web.window.speechSynthesis.cancel();
      web.window.speechSynthesis.speak(u);
    } else {
      _voiceFile!
        ..currentTime = 0
        ..volume = volume;
      await _voiceFile!.play().toDart;
    }
  } catch (_) {}
}

void stop() {
  try {
    _voiceFile?.pause();
    web.window.speechSynthesis.cancel();
  } catch (_) {}
}

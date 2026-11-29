/// Cihazın konuşma tanıması (sesli komut). Yalnız kullanıcı Erişilebilirlik
/// ayarından sesli komutu açınca izin ister; mümkünse tanıma telefonda yapılır.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:studio_core/experience/a11y.dart';

/// Konuşma tanımayı stüdyo çekirdeğine bağlar (birden çok kez çağrılabilir).
/// Merkez açılışta çağırırsa ayar ekranındaki anahtar baştan görünür; oyun
/// ekranları da açılırken çağırır.
void installVoiceInput() {
  if (speechInput is DeviceSpeech || !DeviceSpeech.supported) return;
  speechInput = DeviceSpeech();
}

class DeviceSpeech implements SpeechInput {
  static bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  final stt.SpeechToText _s = stt.SpeechToText();
  bool _ready = false;
  List<stt.LocaleName>? _locales;
  void Function(SpeechRecognitionError e)? _err;
  void Function(String status)? _status;

  @override
  bool get available => supported;

  @override
  Future<bool> prepare() async {
    if (_ready) return true;
    try {
      _ready = await _s.initialize(onError: (e) => _err?.call(e), onStatus: (st) => _status?.call(st));
    } catch (_) {
      _ready = false;
    }
    return _ready;
  }

  /// Dil koduna uyan tanıma yerel ayarı (ör. 'tr' → 'tr_TR'); yoksa sistemin.
  Future<String?> _locale(String lang) async {
    try {
      _locales ??= await _s.locales();
    } catch (_) {
      return null;
    }
    const alias = {'he': ['he', 'iw'], 'id': ['id', 'in'], 'nb': ['nb', 'no'], 'fil': ['fil', 'tl']};
    for (final l in alias[lang] ?? [lang]) {
      for (final x in _locales!) {
        final id = x.localeId.replaceAll('-', '_').toLowerCase();
        if (id == l || id.startsWith('${l}_')) return x.localeId;
      }
    }
    return null;
  }

  Future<String?> _once(String? locale, bool onDevice) {
    final done = Completer<String?>();
    var heard = '';
    var failed = false;
    void finish() {
      if (!done.isCompleted) done.complete(failed && heard.isEmpty ? null : heard);
    }

    _err = (e) {
      failed = true;
      finish();
    };
    _status = (st) {
      if (st == 'done' || st == 'notListening') Future<void>.delayed(const Duration(milliseconds: 300), finish);
    };
    unawaited(_s.listen(
      localeId: locale,
      listenFor: const Duration(seconds: 6),
      pauseFor: const Duration(seconds: 2),
      listenOptions: stt.SpeechListenOptions(
        onDevice: onDevice,
        partialResults: false,
        cancelOnError: true,
        listenMode: stt.ListenMode.confirmation,
      ),
      onResult: (SpeechRecognitionResult r) {
        heard = r.recognizedWords;
        if (r.finalResult) finish();
      },
    ));
    return done.future.timeout(const Duration(seconds: 9), onTimeout: () {
      unawaited(_s.stop());
      return heard.isEmpty ? null : heard;
    });
  }

  @override
  Future<String?> listen(String lang) async {
    if (!await prepare()) return null;
    final locale = await _locale(lang);
    // Önce telefonda tanıma; dil modeli yoksa sistemin tanıma hizmeti.
    final local = await _once(locale, true);
    if (local != null) return local;
    return _once(locale, false);
  }
}

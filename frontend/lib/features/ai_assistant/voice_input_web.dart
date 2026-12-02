import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// التعرّف على الكلام في المتصفح (Chrome / Edge / Safari الحديث).
/// يكتب النص فقط — الإرسال بيد المستخدم بعد المراجعة.
class VoiceInput {
  static JSFunction? get _ctor {
    for (final name in const ['SpeechRecognition', 'webkitSpeechRecognition']) {
      final c = globalContext.getProperty<JSAny?>(name.toJS);
      if (c.typeofEquals('function')) return c as JSFunction;
    }
    return null;
  }

  static bool get supported => _ctor != null;

  JSObject? _rec;

  /// [onText] النص كاملاً حتى الآن، [onEnd] مرة واحدة عند التوقف (null = بلا خطأ).
  bool start({
    required void Function(String text) onText,
    required void Function(String? error) onEnd,
  }) {
    final ctor = _ctor;
    if (ctor == null || _rec != null) return false;
    final rec = ctor.callAsConstructor<JSObject>();
    _rec = rec;
    String? error;

    rec['lang'] = 'ar-EG'.toJS;
    rec['interimResults'] = true.toJS;
    rec['continuous'] = false.toJS;
    rec['onresult'] = ((JSObject event) {
      if (!identical(_rec, rec)) return;
      final results = event['results']! as JSObject;
      final n = (results['length']! as JSNumber).toDartInt;
      final text = StringBuffer();
      for (var i = 0; i < n; i++) {
        final best = (results.getProperty<JSObject>(i.toJS)).getProperty<JSObject>(0.toJS);
        text.write((best['transcript']! as JSString).toDart);
      }
      onText(text.toString().trim());
    }).toJS;
    rec['onerror'] = ((JSObject event) {
      error = _message((event['error'] as JSString?)?.toDart ?? '');
    }).toJS;
    rec['onend'] = ((JSAny? _) {
      if (!identical(_rec, rec)) return;
      _rec = null;
      onEnd(error);
    }).toJS;

    try {
      rec.callMethod<JSAny?>('start'.toJS);
      return true;
    } catch (_) {
      _rec = null;
      return false;
    }
  }

  static String? _message(String code) => switch (code) {
        'aborted' => null,
        'no-speech' => 'مسمعتش حاجة — جرّب تاني',
        'not-allowed' || 'service-not-allowed' =>
          'المايك مقفول للموقع — اسمح بيه من علامة القفل جنب عنوان الصفحة',
        'audio-capture' => 'مفيش مايك متوصل بالجهاز',
        'network' => 'خدمة التعرّف على الصوت مش متاحة دلوقتي — اكتب رسالتك',
        _ => 'الصوت مش شغال على المتصفح ده — جرّب Chrome',
      };

  /// ينهي التسجيل ويحتفظ بما قيل.
  void stop() => _rec?.callMethod<JSAny?>('stop'.toJS);

  void dispose() {
    final rec = _rec;
    _rec = null; // يتجاهل أي حدث لاحق
    rec?.callMethod<JSAny?>('abort'.toJS);
  }
}

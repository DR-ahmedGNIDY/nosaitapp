import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// التعرّف على الكلام في المتصفح (Chrome / Edge / Safari الحديث).
/// يكتب النص فقط — الإرسال بيد المستخدم بعد المراجعة.
class VoiceInput {
  /// يشمل وقت انتظار المستخدم لنافذة إذن المايك.
  static const _startTimeout = Duration(seconds: 20);

  static JSFunction? get _ctor {
    for (final name in const ['SpeechRecognition', 'webkitSpeechRecognition']) {
      final c = globalContext.getProperty<JSAny?>(name.toJS);
      if (c.typeofEquals('function')) return c as JSFunction;
    }
    return null;
  }

  static bool get supported => _ctor != null;

  /// خدمة الصوت في التليفون قد تكون مشغولة لحظة بعد فشل المحاولة الأولى.
  static const _retryDelay = Duration(milliseconds: 500);

  static bool get _isAndroid {
    final nav = globalContext.getProperty<JSObject?>('navigator'.toJS);
    final ua = nav?.getProperty<JSString?>('userAgent'.toJS)?.toDart ?? '';
    return ua.contains('Android');
  }

  JSObject? _rec;
  Timer? _watchdog;
  Timer? _retry;
  void Function()? _cancelRetry;
  bool _stopped = false;

  /// [onText] النص كاملاً حتى الآن، [onEnd] مرة واحدة عند التوقف
  /// (null = انتهى بنص، غير ذلك رسالة توضّح السبب).
  bool start({
    required void Function(String text) onText,
    required void Function(String? error) onEnd,
  }) {
    if (_rec != null) return false;
    _stopped = false;
    return _listen(onText, onEnd, lang: 'ar-EG', canRetry: true);
  }

  bool _listen(
    void Function(String text) onText,
    void Function(String? error) onEnd, {
    required String lang,
    required bool canRetry,
  }) {
    final ctor = _ctor;
    if (ctor == null) return false;
    final rec = ctor.callAsConstructor<JSObject>();
    _rec = rec;
    var code = '';
    var gotText = false;
    var heardSound = false;

    void finish(String? error) {
      _watchdog?.cancel();
      _rec = null;
      onEnd(error);
    }

    rec['lang'] = lang.toJS;
    rec['interimResults'] = true.toJS;
    rec['continuous'] = true.toJS;
    rec['onstart'] = ((JSAny? _) {
      if (identical(_rec, rec)) _watchdog?.cancel();
    }).toJS;
    rec['onsoundstart'] = ((JSAny? _) {
      heardSound = true;
    }).toJS;
    rec['onresult'] = ((JSObject event) {
      if (!identical(_rec, rec)) return;
      final results = event['results']! as JSObject;
      final n = (results['length']! as JSNumber).toDartInt;
      final parts = <String>[];
      for (var i = 0; i < n; i++) {
        final best = (results.getProperty<JSObject>(i.toJS)).getProperty<JSObject>(0.toJS);
        parts.add((best['transcript']! as JSString).toDart);
      }
      final value = (_isAndroid ? _mergeRepeated(parts) : parts.join()).trim();
      if (value.isEmpty) return;
      gotText = true;
      onText(value);
    }).toJS;
    rec['onerror'] = ((JSObject event) {
      code = (event['error'] as JSString?)?.toDart ?? 'unknown';
    }).toJS;
    rec['onend'] = ((JSAny? _) {
      if (!identical(_rec, rec)) return;
      final silent = code.isEmpty || code == 'aborted';
      if (gotText && (silent || code == 'no-speech')) return finish(null);
      // أوقفه المستخدم قبل ما يتكلم: ليس عيباً في الجهاز.
      void fail() =>
          finish(_message(_stopped && silent ? 'no-speech' : code, heardSound));
      if ((silent || code == 'language-not-supported') && !_stopped && canRetry) {
        _watchdog?.cancel();
        _cancelRetry = fail;
        // العربية العامة قد تكون متاحة حين لا تتوفر اللهجة المصرية.
        _retry = Timer(_retryDelay, () {
          _cancelRetry = null;
          if (!_listen(onText, onEnd, lang: _isAndroid || !silent ? 'ar' : lang, canRetry: false)) {
            fail();
          }
        });
        return;
      }
      fail();
    }).toJS;

    _watchdog?.cancel();
    _watchdog = Timer(_startTimeout, () {
      if (!identical(_rec, rec)) return;
      finish('المتصفح مردّش على المايك — اسمح بالمايك أو جرّب Google Chrome (timeout)');
      rec.callMethod<JSAny?>('abort'.toJS);
    });

    try {
      rec.callMethod<JSAny?>('start'.toJS);
      return true;
    } catch (_) {
      _watchdog?.cancel();
      _rec = null;
      return false;
    }
  }

  /// Chrome على أندرويد يعيد النص المتراكم كنتيجة جديدة مع continuous:
  /// "سجل" ثم "سجل اشتراك" — نأخذ الأطول بدل جمعهما.
  static String _mergeRepeated(List<String> parts) {
    final out = <String>[];
    for (final raw in parts) {
      final t = raw.trim();
      if (t.isEmpty) continue;
      if (out.isNotEmpty) {
        if (t.startsWith(out.join(' '))) {
          out.clear();
        } else if (t.startsWith(out.last)) {
          out.removeLast();
        } else if (out.last.startsWith(t)) {
          continue;
        }
      }
      out.add(t);
    }
    return out.join(' ');
  }

  /// الكود بين القوسين للتشخيص عند إرسال صورة الشاشة.
  static String _message(String code, bool heardSound) {
    final text = switch (code) {
      'no-speech' => 'مسمعتش حاجة — جرّب تاني',
      'not-allowed' || 'service-not-allowed' =>
        'المايك مقفول للموقع — اسمح بيه من علامة القفل جنب عنوان الصفحة',
      'audio-capture' => 'مفيش مايك متوصل بالجهاز',
      'network' => 'خدمة التعرّف على الصوت مش متاحة دلوقتي — اكتب رسالتك',
      '' || 'aborted' when _isAndroid =>
        'خدمة الصوت في التليفون قفلت التسجيل — حدّث تطبيق Google واسمح له بالمايك، '
            'أو استخدم مايك الكيبورد',
      '' || 'aborted' => heardSound
          ? 'وصلني صوت بس متحوّلش لكلام — جرّب تاني أو جرّب Google Chrome'
          : 'التسجيل وقف من غير ما يوصل صوت — راجع المايك المختار في المتصفح',
      _ => 'الصوت مش شغال على المتصفح ده — جرّب Chrome',
    };
    return '$text (${code.isEmpty ? 'ended' : code})';
  }

  /// ينهي التسجيل ويحتفظ بما قيل.
  void stop() {
    _stopped = true;
    final cancelRetry = _cancelRetry;
    if (cancelRetry != null) {
      _retry?.cancel();
      _cancelRetry = null;
      cancelRetry();
      return;
    }
    _rec?.callMethod<JSAny?>('stop'.toJS);
  }

  void dispose() {
    final rec = _rec;
    _rec = null; // يتجاهل أي حدث لاحق
    _watchdog?.cancel();
    _retry?.cancel();
    _cancelRetry = null;
    rec?.callMethod<JSAny?>('abort'.toJS);
  }
}

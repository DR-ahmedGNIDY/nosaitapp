/// المنصات غير الويب: لا يوجد إدخال صوتي ⇒ الزر لا يظهر.
class VoiceInput {
  static bool get supported => false;

  bool start({
    required void Function(String text) onText,
    required void Function(String? error) onEnd,
  }) =>
      false;

  void stop() {}
  void dispose() {}
}

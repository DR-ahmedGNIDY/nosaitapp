import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/core/errors/exceptions.dart';
import 'package:basketball_academy/core/network/api_client.dart';

/// حالة المساعد الذكي لأكاديمية المدير (ميزة مدفوعة بحد يومي).
class AiStatus {
  final bool enabled;
  final bool blockedBySubscription;
  final bool configured;
  final int dailyLimit;
  final int usedToday;
  final int remainingToday;

  const AiStatus({
    required this.enabled,
    required this.blockedBySubscription,
    required this.configured,
    required this.dailyLimit,
    required this.usedToday,
    required this.remainingToday,
  });

  factory AiStatus.fromJson(Map<String, dynamic> j) {
    int n(String k) => (j[k] as num?)?.toInt() ?? 0;
    return AiStatus(
      enabled: j['enabled'] == true,
      blockedBySubscription: j['blockedBySubscription'] == true,
      configured: j['configured'] == true,
      dailyLimit: n('dailyLimit'),
      usedToday: n('usedToday'),
      remainingToday: n('remainingToday'),
    );
  }

  AiStatus withUsage(int used, int limit, int remaining) => AiStatus(
        enabled: enabled,
        blockedBySubscription: blockedBySubscription,
        configured: configured,
        dailyLimit: limit,
        usedToday: used,
        remainingToday: remaining,
      );
}

/// خانة قابلة للتعديل في كارت التأكيد (رقم أو اختيار).
class AiActionField {
  final String key;
  final String label;
  final String kind;
  final Object? value;
  final double? min;
  final double? max;

  /// رقم يجوز تركه فارغاً (مثل المدفوع = كامل).
  final bool optional;
  final List<({String value, String label})> options;

  const AiActionField({
    required this.key,
    required this.label,
    required this.kind,
    this.value,
    this.min,
    this.max,
    this.optional = false,
    this.options = const [],
  });

  bool get isNumber => kind == 'number';
  bool get isDate => kind == 'date';
  bool get isText => kind == 'text';
  bool get isTime => kind == 'time';

  static String number(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  String get displayValue {
    final v = value;
    if (v is num) return number(v);
    for (final o in options) {
      if (o.value == v) return o.label;
    }
    return v?.toString() ?? '';
  }

  factory AiActionField.fromJson(Map<String, dynamic> j) => AiActionField(
        key: (j['key'] ?? '').toString(),
        label: (j['label'] ?? '').toString(),
        kind: (j['kind'] ?? '').toString(),
        value: j['value'],
        min: (j['min'] as num?)?.toDouble(),
        max: (j['max'] as num?)?.toDouble(),
        optional: j['optional'] == true,
        options: [
          for (final o in (j['options'] as List? ?? const []).whereType<Map>())
            (value: o['value'].toString(), label: o['label'].toString()),
        ],
      );
}

/// كارت تأكيد: أمر مُقترح لا يُنفَّذ إلا بضغطة المدير (صالح 10 دقائق ولمرة واحدة).
class AiAction {
  final String id;
  final String type; // payment | attendance | subscription | freeze | match | match_players
  final String title;
  final List<({String label, String value})> lines;
  final List<AiActionField> fields;
  final List<String> warnings;
  final String status; // pending | executing | confirmed | cancelled | failed | expired
  final String message;
  final Map<String, dynamic> result;

  const AiAction({
    required this.id,
    required this.type,
    required this.title,
    this.lines = const [],
    this.fields = const [],
    this.warnings = const [],
    this.status = 'pending',
    this.message = '',
    this.result = const {},
  });

  bool get isPending => status == 'pending';

  /// اتسجلت دفعة ⇒ لها إيصال.
  bool get hasReceipt => status == 'confirmed' && result['paymentId'] != null;

  factory AiAction.fromJson(Map<String, dynamic> j) => AiAction(
        id: (j['_id'] ?? '').toString(),
        type: (j['type'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        lines: [
          for (final l in (j['lines'] as List? ?? const []).whereType<Map>())
            (label: l['label'].toString(), value: l['value'].toString()),
        ],
        fields: [
          for (final f in (j['fields'] as List? ?? const []).whereType<Map>())
            AiActionField.fromJson(f.cast<String, dynamic>()),
        ],
        warnings: [for (final w in (j['warnings'] as List? ?? const [])) w.toString()],
        status: (j['status'] ?? 'pending').toString(),
        message: (j['message'] ?? '').toString(),
        result: ((j['result'] as Map?) ?? const {}).cast<String, dynamic>(),
      );
}

class AiMessage {
  final String id;
  final String role; // user | assistant
  final String content;
  final bool reported;
  final List<AiAction> actions;

  const AiMessage({
    required this.id,
    required this.role,
    required this.content,
    this.reported = false,
    this.actions = const [],
  });

  bool get isUser => role == 'user';

  factory AiMessage.fromJson(Map<String, dynamic> j) => AiMessage(
        id: (j['_id'] ?? '').toString(),
        role: (j['role'] ?? 'assistant').toString(),
        content: (j['content'] ?? '').toString(),
        reported: j['reported'] == true,
        actions: [
          for (final a in (j['actions'] as List? ?? const []).whereType<Map>())
            AiAction.fromJson(a.cast<String, dynamic>()),
        ],
      );

  AiMessage copyWith({bool? reported, List<AiAction>? actions}) => AiMessage(
        id: id,
        role: role,
        content: content,
        reported: reported ?? this.reported,
        actions: actions ?? this.actions,
      );
}

class AiAssistantApi {
  AiAssistantApi._();

  static ApiClient get _api => sl<ApiClient>();

  static Future<T> _wrap<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on AppException catch (e) {
      throw Exception(e.message);
    }
  }

  static Map<String, dynamic> _data(dynamic body) =>
      ((body as Map)['data'] as Map).cast<String, dynamic>();

  static Future<AiStatus> status() => _wrap(() async {
        final res = await _api.get<Map<String, dynamic>>('/assistant/status');
        return AiStatus.fromJson(_data(res.data));
      });

  static Future<List<AiMessage>> conversation() => _wrap(() async {
        final res = await _api.get<Map<String, dynamic>>('/assistant/conversation');
        return (_data(res.data)['messages'] as List? ?? const [])
            .whereType<Map>()
            .map((m) => AiMessage.fromJson(m.cast<String, dynamic>()))
            .toList();
      });

  /// يرجّع رد المساعد + الاستهلاك المحدّث.
  static Future<({AiMessage reply, int used, int limit, int remaining})> send(String text) =>
      _wrap(() async {
        final res = await _api.post<Map<String, dynamic>>('/assistant/chat', data: {'message': text});
        final d = _data(res.data);
        final usage = ((d['usage'] as Map?) ?? const {}).cast<String, dynamic>();
        int n(String k) => (usage[k] as num?)?.toInt() ?? 0;
        return (
          reply: AiMessage.fromJson(((d['reply'] as Map?) ?? const {}).cast<String, dynamic>()),
          used: n('usedToday'),
          limit: n('dailyLimit'),
          remaining: n('remainingToday'),
        );
      });

  static Future<AiAction> confirmAction(String id, Map<String, dynamic> values) => _wrap(() async {
        final res = await _api.post<Map<String, dynamic>>('/assistant/actions/$id/confirm', data: {'values': values});
        return AiAction.fromJson((_data(res.data)['action'] as Map).cast<String, dynamic>());
      });

  static Future<AiAction> cancelAction(String id) => _wrap(() async {
        final res = await _api.post<Map<String, dynamic>>('/assistant/actions/$id/cancel');
        return AiAction.fromJson((_data(res.data)['action'] as Map).cast<String, dynamic>());
      });

  static Future<void> reset() => _wrap(() async {
        await _api.delete('/assistant/conversation');
      });

  static Future<void> report(String messageId, String reason) => _wrap(() async {
        await _api.post('/assistant/messages/$messageId/report', data: {'reason': reason});
      });
}

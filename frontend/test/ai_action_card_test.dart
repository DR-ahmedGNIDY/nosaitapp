import 'package:basketball_academy/features/ai_assistant/ai_action_card.dart';
import 'package:basketball_academy/features/ai_assistant/ai_assistant_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AiAction _payment({String status = 'pending', num amount = 200}) => AiAction.fromJson({
      '_id': 'a1',
      'type': 'payment',
      'title': 'تسجيل دفعة',
      'status': status,
      'message': status == 'confirmed' ? 'تم تسجيل دفعة' : '',
      'lines': [
        {'label': 'اللاعب', 'value': 'أحمد علي'},
      ],
      'fields': [
        {'key': 'amount', 'label': 'المبلغ', 'kind': 'number', 'value': amount, 'min': 0.01, 'max': 200},
        {
          'key': 'method', 'label': 'طريقة الدفع', 'kind': 'select', 'value': 'cash',
          'options': [
            {'value': 'cash', 'label': 'كاش'},
            {'value': 'card', 'label': 'بطاقة'},
          ],
        },
      ],
    });

Future<List<Map<String, dynamic>>> _pump(WidgetTester t, AiAction a) async {
  final confirmed = <Map<String, dynamic>>[];
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: AiActionCard(action: a, onConfirm: (v) async => confirmed.add(v), onCancel: () async {}),
    ),
  ));
  return confirmed;
}

void main() {
  testWidgets('edited amount is what gets confirmed', (t) async {
    final confirmed = await _pump(t, _payment());
    await t.enterText(find.byType(TextFormField).first, '150');
    expect(confirmed, isEmpty);
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(confirmed, [
      {'amount': 150.0, 'method': 'cash'},
    ]);
  });

  testWidgets('amount above the remaining is blocked', (t) async {
    final confirmed = await _pump(t, _payment());
    await t.enterText(find.byType(TextFormField).first, '201');
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(confirmed, isEmpty);
    expect(find.text('أقصى قيمة 200'), findsOneWidget);
  });

  testWidgets('a choice without default must be picked', (t) async {
    final confirmed = await _pump(
      t,
      AiAction.fromJson({
        '_id': 'a2', 'type': 'attendance', 'title': 'تسجيل حضور', 'status': 'pending',
        'fields': [
          {
            'key': 'mode', 'label': 'نوع الحضور', 'kind': 'select', 'value': null,
            'options': [
              {'value': 'free', 'label': 'حصة مجانية'},
            ],
          },
        ],
      }),
    );
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(confirmed, isEmpty);
    expect(find.text('اختار نوع الحضور'), findsOneWidget);
  });

  testWidgets('subscription card: live net, empty paid = full, dates sent', (t) async {
    final confirmed = await _pump(
      t,
      AiAction.fromJson({
        '_id': 'a3', 'type': 'subscription', 'title': 'تجديد اشتراك', 'status': 'pending',
        'fields': [
          {'key': 'price', 'label': 'السعر', 'kind': 'number', 'value': 500, 'min': 0.01, 'max': 1000000},
          {'key': 'discount', 'label': 'الخصم', 'kind': 'number', 'value': 0, 'min': 0, 'max': 1000000},
          {'key': 'paid', 'label': 'المدفوع', 'kind': 'number', 'value': null, 'min': 0, 'max': 1000000, 'optional': true},
          {'key': 'startDate', 'label': 'من', 'kind': 'date', 'value': '2026-12-02'},
        ],
      }),
    );
    expect(find.text('المطلوب بعد الخصم: 500'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).at(1), '50');
    await t.pump();
    expect(find.text('المطلوب بعد الخصم: 450'), findsOneWidget);
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(confirmed, [
      {'price': 500.0, 'discount': 50.0, 'paid': null, 'startDate': '2026-12-02'},
    ]);
  });

  testWidgets('match card: text required, missing time blocks confirm', (t) async {
    Map<String, dynamic> match(String? time) => {
          '_id': 'm$time', 'type': 'match', 'title': 'إضافة مباراة', 'status': 'pending',
          'fields': [
            {'key': 'location', 'label': 'المكان', 'kind': 'text', 'value': null, 'min': 2, 'max': 200},
            {'key': 'time', 'label': 'الساعة', 'kind': 'time', 'value': time},
          ],
        };
    var confirmed = await _pump(t, AiAction.fromJson(match(null)));
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(find.text('اكتب المكان'), findsOneWidget);
    await t.enterText(find.byType(TextFormField), 'الصالة');
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(find.text('اختار الساعة'), findsOneWidget);
    expect(confirmed, isEmpty);

    await t.pumpWidget(const SizedBox());
    confirmed = await _pump(t, AiAction.fromJson(match('17:00')));
    await t.enterText(find.byType(TextFormField), 'الصالة');
    await t.tap(find.text('تأكيد'));
    await t.pumpAndSettle();
    expect(confirmed, [
      {'location': 'الصالة', 'time': '17:00'},
    ]);
  });

  testWidgets('finished cards have no buttons', (t) async {
    for (final s in ['confirmed', 'cancelled', 'failed', 'expired', 'executing']) {
      await _pump(t, _payment(status: s));
      await t.pumpAndSettle();
      expect(find.text('تأكيد'), findsNothing, reason: s);
      expect(find.text('إلغاء'), findsNothing, reason: s);
    }
  });

  test('messages without actions (old server) still parse', () {
    expect(AiMessage.fromJson({'_id': 'm', 'role': 'assistant', 'content': 'x'}).actions, isEmpty);
  });
}

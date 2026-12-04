import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/features/platform_subscription/data/platform_records.dart';
import 'package:basketball_academy/features/platform_subscription/data/platform_subscription_service.dart';
import 'package:basketball_academy/features/platform_subscription/presentation/screens/platform_subscriptions_screen.dart';
import 'package:basketball_academy/features/platform_subscription/presentation/widgets/platform_revenue_tab.dart';
import 'package:basketball_academy/features/platform_subscription/presentation/widgets/subscription_plan_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Map<String, dynamic> row(String name, String category, {Map<String, dynamic>? sub}) => {
      'academyId': name,
      'academyName': name,
      'playerCount': 350,
      'currency': 'EGP',
      'category': category,
      'trialEnded': false,
      'subscription': {
        'status': 'active',
        'plan': 'month',
        'maxPlayers': 300,
        'packageSize': 300,
        'durationMonths': 1,
        'endDate': '2099-01-01T00:00:00.000Z',
        ...?sub,
      },
    };

Map<String, dynamic> record(Map<String, dynamic> extra) => {
      '_id': 'r1',
      'academyName': 'النجوم',
      'kind': 'new',
      'packageSize': 300,
      'maxPlayers': 400,
      'durationMonths': 1,
      'startDate': '2026-12-01T10:00:00.000Z',
      'endDate': '2027-01-01T10:00:00.000Z',
      'currency': 'EGP',
      'amount': null,
      'paid': false,
      'date': '2026-12-01',
      ...extra,
    };

class FakeService extends Fake implements PlatformSubscriptionService {
  final rows = [
    row('أكاديمية النجوم', 'active'),
    row('القمة', 'expired'),
    row('الأبطال', 'trial', sub: {'plan': 'trial', 'status': 'trial', 'packageSize': null, 'maxPlayers': 25}),
  ];
  Map<String, dynamic>? activated;
  Map<String, dynamic>? updated;
  Map<String, dynamic>? recordPatch;
  final states = <String?>[];

  @override
  Future<List<Map<String, dynamic>>> list() async => rows;

  @override
  Future<Map<String, dynamic>> activate({
    required String academyId,
    required String plan,
    required int maxPlayers,
    int? durationMonths,
    bool? playerPortalEnabled,
    int? packageSize,
    double? amount,
    bool paid = false,
    String? paidOn,
    bool fromCurrentEnd = false,
    String? requestId,
  }) async =>
      activated = {
        'maxPlayers': maxPlayers,
        'packageSize': packageSize,
        'amount': amount,
        'paid': paid,
        'fromCurrentEnd': fromCurrentEnd,
      };

  @override
  Future<Map<String, dynamic>> update({
    required String academyId,
    String? plan,
    int? maxPlayers,
    int? packageSize,
    int? durationMonths,
    String? status,
    bool? playerPortalEnabled,
  }) async =>
      updated = {
        'plan': plan,
        'maxPlayers': maxPlayers,
        'packageSize': packageSize,
        'durationMonths': durationMonths,
        'status': status,
      };

  @override
  Future<({List<PlatformRecord> rows, int total})> records({
    String search = '',
    String? state,
    String? from,
    String? to,
    int page = 1,
  }) async {
    states.add(state);
    return (rows: [PlatformRecord.fromJson(record({}))], total: 1);
  }

  @override
  Future<void> updateRecord(String id, Map<String, dynamic> data) async => recordPatch = data;

  @override
  Future<List<CurrencyRevenue>> revenue({required String from, required String to}) async => [
        CurrencyRevenue.fromJson({
          'currency': 'EGP',
          'collected': 1650,
          'paidCount': 3,
          'previous': 1000,
          'changePct': 65,
          'unpaidAmount': 400,
          'unpaidCount': 2,
          'unpaidWithoutAmount': 1,
          'months': [
            for (var m = 1; m <= 12; m++) {'month': '2026-${'$m'.padLeft(2, '0')}', 'amount': m * 100},
          ],
          'byPackage': [
            {'key': '300', 'label': 'باقة 300 لاعب', 'amount': 1650, 'count': 3},
          ],
          'topAcademies': [
            {'key': 'a', 'label': 'أكاديمية النجوم', 'amount': 1650, 'count': 3},
          ],
        }),
        CurrencyRevenue.fromJson({'currency': 'USD', 'collected': 0}),
      ];
}

Widget app(Widget home) => ProviderScope(
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: Directionality(textDirection: TextDirection.rtl, child: home),
        ),
      ),
    );

void main() {
  late FakeService service;

  setUpAll(() => initializeDateFormatting());
  setUp(() {
    service = FakeService();
    sl.registerSingleton<PlatformSubscriptionService>(service);
  });
  tearDown(() => sl.reset());

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(900, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(app(const PlatformSubscriptionsScreen()));
    await t.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('search ignores hamza/taa and filters show counts', (t) async {
    await open(t);
    expect(find.text('الكل (3)'), findsOneWidget);
    expect(find.text('نشط (1)'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'اكاديميه');
    await t.pumpAndSettle();
    expect(find.text('أكاديمية النجوم'), findsOneWidget);
    expect(find.text('القمة'), findsNothing);
    await t.enterText(find.byType(TextField).first, '');
    await t.pumpAndSettle();
    await t.tap(find.text('منتهي (1)'));
    await t.pumpAndSettle();
    expect(find.text('القمة'), findsOneWidget);
    expect(find.text('الأبطال'), findsNothing);
  });

  testWidgets('activate: 300 package changed to 400, paid, after the current end', (t) async {
    await open(t);
    await tapText(t, find.text('تفعيل اشتراك').first);
    await t.enterText(find.byKey(const Key('playersCount')), '400');
    await t.ensureVisible(find.byKey(const Key('amount')));
    await t.enterText(find.byKey(const Key('amount')), '450');
    // الخانة المركّزة ترجع للشاشة بعد تغيّر الشكل؛ نقفل الكيبورد زي المستخدم.
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await tapText(t, find.descendant(of: find.byKey(const Key('paid')), matching: find.byType(Checkbox)));
    await tapText(t, find.text('تفعيل الاشتراك'));
    expect(service.activated, {
      'maxPlayers': 400,
      'packageSize': 300,
      'amount': 450.0,
      'paid': true,
      'fromCurrentEnd': true,
    });
  });

  testWidgets('a typed amount survives later changes; Arabic digits work', (t) async {
    await open(t);
    await tapText(t, find.text('تفعيل اشتراك').first);
    await t.ensureVisible(find.byKey(const Key('amount')));
    await t.enterText(find.byKey(const Key('amount')), '٣٥٠');
    await t.pumpAndSettle();
    // تغيير المدة والإضافة بعد كتابة المبلغ كان يرجّعه لسعر الجدول.
    await tapText(t, find.text('3 أشهر'));
    await tapText(t, find.textContaining('تفعيل حسابات اللاعبين'));
    expect(find.text('350 جنيه'), findsWidgets);
    await tapText(t, find.descendant(of: find.byKey(const Key('paid')), matching: find.byType(Checkbox)));
    await tapText(t, find.text('تفعيل الاشتراك'));
    expect(service.activated!['amount'], 350.0);
    expect(service.activated!['paid'], isTrue);
  });

  testWidgets('reset button brings back the table price', (t) async {
    await open(t);
    await tapText(t, find.text('تفعيل اشتراك').first);
    await t.ensureVisible(find.byKey(const Key('amount')));
    await t.enterText(find.byKey(const Key('amount')), '1');
    await t.pumpAndSettle();
    await tapText(t, find.byKey(const Key('resetAmount')));
    await tapText(t, find.text('تفعيل الاشتراك'));
    expect(service.activated!['amount'], 400.0);
  });

  test('AmountInputFormatter normalizes digits and keeps one dot', () {
    expect(AmountInputFormatter.normalize('١٢٣٫٥'), '123.5');
    expect(AmountInputFormatter.normalize('۴۵۰'), '450');
    expect(AmountInputFormatter.normalize('1,2.3.4a'), '1.234');
  });

  testWidgets('activate without paid sends paid=false with the table price', (t) async {
    await open(t);
    await tapText(t, find.text('تفعيل اشتراك').first);
    await tapText(t, find.text('تفعيل الاشتراك'));
    expect(service.activated!['paid'], isFalse);
    expect(service.activated!['amount'], 400.0);
  });

  testWidgets('paid needs an amount', (t) async {
    await open(t);
    await tapText(t, find.text('تفعيل اشتراك').first);
    await tapText(t, find.descendant(of: find.byKey(const Key('paid')), matching: find.byType(Checkbox)));
    await t.enterText(find.byKey(const Key('amount')), '');
    await t.pumpAndSettle();
    await tapText(t, find.text('تفعيل الاشتراك'));
    expect(service.activated, isNull);
  });

  testWidgets('edit sends only the changed count', (t) async {
    await open(t);
    await tapText(t, find.text('تعديل').first);
    await t.enterText(find.byKey(const Key('playersCount')), '400');
    await t.pumpAndSettle();
    await tapText(t, find.text('حفظ التعديلات'));
    expect(service.updated, {
      'plan': null, 'maxPlayers': 400, 'packageSize': 300, 'durationMonths': null, 'status': null,
    });
  });

  testWidgets('editing a trial academy never sends a status or a package', (t) async {
    await open(t);
    await tapText(t, find.text('تعديل').at(2));
    expect(find.textContaining('لسه مسجّلتش اشتراك'), findsOneWidget);
    await tapText(t, find.text('حفظ التعديلات'));
    expect(service.updated!.values.every((v) => v == null || v == false), isTrue);
  });

  testWidgets('log: filter, then mark an old row as paid with the suggested price', (t) async {
    await open(t);
    await tapText(t, find.text('سجل الاشتراكات'));
    expect(find.textContaining('باقة 300 (معدّلة 400)'), findsOneWidget);
    await tapText(t, find.text('غير مدفوع').first);
    expect(service.states.last, 'unpaid');
    await tapText(t, find.text('تسجيل كمدفوع'));
    await tapText(t, find.text('حفظ'));
    expect(service.recordPatch, {'paid': true, 'amount': 400.0});
  });

  testWidgets('revenue tab hides an empty USD section', (t) async {
    await open(t);
    await tapText(t, find.text('الإيرادات'));
    expect(find.text('1,650 جنيه'), findsWidgets);
    expect(find.text('زيادة 65%'), findsOneWidget);
    expect(find.text('بالدولار'), findsNothing);
  });

  test('revenue periods are whole calendar months', () {
    final now = DateTime(2026, 2, 14);
    expect(revenuePeriodDates(RevenuePeriod.month, now), ('2026-02-01', '2026-02-28'));
    expect(revenuePeriodDates(RevenuePeriod.threeMonths, now), ('2025-12-01', '2026-02-28'));
    expect(revenuePeriodDates(RevenuePeriod.year, now), ('2025-03-01', '2026-02-28'));
  });

  test('suggested price: portal add-on, USD, and non-standard package', () {
    int? p(int? size, {bool portal = false, String currency = 'EGP'}) => suggestedPlatformPrice(
        packageSize: size, durationMonths: 12, portal: portal, currency: currency);
    expect(p(300), 3200);
    expect(p(300, portal: true), 4200);
    expect(p(100, currency: 'USD'), 63);
    expect(p(null), isNull);
  });

  test('dialog result defaults', () {
    const r = SubscriptionPlanResult(
        sendDuration: true, maxPlayers: 100, durationMonths: 1, plan: 'month', playerPortalEnabled: false);
    expect(r.paid, isFalse);
    expect(r.fromCurrentEnd, isFalse);
  });
}

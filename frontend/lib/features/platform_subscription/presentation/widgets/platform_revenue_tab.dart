import 'package:basketball_academy/core/constants/app_colors.dart';
import 'package:basketball_academy/core/di/injection_container.dart';
import 'package:basketball_academy/core/errors/exceptions.dart';
import 'package:basketball_academy/features/platform_subscription/data/platform_records.dart';
import 'package:basketball_academy/features/platform_subscription/data/platform_subscription_service.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

final _ymd = DateFormat('yyyy-MM-dd', 'en');

enum RevenuePeriod { month, threeMonths, year, custom }

const _labels = {
  RevenuePeriod.month: 'الشهر الحالي',
  RevenuePeriod.threeMonths: 'آخر 3 شهور',
  RevenuePeriod.year: 'آخر 12 شهر',
  RevenuePeriod.custom: 'فترة مخصصة',
};

/// شهور تقويمية كاملة تنتهي بالشهر الحالي.
(String, String) revenuePeriodDates(RevenuePeriod p, DateTime now, [DateTimeRange? custom]) {
  if (p == RevenuePeriod.custom && custom != null) {
    return (_ymd.format(custom.start), _ymd.format(custom.end));
  }
  final back = switch (p) {
    RevenuePeriod.threeMonths => 2,
    RevenuePeriod.year => 11,
    _ => 0,
  };
  return (
    _ymd.format(DateTime(now.year, now.month - back, 1)),
    _ymd.format(DateTime(now.year, now.month + 1, 0)),
  );
}

/// إيرادات اشتراكات الأكاديميات (المدفوع فقط، بتاريخ الدفع).
class PlatformRevenueTab extends StatefulWidget {
  const PlatformRevenueTab({super.key});

  @override
  State<PlatformRevenueTab> createState() => _PlatformRevenueTabState();
}

class _PlatformRevenueTabState extends State<PlatformRevenueTab> {
  RevenuePeriod _period = RevenuePeriod.month;
  DateTimeRange? _custom;
  late Future<List<CurrencyRevenue>> _future = _fetch();

  Future<List<CurrencyRevenue>> _fetch() {
    final (from, to) = revenuePeriodDates(_period, DateTime.now(), _custom);
    return sl<PlatformSubscriptionService>().revenue(from: from, to: to);
  }

  void _reload() => setState(() {
        _future = _fetch();
      });

  Future<void> _select(RevenuePeriod p) async {
    if (p == RevenuePeriod.custom) {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2024),
        lastDate: DateTime(DateTime.now().year, 12, 31),
        initialDateRange: _custom,
        locale: const Locale('ar'),
      );
      if (picked == null || !mounted) return;
      _custom = picked;
    }
    _period = p;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final (from, to) = revenuePeriodDates(_period, DateTime.now(), _custom);
    return Column(children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(children: [
          for (final p in RevenuePeriod.values)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(_labels[p]!),
                selected: _period == p,
                onSelected: (_) => _select(p),
              ),
            ),
        ]),
      ),
      Text('من $from إلى $to', style: const TextStyle(fontSize: 12, color: AppColors.grey600)),
      Expanded(
        child: FutureBuilder<List<CurrencyRevenue>>(
          future: _future,
          builder: (_, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              final e = snap.error;
              return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(e is AppException ? e.message : 'حدث خطأ'),
                  const SizedBox(height: 8),
                  ElevatedButton(onPressed: _reload, child: const Text('إعادة المحاولة')),
                ]),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final c in snap.data!)
                  // الدولار يظهر فقط إن كان له بيانات.
                  if (c.currency == 'EGP' || !c.isEmpty) PlatformRevenueSection(data: c),
                const Text(
                  'بيتحسب المدفوع بس بتاريخ الدفع. الاشتراكات غير المدفوعة والملغية مش داخلة في المحصّل.',
                  style: TextStyle(fontSize: 12, color: AppColors.grey600),
                ),
              ],
            );
          },
        ),
      ),
    ]);
  }
}

class PlatformRevenueSection extends StatelessWidget {
  final CurrencyRevenue data;
  const PlatformRevenueSection({super.key, required this.data});

  String _m(num v) => platformMoney(v, data.currency);

  @override
  Widget build(BuildContext context) {
    final c = data;
    final change = c.changePct;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(c.currency == 'USD' ? 'بالدولار' : 'بالجنيه المصري',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        LayoutBuilder(
            builder: (_, box) => Wrap(spacing: 10, runSpacing: 10, children: [
                  _stat(box, 'المحصّل', _m(c.collected), '${c.paidCount} اشتراك مدفوع',
                      AppColors.success),
                  _stat(
                    box,
                    'الفترة السابقة',
                    _m(c.previous),
                    change == null
                        ? 'مفيش نسبة للمقارنة'
                        : '${change >= 0 ? 'زيادة' : 'نقص'} ${change.abs().toStringAsFixed(0)}%',
                    AppColors.primary,
                  ),
                  _stat(
                    box,
                    'غير مدفوع',
                    _m(c.unpaidAmount),
                    '${c.unpaidCount} اشتراك'
                        '${c.unpaidWithoutAmount > 0 ? '، منهم ${c.unpaidWithoutAmount} من غير مبلغ' : ''}',
                    AppColors.warning,
                  ),
                ])),
        const SizedBox(height: 16),
        const Text('المحصّل بالشهور (12 شهر)', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SizedBox(height: 170, child: _chart()),
        _table('حسب الباقة', c.byPackage),
        _table('أعلى الأكاديميات', c.topAcademies),
      ]),
    );
  }

  Widget _stat(BoxConstraints box, String title, String value, String hint, Color color) =>
      Container(
        width: box.maxWidth < 700 ? box.maxWidth : 220,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.grey200),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 13, color: AppColors.grey600)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 2),
          Text(hint, style: const TextStyle(fontSize: 12, color: AppColors.grey600)),
        ]),
      );

  Widget _chart() {
    final months = data.months;
    final maxY = months.fold<double>(0, (m, e) => e.amount > m ? e.amount : m);
    const none = AxisTitles(sideTitles: SideTitles(showTitles: false));
    return BarChart(BarChartData(
      maxY: maxY <= 0 ? 1 : maxY * 1.15,
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      barTouchData: BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          getTooltipItem: (g, _, rod, __) => BarTooltipItem(
            '${months[g.x].label}\n${_m(rod.toY)}',
            const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
      ),
      titlesData: FlTitlesData(
        leftTitles: none,
        rightTitles: none,
        topTitles: none,
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 24,
            getTitlesWidget: (v, _) {
              final i = v.toInt();
              if (i < 0 || i >= months.length) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${int.tryParse(months[i].label.split('-').last) ?? ''}',
                    style: const TextStyle(fontSize: 11, color: AppColors.grey600)),
              );
            },
          ),
        ),
      ),
      barGroups: [
        for (var i = 0; i < months.length; i++)
          BarChartGroupData(x: i, barRods: [
            BarChartRodData(toY: months[i].amount, color: AppColors.success, width: 12),
          ]),
      ],
    ));
  }

  Widget _table(String title, List<RevenueItem> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final i in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Text('${i.label} (${i.count})')),
              Text(_m(i.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
      ]),
    );
  }
}

import 'package:basketball_academy/core/constants/platform_pricing.dart';
import 'package:intl/intl.dart';

double? _num(dynamic v) => (v as num?)?.toDouble();

String platformMoney(num amount, String currency) {
  final n = NumberFormat('#,##0.##', 'en').format(amount);
  return currency == 'USD' ? '\$$n' : '$n جنيه';
}

/// السعر المقترح من جدول الأسعار، أو null إن لم تكن باقة قياسية.
int? suggestedPlatformPrice({
  required int? packageSize,
  required int? durationMonths,
  required bool portal,
  required String currency,
}) {
  final prices = packagePricesEgp[packageSize];
  final i = const [1, 3, 6, 12].indexOf(durationMonths ?? 0);
  if (prices == null || i < 0) return null;
  final pricing = PlatformPricing.forCurrency(currency);
  return pricing.price(prices[i]) + (portal ? pricing.price(playerAccountsPriceEgp) : 0);
}

/// "باقة 300 لاعب" أو "باقة 300 (معدّلة 400)" أو "150 لاعب".
String platformPackageLabel(int? packageSize, int? maxPlayers) {
  if (packageSize == null) return maxPlayers == null ? '-' : '$maxPlayers لاعب';
  return maxPlayers == null || maxPlayers == packageSize
      ? 'باقة $packageSize لاعب'
      : 'باقة $packageSize (معدّلة $maxPlayers)';
}

/// سطر في سجل اشتراكات المنصة.
class PlatformRecord {
  final String id;
  final String academyName;
  final bool isRenewal;
  final int? packageSize;
  final int maxPlayers;
  final int? durationMonths;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool portalIncluded;
  final String currency;
  final double? amount;
  final bool paid;
  final String? paidOn;
  final String date;
  final String note;
  final bool voided;
  final bool isOld;
  final String createdByName;

  PlatformRecord.fromJson(Map<String, dynamic> j)
      : id = j['_id'] as String,
        academyName = j['academyName'] as String? ?? '',
        isRenewal = j['kind'] == 'renewal',
        packageSize = (j['packageSize'] as num?)?.toInt(),
        maxPlayers = (j['maxPlayers'] as num?)?.toInt() ?? 0,
        durationMonths = (j['durationMonths'] as num?)?.toInt(),
        startDate = DateTime.tryParse(j['startDate'] as String? ?? ''),
        endDate = DateTime.tryParse(j['endDate'] as String? ?? ''),
        portalIncluded = j['portalIncluded'] == true,
        currency = j['currency'] as String? ?? 'EGP',
        amount = _num(j['amount']),
        paid = j['paid'] == true,
        paidOn = j['paidOn'] as String?,
        date = j['date'] as String? ?? '',
        note = j['note'] as String? ?? '',
        voided = j['voided'] == true,
        isOld = j['source'] == 'backfill',
        createdByName = j['createdByName'] as String? ?? '';

  int? get suggestedPrice => suggestedPlatformPrice(
        packageSize: packageSize,
        durationMonths: durationMonths,
        portal: portalIncluded,
        currency: currency,
      );
}

/// بند في تقرير الإيرادات (شهر أو باقة أو أكاديمية).
class RevenueItem {
  final String label;
  final double amount;
  final int count;

  RevenueItem.fromJson(Map<String, dynamic> j)
      : label = (j['label'] ?? j['month']) as String? ?? '',
        amount = _num(j['amount']) ?? 0,
        count = (j['count'] as num?)?.toInt() ?? 0;
}

/// إيرادات عملة واحدة (الجنيه والدولار لا يُجمعان).
class CurrencyRevenue {
  final String currency;
  final double collected;
  final int paidCount;
  final double previous;
  final double? changePct;
  final double unpaidAmount;
  final int unpaidCount;
  final int unpaidWithoutAmount;
  final List<RevenueItem> months;
  final List<RevenueItem> byPackage;
  final List<RevenueItem> topAcademies;

  CurrencyRevenue.fromJson(Map<String, dynamic> j)
      : currency = j['currency'] as String,
        collected = _num(j['collected']) ?? 0,
        paidCount = (j['paidCount'] as num?)?.toInt() ?? 0,
        previous = _num(j['previous']) ?? 0,
        changePct = _num(j['changePct']),
        unpaidAmount = _num(j['unpaidAmount']) ?? 0,
        unpaidCount = (j['unpaidCount'] as num?)?.toInt() ?? 0,
        unpaidWithoutAmount = (j['unpaidWithoutAmount'] as num?)?.toInt() ?? 0,
        months = _items(j['months']),
        byPackage = _items(j['byPackage']),
        topAcademies = _items(j['topAcademies']);

  static List<RevenueItem> _items(dynamic v) => [
        for (final e in (v as List<dynamic>? ?? const []))
          RevenueItem.fromJson(e as Map<String, dynamic>),
      ];

  bool get isEmpty =>
      collected == 0 && unpaidCount == 0 && months.every((m) => m.amount == 0);
}
